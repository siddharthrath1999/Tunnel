//! The C interface between Tunnel's Rust engine and its Swift app.
//! The matching header is `include/tunnel.h`; keep the two in sync.

use std::ffi::{CStr, CString, OsStr, c_char, c_void};
use std::os::unix::ffi::OsStrExt;
use std::path::Path;
use std::ptr;
use std::sync::Mutex;
use std::time::Duration;

use tunnel_media::audio::{AudioDecoder, SurroundEncoder};
use tunnel_media::captions::{Captions, milliseconds};
use tunnel_media::h264::Fields;
use tunnel_media::video::{Chroma, VideoDecoder};
use tunnel_media::{Codec, Demuxer, Error, LinkReader, MediaKind, NO_TIMESTAMP, StreamInfo};
use tunnel_subtitles::{Edge, Format, Lines, Look, Subtitles, timed_text};

/// An open file. Opaque to C.
pub struct TNDemuxer {
    inner: Demuxer,
}

#[repr(C)]
#[derive(Debug, Clone, Copy)]
pub struct TNStreamInfo {
    pub index: i32,
    pub kind: i32,
    pub codec: u32,
    pub codec_name: [c_char; 32],
    pub time_base_num: i32,
    pub time_base_den: i32,
    pub profile: i32,
    pub level: i32,
    pub width: i32,
    pub height: i32,
    pub sar_num: i32,
    pub sar_den: i32,
    pub frame_rate_num: i32,
    pub frame_rate_den: i32,
    pub color_primaries: i32,
    pub color_transfer: i32,
    pub color_matrix: i32,
    pub color_range: i32,
    pub has_mastering_display: bool,
    pub has_content_light: bool,
    pub has_dolby_vision: bool,
    pub is_default: bool,
    pub is_forced: bool,
    pub is_described: bool,
    pub is_for_deaf: bool,
    pub is_commentary: bool,
    pub dv_profile: u8,
    pub dv_level: u8,
    pub dv_bl_signal_compatibility_id: u8,
    pub dv_rpu_present: u8,
    pub dv_el_present: u8,
    pub dv_bl_present: u8,
    pub dv_md_compression: u8,
    pub dv_source_profile: u8,
    pub dv_source_bl_compatibility_id: u8,
    pub bit_depth: u8,
    pub decodable: bool,
    pub interlaced: bool,
    pub reorder: i32,
    pub mastering_primaries: [f64; 6],
    pub mastering_white_point: [f64; 2],
    pub mastering_min_luminance: f64,
    pub mastering_max_luminance: f64,
    pub max_cll: u32,
    pub max_fall: u32,
    pub sample_rate: i32,
    pub channels: i32,
    pub frame_size: i32,
    pub channel_mask: u64,
    pub language: [c_char; 16],
    pub title: [c_char; 64],
    pub dv_config_box: u32,
    pub dv_config: [u8; 24],
    pub extradata: *const u8,
    pub extradata_size: i32,
}

#[repr(C)]
#[derive(Debug, Clone, Copy)]
pub struct TNPacket {
    pub stream_index: i32,
    pub keyframe: bool,
    pub pts: i64,
    pub dts: i64,
    pub duration: i64,
    pub data: *const u8,
    pub size: i32,
    pub new_setup: bool,
    pub fields: u8,
}

const ERR_INVALID_ARGUMENT: i32 = -22; // -EINVAL
/// Something unexpected inside the engine (FFmpeg's AVERROR_BUG): what an entry point returns
/// instead of closing Tunnel when a file is stranger than anything the engine was made for.
const ERR_ENGINE_FAULT: i32 = -0x2147_5542;

/// Runs an entry point's body. A panic inside (a bug, or a damaged file the engine didn't
/// expect) becomes `fallback`, an error the app already handles, instead of closing Tunnel:
/// Rust stops the whole app when a panic reaches a C caller. The panic's message still goes
/// to the log.
fn guarded<T>(fallback: T, body: impl FnOnce() -> T) -> T {
    std::panic::catch_unwind(std::panic::AssertUnwindSafe(body)).unwrap_or(fallback)
}

fn code_of(error: &Error) -> i32 {
    if error.code < 0 { error.code } else { -1 }
}

/// Copies `text` into a fixed C buffer, truncating and NUL-terminating it.
fn fill<const N: usize>(dest: &mut [c_char; N], text: &str) {
    let bytes = text.as_bytes();
    let len = bytes.len().min(N - 1);
    for (d, s) in dest.iter_mut().zip(&bytes[..len]) {
        *d = *s as c_char;
    }
    dest[len] = 0;
}

/// Copies `text` into a caller-supplied buffer; returns the full length.
///
/// # Safety
/// `buffer` must be null or point to at least `size` writable bytes.
unsafe fn copy_out(text: &str, buffer: *mut c_char, size: i32) -> i32 {
    if !buffer.is_null() && size > 0 {
        let len = text.len().min(size as usize - 1);
        // SAFETY: the caller guarantees `size` writable bytes.
        unsafe {
            ptr::copy_nonoverlapping(text.as_ptr() as *const c_char, buffer, len);
            *buffer.add(len) = 0;
        }
    }
    text.len() as i32
}

fn to_c(info: &StreamInfo) -> TNStreamInfo {
    let mut out = TNStreamInfo {
        index: info.index as i32,
        kind: match info.kind {
            MediaKind::Video => 1,
            MediaKind::Audio => 2,
            MediaKind::Subtitle => 3,
            MediaKind::Attachment => 4,
            MediaKind::Other => 0,
        },
        codec: info.codec.fourcc(),
        codec_name: [0; 32],
        time_base_num: info.time_base.0,
        time_base_den: info.time_base.1,
        profile: info.profile,
        level: info.level,
        width: info.width,
        height: info.height,
        sar_num: info.sample_aspect_ratio.0,
        sar_den: info.sample_aspect_ratio.1,
        frame_rate_num: info.frame_rate.0,
        frame_rate_den: info.frame_rate.1,
        color_primaries: info.color_primaries,
        color_transfer: info.color_transfer,
        color_matrix: info.color_matrix,
        color_range: info.color_range,
        has_mastering_display: info.mastering_display.is_some(),
        has_content_light: info.content_light.is_some(),
        has_dolby_vision: info.dolby_vision.is_some(),
        is_default: info.is_default,
        is_forced: info.is_forced,
        is_described: info.is_described,
        is_for_deaf: info.is_for_deaf,
        is_commentary: info.is_commentary,
        dv_profile: 0,
        dv_level: 0,
        dv_bl_signal_compatibility_id: 0,
        dv_rpu_present: 0,
        dv_el_present: 0,
        dv_bl_present: 0,
        dv_md_compression: 0,
        dv_source_profile: 0,
        dv_source_bl_compatibility_id: 0,
        bit_depth: info.bit_depth,
        decodable: info.decodable,
        interlaced: info.interlaced,
        reorder: info.reorder as i32,
        mastering_primaries: [0.0; 6],
        mastering_white_point: [0.0; 2],
        mastering_min_luminance: 0.0,
        mastering_max_luminance: 0.0,
        max_cll: 0,
        max_fall: 0,
        sample_rate: info.sample_rate,
        channels: info.channels,
        frame_size: info.frame_size,
        channel_mask: info.channel_mask,
        language: [0; 16],
        title: [0; 64],
        dv_config_box: 0,
        dv_config: [0; 24],
        extradata: if info.extradata.is_empty() {
            ptr::null()
        } else {
            info.extradata.as_ptr()
        },
        extradata_size: info.extradata.len() as i32,
    };
    fill(&mut out.codec_name, &info.codec_name);
    fill(&mut out.language, info.language.as_deref().unwrap_or(""));
    fill(&mut out.title, info.title.as_deref().unwrap_or(""));
    if let Some(m) = info.mastering_display {
        out.mastering_primaries = [
            m.primaries[0][0],
            m.primaries[0][1],
            m.primaries[1][0],
            m.primaries[1][1],
            m.primaries[2][0],
            m.primaries[2][1],
        ];
        out.mastering_white_point = m.white_point;
        out.mastering_min_luminance = m.min_luminance;
        out.mastering_max_luminance = m.max_luminance;
    }
    if let Some(c) = info.content_light {
        out.max_cll = c.max_cll;
        out.max_fall = c.max_fall;
    }
    if let Some(dv) = info.dolby_vision {
        out.dv_profile = dv.profile;
        out.dv_level = dv.level;
        out.dv_bl_signal_compatibility_id = dv.bl_signal_compatibility_id;
        out.dv_rpu_present = dv.rpu_present as u8;
        out.dv_el_present = dv.el_present as u8;
        out.dv_bl_present = dv.bl_present as u8;
        out.dv_md_compression = dv.md_compression;
        out.dv_config_box = u32::from_be_bytes(dv.box_type());
        out.dv_config = dv.config_record();
    }
    if let Some(source) = info.dolby_vision_source {
        out.dv_source_profile = source.profile;
        out.dv_source_bl_compatibility_id = source.bl_signal_compatibility_id;
    }
    out
}

