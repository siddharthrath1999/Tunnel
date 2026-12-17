//! Opens media files with FFmpeg and hands out stream descriptions and
//! compressed packets. Platform-neutral: no Apple APIs live here.

use std::ffi::{CStr, CString, c_char, c_int};
use std::fmt;
use std::path::Path;
use std::ptr;

use tunnel_ffmpeg_sys as ff;

pub mod audio;
mod bits;
pub mod dovi;
pub mod eac3;
pub mod hevc;

/// FFmpeg's end-of-file error code: `-MKTAG('E','O','F',' ')`.
pub const AVERROR_EOF: i32 = -0x2046_4F45;
/// Marks a timestamp FFmpeg doesn't know.
pub const NO_TIMESTAMP: i64 = i64::MIN;

const AV_PKT_FLAG_KEY: c_int = 0x0001;
const AV_DISPOSITION_DEFAULT: c_int = 1 << 0;
const AV_DISPOSITION_FORCED: c_int = 1 << 6;
const AV_TIME_BASE: f64 = 1_000_000.0;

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
    WebVtt,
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
            ff::AV_CODEC_ID_SUBRIP => Codec::Srt,
            ff::AV_CODEC_ID_HDMV_PGS_SUBTITLE => Codec::Pgs,
            ff::AV_CODEC_ID_DVD_SUBTITLE => Codec::VobSub,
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
            Codec::WebVtt => b"wvtt",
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
    /// Luma bit depth from the stream's own header (HEVC for now); 0 when unknown.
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
    pub data: &'a [u8],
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
    /// Per stream: the packet converter it needs, if any.
    converters: Vec<Option<dovi::Profile7To81>>,
    /// The last converted packet.
    converted: Vec<u8>,
    /// The stream seeks go by once the demuxer reads only one stream (`read_only`); -1 before.
    seek_stream: i32,
}

// SAFETY: the FFmpeg context is only used through `&self`/`&mut self`, so
// moving the demuxer to another thread is fine; it is not `Sync`.
unsafe impl Send for Demuxer {}

impl Demuxer {
    /// Opens a file and reads enough of it to describe every stream.
    pub fn open(path: &Path) -> Result<Self, Error> {
        let c_path = CString::new(path.as_os_str().as_encoded_bytes())
            .map_err(|_| Error::other("path contains a NUL byte"))?;
        let mut ctx: *mut ff::AVFormatContext = ptr::null_mut();
        // SAFETY: `ctx` is a valid out-pointer and `c_path` outlives the call.
        let rc = unsafe {
            ff::avformat_open_input(&mut ctx, c_path.as_ptr(), ptr::null(), ptr::null_mut())
        };
        if rc < 0 {
            return Err(Error::from_av(rc));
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
        let mut streams = unsafe { read_streams(ctx) };
        let converters = streams.iter_mut().map(prepare_stream).collect();
        Ok(Self {
            ctx,
            packet,
            streams,
            converters,
            converted: Vec::new(),
            seek_stream: -1,
        })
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

    /// The packet the last `read` returned (FFmpeg's own, with side data).
    pub(crate) fn current_packet(&self) -> *const ff::AVPacket {
        self.packet
    }

    /// For a stream converted from Dolby Vision profile 7: what its
    /// enhancement layer carried, once the first RPU has been read.
    pub fn dolby_vision_enhancement_layer(&self, stream: usize) -> Option<dovi::EnhancementLayer> {
        self.converters.get(stream)?.as_ref()?.enhancement_layer()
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

    /// Reads the next packet, or `None` at the end of the file.
    pub fn read(&mut self) -> Result<Option<Packet<'_>>, Error> {
        // SAFETY: `ctx` and `packet` are valid; the returned slice borrows
        // `self`, so it can't outlive the next unref.
        unsafe {
            loop {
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
                    return Ok(None);
                }
                if rc < 0 {
                    return Err(Error::from_av(rc));
                }
                // A one-track reader (`read_only`) keeps only the picture's keyframes: not
                // every container's reader leaves the others out by itself.
                let p = &*self.packet;
                if self.seek_stream >= 0
                    && p.stream_index == self.seek_stream
                    && p.flags & AV_PKT_FLAG_KEY == 0
                {
                    continue;
                }
                break;
            }
            let p = &*self.packet;
            let raw = if p.data.is_null() || p.size <= 0 {
                &[][..]
            } else {
                std::slice::from_raw_parts(p.data, p.size as usize)
            };
            let converter = self
                .converters
                .get_mut(p.stream_index as usize)
                .and_then(Option::as_mut);
            let converted = converter.is_some_and(|c| c.convert(raw, &mut self.converted));
            let data = if converted { &self.converted[..] } else { raw };
            Ok(Some(Packet {
                stream_index: p.stream_index as usize,
                pts: p.pts,
                dts: p.dts,
                duration: p.duration,
                keyframe: p.flags & AV_PKT_FLAG_KEY != 0,
                data,
            }))
        }
    }

    /// Moves to the keyframe at or before `seconds`.
    pub fn seek(&mut self, seconds: f64) -> Result<(), Error> {
        let target = (seconds.max(0.0) * AV_TIME_BASE) as i64;
        // SAFETY: `ctx` and `packet` are valid; `seek_stream` is one of its streams when set.
        let rc = unsafe {
            ff::av_packet_unref(self.packet);
            if self.seek_stream >= 0 {
                let st = *(*self.ctx).streams.add(self.seek_stream as usize);
                let ts = ff::av_rescale_q(
                    target,
                    ff::AVRational {
                        num: 1,
                        den: AV_TIME_BASE as i32,
                    },
                    (*st).time_base,
                );
                ff::avformat_seek_file(self.ctx, self.seek_stream, i64::MIN, ts, ts, 0)
            } else {
                ff::avformat_seek_file(self.ctx, -1, i64::MIN, target, target, 0)
            }
        };
        if rc < 0 {
            return Err(Error::from_av(rc));
        }
        Ok(())
    }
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
            frame_rate: (st.avg_frame_rate.num, st.avg_frame_rate.den),
            bit_depth: 0,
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
            language: dict_value(st.metadata, c"language"),
            title: dict_value(st.metadata, c"title"),
            filename: dict_value(st.metadata, c"filename"),
            mime_type: dict_value(st.metadata, c"mimetype"),
        }
    }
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
