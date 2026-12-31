//! Opens media files with FFmpeg and hands out stream descriptions and
//! compressed packets. Platform-neutral: no Apple APIs live here.

use std::collections::VecDeque;
use std::ffi::{CStr, CString, c_char, c_int};
use std::fmt;
use std::path::Path;
use std::ptr;
use std::time::Duration;

use tunnel_ffmpeg_sys as ff;

pub mod audio;
mod bits;
pub mod captions;
pub mod dovi;
pub mod eac3;
pub mod h264;
pub mod hevc;
mod link;
mod pictures;
mod read_ahead;
pub mod video;

pub use link::{LinkReader, set_reader as set_link_reader};
use pictures::{Picture, Pictures};
pub use read_ahead::Buffered;
use read_ahead::{AheadInput, ReadAhead};

/// FFmpeg's end-of-file error code: `-MKTAG('E','O','F',' ')`.
pub const AVERROR_EOF: i32 = -0x2046_4F45;
/// FFmpeg's code for a file that isn't what it should be: `-MKTAG('I','N','D','A')`.
const AVERROR_INVALIDDATA: i32 = -0x4144_4E49;
/// Marks a timestamp FFmpeg doesn't know.
pub const NO_TIMESTAMP: i64 = i64::MIN;

const AV_PKT_FLAG_KEY: c_int = 0x0001;
const AV_DISPOSITION_DEFAULT: c_int = 1 << 0;
const AV_DISPOSITION_COMMENT: c_int = 1 << 3;
const AV_DISPOSITION_FORCED: c_int = 1 << 6;
const AV_DISPOSITION_HEARING_IMPAIRED: c_int = 1 << 7;
const AV_DISPOSITION_VISUAL_IMPAIRED: c_int = 1 << 8;
const AV_DISPOSITION_ATTACHED_PIC: c_int = 1 << 10;
const AV_DISPOSITION_DESCRIPTIONS: c_int = 1 << 17;
const AV_TIME_BASE: f64 = 1_000_000.0;
/// How far before a jump's target a broadcast stream is searched for a full picture, in
/// microseconds: they come every half second to two seconds in most, ten at the outside.
const LOOK_BACK: [i64; 4] = [1_000_000, 3_000_000, 8_000_000, 20_000_000];
/// The same for Windows Media and Flash files: most jumps land well, so the first try is the
/// target itself. (Flash files end with a marker that passes for a full picture.)
const LOOK_BACK_INDEXED: [i64; 4] = [0, 3_000_000, 10_000_000, 30_000_000];
/// Packets read at most to learn what a file's headers leave out, or to find a full picture.
const MOST_READ_AHEAD: usize = 4_000;

/// An error from FFmpeg or from Tunnel's own checks.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Error {
    /// The FFmpeg error code, or -1 for Tunnel's own errors.
    pub code: i32,
    pub message: String,
}

impl Error {
    fn from_av(code: i32) -> Self {
        Self {
            code,
            message: error_string(code),
        }
    }

    fn other(message: impl Into<String>) -> Self {
        Self {
            code: -1,
            message: message.into(),
        }
    }
}

impl fmt::Display for Error {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{} ({})", self.message, self.code)
    }
}

impl std::error::Error for Error {}

/// FFmpeg's "not now: hand over more, or take what's ready" (`AVERROR(EAGAIN)` on macOS).
pub(crate) fn averror_eagain() -> i32 {
    -35
}

/// Human-readable text for an FFmpeg error code.
pub fn error_string(code: i32) -> String {
    let mut buf = [0 as c_char; 128];
    // SAFETY: the buffer and its length are valid; av_strerror always terminates it.
    unsafe {
        ff::av_strerror(code, buf.as_mut_ptr(), buf.len());
        CStr::from_ptr(buf.as_ptr()).to_string_lossy().into_owned()
    }
}

/// The licence the linked FFmpeg was built under, e.g. "LGPL version 2.1 or later".
pub fn ffmpeg_license() -> String {
    // SAFETY: avutil_license returns a static, NUL-terminated string.
    unsafe {
        CStr::from_ptr(ff::avutil_license())
            .to_string_lossy()
            .into_owned()
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum MediaKind {
    Video,
    Audio,
    Subtitle,
    /// A file carried inside the container, such as a font for styled subtitles.
    Attachment,
    Other,
}

/// The codecs Tunnel cares about by name; everything else is `Other`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Codec {
    Hevc,
    H264,
    Av1,
    Vp9,
    Mpeg2,
    Mpeg4,
    Vc1,
    Eac3,
    Ac3,
    Aac,
    Alac,
    Flac,
    Opus,
    Mp3,
    Mp2,
    TrueHd,
    Dts,
    Vorbis,
    /// Uncompressed PCM, any sample format.
    Pcm,
    Ass,
    Srt,
    Pgs,
    VobSub,
    /// TV's picture subtitles.
    DvbSub,
    /// DivX's picture subtitles.
    Xsub,
    WebVtt,
    /// The text subtitles of MP4 files.
    MovText,
    Other,
}

impl Codec {
    fn from_av(id: ff::AVCodecID) -> Self {
        match id {
            ff::AV_CODEC_ID_HEVC => Codec::Hevc,
            ff::AV_CODEC_ID_H264 => Codec::H264,
            ff::AV_CODEC_ID_AV1 => Codec::Av1,
            ff::AV_CODEC_ID_VP9 => Codec::Vp9,
            ff::AV_CODEC_ID_MPEG2VIDEO => Codec::Mpeg2,
            ff::AV_CODEC_ID_MPEG4 => Codec::Mpeg4,
            ff::AV_CODEC_ID_VC1 => Codec::Vc1,
            ff::AV_CODEC_ID_EAC3 => Codec::Eac3,
            ff::AV_CODEC_ID_AC3 => Codec::Ac3,
            ff::AV_CODEC_ID_AAC => Codec::Aac,
            ff::AV_CODEC_ID_ALAC => Codec::Alac,
            ff::AV_CODEC_ID_FLAC => Codec::Flac,
            ff::AV_CODEC_ID_OPUS => Codec::Opus,
            ff::AV_CODEC_ID_MP3 => Codec::Mp3,
            ff::AV_CODEC_ID_MP2 => Codec::Mp2,
            ff::AV_CODEC_ID_TRUEHD | ff::AV_CODEC_ID_MLP => Codec::TrueHd,
            ff::AV_CODEC_ID_DTS => Codec::Dts,
            ff::AV_CODEC_ID_VORBIS => Codec::Vorbis,
            ff::AV_CODEC_ID_PCM_S16LE
            | ff::AV_CODEC_ID_PCM_S16BE
            | ff::AV_CODEC_ID_PCM_S24LE
            | ff::AV_CODEC_ID_PCM_S24BE
            | ff::AV_CODEC_ID_PCM_S32LE
            | ff::AV_CODEC_ID_PCM_S32BE
            | ff::AV_CODEC_ID_PCM_F32LE
            | ff::AV_CODEC_ID_PCM_F32BE
            | ff::AV_CODEC_ID_PCM_F64LE
            | ff::AV_CODEC_ID_PCM_F64BE => Codec::Pcm,
            ff::AV_CODEC_ID_ASS | ff::AV_CODEC_ID_SSA => Codec::Ass,
            ff::AV_CODEC_ID_SUBRIP | ff::AV_CODEC_ID_TEXT => Codec::Srt,
            ff::AV_CODEC_ID_MOV_TEXT => Codec::MovText,
            ff::AV_CODEC_ID_HDMV_PGS_SUBTITLE => Codec::Pgs,
            ff::AV_CODEC_ID_DVD_SUBTITLE => Codec::VobSub,
            ff::AV_CODEC_ID_DVB_SUBTITLE => Codec::DvbSub,
            ff::AV_CODEC_ID_XSUB => Codec::Xsub,
            ff::AV_CODEC_ID_WEBVTT => Codec::WebVtt,
            _ => Codec::Other,
        }
    }

    /// A four-character code shared with the app layer. Audio codes match
    /// Apple's `kAudioFormat…` values where Apple has one. Zero for `Other`.
    pub fn fourcc(self) -> u32 {
        let code: &[u8; 4] = match self {
            Codec::Hevc => b"hvc1",
            Codec::H264 => b"avc1",
            Codec::Av1 => b"av01",
            Codec::Vp9 => b"vp09",
            Codec::Mpeg2 => b"mp2v",
            Codec::Mpeg4 => b"mp4v",
            Codec::Vc1 => b"vc-1",
            Codec::Eac3 => b"ec-3",
            Codec::Ac3 => b"ac-3",
            Codec::Aac => b"aac ",
            Codec::Alac => b"alac",
            Codec::Flac => b"flac",
            Codec::Opus => b"opus",
            Codec::Mp3 => b".mp3",
            Codec::Mp2 => b".mp2",
            Codec::TrueHd => b"mlpa",
            Codec::Dts => b"dtsc",
            Codec::Vorbis => b"vorb",
            Codec::Pcm => b"lpcm",
            Codec::Ass => b"ass ",
            Codec::Srt => b"srt ",
            Codec::Pgs => b"pgs ",
            Codec::VobSub => b"vobs",
            Codec::DvbSub => b"dvbs",
            Codec::Xsub => b"xsub",
            Codec::WebVtt => b"wvtt",
            Codec::MovText => b"tx3g",
            Codec::Other => return 0,
        };
        u32::from_be_bytes(*code)
    }
}

/// HDR mastering display colour volume (SMPTE ST 2086).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct MasteringDisplay {
    /// Red, green and blue primaries as CIE 1931 (x, y).
    pub primaries: [[f64; 2]; 3],
    pub white_point: [f64; 2],
    /// In candela per square metre.
    pub min_luminance: f64,
    pub max_luminance: f64,
}