/// # Safety
/// `path` must be a NUL-terminated string; `out` must be a valid pointer.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_demuxer_open(path: *const c_char, out: *mut *mut TNDemuxer) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        if path.is_null() || out.is_null() {
            return ERR_INVALID_ARGUMENT;
        }
        // SAFETY: checked non-null; the caller guarantees NUL termination.
        let path = unsafe { CStr::from_ptr(path) };
        let path = Path::new(OsStr::from_bytes(path.to_bytes()));
        match Demuxer::open(path) {
            Ok(inner) => {
                // SAFETY: `out` is a valid pointer (checked above).
                unsafe { *out = Box::into_raw(Box::new(TNDemuxer { inner })) };
                0
            }
            Err(error) => code_of(&error),
        }
    })
}

/// `tn_demuxer_open` for a file on a network drive or in the cloud: `bytes` of it are kept read
/// ahead, and opening it waits up to `patience` seconds for bytes that are slow to come.
///
/// # Safety
/// As `tn_demuxer_open`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_demuxer_open_ahead(
    path: *const c_char,
    bytes: i64,
    patience: f64,
    out: *mut *mut TNDemuxer,
) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        if path.is_null() || out.is_null() || bytes < 0 {
            return ERR_INVALID_ARGUMENT;
        }
        // SAFETY: checked non-null; the caller guarantees NUL termination.
        let path = unsafe { CStr::from_ptr(path) };
        let path = Path::new(OsStr::from_bytes(path.to_bytes()));
        let patience = Duration::try_from_secs_f64(patience).unwrap_or(Duration::from_secs(25));
        match Demuxer::open_ahead(path, bytes as u64, patience) {
            Ok(inner) => {
                // SAFETY: `out` is a valid pointer (checked above).
                unsafe { *out = Box::into_raw(Box::new(TNDemuxer { inner })) };
                0
            }
            Err(error) => code_of(&error),
        }
    })
}

/// How the engine reads films at the end of a web link: `TNLinkReader` in `tunnel.h`.
///
/// # Safety
/// The four functions must do what the header asks, from any thread, for as long as the app runs.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_set_link_reader(
    open: unsafe extern "C" fn(*const c_char, *mut *mut c_void, *mut i64) -> i32,
    read: unsafe extern "C" fn(*mut c_void, i64, *mut u8, i32) -> i32,
    leave: unsafe extern "C" fn(*mut c_void, bool),
    close: unsafe extern "C" fn(*mut c_void),
) {
    guarded((), || {
        tunnel_media::set_link_reader(LinkReader {
            open,
            read,
            leave,
            close,
        })
    })
}

/// Changes how much is kept read ahead.
///
/// # Safety
/// `demuxer` must come from `tn_demuxer_open_ahead`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_demuxer_set_ahead(demuxer: *const TNDemuxer, bytes: i64) {
    guarded((), || {
        // SAFETY: the caller passes a live demuxer or null.
        if let Some(d) = unsafe { demuxer.as_ref() } {
            d.inner.set_ahead(bytes.max(0) as u64);
        }
    })
}

/// What's read ahead of the player.
#[repr(C)]
#[derive(Debug, Clone, Copy, Default)]
pub struct TNBuffered {
    /// In memory from where the player reads next.
    pub bytes: i64,
    /// All of the rest of the file is there.
    pub to_the_end: bool,
    /// The last read failed: the drive isn't giving anything at the moment.
    pub failing: bool,
    /// What the film needed couldn't be read: seek, and read on.
    pub gave_up: bool,
    pub file_size: i64,
}

/// Returns 0, or an error code for a file that isn't read ahead.
///
/// # Safety
/// `demuxer` must come from `tn_demuxer_open` or `tn_demuxer_open_ahead`; `out` must be valid.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_demuxer_buffered(
    demuxer: *const TNDemuxer,
    out: *mut TNBuffered,
) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        // SAFETY: the caller passes a live demuxer or null, and a valid `out` or null.
        let (Some(d), Some(out)) = (unsafe { demuxer.as_ref() }, unsafe { out.as_mut() }) else {
            return ERR_INVALID_ARGUMENT;
        };
        let Some(there) = d.inner.buffered() else {
            return ERR_INVALID_ARGUMENT;
        };
        *out = TNBuffered {
            bytes: there.bytes as i64,
            to_the_end: there.to_the_end,
            failing: there.failing,
            gave_up: there.gave_up,
            file_size: there.file_size as i64,
        };
        0
    })
}

/// # Safety
/// `demuxer` must come from `tn_demuxer_open` and not be used afterwards.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_demuxer_close(demuxer: *mut TNDemuxer) {
    guarded((), || {
        if !demuxer.is_null() {
            // SAFETY: created by Box::into_raw in tn_demuxer_open.
            drop(unsafe { Box::from_raw(demuxer) });
        }
    })
}

/// # Safety
/// `demuxer` must be a live demuxer.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_demuxer_stream_count(demuxer: *const TNDemuxer) -> i32 {
    guarded(ERR_ENGINE_FAULT, || match unsafe { demuxer.as_ref() } {
        Some(d) => d.inner.streams().len() as i32,
        None => 0,
    })
}

/// # Safety
/// `demuxer` must be a live demuxer; `out` must be a valid pointer.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_demuxer_stream_info(
    demuxer: *const TNDemuxer,
    index: i32,
    out: *mut TNStreamInfo,
) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        let (Some(d), false) = (unsafe { demuxer.as_ref() }, out.is_null()) else {
            return ERR_INVALID_ARGUMENT;
        };
        match d.inner.streams().get(index as usize) {
            Some(info) if index >= 0 => {
                unsafe { *out = to_c(info) };
                0
            }
            _ => ERR_INVALID_ARGUMENT,
        }
    })
}

/// # Safety
/// `demuxer` must be a live demuxer.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_demuxer_duration(demuxer: *const TNDemuxer) -> f64 {
    guarded(0.0, || {
        unsafe { demuxer.as_ref() }.map_or(0.0, |d| d.inner.duration_seconds())
    })
}

/// A chapter marker: start and end in seconds, and its name (empty if none).
#[repr(C)]
#[derive(Debug, Clone, Copy)]
pub struct TNChapter {
    pub start: f64,
    pub end: f64,
    pub title: [c_char; 128],
}

