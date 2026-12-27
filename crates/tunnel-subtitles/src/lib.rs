//! Styled subtitles for Tunnel. libass renders ASS tracks (and SRT tracks,
//! converted to ASS here) into small coverage masks, which this crate
//! composites into one premultiplied BGRA bitmap per change. The app shows
//! that bitmap in its own layer above the video, never inside the video
//! frames (prototype 3). Platform-neutral apart from libass's font provider.

use std::collections::HashSet;
use std::ffi::{CString, c_char, c_int, c_void};
use std::fmt;
use std::path::Path;
use std::ptr::NonNull;

use tunnel_libass_sys as sys;

mod file;
mod lines;
mod look;
mod srt;

pub use file::{Event, Parsed, parse};
pub use lines::{Line, Lines, plain_from_ass, plain_from_srt};
pub use look::{Edge, Look};
pub use srt::{SRT_HEADER, srt_to_ass_text, timed_text};

/// The subtitle formats this crate renders.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Format {
    /// ASS/SSA, with the track's header as codec configuration (as in Matroska).
    Ass,
    /// SubRip text, with basic `<i>`, `<b>`, `<u>` and `<font color>` tags.
    Srt,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Error(pub String);

impl fmt::Display for Error {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(&self.0)
    }
}

impl std::error::Error for Error {}

/// The subtitles on screen at one moment: a premultiplied BGRA bitmap
/// (blue, green, red, alpha in memory; stride `width * 4`) placed at
/// (`x`, `y`) from the top left of the frame, in frame pixels.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Bitmap {
    pub x: i32,
    pub y: i32,
    pub width: u32,
    pub height: u32,
    pub pixels: Vec<u8>,
}

/// The result of rendering one moment.
#[derive(Debug, Clone, Copy)]
pub struct Rendered<'a> {
    /// False when the picture is the same as last time, so the app can keep
    /// showing its current image.
    pub changed: bool,
    /// What to show, or `None` when no subtitle is on screen.
    pub bitmap: Option<&'a Bitmap>,
}

/// One subtitle track with its own libass renderer.
pub struct Subtitles {
    library: NonNull<sys::ASS_Library>,
    renderer: NonNull<sys::ASS_Renderer>,
    track: NonNull<sys::ASS_Track>,
    format: Format,
    /// Packets already added, by start, duration and bytes, so packets read again (after a
    /// seek, or by a second reader catching up) are neither shown nor counted twice. An ASS
    /// packet starts with its own read order, so two different events never match.
    seen: HashSet<(i64, i64, u64)>,
    next_read_order: i64,
    bitmap: Option<Bitmap>,
    /// Every event's time span, and whether it animates (karaoke, fades,
    /// transforms, movement, effects), so still pictures aren't redrawn.
    events: Vec<Span>,
    /// The time range in which `bitmap` is known to stay the same.
    still: Option<(i64, i64)>,
    /// True time = time in the file × scale + offset (after syncing to speech).
    scale: f64,
    offset_ms: f64,
    /// How plain subtitles look, and how tall the frame they're drawn for is.
    look: Look,
    frame_height: u32,
}

#[derive(Debug, Clone, Copy)]
struct Span {
    start: i64,
    end: i64,
    animated: bool,
}

/// Whether an ASS event (Matroska block: ReadOrder, Layer, Style, Name,
/// MarginL, MarginR, MarginV, Effect, Text) changes while it's on screen.
fn ass_event_animates(block: &str) -> bool {
    let mut fields = block.splitn(9, ',');
    let effect = fields.nth(7).unwrap_or("");
    let text = fields.next().unwrap_or("").to_ascii_lowercase();
    !effect.trim().is_empty()
        || ["\\k", "\\t(", "\\fad", "\\move("]
            .iter()
            .any(|tag| text.contains(tag))
}

// SAFETY: the libass objects belong to this value alone and are only used
// through `&mut self`; callers that share it across threads must lock it.
unsafe impl Send for Subtitles {}