/// HDR content light level (MaxCLL and MaxFALL, in nits).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct ContentLight {
    pub max_cll: u32,
    pub max_fall: u32,
}

/// The Dolby Vision configuration record from the container.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct DolbyVision {
    pub version_major: u8,
    pub version_minor: u8,
    pub profile: u8,
    pub level: u8,
    pub rpu_present: bool,
    pub el_present: bool,
    pub bl_present: bool,
    pub bl_signal_compatibility_id: u8,
    pub md_compression: u8,
}

impl DolbyVision {
    /// The ISO-BMFF box this record travels in: `dvcC` up to profile 7,
    /// `dvvC` for profiles 8–10, `dvwC` above that.
    pub fn box_type(&self) -> [u8; 4] {
        match self.profile {
            0..=7 => *b"dvcC",
            8..=10 => *b"dvvC",
            _ => *b"dvwC",
        }
    }

    /// The 24-byte `DOVIDecoderConfigurationRecord`, as Apple expects it in a
    /// format description's sample-description extension atoms.
    pub fn config_record(&self) -> [u8; 24] {
        let mut record = [0u8; 24];
        record[0] = if self.version_major == 0 {
            1
        } else {
            self.version_major
        };
        record[1] = self.version_minor;
        let bits: u16 = (u16::from(self.profile & 0x7F) << 9)
            | (u16::from(self.level & 0x3F) << 3)
            | (u16::from(self.rpu_present) << 2)
            | (u16::from(self.el_present) << 1)
            | u16::from(self.bl_present);
        record[2..4].copy_from_slice(&bits.to_be_bytes());
        record[4] =
            ((self.bl_signal_compatibility_id & 0x0F) << 4) | ((self.md_compression & 0x03) << 2);
        record
    }
}

/// Everything the app needs to describe one stream to Apple's renderers.
#[derive(Debug, Clone)]
pub struct StreamInfo {
    pub index: usize,
    pub kind: MediaKind,
    pub codec: Codec,
    pub codec_name: String,
    /// (numerator, denominator) of the stream's time base.
    pub time_base: (i32, i32),
    /// Codec configuration, e.g. the `hvcC` record for HEVC in MKV or MP4.
    pub extradata: Vec<u8>,
    pub profile: i32,
    pub level: i32,
    pub width: i32,
    pub height: i32,
    pub sample_aspect_ratio: (i32, i32),
    pub frame_rate: (i32, i32),
    /// Whether the engine has a decoder for it: pictures ([`video`]) and sound ([`audio`]).
    pub decodable: bool,
    /// H.264 whose pictures may be made of two halves (`Fields`).
    pub interlaced: bool,
    /// H.264 and HEVC: how many pictures can be stored before one that's shown ahead of them.
    pub reorder: u32,
    /// Luma bit depth, from the stream's own header or its decoder; 0 when unknown.
    pub bit_depth: u8,
    /// ITU-T H.273 code points (FFmpeg's `AVCOL_*` values).
    pub color_primaries: i32,
    pub color_transfer: i32,
    pub color_matrix: i32,
    /// 0 unknown, 1 limited (TV), 2 full (PC).
    pub color_range: i32,
    pub mastering_display: Option<MasteringDisplay>,
    pub content_light: Option<ContentLight>,
    /// The Dolby Vision configuration the packets match: the container's
    /// record, or the converted one when the engine converts the stream.
    pub dolby_vision: Option<DolbyVision>,
    /// The container's own record when the engine converts the stream
    /// (profile 7 to 8.1, see [`dovi`]); `None` otherwise.
    pub dolby_vision_source: Option<DolbyVision>,
    pub sample_rate: i32,
    pub channels: i32,
    /// FFmpeg's channel bits (WAVE order) when the container says; 0 otherwise.
    pub channel_mask: u64,
    pub frame_size: i32,
    pub is_default: bool,
    pub is_forced: bool,
    /// Someone says what can be seen, for viewers who can't.
    pub is_described: bool,
    /// Subtitles that say what can be heard too, for viewers who can't.
    pub is_for_deaf: bool,
    /// Someone talks over the film: a director, say.
    pub is_commentary: bool,
    pub language: Option<String>,
    pub title: Option<String>,
    /// For attachments: the file's name and MIME type, with its bytes in `extradata`.
    pub filename: Option<String>,
    pub mime_type: Option<String>,
}

/// One compressed packet. Borrowed from the demuxer until the next read or seek.
#[derive(Debug)]
pub struct Packet<'a> {
    pub stream_index: usize,
    /// In the stream's time base; `NO_TIMESTAMP` when unknown.
    pub pts: i64,
    pub dts: i64,
    pub duration: i64,
    pub keyframe: bool,
    /// For H.264 (what the engine decodes says it with each frame).
    pub fields: h264::Fields,
    pub data: &'a [u8],
    /// This stream's setup bytes (and maybe its size and colours) changed: ask for
    /// `streams()` again before describing this packet to Apple.
    pub new_setup: bool,
}

/// What the engine does to one stream's packets on their way out.
#[derive(Debug, Default)]
struct Conversion {
    /// H.264 or HEVC stored with start codes, as in MPEG transport streams.
    pictures: Option<Pictures>,
    /// Interlaced H.264 that needs no other change.
    fields: Option<pictures::FieldOrder>,
    /// Dolby Vision profile 7, handed over as 8.1.
    dolby: Option<dovi::Profile7To81>,
    /// AAC with a header on every packet (ADTS), which Apple doesn't want.
    adts: bool,
    /// Dolby Digital Plus of which no packet has been seen: only they say how many channels it has.
    unheard: bool,
}

/// An FFmpeg packet kept for later.
struct KeptPacket(*mut ff::AVPacket);

impl Drop for KeptPacket {
    fn drop(&mut self) {
        // SAFETY: allocated by FFmpeg, freed exactly once.
        unsafe { ff::av_packet_free(&mut self.0) };
    }
}

/// A chapter marker in a file (MKV and MP4 carry them): where it starts and
/// ends, in seconds, and its name if it has one.
#[derive(Debug, Clone, PartialEq)]
pub struct Chapter {
    pub start: f64,
    pub end: f64,
    pub title: Option<String>,
}