/// How many chapter markers the file has.
///
/// # Safety
/// `demuxer` must be null or a live demuxer.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_demuxer_chapter_count(demuxer: *const TNDemuxer) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        unsafe { demuxer.as_ref() }.map_or(0, |d| d.inner.chapters().len() as i32)
    })
}

/// Chapter `index`, in the file's order.
///
/// # Safety
/// `demuxer` must be a live demuxer; `out` must be a valid pointer.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_demuxer_chapter(
    demuxer: *const TNDemuxer,
    index: i32,
    out: *mut TNChapter,
) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        let (Some(demuxer), Some(out)) = (unsafe { demuxer.as_ref() }, unsafe { out.as_mut() })
        else {
            return ERR_INVALID_ARGUMENT;
        };
        let chapters = demuxer.inner.chapters();
        let Some(chapter) = usize::try_from(index).ok().and_then(|i| chapters.get(i)) else {
            return ERR_INVALID_ARGUMENT;
        };
        let mut c = TNChapter {
            start: chapter.start,
            end: chapter.end,
            title: [0; 128],
        };
        fill(&mut c.title, chapter.title.as_deref().unwrap_or(""));
        *out = c;
        0
    })
}

/// # Safety
/// `demuxer` must be a live demuxer; `out` must be a valid pointer.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_demuxer_read(demuxer: *mut TNDemuxer, out: *mut TNPacket) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        let (Some(d), false) = (unsafe { demuxer.as_mut() }, out.is_null()) else {
            return ERR_INVALID_ARGUMENT;
        };
        match d.inner.read() {
            Ok(Some(p)) => {
                let packet = TNPacket {
                    stream_index: p.stream_index as i32,
                    keyframe: p.keyframe,
                    pts: p.pts,
                    dts: p.dts,
                    duration: if p.duration == NO_TIMESTAMP {
                        0
                    } else {
                        p.duration
                    },
                    data: p.data.as_ptr(),
                    size: p.data.len() as i32,
                    new_setup: p.new_setup,
                    fields: fields_code(p.fields),
                };
                unsafe { *out = packet };
                0
            }
            Ok(None) => 1,
            Err(error) => code_of(&error),
        }
    })
}

/// # Safety
/// `demuxer` must be a live demuxer.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_demuxer_seek(demuxer: *mut TNDemuxer, seconds: f64) -> i32 {
    guarded(ERR_ENGINE_FAULT, || match unsafe { demuxer.as_mut() } {
        Some(d) => match d.inner.seek(seconds) {
            Ok(()) => 0,
            Err(error) => code_of(&error),
        },
        None => ERR_INVALID_ARGUMENT,
    })
}

/// # Safety
/// `demuxer` must be a live demuxer; `out` must have room for `capacity` numbers, or be null.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_demuxer_keyframes(
    demuxer: *mut TNDemuxer,
    out: *mut f64,
    capacity: i32,
) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        let Some(d) = (unsafe { demuxer.as_mut() }) else {
            return ERR_INVALID_ARGUMENT;
        };
        let times = d.inner.keyframes().unwrap_or_default();
        let room = usize::try_from(capacity).unwrap_or(0).min(times.len());
        if !out.is_null() {
            // SAFETY: `out` has room for `capacity` numbers.
            unsafe { ptr::copy_nonoverlapping(times.as_ptr(), out, room) };
        }
        times.len() as i32
    })
}

/// # Safety
/// `demuxer` must be a live demuxer.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_demuxer_seek_listed(
    demuxer: *mut TNDemuxer,
    stream_index: i32,
    after: f64,
    to: f64,
) -> i32 {
    guarded(ERR_ENGINE_FAULT, || match unsafe { demuxer.as_mut() } {
        Some(d) if stream_index >= 0 => {
            match d.inner.seek_listed(stream_index as usize, after, to) {
                Ok(()) => 0,
                Err(error) => code_of(&error),
            }
        }
        _ => ERR_INVALID_ARGUMENT,
    })
}

/// # Safety
/// `demuxer` must be a live demuxer.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_demuxer_read_only(demuxer: *mut TNDemuxer, stream_index: i32) -> i32 {
    guarded(ERR_ENGINE_FAULT, || match unsafe { demuxer.as_mut() } {
        Some(d) if stream_index >= 0 && (stream_index as usize) < d.inner.streams().len() => {
            d.inner.read_only(stream_index as usize);
            0
        }
        _ => ERR_INVALID_ARGUMENT,
    })
}

/// # Safety
/// `buffer` must be null or point to `size` writable bytes.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_error_string(code: i32, buffer: *mut c_char, size: i32) -> i32 {
    guarded(ERR_ENGINE_FAULT, || unsafe {
        copy_out(&tunnel_media::error_string(code), buffer, size)
    })
}

/// # Safety
/// `buffer` must be null or point to `size` writable bytes.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_ffmpeg_license(buffer: *mut c_char, size: i32) -> i32 {
    guarded(ERR_ENGINE_FAULT, || unsafe {
        copy_out(&tunnel_media::ffmpeg_license(), buffer, size)
    })
}

// MARK: Audio decoding

/// An FFmpeg audio decoder for one stream. Opaque to C; used on the reading queue.
pub struct TNAudioDecoder {
    inner: AudioDecoder,
}

#[repr(C)]
#[derive(Debug, Clone, Copy)]
pub struct TNAudioFrame {
    pub samples: *const f32,
    pub frames: i32,
    pub channels: i32,
    pub sample_rate: i32,
    pub channel_mask: u64,
    pub pts: i64,
}

/// # Safety
/// `demuxer` must be a live demuxer; `out` must be a valid pointer.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_audio_decoder_open(
    demuxer: *const TNDemuxer,
    index: i32,
    out: *mut *mut TNAudioDecoder,
) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        let (Some(d), false, Ok(index)) = (
            unsafe { demuxer.as_ref() },
            out.is_null(),
            usize::try_from(index),
        ) else {
            return ERR_INVALID_ARGUMENT;
        };
        match AudioDecoder::open(&d.inner, index) {
            Ok(inner) => {
                // SAFETY: `out` is a valid pointer (checked above).
                unsafe { *out = Box::into_raw(Box::new(TNAudioDecoder { inner })) };
                0
            }
            Err(error) => code_of(&error),
        }
    })
}

/// # Safety
/// `decoder` must come from `tn_audio_decoder_open` and not be used afterwards.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_audio_decoder_close(decoder: *mut TNAudioDecoder) {
    guarded((), || {
        if !decoder.is_null() {
            // SAFETY: created by Box::into_raw in tn_audio_decoder_open.
            drop(unsafe { Box::from_raw(decoder) });
        }
    })
}

/// # Safety
/// Both must be live; the demuxer's last packet must be from the decoder's stream.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_audio_decoder_send(
    decoder: *mut TNAudioDecoder,
    demuxer: *const TNDemuxer,
) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        let (Some(a), Some(d)) = (unsafe { decoder.as_mut() }, unsafe { demuxer.as_ref() }) else {
            return ERR_INVALID_ARGUMENT;
        };
        match a.inner.send_current(&d.inner) {
            Ok(()) => 0,
            Err(error) => code_of(&error),
        }
    })
}