impl Subtitles {
    /// Starts a track. `header` is the codec configuration: the ASS header
    /// for `Format::Ass` (ignored for SRT, which gets Tunnel's default style).
    pub fn new(format: Format, header: &[u8]) -> Result<Self, Error> {
        // SAFETY: plain constructor calls; every pointer is checked before use.
        unsafe {
            let library = NonNull::new(sys::ass_library_init())
                .ok_or_else(|| Error("libass didn't start".into()))?;
            sys::ass_set_message_cb(library.as_ptr(), Some(log_message), std::ptr::null_mut());
            let Some(renderer) = NonNull::new(sys::ass_renderer_init(library.as_ptr())) else {
                sys::ass_library_done(library.as_ptr());
                return Err(Error("libass renderer didn't start".into()));
            };
            let Some(track) = NonNull::new(sys::ass_new_track(library.as_ptr())) else {
                sys::ass_renderer_done(renderer.as_ptr());
                sys::ass_library_done(library.as_ptr());
                return Err(Error("libass track didn't start".into()));
            };
            let header = match format {
                Format::Ass => header,
                Format::Srt => SRT_HEADER.as_bytes(),
            };
            sys::ass_process_codec_private(
                track.as_ptr(),
                header.as_ptr() as *const c_char,
                header.len() as c_int,
            );
            if format == Format::Srt {
                // Tunnel numbers SRT events itself and removes duplicates.
                sys::ass_set_check_readorder(track.as_ptr(), 0);
            }
            // When a style's font lacks a character (a sign in Avenir Next reading 出口), libass
            // tries the default family (sans-serif: Helvetica, for a missing Western font), then
            // asks macOS, which for Chinese and Japanese offers a font in a private system folder
            // FreeType can't open, so boxes showed (#3). Last comes Arial Unicode, which every Mac
            // has in the open and which covers Chinese, Japanese, Korean and much more.
            let last_resort = c"/System/Library/Fonts/Supplemental/Arial Unicode.ttf";
            let last_resort = if Path::new(last_resort.to_str().unwrap_or_default()).exists() {
                last_resort.as_ptr()
            } else {
                std::ptr::null()
            };
            sys::ass_set_fonts(
                renderer.as_ptr(),
                last_resort,
                c"sans-serif".as_ptr(),
                sys::ASS_FONTPROVIDER_AUTODETECT as c_int,
                std::ptr::null(),
                1,
            );
            Ok(Self {
                library,
                renderer,
                track,
                format,
                seen: HashSet::new(),
                next_read_order: 0,
                bitmap: None,
                events: Vec::new(),
                still: None,
                scale: 1.0,
                offset_ms: 0.0,
                look: Look::default(),
                frame_height: 1080,
            })
        }
    }

    /// Adds a font the file carries (a Matroska attachment).
    pub fn add_font(&mut self, name: &str, data: &[u8]) {
        let Ok(name) = CString::new(name) else { return };
        // SAFETY: libass copies the name and the font data.
        unsafe {
            sys::ass_add_font(
                self.library.as_ptr(),
                name.as_ptr(),
                data.as_ptr() as *const c_char,
                data.len() as c_int,
            );
        }
    }

    /// How plain subtitles (SRT, WebVTT and an MP4's) look: the viewer's font, size, colours and
    /// height. Styled subtitles keep what their makers chose, so signs and effects stay where they
    /// belong.
    pub fn set_look(&mut self, look: &Look) {
        if self.format != Format::Srt {
            return;
        }
        self.look = look.clone();
        // SAFETY: the track and its styles, and the renderer, are valid for the lifetime of `self`.
        unsafe {
            let track = self.track.as_ref();
            for i in 0..track.n_styles.max(0) as usize {
                look.apply(&mut *track.styles.add(i));
            }
            // A line on screen keeps the place it was first given, whatever its style says since,
            // until libass is set up again: a new font scale does that, so it always gets one.
            let scale = look.scale.clamp(0.5, 2.0);
            sys::ass_set_font_scale(self.renderer.as_ptr(), scale / 2.0);
            sys::ass_set_font_scale(self.renderer.as_ptr(), scale);
        }
        self.bitmap = None;
        self.still = None;
    }

    /// The size, in pixels, of the frame the subtitles are drawn for: the
    /// video's rectangle on screen. `video` is the video's own size, which
    /// keeps styled effects in proportion.
    pub fn set_frame_size(&mut self, frame: (u32, u32), video: (u32, u32)) {
        // SAFETY: the renderer is valid for the lifetime of `self`.
        unsafe {
            sys::ass_set_frame_size(self.renderer.as_ptr(), frame.0 as c_int, frame.1 as c_int);
            sys::ass_set_storage_size(self.renderer.as_ptr(), video.0 as c_int, video.1 as c_int);
        }
        self.frame_height = frame.1;
        self.bitmap = None;
        self.still = None;
    }