/// An open media file.
pub struct Demuxer {
    ctx: *mut ff::AVFormatContext,
    packet: *mut ff::AVPacket,
    streams: Vec<StreamInfo>,
    /// Per stream: what its packets need.
    conversions: Vec<Conversion>,
    /// The last converted packet.
    converted: Vec<u8>,
    /// Packets read ahead, in order, to hand out before reading on.
    replay: VecDeque<KeptPacket>,
    /// Converted pictures to hand out first, and the last one handed out.
    ready: VecDeque<Picture>,
    current: Option<Picture>,
    /// Setup bytes a stream no longer uses: the app may still point at them.
    retired: Vec<Vec<u8>>,
    /// Where the file's own clock starts, in microseconds. Broadcast streams start it
    /// anywhere (a recording at hours, a Blu-ray at 11 minutes), so theirs is taken off
    /// every time, and films start at zero; 0 for every other kind of file.
    start: i64,
    /// A broadcast stream, a transport stream (.ts, .m2ts) or a program stream (.mpg, .vob):
    /// no index, so jumps have to look for a full picture, and the pictures' own word on their
    /// shape beats the file's.
    broadcast: bool,
    /// The transport kind of the two.
    transport_stream: bool,
    /// How far back jumps look for a full picture, where the file may have no index.
    look_back: Option<&'static [i64; 4]>,
    /// AVI and Matroska may give only the order pictures are decoded in, not when they show.
    may_be_untimed: bool,
    /// The stream seeks go by once the demuxer reads only one stream (`read_only`); -1 before.
    seek_stream: i32,
    /// Whether the file's index lists the packets of the stream `read_only` chose. Known from the
    /// first `seek_listed` on.
    lists_stream: Option<bool>,
    /// The listed packets `read` hands out, after `seek_listed`.
    listed: Option<Listed>,
    /// Reads the file ahead, for one on a network drive (`open_ahead`). Let go of after `ctx`.
    ahead: Option<AheadInput>,
}

/// Packets of one stream being read by the file's own index: those that begin after `after` and no
/// later than `to` (seconds).
struct Listed {
    stream: usize,
    after: f64,
    to: f64,
    /// When the last packet kept at the place being read begins; `None` between two places.
    last: Option<f64>,
}

/// Matroska keeps whole milliseconds: times closer than this are the same.
const SAME_TIME: f64 = 0.0005;

// SAFETY: the FFmpeg context is only used through `&self`/`&mut self`, so
// moving the demuxer to another thread is fine; it is not `Sync`.
unsafe impl Send for Demuxer {}

impl Demuxer {
    /// Opens a file and reads enough of it to describe every stream. A film at the end of a web
    /// link is read here and there this way, a little at a time, for as long as each read takes.
    pub fn open(path: &Path) -> Result<Self, Error> {
        if link::is_link(path) {
            return Self::open_reading(path, 0, read_ahead::PATIENCE_OPENING);
        }
        Self::open_from(path, None)
    }

    /// The same for a file on a network drive or in the cloud, or at the end of a web link: a
    /// thread of its own keeps `bytes` of
    /// it read ahead. Opening waits this long for a file that comes slowly (but not for one that
    /// can't be read).
    pub fn open_ahead(path: &Path, bytes: u64, patience: Duration) -> Result<Self, Error> {
        let demuxer = Self::open_reading(path, bytes, patience)?;
        if let Some(ahead) = &demuxer.ahead {
            ahead.reader().opened();
        }
        Ok(demuxer)
    }

    fn open_reading(path: &Path, bytes: u64, patience: Duration) -> Result<Self, Error> {
        let reader = ReadAhead::open(path, bytes, patience)
            .map_err(|e| Error::from_av(-e.raw_os_error().unwrap_or(5)))?;
        let gave_up = reader.given_up();
        let demuxer = Self::open_from(path, Some(AheadInput::new(reader)?));
        // FFmpeg takes a read that gave up for the file's end, and may even open what came before.
        if gave_up() {
            return Err(Error::from_av(read_ahead::TIMED_OUT));
        }
        demuxer
    }

    /// How much is read ahead of the player; `None` for a file that isn't (`open`).
    pub fn buffered(&self) -> Option<Buffered> {
        self.ahead.as_ref().map(|a| a.reader().buffered())
    }

    /// Changes how much is kept read ahead, now that the film's length is known, say.
    pub fn set_ahead(&self, bytes: u64) {
        if let Some(ahead) = &self.ahead {
            ahead.reader().set_ahead(bytes);
        }
    }

    fn open_from(path: &Path, ahead: Option<AheadInput>) -> Result<Self, Error> {
        let name = if link::is_link(path) {
            link::file_name(path)
        } else {
            path.as_os_str().as_encoded_bytes()
        };
        let c_path = CString::new(name).map_err(|_| Error::other("path contains a NUL byte"))?;
        let mut ctx: *mut ff::AVFormatContext = ptr::null_mut();
        if let Some(ahead) = &ahead {
            // SAFETY: a new context, given its input before it's opened, as FFmpeg asks.
            unsafe {
                ctx = ff::avformat_alloc_context();
                if ctx.is_null() {
                    return Err(Error::other("out of memory"));
                }
                (*ctx).pb = ahead.context();
            }
        }
        // SAFETY: `ctx` is a valid out-pointer and `c_path` outlives the call.
        let rc = unsafe {
            ff::avformat_open_input(&mut ctx, c_path.as_ptr(), ptr::null(), ptr::null_mut())
        };
        if rc < 0 {
            return Err(Error::from_av(rc));
        }
        // SAFETY: FFmpeg names every input format with a static string.
        let container = unsafe { CStr::from_ptr((*(*ctx).iformat).name) };
        // Bare pictures without a file around them (or damage that looks like it): no times, no
        // sound, no jumps. FFmpeg knows them only to recognise what's inside a program stream.
        if [c"mpegvideo", c"h264", c"hevc"].contains(&container) {
            unsafe { ff::avformat_close_input(&mut ctx) };
            return Err(Error::from_av(AVERROR_INVALIDDATA));
        }
        // SAFETY: `ctx` was just opened successfully.
        let rc = unsafe { ff::avformat_find_stream_info(ctx, ptr::null_mut()) };
        if rc < 0 {
            unsafe { ff::avformat_close_input(&mut ctx) };
            return Err(Error::from_av(rc));
        }
        let packet = unsafe { ff::av_packet_alloc() };
        if packet.is_null() {
            unsafe { ff::avformat_close_input(&mut ctx) };
            return Err(Error::other("out of memory"));
        }
        // SAFETY: `ctx` is open and its streams are initialised.
        let streams = unsafe { read_streams(ctx) };
        let transport_stream = container == c"mpegts";
        let broadcast = transport_stream || container == c"mpeg";
        let start_time = unsafe { (*ctx).start_time };
        let mut demuxer = Self {
            ctx,
            packet,
            conversions: streams.iter().map(|_| Conversion::default()).collect(),
            streams,
            converted: Vec::new(),
            replay: VecDeque::new(),
            ready: VecDeque::new(),
            current: None,
            retired: Vec::new(),
            start: if broadcast && start_time != NO_TIMESTAMP {
                start_time
            } else {
                0
            },
            broadcast,
            transport_stream,
            look_back: if broadcast {
                Some(&LOOK_BACK)
            } else if container == c"asf" || container == c"flv" {
                Some(&LOOK_BACK_INDEXED)
            } else {
                None
            },
            may_be_untimed: container == c"avi" || container == c"matroska,webm",
            seek_stream: -1,
            lists_stream: None,
            listed: None,
            ahead,
        };
        demuxer.prepare(broadcast || container == c"avi");
        Ok(demuxer)
    }

    /// Works out what each stream's packets need, and corrects what the container says about
    /// it before the app sees it. `bare`: the kind of file that may leave setup bytes out.
    fn prepare(&mut self, bare: bool) {
        for (info, conversion) in self.streams.iter().zip(&mut self.conversions) {
            let missing = bare && info.extradata.is_empty();
            match info.codec {
                Codec::H264 | Codec::Hevc
                    if missing
                        || pictures::has_start_code(&info.extradata)
                        || bare && info.codec == Codec::H264 =>
                {
                    let frame = one_frame(info.frame_rate, info.time_base);
                    conversion.pictures = Some(Pictures::new(
                        info.codec,
                        &info.extradata,
                        frame,
                        self.transport_stream,
                    ));
                }
                Codec::H264 => conversion.fields = pictures::FieldOrder::new(&info.extradata),
                Codec::Aac if missing => conversion.adts = true,
                Codec::Eac3 => conversion.unheard = true,
                _ => {}
            }
        }
        if self
            .conversions
            .iter()
            .any(|c| c.adts || c.unheard || c.pictures.is_some())
        {
            self.read_ahead();
        }
        for (info, conversion) in self.streams.iter_mut().zip(&mut self.conversions) {
            if let Some(setup) = conversion.pictures.as_ref().and_then(Pictures::setup) {
                apply_setup(info, setup);
            }
            info.interlaced |= conversion.fields.is_some();
            if info.codec == Codec::H264
                && let Some((_, units)) = h264::avcc_units(&info.extradata)
                && let Some(sps) = units.into_iter().find_map(h264::parse_sps)
            {
                info.reorder = sps.reorder;
            }
            conversion.dolby = prepare_stream(info);
        }
    }