/// # Safety
/// `decoder` must be live; `out` must be a valid pointer.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_audio_decoder_receive(
    decoder: *mut TNAudioDecoder,
    out: *mut TNAudioFrame,
) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        let (Some(a), false) = (unsafe { decoder.as_mut() }, out.is_null()) else {
            return ERR_INVALID_ARGUMENT;
        };
        match a.inner.receive() {
            Ok(Some(f)) => {
                let frame = TNAudioFrame {
                    samples: f.samples.as_ptr(),
                    frames: f.frames as i32,
                    channels: f.channels as i32,
                    sample_rate: f.sample_rate as i32,
                    channel_mask: f.channel_mask,
                    pts: f.pts,
                };
                // SAFETY: `out` is a valid pointer (checked above).
                unsafe { *out = frame };
                0
            }
            Ok(None) => 1,
            Err(error) => code_of(&error),
        }
    })
}

/// # Safety
/// `decoder` must be live.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_audio_decoder_flush(decoder: *mut TNAudioDecoder) {
    guarded((), || {
        if let Some(a) = unsafe { decoder.as_mut() } {
            a.inner.flush();
        }
    })
}

/// # Safety
/// `decoder` must be live.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_audio_decoder_is_atmos(decoder: *const TNAudioDecoder) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        unsafe { decoder.as_ref() }.is_some_and(|a| a.inner.is_atmos()) as i32
    })
}

// MARK: Surround sound for a TV

/// Makes Dolby Digital Plus of 5.1 sound. Opaque to C; used on one queue.
pub struct TNSurroundEncoder {
    inner: SurroundEncoder,
}

/// Null when it can't be made.
#[unsafe(no_mangle)]
pub extern "C" fn tn_surround_encoder_open(bit_rate: i64) -> *mut TNSurroundEncoder {
    guarded(ptr::null_mut(), || {
        SurroundEncoder::new(bit_rate).map_or(ptr::null_mut(), |inner| {
            Box::into_raw(Box::new(TNSurroundEncoder { inner }))
        })
    })
}

/// # Safety
/// `encoder` must come from `tn_surround_encoder_open` and not be used afterwards.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_surround_encoder_close(encoder: *mut TNSurroundEncoder) {
    guarded((), || {
        if !encoder.is_null() {
            // SAFETY: created by Box::into_raw in tn_surround_encoder_open.
            drop(unsafe { Box::from_raw(encoder) });
        }
    })
}

/// # Safety
/// `encoder` must be live, `samples` hold 1,536 samples of six channels, and `size` be a valid pointer.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_surround_encoder_encode(
    encoder: *mut TNSurroundEncoder,
    samples: *const f32,
    size: *mut i32,
) -> *const u8 {
    guarded(ptr::null(), || {
        let (Some(e), false, false) = (
            unsafe { encoder.as_mut() },
            samples.is_null(),
            size.is_null(),
        ) else {
            return ptr::null();
        };
        let count = SurroundEncoder::FRAMES * SurroundEncoder::CHANNELS;
        // SAFETY: the caller guarantees that many samples.
        match e
            .inner
            .encode(unsafe { std::slice::from_raw_parts(samples, count) })
        {
            Ok(packet) => {
                // SAFETY: `size` is a valid pointer (checked above).
                unsafe { *size = packet.len() as i32 };
                packet.as_ptr()
            }
            Err(_) => ptr::null(),
        }
    })
}

// MARK: Picture decoding

/// A picture decoder for one stream. Opaque to C.
pub struct TNVideoDecoder {
    inner: VideoDecoder,
}

/// A decoded picture, described; `tn_video_decoder_copy` hands over its pixels.
#[repr(C)]
#[derive(Debug, Clone, Copy)]
pub struct TNVideoFrame {
    pub pts: i64,
    pub duration: i64,
    pub width: i32,
    pub height: i32,
    pub sar_num: i32,
    pub sar_den: i32,
    pub color_primaries: i32,
    pub color_transfer: i32,
    pub color_matrix: i32,
    pub full_range: bool,
    pub bit_depth: u8,
    pub chroma: i32,
    pub fields: u8,
}

/// TN_FIELDS_* in tunnel.h.
fn fields_code(fields: Fields) -> u8 {
    match fields {
        Fields::Whole => 0,
        Fields::TopFirst => 1,
        Fields::BottomFirst => 2,
    }
}

/// # Safety
/// `demuxer` must be a live demuxer; `out` must be a valid pointer.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_video_decoder_open(
    demuxer: *const TNDemuxer,
    index: i32,
    single: bool,
    out: *mut *mut TNVideoDecoder,
) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        let (Some(d), false, Ok(index)) = (
            unsafe { demuxer.as_ref() },
            out.is_null(),
            usize::try_from(index),
        ) else {
            return ERR_INVALID_ARGUMENT;
        };
        match VideoDecoder::open(&d.inner, index, single) {
            Ok(inner) => {
                // SAFETY: `out` is a valid pointer (checked above).
                unsafe { *out = Box::into_raw(Box::new(TNVideoDecoder { inner })) };
                0
            }
            Err(error) => code_of(&error),
        }
    })
}

/// # Safety
/// `decoder` must come from `tn_video_decoder_open` and not be used afterwards.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_video_decoder_close(decoder: *mut TNVideoDecoder) {
    guarded((), || {
        if !decoder.is_null() {
            // SAFETY: created by Box::into_raw in tn_video_decoder_open.
            drop(unsafe { Box::from_raw(decoder) });
        }
    })
}

/// # Safety
/// Both must be live; the demuxer's last packet must be from the decoder's stream.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_video_decoder_send(
    decoder: *mut TNVideoDecoder,
    demuxer: *const TNDemuxer,
) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        let (Some(v), Some(d)) = (unsafe { decoder.as_mut() }, unsafe { demuxer.as_ref() }) else {
            return ERR_INVALID_ARGUMENT;
        };
        match v.inner.send_current(&d.inner) {
            Ok(()) => 0,
            Err(error) => code_of(&error),
        }
    })
}

/// # Safety
/// `decoder` must be live.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_video_decoder_waiting(decoder: *const TNVideoDecoder) -> i32 {
    guarded(0, || {
        unsafe { decoder.as_ref() }.map_or(0, |v| v.inner.waiting() as i32)
    })
}

/// # Safety
/// `decoder` must be live.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_video_decoder_finish(decoder: *mut TNVideoDecoder) {
    guarded((), || {
        if let Some(v) = unsafe { decoder.as_mut() } {
            v.inner.finish();
        }
    })
}

/// # Safety
/// `decoder` must be live.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_video_decoder_flush(decoder: *mut TNVideoDecoder) {
    guarded((), || {
        if let Some(v) = unsafe { decoder.as_mut() } {
            v.inner.flush();
        }
    })
}

/// # Safety
/// `decoder` must be live; `out` must be a valid pointer.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_video_decoder_receive(
    decoder: *mut TNVideoDecoder,
    out: *mut TNVideoFrame,
) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        let (Some(v), false) = (unsafe { decoder.as_mut() }, out.is_null()) else {
            return ERR_INVALID_ARGUMENT;
        };
        match v.inner.receive() {
            Ok(Some(f)) => {
                let frame = TNVideoFrame {
                    pts: f.pts,
                    duration: f.duration,
                    width: f.width as i32,
                    height: f.height as i32,
                    sar_num: f.sample_aspect_ratio.0,
                    sar_den: f.sample_aspect_ratio.1,
                    color_primaries: f.color_primaries,
                    color_transfer: f.color_transfer,
                    color_matrix: f.color_matrix,
                    full_range: f.full_range,
                    bit_depth: f.bit_depth,
                    chroma: match f.chroma {
                        Chroma::C420 => 420,
                        Chroma::C422 => 422,
                        Chroma::C444 => 444,
                    },
                    fields: fields_code(f.fields),
                };
                // SAFETY: `out` is a valid pointer (checked above).
                unsafe { *out = frame };
                0
            }
            Ok(None) => 1,
            Err(error) => code_of(&error),
        }
    })
}