    /// Adds one subtitle packet, with its start and duration in milliseconds.
    pub fn add_packet(&mut self, data: &[u8], start_ms: i64, duration_ms: i64) {
        if !self.seen.insert((start_ms, duration_ms, hash(data))) {
            return;
        }
        let animated =
            self.format == Format::Ass && ass_event_animates(&String::from_utf8_lossy(data));
        self.events.push(Span {
            start: start_ms,
            end: start_ms.saturating_add(duration_ms),
            animated,
        });
        self.still = None;
        let chunk: Vec<u8> = match self.format {
            Format::Ass => data.to_vec(),
            Format::Srt => {
                let text = String::from_utf8_lossy(data);
                self.next_read_order += 1;
                format!(
                    "{},0,Default,,0,0,0,,{}",
                    self.next_read_order,
                    srt_to_ass_text(&text)
                )
                .into_bytes()
            }
        };
        // SAFETY: libass copies the chunk.
        unsafe {
            sys::ass_process_chunk(
                self.track.as_ptr(),
                chunk.as_ptr() as *const c_char,
                chunk.len() as c_int,
                start_ms,
                duration_ms,
            );
        }
    }

    /// A whole subtitle file the viewer has (SRT, WebVTT, ASS or SSA), as UTF-8 text.
    pub fn from_text(text: &str) -> Result<Self, Error> {
        let mut subtitles = match parse(text) {
            Parsed::Ass { header, events } if !events.is_empty() => {
                let mut s = Self::new(Format::Ass, header.as_bytes())?;
                for e in events {
                    s.add_packet(e.text.as_bytes(), e.start_ms, e.end_ms - e.start_ms);
                }
                s
            }
            Parsed::Srt(events) if !events.is_empty() => {
                let mut s = Self::new(Format::Srt, &[])?;
                for e in events {
                    s.add_packet(e.text.as_bytes(), e.start_ms, e.end_ms - e.start_ms);
                }
                s
            }
            _ => return Err(Error("no subtitles found in the file".into())),
        };
        subtitles.still = None;
        Ok(subtitles)
    }

    /// Every line's start and end in the file's own time, in seconds, in order:
    /// what lining the subtitles up with the speech needs.
    pub fn cue_times(&self) -> Vec<(f64, f64)> {
        let mut cues: Vec<(f64, f64)> = self
            .events
            .iter()
            .map(|e| (e.start as f64 / 1000.0, e.end as f64 / 1000.0))
            .collect();
        cues.sort_by(|a, b| a.partial_cmp(b).unwrap_or(std::cmp::Ordering::Equal));
        cues.dedup();
        cues
    }

    /// Shows the lines at `time × scale + offset` instead of the file's own
    /// times: how syncing to the speech corrects a file made for another release.
    pub fn set_timing(&mut self, scale: f64, offset_seconds: f64) {
        if scale.is_finite() && scale > 0.0 && offset_seconds.is_finite() {
            self.scale = scale;
            self.offset_ms = offset_seconds * 1000.0;
            self.still = None;
        }
    }

    /// Renders the subtitles for `time_ms` (on the video's clock). While the
    /// picture can't change (no event starts, ends or animates), libass isn't
    /// called at all.
    pub fn render(&mut self, time_ms: i64) -> Rendered<'_> {
        let time_ms = ((time_ms as f64 - self.offset_ms) / self.scale).round() as i64;
        if let Some((from, until)) = self.still
            && (from..until).contains(&time_ms)
        {
            return Rendered {
                changed: false,
                bitmap: self.bitmap.as_ref(),
            };
        }
        self.still = self.still_range(time_ms);
        let mut change: c_int = 0;
        let panel = (self.format == Format::Srt)
            .then(|| self.look.panel(self.frame_height))
            .flatten();
        // SAFETY: the images live until the next render call, and are only
        // read inside `composite` before this function returns.
        let changed = unsafe {
            let images = sys::ass_render_frame(
                self.renderer.as_ptr(),
                self.track.as_ptr(),
                time_ms,
                &mut change,
            );
            if change != 0 || self.bitmap.is_none() && !images.is_null() {
                self.bitmap = composite(images, panel.as_ref());
                true
            } else {
                false
            }
        };
        Rendered {
            changed,
            bitmap: self.bitmap.as_ref(),
        }
    }
}