    /// Reads the first packets, to learn from them what the file's headers left out; they're
    /// handed out again afterwards. Stops as soon as nothing is missing.
    fn read_ahead(&mut self) {
        /// Enough pictures to see how far apart they are in display order.
        const PICTURES: usize = 24;
        /// As far as it's worth looking for a sound's true channels: a track that begins later keeps
        /// the number FFmpeg gave it. (FFmpeg has read most of this already, to recognise the streams.)
        const WORTH_HEARING: usize = 8_000_000;
        let mut untimed: Vec<usize> = vec![0; self.streams.len()];
        let mut seen = vec![false; self.streams.len()];
        let mut bytes = 0;
        while self.replay.len() < MOST_READ_AHEAD {
            let missing = (0..self.streams.len()).any(|i| {
                let c = &self.conversions[i];
                c.adts && self.streams[i].extradata.is_empty()
                    || c.unheard && bytes < WORTH_HEARING
                    || c.pictures.as_ref().is_some_and(|p| p.setup().is_none())
                    || c.pictures.is_some() && (!seen[i] || (1..PICTURES).contains(&untimed[i]))
            });
            if !missing || !matches!(self.fetch(), Ok(true)) {
                break;
            }
            // SAFETY: `packet` holds what `fetch` just read.
            let p = unsafe { &*self.packet };
            let index = p.stream_index as usize;
            let untimed_here = p.pts == NO_TIMESTAMP;
            // SAFETY: the bytes are read before the packet moves on.
            let data = unsafe { packet_data(p) };
            bytes += data.len();
            if let Some(conversion) = self.conversions.get_mut(index) {
                seen[index] = true;
                if conversion.unheard && !data.is_empty() {
                    conversion.unheard = false;
                    if let Some(sound) = eac3::describe(data) {
                        self.streams[index].channels = sound.channels as i32;
                        self.streams[index].channel_mask = sound.channel_mask;
                    }
                }
                if let Some(pictures) = &mut conversion.pictures {
                    if pictures.setup().is_none() {
                        pictures.learn(data);
                    }
                    untimed[index] += usize::from(untimed_here || untimed[index] > 0);
                }
                if conversion.adts && self.streams[index].extradata.is_empty() {
                    match Adts::parse(data) {
                        Some(header) => header.describe(&mut self.streams[index]),
                        // Not what it looked like: leave this stream's packets alone.
                        None => conversion.adts = false,
                    }
                }
            }
            if !self.keep() {
                break;
            }
        }
        for (index, conversion) in self.conversions.iter_mut().enumerate() {
            if let Some(pictures) = &mut conversion.pictures
                && untimed[index] > 0
            {
                // SAFETY: kept packets own their bytes.
                pictures.learn_step(self.replay.iter().filter_map(|kept| unsafe {
                    let p = &*kept.0;
                    (p.stream_index as usize == index).then(|| packet_data(p))
                }));
            }
        }
    }

    /// Moves the packet just read to the end of `replay`. False when memory runs out.
    fn keep(&mut self) -> bool {
        // SAFETY: both packets are valid; the bytes move without being copied.
        unsafe {
            let kept = ff::av_packet_alloc();
            if kept.is_null() {
                return false;
            }
            ff::av_packet_move_ref(kept, self.packet);
            self.replay.push_back(KeptPacket(kept));
        }
        true
    }

    /// Reads only `stream` from now on (a second reader for a subtitle track, say), plus the
    /// keyframes of the stream seeks go by, the picture's: they say how far reading has got, so
    /// a reader looking for lines that aren't there knows when to stop. FFmpeg skips every other
    /// packet. Seeks still go by the picture's index, so they stay quick.
    pub fn read_only(&mut self, stream: usize) {
        // SAFETY: `ctx` is open; `streams` holds `nb_streams` valid pointers.
        unsafe {
            self.seek_stream = ff::av_find_default_stream_index(self.ctx);
            let ctx = &*self.ctx;
            for i in 0..ctx.nb_streams as usize {
                let st = *ctx.streams.add(i);
                (*st).discard = if i == stream {
                    ff::AVDISCARD_DEFAULT
                } else if i as i32 == self.seek_stream {
                    ff::AVDISCARD_NONKEY
                } else {
                    ff::AVDISCARD_ALL
                };
            }
        }
        let seek_stream = self.seek_stream;
        self.replay.retain(|kept| {
            // SAFETY: a kept packet is valid until it's dropped.
            let index = unsafe { (*kept.0).stream_index };
            index == stream as i32 || index == seek_stream
        });
    }

    /// For a one-track reader (`read_only` first): from now on, `read` hands out only the packets
    /// of `stream` that begin after `after` and no later than `to` (seconds), then the end. It
    /// goes straight to them by the file's own index, and reads one cluster of the file for each,
    /// a few megabytes at most, where ten seconds of a heavy film are a hundred.
    ///
    /// An error when the file doesn't list that stream: only Matroska does, and not every one.
    pub fn seek_listed(&mut self, stream: usize, after: f64, to: f64) -> Result<(), Error> {
        let not_listed = || Error::other("the file has no index of this stream");
        // SAFETY: `ctx` is open, and FFmpeg names every input format with a static string.
        let container = unsafe { CStr::from_ptr((*(*self.ctx).iformat).name) };
        let (Some(st), Some(picture)) = (
            self.av_stream(stream),
            self.seek_stream().and_then(|i| self.av_stream(i)),
        ) else {
            return Err(not_listed());
        };
        if !container.to_bytes().starts_with(b"matroska") || st == picture {
            return Err(not_listed());
        }
        if self.lists_stream.is_none() {
            // FFmpeg reads the index at the first jump. It also adds what it comes across by
            // itself while it looks, so an index counts only if it reaches well into the film.
            let before = index_length(st);
            self.seek(0.0)?;
            let reaches = index_length(picture).checked_sub(1).is_some_and(|last| {
                self.index_entry(picture, last).1 > self.duration_seconds() / 2.0
            });
            let lists = reaches && index_length(st) > before;
            self.lists_stream = Some(lists);
            // The sound says how far reading has got: small packets, evenly spread.
            let is_sound = |s: &&StreamInfo| s.kind == MediaKind::Audio;
            let sound = self.streams.iter().find(is_sound).map(|s| s.index);
            if let Some(sound) = sound.and_then(|i| self.av_stream(i)).filter(|_| lists) {
                // SAFETY: the stream belongs to the open `ctx`.
                unsafe { (*sound).discard = ff::AVDISCARD_DEFAULT };
            }
        }
        if self.lists_stream != Some(true) {
            return Err(not_listed());
        }
        self.replay.clear();
        self.ready.clear();
        self.listed = Some(Listed {
            stream,
            after,
            to,
            last: None,
        });
        Ok(())
    }

    /// When the pictures a player can begin at are (seconds, in order), by the file's own index.
    /// None when it has no index, or one that doesn't reach across the film. In MP4 these are the
    /// times they're decoded, a moment before they show.
    pub fn keyframes(&mut self) -> Option<Vec<f64>> {
        if self.look_back.is_some() {
            return None;
        }
        self.seek(0.0).ok()?; // (FFmpeg reads Matroska's index at the first jump)
        let picture = self.picture_stream().and_then(|i| self.av_stream(i))?;
        let mut times: Vec<f64> = (0..index_length(picture))
            .filter_map(|i| {
                // SAFETY: `picture` belongs to the open `ctx`, and `i` is below its index's length.
                let flags = unsafe { (*ff::avformat_index_get_entry(picture, i)).flags() };
                (flags & AVINDEX_KEYFRAME != 0).then(|| self.index_entry(picture, i).1)
            })
            .collect();
        times.sort_by(f64::total_cmp);
        times.dedup();
        let far = self.duration_seconds() - 60.0;
        (*times.last()? >= far.min(self.duration_seconds() / 2.0)).then_some(times)
    }