/// # Safety
/// `decoder` must be live; `luma` and `chroma` must point to `luma_size` and `chroma_size`
/// writable bytes that nothing else uses during the call.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_video_decoder_copy(
    decoder: *const TNVideoDecoder,
    luma: *mut u8,
    luma_stride: usize,
    luma_size: usize,
    chroma: *mut u8,
    chroma_stride: usize,
    chroma_size: usize,
) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        let (Some(v), false) = (
            unsafe { decoder.as_ref() },
            luma.is_null() || chroma.is_null(),
        ) else {
            return ERR_INVALID_ARGUMENT;
        };
        // SAFETY: the caller guarantees both buffers and their sizes.
        let (luma, chroma) = unsafe {
            (
                std::slice::from_raw_parts_mut(luma, luma_size),
                std::slice::from_raw_parts_mut(chroma, chroma_size),
            )
        };
        match v.inner.copy(luma, luma_stride, chroma, chroma_stride) {
            Ok(()) => 0,
            Err(error) => code_of(&error),
        }
    })
}

// MARK: Dolby Digital Plus

#[repr(C)]
#[derive(Debug, Clone, Copy)]
pub struct TNEac3Info {
    pub channels: u32,
    pub channel_mask: u64,
    pub sample_rate: i32,
    pub atmos: bool,
    pub atmos_complexity: u8,
    pub dec3_size: u8,
    pub dec3: [u8; 32],
}

/// # Safety
/// `data` must point to `size` readable bytes; `out` must be a valid pointer.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_eac3_describe(data: *const u8, size: i32, out: *mut TNEac3Info) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        if data.is_null() || size <= 0 || out.is_null() {
            return ERR_INVALID_ARGUMENT;
        }
        // SAFETY: the caller guarantees `size` readable bytes.
        let packet = unsafe { std::slice::from_raw_parts(data, size as usize) };
        let Some(info) = tunnel_media::eac3::describe(packet) else {
            return 0;
        };
        let mut dec3 = [0u8; 32];
        let len = info.dec3.len().min(32);
        dec3[..len].copy_from_slice(&info.dec3[..len]);
        let described = TNEac3Info {
            channels: info.channels,
            channel_mask: info.channel_mask,
            sample_rate: info.sample_rate as i32,
            atmos: info.atmos,
            atmos_complexity: info.atmos_complexity,
            dec3_size: len as u8,
            dec3,
        };
        // SAFETY: `out` is a valid pointer (checked above).
        unsafe { *out = described };
        1
    })
}

// MARK: Subtitles

/// One subtitle track being rendered. Opaque to C; safe to use from several
/// threads (packets arrive on the reading queue, rendering on the main thread).
pub struct TNSubtitles {
    inner: Mutex<Drawn>,
    time_base: (i32, i32),
    /// Its packets are an MP4 film's: text with its length before it and styling after it.
    timed_text: bool,
}

/// Text that libass draws, or pictures the disc brought along.
enum Drawn {
    Text(Subtitles),
    Pictures(Captions),
}

impl Drawn {
    fn cue_times(&self) -> Vec<(f64, f64)> {
        match self {
            Drawn::Text(s) => s.cue_times(),
            Drawn::Pictures(s) => s.cue_times(),
        }
    }
}

/// The subtitles on screen: premultiplied BGRA pixels (blue, green, red,
/// alpha in memory) placed at (`x`, `y`) from the top left of the frame.
#[repr(C)]
#[derive(Debug, Clone, Copy)]
pub struct TNSubtitleImage {
    pub x: i32,
    pub y: i32,
    pub width: i32,
    pub height: i32,
    /// The picture's own size: a disc's is scaled to fit `width` × `height`.
    pub pixel_width: i32,
    pub pixel_height: i32,
    pub stride: i32,
    pub changed: bool,
    pub pixels: *const u8,
}

const ERR_UNSUPPORTED: i32 = -45; // -ENOTSUP

fn is_font(info: &StreamInfo) -> bool {
    let mime = info.mime_type.as_deref().unwrap_or("").to_ascii_lowercase();
    let name = info.filename.as_deref().unwrap_or("").to_ascii_lowercase();
    mime.contains("font")
        || mime.contains("truetype")
        || mime.contains("opentype")
        || [".ttf", ".otf", ".ttc"]
            .iter()
            .any(|ext| name.ends_with(ext))
}

/// Opens subtitle stream `index` of an open file for rendering: text (ASS and
/// SRT) with any fonts the file carries, or a disc's pictures.
///
/// # Safety
/// `demuxer` must be a live demuxer; `out` must be a valid pointer.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_subtitles_open(
    demuxer: *const TNDemuxer,
    index: i32,
    out: *mut *mut TNSubtitles,
) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        let (Some(d), false) = (unsafe { demuxer.as_ref() }, out.is_null()) else {
            return ERR_INVALID_ARGUMENT;
        };
        let streams = d.inner.streams();
        let Some(info) = usize::try_from(index).ok().and_then(|i| streams.get(i)) else {
            return ERR_INVALID_ARGUMENT;
        };
        let format = match info.codec {
            Codec::Ass => Format::Ass,
            Codec::Srt | Codec::WebVtt | Codec::MovText => Format::Srt,
            Codec::Pgs | Codec::VobSub | Codec::DvbSub | Codec::Xsub => {
                let Ok(captions) = Captions::open(&d.inner, index as usize) else {
                    return ERR_UNSUPPORTED;
                };
                let track = TNSubtitles {
                    inner: Mutex::new(Drawn::Pictures(captions)),
                    time_base: info.time_base,
                    timed_text: false,
                };
                // SAFETY: `out` is a valid pointer (checked above).
                unsafe { *out = Box::into_raw(Box::new(track)) };
                return 0;
            }
            _ => return ERR_UNSUPPORTED,
        };
        let Ok(mut subtitles) = Subtitles::new(format, &info.extradata) else {
            return -1;
        };
        for font in streams
            .iter()
            .filter(|s| s.kind == MediaKind::Attachment && is_font(s))
        {
            subtitles.add_font(font.filename.as_deref().unwrap_or("font"), &font.extradata);
        }
        let track = TNSubtitles {
            inner: Mutex::new(Drawn::Text(subtitles)),
            time_base: info.time_base,
            timed_text: info.codec == Codec::MovText,
        };
        // SAFETY: `out` is a valid pointer (checked above).
        unsafe { *out = Box::into_raw(Box::new(track)) };
        0
    })
}

/// Opens a subtitle file the viewer has (SRT, WebVTT, ASS or SSA), given as
/// UTF-8 text ending in a zero byte.
///
/// # Safety
/// `text` must be a valid C string and `out` a valid pointer.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_subtitles_open_text(
    text: *const c_char,
    out: *mut *mut TNSubtitles,
) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        if text.is_null() || out.is_null() {
            return ERR_INVALID_ARGUMENT;
        }
        let text = unsafe { CStr::from_ptr(text) }.to_string_lossy();
        let Ok(subtitles) = Subtitles::from_text(&text) else {
            return ERR_UNSUPPORTED;
        };
        let track = TNSubtitles {
            inner: Mutex::new(Drawn::Text(subtitles)),
            time_base: (1, 1000),
            timed_text: false,
        };
        unsafe { *out = Box::into_raw(Box::new(track)) };
        0
    })
}