impl Subtitles {
    /// From `time`, how long the picture stays the same: until the next event
    /// starts or an active one ends. `None` while an active event animates.
    fn still_range(&self, time: i64) -> Option<(i64, i64)> {
        let mut until = i64::MAX;
        for e in &self.events {
            if e.start <= time && time < e.end {
                if e.animated {
                    return None;
                }
                until = until.min(e.end);
            } else if e.start > time {
                until = until.min(e.start);
            }
        }
        Some((time, until))
    }
}

impl Drop for Subtitles {
    fn drop(&mut self) {
        // SAFETY: each object was created in `new` and is freed exactly once.
        unsafe {
            sys::ass_free_track(self.track.as_ptr());
            sys::ass_renderer_done(self.renderer.as_ptr());
            sys::ass_library_done(self.library.as_ptr());
        }
    }
}

fn hash(data: &[u8]) -> u64 {
    use std::hash::{Hash, Hasher};
    let mut h = std::collections::hash_map::DefaultHasher::new();
    data.hash(&mut h);
    h.finish()
}

unsafe extern "C" {
    fn vsnprintf(buf: *mut c_char, size: usize, fmt: *const c_char, args: sys::va_list) -> c_int;
}

/// Passes libass's warnings and errors to standard error and drops the
/// chatter; `TUNNEL_LIBASS_LOG` (0-7) shows more, e.g. 4 for font choices.
unsafe extern "C" fn log_message(
    level: c_int,
    fmt: *const c_char,
    args: sys::va_list,
    _data: *mut c_void,
) {
    static MAX_LEVEL: std::sync::OnceLock<c_int> = std::sync::OnceLock::new();
    let max = *MAX_LEVEL.get_or_init(|| {
        std::env::var("TUNNEL_LIBASS_LOG")
            .ok()
            .and_then(|v| v.parse().ok())
            .unwrap_or(2)
    });
    if level > max {
        return;
    }
    let mut buf = [0 as c_char; 512];
    // SAFETY: the buffer and its size are valid; vsnprintf always terminates it.
    let text = unsafe {
        vsnprintf(buf.as_mut_ptr(), buf.len(), fmt, args);
        std::ffi::CStr::from_ptr(buf.as_ptr()).to_string_lossy()
    };
    // libass repeats some warnings on every frame (a missing glyph, say).
    static SEEN: std::sync::Mutex<Option<HashSet<String>>> = std::sync::Mutex::new(None);
    let text = text.trim_end().to_owned();
    if let Ok(mut seen) = SEEN.lock()
        && seen.get_or_insert_with(HashSet::new).insert(text.clone())
    {
        // Not eprintln!: it panics when standard error is closed, and a panic here, inside
        // libass's callback, would stop the whole app.
        use std::io::Write;
        let _ = writeln!(std::io::stderr(), "[libass] {text}");
    }
}