    /// An entry of a stream's index: the place in the file, and the time in seconds.
    fn index_entry(&self, st: *mut ff::AVStream, i: i32) -> (i64, f64) {
        // SAFETY: `st` belongs to the open `ctx`, and `i` is below its index's length. The entry
        // is copied before anything else touches the demuxer.
        unsafe {
            let entry = &*ff::avformat_index_get_entry(st, i);
            let base = (*st).time_base;
            let unit = f64::from(base.num) / f64::from(base.den);
            let start = self.start as f64 / AV_TIME_BASE;
            (entry.pos, entry.timestamp as f64 * unit - start)
        }
    }

    /// Goes to the next place that holds packets of `listed`. False when there are no more.
    fn next_place(&mut self) -> Result<bool, Error> {
        let Some(&Listed {
            stream, after, to, ..
        }) = self.listed.as_ref()
        else {
            return Ok(false);
        };
        let Some(st) = self.av_stream(stream) else {
            return Ok(false);
        };
        let count = index_length(st);
        let (mut i, mut end) = (0, count);
        while i < end {
            let middle = i + (end - i) / 2;
            if self.index_entry(st, middle).1 <= after + SAME_TIME {
                i = middle + 1;
            } else {
                end = middle;
            }
        }
        if i >= count || self.index_entry(st, i).1 > to + SAME_TIME {
            return Ok(false);
        }
        let (place, mut last) = self.index_entry(st, i);
        for next in i + 1..count {
            let (at, time) = self.index_entry(st, next);
            if at != place || time > to + SAME_TIME {
                break;
            }
            last = time;
        }
        // A jump by the picture leaves FFmpeg's reader at the start of a cluster, with nothing
        // read yet; moving to another cluster's start then is the same to it. (Its own jump to a
        // stream's last listed packet would read on to the end of the file.)
        self.seek_file(0)?;
        // SAFETY: `ctx` is open and reads from a file.
        let rc = unsafe { ff::avio_seek((*self.ctx).pb, place, 0) };
        if rc < 0 {
            return Err(Error::from_av(rc as i32));
        }
        if let Some(listed) = &mut self.listed {
            listed.last = Some(last);
        }
        Ok(true)
    }

    /// The next of the `listed` packets into `packet`. False after the last.
    fn next_listed(&mut self) -> Result<bool, Error> {
        loop {
            let last = match self.listed.as_ref().and_then(|l| l.last) {
                Some(last) => last,
                None if self.next_place()? => continue,
                None => return Ok(false),
            };
            let more = self.next_packet()?;
            let Some(listed) = &mut self.listed else {
                return Ok(false);
            };
            // SAFETY: `packet` is valid, and its stream is one of `ctx`'s.
            let (index, time, sound) = unsafe {
                let p = &*self.packet;
                let st = &**(*self.ctx).streams.add(p.stream_index as usize);
                let unit = f64::from(st.time_base.num) / f64::from(st.time_base.den);
                let sound = (*st.codecpar).codec_type == ff::AVMEDIA_TYPE_AUDIO;
                (p.stream_index as usize, p.pts as f64 * unit, sound)
            };
            let past = if !more {
                true
            } else if index == listed.stream {
                if time > listed.after + SAME_TIME && time <= last + SAME_TIME {
                    return Ok(true);
                }
                time > last
            } else {
                // Lines can share a start, and lie a little after the sound of that moment.
                time > last + if sound { 0.25 } else { 2.0 }
            };
            if past {
                listed.after = last;
                listed.last = None;
            }
        }
    }

    /// The stream a one-track reader's seeks go by, whose keyframes it also returns.
    pub fn seek_stream(&self) -> Option<usize> {
        usize::try_from(self.seek_stream).ok()
    }

    pub fn streams(&self) -> &[StreamInfo] {
        &self.streams
    }

    /// The FFmpeg stream behind `index`, for decoders in this crate.
    pub(crate) fn av_stream(&self, index: usize) -> Option<*mut ff::AVStream> {
        // SAFETY: `ctx` is open; the index is checked against its stream count.
        unsafe {
            let ctx = &*self.ctx;
            (index < ctx.nb_streams as usize).then(|| *ctx.streams.add(index))
        }
    }

    /// Whether the file may leave out when its pictures show (see [`video`]).
    pub(crate) fn may_be_untimed(&self) -> bool {
        self.may_be_untimed
    }

    /// The packet the last `read` returned (FFmpeg's own, with side data).
    pub(crate) fn current_packet(&self) -> *const ff::AVPacket {
        self.packet
    }

    /// For a stream converted from Dolby Vision profile 7: what its
    /// enhancement layer carried, once the first RPU has been read.
    pub fn dolby_vision_enhancement_layer(&self, stream: usize) -> Option<dovi::EnhancementLayer> {
        self.conversions
            .get(stream)?
            .dolby
            .as_ref()?
            .enhancement_layer()
    }

    /// The file's chapter markers, in the order the file lists them.
    pub fn chapters(&self) -> Vec<Chapter> {
        // SAFETY: `ctx` is open; the index is checked against its chapter count,
        // and each chapter and its metadata live as long as the context.
        unsafe {
            let ctx = &*self.ctx;
            if ctx.chapters.is_null() {
                return Vec::new();
            }
            (0..ctx.nb_chapters as usize)
                .filter_map(|i| {
                    let chapter = (*ctx.chapters.add(i)).as_ref()?;
                    let base = chapter.time_base;
                    if base.den == 0 {
                        return None;
                    }
                    let unit = base.num as f64 / base.den as f64;
                    Some(Chapter {
                        start: chapter.start as f64 * unit,
                        end: chapter.end as f64 * unit,
                        title: dict_value(chapter.metadata, c"title"),
                    })
                })
                .collect()
        }
    }

    /// The file's duration in seconds, or 0 when unknown.
    pub fn duration_seconds(&self) -> f64 {
        // SAFETY: `ctx` is valid for the demuxer's lifetime.
        let duration = unsafe { (*self.ctx).duration };
        if duration == NO_TIMESTAMP || duration <= 0 {
            0.0
        } else {
            duration as f64 / AV_TIME_BASE
        }
    }

    /// Reads the next packet of the file into `packet`, its times counted from the film's
    /// start. False at the end of the file.
    fn fetch(&mut self) -> Result<bool, Error> {
        // SAFETY: `ctx` and `packet` are valid.
        unsafe {
            ff::av_packet_unref(self.packet);
            let rc = ff::av_read_frame(self.ctx, self.packet);
            // A failed read (a drive pulled out mid-film, say) can surface as the
            // end of the file, or as one cut-short packet before the error. The
            // file's I/O context keeps the real error: report that instead.
            let pb = (*self.ctx).pb;
            let io_error = if pb.is_null() { 0 } else { (*pb).error };
            if io_error < 0 && (rc >= 0 || rc == AVERROR_EOF) {
                ff::av_packet_unref(self.packet);
                return Err(Error::from_av(io_error));
            }
            if rc == AVERROR_EOF {
                return Ok(false);
            }
            if rc < 0 {
                return Err(Error::from_av(rc));
            }
            if self.start != 0 {
                let p = &mut *self.packet;
                let st = *(*self.ctx).streams.add(p.stream_index as usize);
                let start = ff::av_rescale_q(self.start, MICROSECONDS, (*st).time_base);
                for time in [&mut p.pts, &mut p.dts] {
                    if *time != NO_TIMESTAMP {
                        *time = time.saturating_sub(start).max(NO_TIMESTAMP + 1);
                    }
                }
            }
        }
        Ok(true)
    }