/// Opens a file of picture subtitles beside a film (.sup, or .idx with its
/// .sub): language `stream` of it, read whole. The film's picture is `width` ×
/// `height` pixels, each `pixel_shape` wide for its height.
///
/// # Safety
/// `path` must be a valid C string and `out` a valid pointer.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_subtitles_open_pictures(
    path: *const c_char,
    stream: i32,
    width: i32,
    height: i32,
    pixel_shape: f64,
    out: *mut *mut TNSubtitles,
) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        if path.is_null() || out.is_null() {
            return ERR_INVALID_ARGUMENT;
        }
        let path = Path::new(OsStr::from_bytes(
            unsafe { CStr::from_ptr(path) }.to_bytes(),
        ));
        let mut file = match Demuxer::open(path) {
            Ok(file) => file,
            Err(error) => return code_of(&error),
        };
        let Some(info) = usize::try_from(stream)
            .ok()
            .and_then(|i| file.streams().get(i))
        else {
            return ERR_INVALID_ARGUMENT;
        };
        let time_base = info.time_base;
        let Ok(captions) =
            Captions::from_file(&mut file, stream as usize, (width, height), pixel_shape)
        else {
            return ERR_UNSUPPORTED;
        };
        let track = TNSubtitles {
            inner: Mutex::new(Drawn::Pictures(captions)),
            time_base,
            timed_text: false,
        };
        unsafe { *out = Box::into_raw(Box::new(track)) };
        0
    })
}

/// How many lines the track holds so far (all of them, for a file).
///
/// # Safety
/// `subtitles` must come from `tn_subtitles_open` or `tn_subtitles_open_text`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_subtitles_cue_count(subtitles: *const TNSubtitles) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        let Some(s) = (unsafe { subtitles.as_ref() }) else {
            return 0;
        };
        s.inner
            .lock()
            .map(|inner| inner.cue_times().len() as i32)
            .unwrap_or(0)
    })
}

/// Writes each line's start and end (seconds, in the file's own time) into
/// `out`, two numbers per line, for at most `capacity` lines. Returns how many.
///
/// # Safety
/// `subtitles` must be a track from this library, and `out` must have room
/// for `2 * capacity` numbers.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_subtitles_cue_times(
    subtitles: *const TNSubtitles,
    out: *mut f64,
    capacity: usize,
) -> usize {
    guarded(0, || {
        let (Some(s), false) = (unsafe { subtitles.as_ref() }, out.is_null()) else {
            return 0;
        };
        let Ok(inner) = s.inner.lock() else {
            return 0;
        };
        let cues = inner.cue_times();
        let count = cues.len().min(capacity);
        let out = unsafe { std::slice::from_raw_parts_mut(out, count * 2) };
        for (i, (start, end)) in cues.into_iter().take(count).enumerate() {
            out[2 * i] = start;
            out[2 * i + 1] = end;
        }
        count
    })
}

/// How plain subtitles look (`Look` in tunnel-subtitles).
#[repr(C)]
#[derive(Debug, Clone, Copy)]
pub struct TNSubtitleLook {
    /// A font family on this Mac, or null for Tunnel's own.
    pub font: *const c_char,
    pub bold: bool,
    /// 1.0 is Tunnel's own size.
    pub scale: f64,
    /// 0xRRGGBB.
    pub colour: u32,
    /// 0 an outline, 1 a thick one, 2 a shadow, 3 nothing.
    pub edge: i32,
    /// How solid the box behind the lines is, 0 (no box) to 1.
    pub panel: f64,
    /// How far up the picture the lowest line stands, 0 to 1.
    pub height: f64,
}

/// Draws plain subtitles (SRT, WebVTT, an MP4's) the way the viewer likes them. Styled subtitles
/// keep the look their makers chose, and a disc's pictures come as they were made.
///
/// # Safety
/// `subtitles` must be a track from this library, `look` a valid pointer, and its font null or a
/// C string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_subtitles_set_look(
    subtitles: *mut TNSubtitles,
    look: *const TNSubtitleLook,
) {
    guarded((), || {
        let (Some(s), Some(wanted)) = (unsafe { (subtitles.as_ref(), look.as_ref()) }) else {
            return;
        };
        let mut look = Look {
            bold: wanted.bold,
            scale: wanted.scale,
            panel: wanted.panel,
            height: wanted.height,
            edge: match wanted.edge {
                1 => Edge::Thick,
                2 => Edge::Shadow,
                3 => Edge::None,
                _ => Edge::Outline,
            },
            ..Look::default()
        };
        let [_, r, g, b] = wanted.colour.to_be_bytes();
        look.colour = [r, g, b];
        if !wanted.font.is_null() {
            look.font = unsafe { CStr::from_ptr(wanted.font) }
                .to_string_lossy()
                .into_owned();
        }
        if let Ok(mut inner) = s.inner.lock()
            && let Drawn::Text(text) = &mut *inner
        {
            text.set_look(&look);
        }
    })
}

/// Shows the lines at `time × scale + offset_seconds`: a sync to the speech.
///
/// # Safety
/// `subtitles` must be a track from this library.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_subtitles_set_timing(
    subtitles: *mut TNSubtitles,
    scale: f64,
    offset_seconds: f64,
) {
    guarded((), || {
        let Some(s) = (unsafe { subtitles.as_ref() }) else {
            return;
        };
        if let Ok(mut inner) = s.inner.lock() {
            match &mut *inner {
                Drawn::Text(s) => s.set_timing(scale, offset_seconds),
                Drawn::Pictures(s) => s.set_timing(scale, offset_seconds),
            }
        }
    })
}

/// # Safety
/// `subtitles` must come from `tn_subtitles_open` and not be used afterwards.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_subtitles_close(subtitles: *mut TNSubtitles) {
    guarded((), || {
        if !subtitles.is_null() {
            // SAFETY: created by Box::into_raw in tn_subtitles_open.
            drop(unsafe { Box::from_raw(subtitles) });
        }
    })
}

/// Sets the frame the subtitles are drawn for: the video's rectangle on
/// screen, in pixels, and the video's own size.
///
/// # Safety
/// `subtitles` must be a live track.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_subtitles_set_size(
    subtitles: *mut TNSubtitles,
    frame_width: i32,
    frame_height: i32,
    video_width: i32,
    video_height: i32,
) {
    guarded((), || {
        let Some(s) = (unsafe { subtitles.as_ref() }) else {
            return;
        };
        let size = |v: i32| v.max(1) as u32;
        if let Ok(mut inner) = s.inner.lock() {
            let frame = (size(frame_width), size(frame_height));
            match &mut *inner {
                Drawn::Text(s) => s.set_frame_size(frame, (size(video_width), size(video_height))),
                Drawn::Pictures(s) => s.set_frame_size(frame),
            }
        }
    })
}

/// Adds a packet read from the track's stream.
///
/// # Safety
/// `subtitles` must be a live track; `packet` must point to a packet from
/// `tn_demuxer_read` whose data is still valid.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_subtitles_add_packet(
    subtitles: *mut TNSubtitles,
    packet: *const TNPacket,
) {
    unsafe { add_packet(subtitles, packet, false) }
}

/// The same for a packet a second reader fetched from just before a jump's target.
///
/// # Safety
/// As for `tn_subtitles_add_packet`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_subtitles_add_earlier_packet(
    subtitles: *mut TNSubtitles,
    packet: *const TNPacket,
) {
    unsafe { add_packet(subtitles, packet, true) }
}

/// Reading goes on somewhere else in the film.
///
/// # Safety
/// `subtitles` must be a live track.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_subtitles_jumped(subtitles: *mut TNSubtitles) {
    guarded((), || {
        if let Some(s) = unsafe { subtitles.as_ref() }
            && let Ok(mut inner) = s.inner.lock()
            && let Drawn::Pictures(pictures) = &mut *inner
        {
            pictures.restart();
        }
    })
}