/// Blends libass's list of coloured coverage masks, back to front, into one
/// premultiplied BGRA bitmap covering all of them.
///
/// # Safety
/// `head` must be null or the start of a list returned by `ass_render_frame`
/// that is still valid.
unsafe fn composite(head: *const sys::ASS_Image, panel: Option<&look::Panel>) -> Option<Bitmap> {
    let images: Vec<&sys::ASS_Image> = {
        let mut list = Vec::new();
        let mut node = head;
        // SAFETY: libass guarantees the list is well formed while valid.
        while let Some(image) = unsafe { node.as_ref() } {
            if image.w > 0 && image.h > 0 && !image.bitmap.is_null() {
                list.push(image);
            }
            node = image.next;
        }
        list
    };
    // libass's box behind a line is drawn here instead, wider and with round corners.
    let boxed = |i: &sys::ASS_Image| panel.filter(|p| unsafe { p.is_box(i) });
    let wider = |i: &sys::ASS_Image| boxed(i).map_or(0, |p| p.wider);
    let x0 = images.iter().map(|i| i.dst_x - wider(i)).min()?;
    let y0 = images.iter().map(|i| i.dst_y).min()?;
    let x1 = images.iter().map(|i| i.dst_x + i.w + wider(i)).max()?;
    let y1 = images.iter().map(|i| i.dst_y + i.h).max()?;
    let (width, height) = ((x1 - x0) as usize, (y1 - y0) as usize);
    let mut pixels = vec![0u8; width * height * 4];

    for image in images {
        let [r, g, b, transparency] = image.color.to_be_bytes().map(u32::from);
        let opacity = 255 - transparency;
        let blend =
            |src: u32, k: u32, dst: u8| ((src * k + u32::from(dst) * (255 - k) + 127) / 255) as u8;
        let paint = |px: &mut [u8; 4], coverage: u8| {
            let k = (u32::from(coverage) * opacity + 127) / 255;
            if k > 0 {
                *px = [
                    blend(b, k, px[0]),
                    blend(g, k, px[1]),
                    blend(r, k, px[2]),
                    blend(255, k, px[3]),
                ];
            }
        };
        if let Some(panel) = boxed(image) {
            let (w, h) = ((image.w + 2 * panel.wider) as usize, image.h as usize);
            let left = (image.dst_x - panel.wider - x0) as usize;
            for row in 0..h {
                let start = ((image.dst_y - y0) as usize + row) * width + left;
                let out = &mut pixels[start * 4..(start + w) * 4];
                for (column, px) in out.as_chunks_mut::<4>().0.iter_mut().enumerate() {
                    paint(px, panel.coverage(column, row, w, h));
                }
            }
            continue;
        }
        for row in 0..image.h as usize {
            // SAFETY: each mask row holds `w` bytes, `stride` apart.
            let mask = unsafe {
                std::slice::from_raw_parts(
                    image.bitmap.add(row * image.stride as usize),
                    image.w as usize,
                )
            };
            let start = ((image.dst_y - y0) as usize + row) * width + (image.dst_x - x0) as usize;
            let out = &mut pixels[start * 4..(start + image.w as usize) * 4];
            for (&coverage, px) in mask.iter().zip(out.as_chunks_mut::<4>().0) {
                paint(px, coverage);
            }
        }
    }
    Some(Bitmap {
        x: x0,
        y: y0,
        width: width as u32,
        height: height as u32,
        pixels,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    pub(super) const HEADER_FOR_LATE: &str = HEADER;
    const HEADER: &str = "[Script Info]\nScriptType: v4.00+\nPlayResX: 1920\nPlayResY: 1080\n\n\
[V4+ Styles]\nFormat: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding\n\
Style: Default,Helvetica Neue,72,&H00FFFFFF,&H000000FF,&H00000000,&H00000000,0,0,0,0,100,100,0,0,1,3,0,2,60,60,60,1\n\n\
[Events]\nFormat: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n";

    #[test]
    fn renders_an_ass_event_only_while_it_is_on() {
        let mut subs = Subtitles::new(Format::Ass, HEADER.as_bytes()).unwrap();
        subs.set_frame_size((1920, 1080), (1920, 1080));
        subs.add_packet(b"0,0,Default,,0,0,0,,Hello, world", 1000, 2000);

        let before = subs.render(500);
        assert!(before.bitmap.is_none());

        let during = subs.render(1500);
        assert!(during.changed);
        let bitmap = during.bitmap.expect("subtitle on screen").clone();
        assert!(
            bitmap.width > 200 && bitmap.height > 40,
            "{}x{}",
            bitmap.width,
            bitmap.height
        );
        assert!(bitmap.y > 900, "bottom of the frame, got y {}", bitmap.y);
        // White text in a black outline: some opaque white and black pixels.
        let px = bitmap.pixels.as_chunks::<4>().0;
        assert!(px.contains(&[255, 255, 255, 255]), "white fill");
        assert!(px.contains(&[0, 0, 0, 255]), "black outline");

        assert!(!subs.render(1600).changed, "same picture, reused");
        let after = subs.render(3500);
        assert!(after.changed && after.bitmap.is_none());
    }

    #[test]
    fn srt_events_are_styled_and_not_doubled() {
        let mut subs = Subtitles::new(Format::Srt, b"").unwrap();
        subs.set_frame_size((1280, 720), (1920, 1080));
        subs.add_packet(b"<i>Hello</i>\nthere", 0, 1000);
        subs.add_packet(b"<i>Hello</i>\nthere", 0, 1000); // read again after a seek
        let shown = subs.render(500).bitmap.expect("on screen").clone();
        assert!(shown.height > 60, "two lines, got {}", shown.height);
        assert_eq!((subs.seen.len(), subs.events.len()), (1, 1));
    }

    #[test]
    fn plain_subtitles_grow_with_the_viewers_size_and_styled_ones_do_not() {
        // A line's width follows its size (its picture's height also holds room for the outline).
        let line_width = |format: Format, header: &[u8], packet: &[u8], scale: f64| {
            let mut subs = Subtitles::new(format, header).unwrap();
            subs.set_frame_size((1280, 720), (1920, 1080));
            subs.add_packet(packet, 0, 2_000);
            let standard = subs.render(500).bitmap.expect("on screen").width;
            subs.set_look(&Look {
                scale,
                ..Look::default()
            });
            let after = subs.render(600);
            let changed = after.changed;
            (standard, after.bitmap.map(|b| b.width), changed)
        };
        let (standard, large, redrawn) = line_width(Format::Srt, b"", b"Hello there", 1.5);
        assert!(redrawn, "a new size is drawn at once");
        let large = large.expect("still on screen");
        assert!(
            large as f64 > standard as f64 * 1.4,
            "plain: {standard} px wide, then {large} px at 1.5"
        );
        let (styled, unchanged, _) = line_width(
            Format::Ass,
            HEADER.as_bytes(),
            b"0,0,Default,,0,0,0,,Hello there",
            1.5,
        );
        assert!(
            unchanged.is_none_or(|height| height == styled),
            "styled subtitles keep their size"
        );
    }
}

#[cfg(test)]
mod still_pictures {
    use super::*;

    #[test]
    fn animation_tags_are_spotted() {
        assert!(!ass_event_animates("1,0,Default,,0,0,0,,Plain {\\i1}words"));
        assert!(ass_event_animates("2,0,Default,,0,0,0,,{\\k40}Ka{\\k40}ra"));
        assert!(ass_event_animates(
            "3,0,Default,,0,0,0,,{\\fad(300,300)}Fades"
        ));
        assert!(ass_event_animates("4,0,Default,,0,0,0,Banner;20,Scrolls"));
        assert!(ass_event_animates(
            "5,0,Default,,0,0,0,,{\\t(\\frz90)}Turns, with, commas"
        ));
    }

    #[test]
    fn a_still_picture_is_reused_until_the_next_change() {
        let mut subs =
            Subtitles::new(Format::Ass, super::tests::HEADER_FOR_LATE.as_bytes()).unwrap();
        subs.set_frame_size((1280, 720), (1920, 1080));
        subs.add_packet(b"0,0,Default,,0,0,0,,Still line", 0, 2_000);
        subs.add_packet(b"1,0,Default,,0,0,0,,{\\k50}Sung", 3_000, 1_000);
        assert!(subs.render(100).changed);
        assert_eq!(subs.still, Some((100, 2_000)), "still until the line ends");
        assert!(!subs.render(1_900).changed);
        assert!(subs.render(2_100).changed, "the line ended");
        assert_eq!(
            subs.still,
            Some((2_100, 3_000)),
            "nothing until karaoke starts"
        );
        subs.render(3_100);
        assert_eq!(subs.still, None, "karaoke animates: render every time");
    }
}

#[cfg(test)]
mod late_packets {
    use super::*;

    #[test]
    fn an_event_added_after_a_render_still_appears() {
        let header = super::tests::HEADER_FOR_LATE.as_bytes();
        let mut subs = Subtitles::new(Format::Ass, header).unwrap();
        subs.set_frame_size((1280, 720), (1920, 1080));
        subs.add_packet(b"0,0,Default,,0,0,0,,{\\an8}Top line", 0, 20_000);
        let first = subs.render(0).bitmap.cloned();
        subs.add_packet(b"1,0,Default,,0,0,0,,Bottom line", 0, 4_000);
        let second = subs.render(40);
        eprintln!("first {:?}", first.as_ref().map(|b| (b.y, b.height)));
        eprintln!(
            "second changed {} {:?}",
            second.changed,
            second.bitmap.map(|b| (b.y, b.height))
        );
        assert!(second.changed);
    }
}