    /// The next packet into `packet`: one read ahead, or the file's next.
    fn next_packet(&mut self) -> Result<bool, Error> {
        loop {
            if let Some(kept) = self.replay.pop_front() {
                // SAFETY: both packets are valid; the kept one is freed empty.
                unsafe {
                    ff::av_packet_unref(self.packet);
                    ff::av_packet_move_ref(self.packet, kept.0);
                }
            } else if !self.fetch()? {
                return Ok(false);
            }
            // A one-track reader (`read_only`) keeps only the picture's keyframes: not
            // every container's reader leaves the others out by itself.
            // SAFETY: `packet` holds the packet just read.
            let p = unsafe { &*self.packet };
            if self.seek_stream < 0
                || p.stream_index != self.seek_stream
                || p.flags & AV_PKT_FLAG_KEY != 0
            {
                return Ok(true);
            }
        }
    }

    /// Reads the next packet, or `None` at the end of the file.
    pub fn read(&mut self) -> Result<Option<Packet<'_>>, Error> {
        while self.ready.is_empty() {
            let more = match self.listed {
                Some(_) => self.next_listed()?,
                None => self.next_packet()?,
            };
            if !more {
                for conversion in &mut self.conversions {
                    if let Some(pictures) = &mut conversion.pictures {
                        pictures.finish(&mut self.ready);
                    }
                }
                if self.ready.is_empty() {
                    return Ok(None);
                }
                break;
            }
            // SAFETY: `packet` is valid; the slice borrows `self`, so it can't outlive the
            // next read.
            let p = unsafe { &*self.packet };
            let raw = unsafe { packet_data(p) };
            let index = p.stream_index as usize;
            if index >= self.streams.len() {
                continue; // (a stream that turned up after the film was opened: nobody knows of it)
            }
            let mut unchanged = Conversion::default();
            let conversion = self.conversions.get_mut(index).unwrap_or(&mut unchanged);
            if let Some(pictures) = &mut conversion.pictures {
                let picture = Picture {
                    stream_index: index,
                    pts: p.pts,
                    dts: p.dts,
                    duration: p.duration,
                    keyframe: p.flags & AV_PKT_FLAG_KEY != 0,
                    fields: h264::Fields::Whole,
                    data: Vec::new(),
                    setup: None,
                };
                pictures.take(picture, raw, &mut self.ready);
                continue;
            }
            let dolby = conversion.dolby.as_mut();
            let data = if dolby.is_some_and(|d| d.convert(raw, &mut self.converted)) {
                &self.converted[..]
            } else if conversion.adts {
                Adts::strip(raw)
            } else {
                raw
            };
            return Ok(Some(Packet {
                stream_index: index,
                pts: p.pts,
                dts: p.dts,
                duration: p.duration,
                keyframe: p.flags & AV_PKT_FLAG_KEY != 0,
                fields: conversion
                    .fields
                    .as_ref()
                    .map_or(h264::Fields::Whole, |f| f.of(data)),
                data,
                new_setup: false,
            }));
        }
        self.current = self.ready.pop_front();
        let Some(picture) = &mut self.current else {
            return Ok(None);
        };
        let index = picture.stream_index;
        let new_setup = picture.setup.is_some();
        if let (Some(setup), Some(info)) = (picture.setup.take(), self.streams.get_mut(index)) {
            self.retired.push(std::mem::take(&mut info.extradata));
            apply_setup(info, setup);
        }
        let dolby = self
            .conversions
            .get_mut(index)
            .and_then(|c| c.dolby.as_mut());
        let converted = dolby.is_some_and(|d| d.convert(&picture.data, &mut self.converted));
        Ok(Some(Packet {
            stream_index: index,
            pts: picture.pts,
            dts: picture.dts,
            duration: picture.duration,
            keyframe: picture.keyframe,
            fields: picture.fields,
            data: if converted {
                &self.converted
            } else {
                &picture.data
            },
            new_setup,
        }))
    }

    /// Moves to the keyframe at or before `seconds`.
    pub fn seek(&mut self, seconds: f64) -> Result<(), Error> {
        if let Some(ahead) = &self.ahead
            && ahead.reader().start_again()
        {
            // FFmpeg takes bytes that couldn't be read for the end of the file, and keeps to it.
            // SAFETY: `pb` belongs to the open demuxer.
            unsafe {
                (*ahead.context()).eof_reached = 0;
                (*ahead.context()).error = 0;
            }
        }
        self.listed = None;
        self.replay.clear();
        self.ready.clear();
        for conversion in &mut self.conversions {
            if let Some(pictures) = &mut conversion.pictures {
                pictures.restart();
            }
        }
        let target = (seconds.max(0.0) * AV_TIME_BASE) as i64;
        let (Some(look_back), Some(video)) = (self.look_back, self.picture_stream()) else {
            return self.seek_file(target);
        };
        // Without an index FFmpeg lands anywhere: look a little before the target for a full
        // picture, and further back if there's none.
        for &back in look_back {
            let beginning = target <= back;
            // The first pictures are decoded a moment before the film's start: aim well before
            // it, and FFmpeg goes to the file's first byte.
            self.seek_file(if beginning && self.broadcast {
                -LOOK_BACK[3]
            } else if beginning {
                0
            } else {
                target - back
            })?;
            if beginning || self.find_keyframe(video, target)? {
                return Ok(());
            }
            self.replay.clear();
        }
        self.seek_file(target)
    }

    /// The stream whose full pictures jumps land on.
    fn picture_stream(&self) -> Option<usize> {
        let converted = self.conversions.iter().position(|c| c.pictures.is_some());
        converted.or_else(|| {
            let is_video = |s: &StreamInfo| s.kind == MediaKind::Video;
            self.streams.iter().position(is_video)
        })
    }

    /// Reads on to `target` (in microseconds) and keeps what it reads for later, but for the
    /// pictures before the last full one: every picture between that and the target has to be
    /// decoded before anything shows. False when there's no full picture before the target.
    fn find_keyframe(&mut self, video: usize, target: i64) -> Result<bool, Error> {
        let (num, den) = self.streams[video].time_base;
        let target = (i128::from(target) * i128::from(den)
            / (i128::from(num.max(1)) * AV_TIME_BASE as i128)) as i64;
        let mut last_full = None;
        let mut last_picture = None; // where it is, and whether it's full
        while self.replay.len() < MOST_READ_AHEAD && self.fetch()? {
            // SAFETY: `packet` holds what `fetch` just read.
            let p = unsafe { &*self.packet };
            let is_video = p.stream_index as usize == video;
            let time = if p.pts != NO_TIMESTAMP { p.pts } else { p.dts };
            let late = time != NO_TIMESTAMP && time > target;
            let full = p.flags & AV_PKT_FLAG_KEY != 0;
            // Pictures come a little out of order, so go by when this one is decoded.
            let past = p.dts != NO_TIMESTAMP && p.dts > target;
            if !self.keep() {
                return Err(Error::other("out of memory"));
            }
            if !is_video {
                continue;
            }
            let place = self.replay.len() - 1;
            if full && !late {
                // Two full ones in a row can be the halves of one picture: start at the first.
                last_full = match last_picture {
                    Some((before, true)) => Some(before),
                    _ => Some(place),
                };
            } else if full || past {
                break;
            }
            last_picture = Some((place, full));
        }
        let Some(last_full) = last_full else {
            return Ok(false);
        };
        let mut place = 0;
        self.replay.retain(|kept| {
            // SAFETY: a kept packet is valid until it's dropped.
            let is_video = unsafe { (*kept.0).stream_index } as usize == video;
            place += 1;
            !is_video || place > last_full
        });
        Ok(true)
    }

    /// Moves reading to `target` microseconds into the film: an index's keyframe at or before
    /// it, or thereabouts in a file without one.
    fn seek_file(&mut self, target: i64) -> Result<(), Error> {
        let target = target.saturating_add(self.start);
        // SAFETY: `ctx` and `packet` are valid; `seek_stream` is one of its streams when set.
        let rc = unsafe {
            ff::av_packet_unref(self.packet);
            let target = if self.seek_stream >= 0 {
                let st = *(*self.ctx).streams.add(self.seek_stream as usize);
                ff::av_rescale_q(target, MICROSECONDS, (*st).time_base)
            } else {
                target
            };
            let rc =
                ff::avformat_seek_file(self.ctx, self.seek_stream, i64::MIN, target, target, 0);
            if rc < 0 {
                // Nothing before the target (Flash files begin a moment after zero): go to the
                // first full picture after it.
                ff::av_seek_frame(self.ctx, self.seek_stream, target, 0)
            } else {
                rc
            }
        };
        if rc < 0 {
            return Err(Error::from_av(rc));
        }
        Ok(())
    }
}