unsafe fn add_packet(subtitles: *mut TNSubtitles, packet: *const TNPacket, earlier: bool) {
    guarded((), || {
        let (Some(track), Some(p)) = (unsafe { subtitles.as_ref() }, unsafe { packet.as_ref() })
        else {
            return;
        };
        if p.data.is_null() || p.size <= 0 || p.pts == NO_TIMESTAMP {
            return;
        }
        let to_ms = |t: i64| milliseconds(t, track.time_base);
        // SAFETY: the caller guarantees the packet data is valid.
        let data = unsafe { std::slice::from_raw_parts(p.data, p.size as usize) };
        if let Ok(mut inner) = track.inner.lock() {
            let (start, duration) = (to_ms(p.pts), to_ms(p.duration.max(0)));
            match &mut *inner {
                Drawn::Text(s) if track.timed_text => {
                    if let Some(text) = timed_text(data) {
                        s.add_packet(text.as_bytes(), start, duration);
                    }
                }
                Drawn::Text(s) => s.add_packet(data, start, duration),
                Drawn::Pictures(s) => s.add_packet(data, start, duration, earlier),
            }
        }
    })
}

/// Renders the subtitles at `time_ms`. Returns 1 with `out` filled when
/// subtitles are on screen, 0 when none are (`out->changed` still says
/// whether that differs from last time). The pixels stay valid until the
/// next render or size change on this track.
///
/// # Safety
/// `subtitles` must be a live track; `out` must be a valid pointer.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_subtitles_render(
    subtitles: *mut TNSubtitles,
    time_ms: i64,
    out: *mut TNSubtitleImage,
) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        let (Some(s), false) = (unsafe { subtitles.as_ref() }, out.is_null()) else {
            return ERR_INVALID_ARGUMENT;
        };
        let Ok(mut inner) = s.inner.lock() else {
            return -1;
        };
        let mut image = TNSubtitleImage {
            x: 0,
            y: 0,
            width: 0,
            height: 0,
            pixel_width: 0,
            pixel_height: 0,
            stride: 0,
            changed: false,
            pixels: ptr::null(),
        };
        let on_screen = match &mut *inner {
            Drawn::Text(text) => {
                let rendered = text.render(time_ms);
                image.changed = rendered.changed;
                rendered.bitmap.map(|b| {
                    let size = (b.width, b.height);
                    (b.x, b.y, size, size, &b.pixels)
                })
            }
            Drawn::Pictures(pictures) => {
                let (changed, caption) = pictures.render(time_ms);
                image.changed = changed;
                caption.map(|c| {
                    let own = (c.pixel_width, c.pixel_height);
                    (c.x, c.y, (c.width, c.height), own, &c.pixels)
                })
            }
        };
        let on_screen = if let Some((x, y, size, own, pixels)) = on_screen {
            (image.x, image.y) = (x, y);
            (image.width, image.height) = (size.0 as i32, size.1 as i32);
            (image.pixel_width, image.pixel_height) = (own.0 as i32, own.1 as i32);
            image.stride = own.0 as i32 * 4;
            image.pixels = pixels.as_ptr();
            1
        } else {
            0
        };
        // SAFETY: `out` is a valid pointer (checked above).
        unsafe { *out = image };
        on_screen
    })
}

/// `size_of::<TNStreamInfo>()`, so the app can check both sides agree on the layout.
#[unsafe(no_mangle)]
pub extern "C" fn tn_stream_info_size() -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        std::mem::size_of::<TNStreamInfo>() as i32
    })
}

/// The same for `TNVideoFrame`.
#[unsafe(no_mangle)]
pub extern "C" fn tn_video_frame_size() -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        std::mem::size_of::<TNVideoFrame>() as i32
    })
}

// MARK: Subtitle lines (decision D35)

/// Subtitle lines as plain text, for translating them: from a file the viewer
/// has, or read packet by packet from a film's own text subtitle stream.
/// Opaque to C; use from one thread at a time.
pub struct TNSubtitleLines {
    inner: Lines,
    /// The text `tn_subtitle_lines_get` last handed out.
    current: CString,
}

/// A new, empty set of lines. Free it with `tn_subtitle_lines_free`.
#[unsafe(no_mangle)]
pub extern "C" fn tn_subtitle_lines_new() -> *mut TNSubtitleLines {
    guarded(std::ptr::null_mut(), || {
        Box::into_raw(Box::new(TNSubtitleLines {
            inner: Lines::new(),
            current: CString::default(),
        }))
    })
}

/// # Safety
/// `lines` must come from `tn_subtitle_lines_new` (or be null).
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_subtitle_lines_free(lines: *mut TNSubtitleLines) {
    guarded((), || {
        if !lines.is_null() {
            drop(unsafe { Box::from_raw(lines) });
        }
    })
}

/// Adds every line of a subtitle file (SRT, WebVTT, ASS or SSA) given as
/// UTF-8 text ending in a zero byte.
///
/// # Safety
/// `lines` must be live and `text` a valid C string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_subtitle_lines_add_file(
    lines: *mut TNSubtitleLines,
    text: *const c_char,
) {
    guarded((), || {
        let (Some(l), false) = (unsafe { lines.as_mut() }, text.is_null()) else {
            return;
        };
        l.inner
            .add_file(&unsafe { CStr::from_ptr(text) }.to_string_lossy());
    })
}

/// Adds `packet` if it belongs to text subtitle stream `stream_index` (ASS,
/// SRT or WebVTT) of `demuxer`. Returns 1 if it held a line, 0 otherwise.
///
/// # Safety
/// `lines` and `demuxer` must be live; `packet` must come from
/// `tn_demuxer_read` on that demuxer, with its data still valid.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_subtitle_lines_add_packet(
    lines: *mut TNSubtitleLines,
    demuxer: *const TNDemuxer,
    stream_index: i32,
    packet: *const TNPacket,
) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        let (Some(l), Some(d), Some(p)) = (
            unsafe { lines.as_mut() },
            unsafe { demuxer.as_ref() },
            unsafe { packet.as_ref() },
        ) else {
            return 0;
        };
        if p.stream_index != stream_index
            || p.data.is_null()
            || p.size <= 0
            || p.pts == NO_TIMESTAMP
        {
            return 0;
        }
        let streams = d.inner.streams();
        let Some(info) = usize::try_from(stream_index)
            .ok()
            .and_then(|i| streams.get(i))
        else {
            return 0;
        };
        let ass = match info.codec {
            Codec::Ass => true,
            Codec::Srt | Codec::WebVtt | Codec::MovText => false,
            _ => return 0,
        };
        let (num, den) = info.time_base;
        let to_ms = |t: i64| (t as i128 * num as i128 * 1000 / den.max(1) as i128) as i64;
        let start = to_ms(p.pts);
        let end = if p.duration > 0 {
            start + to_ms(p.duration)
        } else {
            start + 3_000
        };
        // SAFETY: the caller guarantees the packet data is valid.
        let data = unsafe { std::slice::from_raw_parts(p.data, p.size as usize) };
        if info.codec == Codec::MovText {
            let Some(text) = timed_text(data) else {
                return 0;
            };
            l.inner.add_packet(false, start, end, text.as_bytes());
        } else {
            l.inner.add_packet(ass, start, end, data);
        }
        1
    })
}

/// How many lines there are, in time order, each kept once.
///
/// # Safety
/// `lines` must be live.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_subtitle_lines_count(lines: *mut TNSubtitleLines) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        unsafe { lines.as_mut() }.map_or(0, |l| l.inner.lines().len() as i32)
    })
}

/// Line `index`: its start and end in seconds, and its text (UTF-8, with
/// `\n` between rows), valid until the next call with `lines`. Null if
/// there's no such line.
///
/// # Safety
/// `lines` must be live; `start` and `end` must be valid pointers.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_subtitle_lines_get(
    lines: *mut TNSubtitleLines,
    index: i32,
    start: *mut f64,
    end: *mut f64,
) -> *const c_char {
    guarded(std::ptr::null(), || {
        let (Some(l), false, false) = (unsafe { lines.as_mut() }, start.is_null(), end.is_null())
        else {
            return ptr::null();
        };
        let Some(line) = usize::try_from(index)
            .ok()
            .and_then(|i| l.inner.lines().get(i))
            .cloned()
        else {
            return ptr::null();
        };
        unsafe {
            *start = line.start_ms as f64 / 1000.0;
            *end = line.end_ms as f64 / 1000.0;
        }
        l.current = CString::new(line.text.replace('\0', "")).unwrap_or_default();
        l.current.as_ptr()
    })
}

// MARK: Analysis (prototype 7)

use tunnel_analysis::{align, fingerprint, segment, speech};

/// Fingerprints mono 8 kHz audio: one value per 50 ms. Returns how many were
/// written (at most `capacity`; `count / 400` is always enough).
///
/// # Safety
/// `samples` must point to `count` floats and `out` to `capacity` values.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_fingerprint(
    samples: *const f32,
    count: usize,
    salt: u32,
    out: *mut u32,
    capacity: usize,
) -> usize {
    guarded(0, || {
        if samples.is_null() || out.is_null() {
            return 0;
        }
        let samples = unsafe { std::slice::from_raw_parts(samples, count) };
        let prints = fingerprint::fingerprint(samples, salt);
        let n = prints.len().min(capacity);
        unsafe { std::ptr::copy_nonoverlapping(prints.as_ptr(), out, n) };
        n
    })
}

/// A stretch of one episode's fingerprints, in prints (50 ms each).
#[repr(C)]
pub struct TNSegment {
    pub found: i32,
    pub start: i32,
    pub length: i32,
}

/// For each of `count` episodes' fingerprints, the stretch it shares with the
/// others: an intro when given their openings, credits when given their endings.
///
/// # Safety
/// `prints` and `lengths` must hold `count` entries, each print array
/// `lengths[i]` long; `out` must have room for `count` segments.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_season_shared(
    prints: *const *const u32,
    lengths: *const usize,
    count: usize,
    min_prints: usize,
    max_prints: usize,
    out: *mut TNSegment,
) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        if prints.is_null() || lengths.is_null() || out.is_null() {
            return ERR_INVALID_ARGUMENT;
        }
        let (pointers, lengths) = unsafe {
            (
                std::slice::from_raw_parts(prints, count),
                std::slice::from_raw_parts(lengths, count),
            )
        };
        let episodes: Vec<&[u32]> = pointers
            .iter()
            .zip(lengths)
            .map(|(&p, &n)| {
                if p.is_null() || n == 0 {
                    &[][..]
                } else {
                    unsafe { std::slice::from_raw_parts(p, n) }
                }
            })
            .collect();
        let found = segment::season_shared(&episodes, min_prints, max_prints);
        let out = unsafe { std::slice::from_raw_parts_mut(out, count) };
        for (slot, segment) in out.iter_mut().zip(found) {
            *slot = match segment {
                Some((start, length)) => TNSegment {
                    found: 1,
                    start: start as i32,
                    length: length as i32,
                },
                None => TNSegment {
                    found: 0,
                    start: 0,
                    length: 0,
                },
            };
        }
        0
    })
}

/// Finds speech in mono 16 kHz audio fed in pieces: one decision per 10 ms.
pub struct TNSpeechDetector(speech::SpeechDetector);

#[unsafe(no_mangle)]
pub extern "C" fn tn_speech_detector_new() -> *mut TNSpeechDetector {
    guarded(std::ptr::null_mut(), || {
        Box::into_raw(Box::new(TNSpeechDetector(speech::SpeechDetector::new())))
    })
}

/// # Safety
/// `detector` must come from `tn_speech_detector_new`; `samples` must point to `count` floats.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_speech_detector_push(
    detector: *mut TNSpeechDetector,
    samples: *const f32,
    count: usize,
) {
    guarded((), || {
        if let (Some(d), false) = (unsafe { detector.as_mut() }, samples.is_null()) {
            d.0.push(unsafe { std::slice::from_raw_parts(samples, count) });
        }
    })
}

/// 10 ms frames seen so far.
///
/// # Safety
/// `detector` must come from `tn_speech_detector_new`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_speech_detector_frames(detector: *const TNSpeechDetector) -> usize {
    guarded(0, || {
        unsafe { detector.as_ref() }.map_or(0, |d| d.0.frames())
    })
}

/// Writes the mask (1 = speech) for everything pushed so far; returns its length.
///
/// # Safety
/// `detector` must come from `tn_speech_detector_new`; `out` must have room for `capacity` bytes.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_speech_detector_finish(
    detector: *const TNSpeechDetector,
    out: *mut u8,
    capacity: usize,
) -> usize {
    guarded(0, || {
        let (Some(d), false) = (unsafe { detector.as_ref() }, out.is_null()) else {
            return 0;
        };
        let mask = d.0.finish();
        let n = mask.len().min(capacity);
        unsafe { std::ptr::copy_nonoverlapping(mask.as_ptr(), out, n) };
        n
    })
}

/// # Safety
/// `detector` must come from `tn_speech_detector_new`, or be null.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_speech_detector_free(detector: *mut TNSpeechDetector) {
    guarded((), || {
        if !detector.is_null() {
            drop(unsafe { Box::from_raw(detector) });
        }
    })
}

/// True time = time in the subtitle file × scale + offset (seconds).
#[repr(C)]
pub struct TNAlignment {
    pub scale: f64,
    pub offset: f64,
    pub score: f64,
    pub runner_up: f64,
}

/// Lines a subtitle's cues (start, end pairs in seconds) up with a speech mask.
///
/// # Safety
/// `speech` must point to `frames` bytes, `cues` to `2 × cue_count` doubles,
/// `out` to one alignment.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn tn_align_cues(
    speech: *const u8,
    frames: usize,
    cues: *const f64,
    cue_count: usize,
    max_offset: f64,
    out: *mut TNAlignment,
) -> i32 {
    guarded(ERR_ENGINE_FAULT, || {
        if speech.is_null() || cues.is_null() || out.is_null() {
            return ERR_INVALID_ARGUMENT;
        }
        let (mask, flat) = unsafe {
            (
                std::slice::from_raw_parts(speech, frames),
                std::slice::from_raw_parts(cues, cue_count * 2),
            )
        };
        let pairs: Vec<(f64, f64)> = flat
            .as_chunks::<2>()
            .0
            .iter()
            .map(|&[start, end]| (start, end))
            .collect();
        let a = align::align(mask, &pairs, max_offset);
        unsafe {
            *out = TNAlignment {
                scale: a.scale,
                offset: a.offset,
                score: a.score,
                runner_up: a.runner_up,
            }
        };
        0
    })
}

#[cfg(test)]
mod guard_tests {
    use super::{ERR_ENGINE_FAULT, guarded};

    #[test]
    fn a_panic_inside_an_entry_point_becomes_an_error() {
        let hook = std::panic::take_hook();
        std::panic::set_hook(Box::new(|_| {})); // keep the test's output quiet
        let caught = guarded(ERR_ENGINE_FAULT, || -> i32 { panic!("a damaged file") });
        let fine = guarded(ERR_ENGINE_FAULT, || 7);
        std::panic::set_hook(hook);
        assert_eq!((caught, fine), (ERR_ENGINE_FAULT, 7));
    }
}