/// Marks a full picture in FFmpeg's index (a macro the bindings leave out).
const AVINDEX_KEYFRAME: i32 = 1;

/// How many places FFmpeg's index of a stream lists.
fn index_length(st: *mut ff::AVStream) -> i32 {
    // SAFETY: called with streams of an open demuxer only.
    unsafe { ff::avformat_index_get_entries_count(st) }
}

impl Drop for Demuxer {
    fn drop(&mut self) {
        // SAFETY: both were allocated by FFmpeg and are freed exactly once.
        unsafe {
            ff::av_packet_free(&mut self.packet);
            ff::avformat_close_input(&mut self.ctx);
        }
    }
}

const MICROSECONDS: ff::AVRational = ff::AVRational {
    num: 1,
    den: AV_TIME_BASE as i32,
};

/// A packet's bytes.
///
/// # Safety
/// `p` must be a valid packet, and the bytes mustn't be used once it moves on.
unsafe fn packet_data<'a>(p: &ff::AVPacket) -> &'a [u8] {
    if p.data.is_null() || p.size <= 0 {
        &[]
    } else {
        // SAFETY: FFmpeg packets hold `size` bytes at `data`.
        unsafe { std::slice::from_raw_parts(p.data, p.size as usize) }
    }
}

/// How long one frame lasts, in a stream's time base (1 when the file doesn't say).
fn one_frame(rate: (i32, i32), time_base: (i32, i32)) -> i64 {
    let ticks = i64::from(rate.1) * i64::from(time_base.1);
    let per = i64::from(rate.0) * i64::from(time_base.0);
    if ticks > 0 && per > 0 {
        ((ticks + per / 2) / per).max(1)
    } else {
        1
    }
}

/// The header each AAC packet carries in a transport stream (ADTS, ISO/IEC 13818-7).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
struct Adts {
    object_type: u8,
    rate_index: u8,
    channels: u8,
    length: usize,
}

impl Adts {
    fn parse(data: &[u8]) -> Option<Self> {
        let &[sync, flags, a, b, ..] = data else {
            return None;
        };
        if sync != 0xFF || flags & 0xF6 != 0xF0 || data.len() < 7 {
            return None;
        }
        let header = Self {
            object_type: (a >> 6) + 1,
            rate_index: (a >> 2) & 0x0F,
            channels: ((a & 1) << 2) | (b >> 6),
            length: if flags & 1 == 0 { 9 } else { 7 },
        };
        (header.sample_rate().is_some() && data.len() > header.length).then_some(header)
    }

    fn sample_rate(self) -> Option<i32> {
        const RATES: [i32; 13] = [
            96_000, 88_200, 64_000, 48_000, 44_100, 32_000, 24_000, 22_050, 16_000, 12_000, 11_025,
            8_000, 7_350,
        ];
        RATES.get(usize::from(self.rate_index)).copied()
    }

    /// Fills in what the packets say about their stream, setup bytes (AudioSpecificConfig)
    /// included.
    fn describe(self, info: &mut StreamInfo) {
        info.extradata = vec![
            (self.object_type << 3) | (self.rate_index >> 1),
            (self.rate_index << 7) | (self.channels << 3),
        ];
        info.sample_rate = self.sample_rate().unwrap_or(info.sample_rate);
        info.channels = match self.channels {
            0 => info.channels,
            7 => 8,
            n => i32::from(n),
        };
        if info.frame_size <= 0 {
            info.frame_size = 1024;
        }
    }

    /// The packet without its header.
    fn strip(data: &[u8]) -> &[u8] {
        match Self::parse(data) {
            Some(header) => &data[header.length..],
            None => data,
        }
    }
}

fn rational(r: ff::AVRational) -> f64 {
    if r.den == 0 {
        0.0
    } else {
        r.num as f64 / r.den as f64
    }
}

/// # Safety
/// `ctx` must be an open format context.
unsafe fn read_streams(ctx: *mut ff::AVFormatContext) -> Vec<StreamInfo> {
    unsafe {
        let ctx = &*ctx;
        (0..ctx.nb_streams as usize)
            .map(|i| stream_info(&**ctx.streams.add(i), i))
            .collect()
    }
}

/// # Safety
/// `dict` must be null or a valid FFmpeg dictionary.
unsafe fn dict_value(dict: *const ff::AVDictionary, key: &CStr) -> Option<String> {
    unsafe {
        let entry = ff::av_dict_get(dict, key.as_ptr(), ptr::null(), 0);
        if entry.is_null() || (*entry).value.is_null() {
            return None;
        }
        let value = CStr::from_ptr((*entry).value)
            .to_string_lossy()
            .trim()
            .to_owned();
        (!value.is_empty()).then_some(value)
    }
}

/// # Safety
/// `st` must be a stream of an open format context.
unsafe fn stream_info(st: &ff::AVStream, index: usize) -> StreamInfo {
    unsafe {
        let par = &*st.codecpar;
        let kind = match par.codec_type {
            // A poster kept in the file, not the film's picture.
            ff::AVMEDIA_TYPE_VIDEO if st.disposition & AV_DISPOSITION_ATTACHED_PIC != 0 => {
                MediaKind::Other
            }
            ff::AVMEDIA_TYPE_VIDEO => MediaKind::Video,
            ff::AVMEDIA_TYPE_AUDIO => MediaKind::Audio,
            ff::AVMEDIA_TYPE_SUBTITLE => MediaKind::Subtitle,
            ff::AVMEDIA_TYPE_ATTACHMENT => MediaKind::Attachment,
            _ => MediaKind::Other,
        };
        let extradata = if par.extradata.is_null() || par.extradata_size <= 0 {
            Vec::new()
        } else {
            std::slice::from_raw_parts(par.extradata, par.extradata_size as usize).to_vec()
        };
        let side_data = |kind: ff::AVPacketSideDataType| -> Option<&[u8]> {
            let sd = ff::av_packet_side_data_get(par.coded_side_data, par.nb_coded_side_data, kind);
            if sd.is_null() || (*sd).data.is_null() {
                None
            } else {
                Some(std::slice::from_raw_parts((*sd).data, (*sd).size))
            }
        };

        let mastering_display = side_data(ff::AV_PKT_DATA_MASTERING_DISPLAY_METADATA)
            .filter(|d| d.len() >= size_of::<ff::AVMasteringDisplayMetadata>())
            .map(|d| &*(d.as_ptr() as *const ff::AVMasteringDisplayMetadata))
            .filter(|m| m.has_primaries != 0 && m.has_luminance != 0)
            .map(|m| MasteringDisplay {
                primaries: [
                    [
                        rational(m.display_primaries[0][0]),
                        rational(m.display_primaries[0][1]),
                    ],
                    [
                        rational(m.display_primaries[1][0]),
                        rational(m.display_primaries[1][1]),
                    ],
                    [
                        rational(m.display_primaries[2][0]),
                        rational(m.display_primaries[2][1]),
                    ],
                ],
                white_point: [rational(m.white_point[0]), rational(m.white_point[1])],
                min_luminance: rational(m.min_luminance),
                max_luminance: rational(m.max_luminance),
            });

        let content_light = side_data(ff::AV_PKT_DATA_CONTENT_LIGHT_LEVEL)
            .filter(|d| d.len() >= size_of::<ff::AVContentLightMetadata>())
            .map(|d| &*(d.as_ptr() as *const ff::AVContentLightMetadata))
            .map(|c| ContentLight {
                max_cll: c.MaxCLL,
                max_fall: c.MaxFALL,
            });

        let dolby_vision = side_data(ff::AV_PKT_DATA_DOVI_CONF)
            .filter(|d| d.len() >= size_of::<ff::AVDOVIDecoderConfigurationRecord>())
            .map(|d| &*(d.as_ptr() as *const ff::AVDOVIDecoderConfigurationRecord))
            .map(|r| DolbyVision {
                version_major: r.dv_version_major,
                version_minor: r.dv_version_minor,
                profile: r.dv_profile,
                level: r.dv_level,
                rpu_present: r.rpu_present_flag != 0,
                el_present: r.el_present_flag != 0,
                bl_present: r.bl_present_flag != 0,
                bl_signal_compatibility_id: r.dv_bl_signal_compatibility_id,
                md_compression: r.dv_md_compression,
            });

        StreamInfo {
            index,
            kind,
            codec: Codec::from_av(par.codec_id),
            codec_name: CStr::from_ptr(ff::avcodec_get_name(par.codec_id))
                .to_string_lossy()
                .into_owned(),
            time_base: (st.time_base.num, st.time_base.den),
            extradata,
            profile: par.profile,
            level: par.level,
            width: par.width,
            height: par.height,
            sample_aspect_ratio: (par.sample_aspect_ratio.num, par.sample_aspect_ratio.den),
            frame_rate: frame_rate(st),
            decodable: video::VideoDecoder::exists_for(par.codec_id),
            interlaced: false,
            reorder: 0,
            bit_depth: if kind == MediaKind::Video {
                bit_depth(par.format)
            } else {
                0
            },
            color_primaries: par.color_primaries as i32,
            color_transfer: par.color_trc as i32,
            color_matrix: par.color_space as i32,
            color_range: par.color_range as i32,
            mastering_display,
            content_light,
            dolby_vision,
            dolby_vision_source: None,
            sample_rate: par.sample_rate,
            channels: par.ch_layout.nb_channels,
            channel_mask: if par.ch_layout.order == ff::AV_CHANNEL_ORDER_NATIVE {
                par.ch_layout.u.mask
            } else {
                0
            },
            frame_size: par.frame_size,
            is_default: st.disposition & AV_DISPOSITION_DEFAULT != 0,
            is_forced: st.disposition & AV_DISPOSITION_FORCED != 0,
            is_described: st.disposition
                & (AV_DISPOSITION_VISUAL_IMPAIRED | AV_DISPOSITION_DESCRIPTIONS)
                != 0,
            is_for_deaf: st.disposition & AV_DISPOSITION_HEARING_IMPAIRED != 0,
            is_commentary: st.disposition & AV_DISPOSITION_COMMENT != 0,
            language: dict_value(st.metadata, c"language"),
            title: dict_value(st.metadata, c"title"),
            filename: dict_value(st.metadata, c"filename"),
            mime_type: dict_value(st.metadata, c"mimetype"),
        }
    }
}

/// Frames a second: the average, or the codec's own word where the file gives no average. Some AVI
/// files claim 600, and fill the gaps between their pictures with empty ones: there FFmpeg's
/// other number, from how far apart the pictures really are, is the right one.
fn frame_rate(st: &ff::AVStream) -> (i32, i32) {
    let known = |r: ff::AVRational| (r.num > 0 && r.den > 0).then_some((r.num, r.den));
    let average = known(st.avg_frame_rate).filter(|a| {
        let rate = |r: (i32, i32)| f64::from(r.0) / f64::from(r.1);
        known(st.r_frame_rate).is_none_or(|real| rate(*a) <= rate(real) * 2.5)
    });
    average
        .or_else(|| known(st.r_frame_rate))
        .unwrap_or((st.avg_frame_rate.num, st.avg_frame_rate.den))
}

/// The bits in a pixel format's brightness samples; 0 when FFmpeg doesn't know the format.
fn bit_depth(format: i32) -> u8 {
    // SAFETY: a lookup in FFmpeg's own table, null for a format it doesn't have.
    unsafe { ff::av_pix_fmt_desc_get(format).as_ref() }
        .and_then(|d| u8::try_from(d.comp[0].depth).ok())
        .unwrap_or(0)
}

/// Corrects what the container says before the app sees it, and returns the
/// packet converter the stream needs, if any.
fn prepare_stream(info: &mut StreamInfo) -> Option<dovi::Profile7To81> {
    if info.codec != Codec::Hevc {
        return None;
    }
    // Profile 5 pictures are in Dolby's IPT colour format, which no colour
    // tag describes, so leave them alone.
    let ipt = info.dolby_vision.is_some_and(|dv| dv.profile == 5);
    if let Some(sps) = hevc::find_sps(&info.extradata).and_then(hevc::sps_info) {
        info.bit_depth = sps.bit_depth;
        info.reorder = sps.reorder;
        if !ipt {
            fill_unknown_colour(info, sps.colour);
        }
    }
    let source = info
        .dolby_vision
        .filter(|dv| dv.profile == 7 && dv.bl_present)?;
    let length_size = hevc::Hvcc::parse(&info.extradata).map_or(4, |h| h.length_size());
    info.dolby_vision_source = Some(source);
    info.dolby_vision = Some(dovi::converted_record(&source));
    Some(dovi::Profile7To81::new(length_size))
}

/// Describes a stream by its own parameter sets, as a setup record Apple can use.
fn apply_setup(info: &mut StreamInfo, setup: pictures::Setup) {
    info.extradata = setup.record;
    (info.width, info.height) = (setup.width, setup.height);
    if let Some(shape) = setup.sample_aspect_ratio {
        info.sample_aspect_ratio = shape;
    }
    info.bit_depth = setup.bit_depth;
    info.interlaced = setup.interlaced;
    info.reorder = setup.reorder;
    fill_unknown_colour(info, setup.colour);
}

/// Fills colour tags the container left unknown from the video stream's own
/// header. Without them Apple treats HDR video as SDR.
fn fill_unknown_colour(info: &mut StreamInfo, colour: hevc::VuiColour) {
    const UNSPECIFIED: i32 = 2;
    // A known code from the stream: neither 0 (reserved) nor 2 (unspecified).
    let known = |code: Option<u8>| code.map(i32::from).filter(|&c| c != 0 && c != UNSPECIFIED);
    if matches!(info.color_primaries, 0 | UNSPECIFIED)
        && let Some(code) = known(colour.primaries)
    {
        info.color_primaries = code;
    }
    if matches!(info.color_transfer, 0 | UNSPECIFIED)
        && let Some(code) = known(colour.transfer)
    {
        info.color_transfer = code;
    }
    // Matrix 0 means RGB, a real value, so only "unspecified" counts as unknown.
    if info.color_matrix == UNSPECIFIED
        && let Some(code) = colour.matrix.map(i32::from).filter(|&c| c != UNSPECIFIED)
    {
        info.color_matrix = code;
    }
    if info.color_range == 0
        && let Some(full) = colour.full_range
    {
        info.color_range = if full { 2 } else { 1 };
    }
}

#[cfg(test)]
mod tests {
    use super::DolbyVision;

    fn record(profile: u8, level: u8, compat: u8) -> DolbyVision {
        DolbyVision {
            version_major: 1,
            version_minor: 0,
            profile,
            level,
            rpu_present: true,
            el_present: false,
            bl_present: true,
            bl_signal_compatibility_id: compat,
            md_compression: 0,
        }
    }

    #[test]
    fn profile_8_1_record_matches_the_spec_layout() {
        let dv = record(8, 3, 1);
        assert_eq!(dv.box_type(), *b"dvvC");
        // profile 8 (0001000) level 3 (000011) rpu 1 el 0 bl 1 -> 0x10 0x1D; compat 1 -> 0x10
        assert_eq!(dv.config_record()[..5], [0x01, 0x00, 0x10, 0x1D, 0x10]);
        assert!(dv.config_record()[5..].iter().all(|&b| b == 0));
    }

    #[test]
    fn profile_5_and_7_use_dvcc() {
        assert_eq!(record(5, 6, 0).box_type(), *b"dvcC");
        assert_eq!(record(7, 6, 6).box_type(), *b"dvcC");
        // profile 5 (0000101) level 6 (000110) rpu 1 el 0 bl 1 -> 0x0A 0x35
        assert_eq!(record(5, 6, 0).config_record()[2..4], [0x0A, 0x35]);
    }
}
