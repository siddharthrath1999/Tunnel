//! Subtitles kept as pictures: Blu-ray's (PGS), DVD's (VobSub), TV's (DVB) and DivX's (XSUB).
//! FFmpeg decodes them; this module keeps what was read, works out which picture shows when, and
//! where it goes on the film's own picture, whatever shape that was cut to.
//!
//! The packets are kept as they came (small) and decoded only when they're due: some build on
//! the ones before them, and after a jump two readers hand them over out of order.

use std::ptr;

use tunnel_ffmpeg_sys as ff;

use crate::{Demuxer, Error, MediaKind};

/// Zero bytes FFmpeg may read past the end of a packet.
const PADDING: usize = ff::AV_INPUT_BUFFER_PADDING_SIZE as usize;
/// The most kept packets may weigh, in bytes: hours of a film's subtitles.
const KEPT: usize = 64 << 20;
/// Larger pictures than any disc holds are damage.
const LARGEST: i32 = 8192;
/// How far back to look for a packet to start decoding from.
const LONGEST_CHAIN: usize = 400;
/// The gap kept to the film's edge when a line has to be moved into the picture.
const MARGIN: f64 = 0.025;

/// What the subtitles look like at one moment: premultiplied BGRA pixels (blue, green, red,
/// alpha in memory; stride `pixel_width * 4`), and the rectangle to draw them in, in pixels of
/// the frame from its top left.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Caption {
    pub x: i32,
    pub y: i32,
    pub width: u32,
    pub height: u32,
    pub pixel_width: u32,
    pub pixel_height: u32,
    pub pixels: Vec<u8>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Kind {
    Pgs,
    Dvd,
    Dvb,
    Xsub,
}

/// Start (milliseconds), then the order they came in.
type Key = (i64, u64);

/// One packet's worth: what changes on screen at one moment.
struct Set {
    key: Key,
    duration: i64,
    data: Vec<u8>,
    /// Decoding can start here: it needs nothing from the sets before it.
    fresh: bool,
    /// It takes the picture away (only Blu-ray says so up front).
    clears: bool,
    /// The set read just before it, and when the one read just after it starts.
    before: Option<Key>,
    until: Option<i64>,
}

/// One reader's place: the set it handed over last, and a Blu-ray set still arriving in pieces.
#[derive(Default)]
struct Reader {
    last: Option<Key>,
    pieces: Vec<u8>,
    start: i64,
    duration: i64,
}

/// A decoded picture, in the subtitle track's own pixels.
struct Part {
    x: i32,
    y: i32,
    width: i32,
    height: i32,
    /// Blue, green, red, alpha; premultiplied.
    pixels: Vec<u8>,
}

struct Page {
    key: Key,
    from: i64,
    until: i64,
    canvas: (i32, i32),
    parts: Vec<Part>,
}

/// One track of picture subtitles.
pub struct Captions {
    parameters: *mut ff::AVCodecParameters,
    ctx: *mut ff::AVCodecContext,
    packet: *mut ff::AVPacket,
    kind: Kind,
    /// A DVD's subtitles don't carry their colours: an MKV or an .idx has them beside, a .vob not.
    colours_known: bool,
    /// The film's picture: its size in pixels, and its shape on screen (width over height).
    video: (i32, i32),
    shape: f64,
    frame: (u32, u32),
    sets: Vec<Set>,
    weight: usize,
    count: u64,
    /// The film's reader, and the one that fetches what came just before a jump.
    readers: [Reader; 2],
    page: Option<Page>,
    /// What `caption` was drawn from: nothing on screen is also an answer.
    drawn: Option<Option<Key>>,
    caption: Option<Caption>,
    now: i64,
    /// True time = time in the file × scale + offset.
    scale: f64,
    offset_ms: f64,
}

// SAFETY: the FFmpeg objects belong to this value alone and are only used through `&mut self`.
unsafe impl Send for Captions {}

impl Captions {
    /// Starts a track for subtitle stream `stream` of an open film.
    pub fn open(demuxer: &Demuxer, stream: usize) -> Result<Self, Error> {
        let picture = demuxer.streams().iter().find_map(|s| {
            (s.kind == MediaKind::Video && s.width > 0 && s.height > 0)
                .then_some(((s.width, s.height), s.sample_aspect_ratio))
        });
        let (video, pixel) = picture.unwrap_or(((1920, 1080), (1, 1)));
        let pixel = if pixel.0 > 0 && pixel.1 > 0 {
            f64::from(pixel.0) / f64::from(pixel.1)
        } else {
            1.0
        };
        Self::with_shape(demuxer, stream, video, pixel)
    }

    /// Starts a track from a subtitle file beside the film (.sup, .idx), and reads all of it.
    /// `film` is the film's stream it goes with: its size and its pixels' shape.
    pub fn from_file(
        demuxer: &mut Demuxer,
        stream: usize,
        video: (i32, i32),
        pixel_shape: f64,
    ) -> Result<Self, Error> {
        let mut captions = Self::with_shape(demuxer, stream, video, pixel_shape)?;
        let base = demuxer.streams()[stream].time_base;
        while captions.weight < KEPT {
            let Ok(Some(packet)) = demuxer.read() else {
                break;
            };
            if packet.stream_index != stream || packet.pts == crate::NO_TIMESTAMP {
                continue;
            }
            let ms = |t: i64| milliseconds(t, base);
            let (start, duration) = (ms(packet.pts), ms(packet.duration.max(0)));
            captions.add_packet(packet.data, start, duration, false);
        }
        if captions.sets.is_empty() {
            return Err(Error::other("no subtitles found in the file"));
        }
        Ok(captions)
    }

    fn with_shape(
        demuxer: &Demuxer,
        stream: usize,
        video: (i32, i32),
        pixel_shape: f64,
    ) -> Result<Self, Error> {
        let st = demuxer
            .av_stream(stream)
            .ok_or_else(|| Error::other("no such stream"))?;
        // SAFETY: the stream belongs to the open demuxer; allocations are checked, and freed by
        // Drop once `captions` exists.
        unsafe {
            let kind = match (*(*st).codecpar).codec_id {
                ff::AV_CODEC_ID_HDMV_PGS_SUBTITLE => Kind::Pgs,
                ff::AV_CODEC_ID_DVD_SUBTITLE => Kind::Dvd,
                ff::AV_CODEC_ID_DVB_SUBTITLE => Kind::Dvb,
                ff::AV_CODEC_ID_XSUB => Kind::Xsub,
                _ => return Err(Error::other("not picture subtitles")),
            };
            let (video, pixel_shape) = if video.0 > 0 && video.1 > 0 && pixel_shape > 0.0 {
                (video, pixel_shape)
            } else {
                ((1920, 1080), 1.0)
            };
            let mut captions = Self {
                parameters: ff::avcodec_parameters_alloc(),
                ctx: ptr::null_mut(),
                packet: ff::av_packet_alloc(),
                kind,
                colours_known: kind != Kind::Dvd || has_palette((*st).codecpar),
                video,
                shape: f64::from(video.0) * pixel_shape / f64::from(video.1),
                frame: (video.0 as u32, video.1 as u32),
                sets: Vec::new(),
                weight: 0,
                count: 0,
                readers: Default::default(),
                page: None,
                drawn: None,
                caption: None,
                now: 0,
                scale: 1.0,
                offset_ms: 0.0,
            };
            if captions.parameters.is_null() || captions.packet.is_null() {
                return Err(Error::other("out of memory"));
            }
            let rc = ff::avcodec_parameters_copy(captions.parameters, (*st).codecpar);
            if rc < 0 {
                return Err(Error::from_av(rc));
            }
            captions.start_decoder()?;
            Ok(captions)
        }
    }

    /// A decoder that remembers nothing.
    fn start_decoder(&mut self) -> Result<(), Error> {
        // SAFETY: `parameters` is valid; the old context is freed once and replaced.
        unsafe {
            ff::avcodec_free_context(&mut self.ctx);
            let codec = ff::avcodec_find_decoder((*self.parameters).codec_id);
            if codec.is_null() {
                return Err(Error::other("no decoder for these subtitles"));
            }
            self.ctx = ff::avcodec_alloc_context3(codec);
            if self.ctx.is_null() {
                return Err(Error::other("out of memory"));
            }
            let mut rc = ff::avcodec_parameters_to_context(self.ctx, self.parameters);
            if rc >= 0 {
                (*self.ctx).pkt_timebase = ff::AVRational { num: 1, den: 1000 };
                rc = ff::avcodec_open2(self.ctx, codec, ptr::null_mut());
            }
            if rc < 0 {
                ff::avcodec_free_context(&mut self.ctx);
                return Err(Error::from_av(rc));
            }
        }
        Ok(())
    }

    /// The size, in pixels, of the film's rectangle on screen.
    pub fn set_frame_size(&mut self, frame: (u32, u32)) {
        if frame != self.frame {
            self.frame = (frame.0.max(1), frame.1.max(1));
            self.drawn = None;
        }
    }

    /// Shows the pictures at `time × scale + offset` instead of the file's own times.
    pub fn set_timing(&mut self, scale: f64, offset_seconds: f64) {
        if scale.is_finite() && scale > 0.0 && offset_seconds.is_finite() {
            self.scale = scale;
            self.offset_ms = offset_seconds * 1000.0;
        }
    }

    /// Reading goes on somewhere else (a jump). What was read stays, except the last picture of
    /// each reader: nothing says how long it should show.
    pub fn restart(&mut self) {
        self.readers = Default::default();
        let mut weight = 0;
        self.sets.retain(|s| {
            let keep = s.until.is_some() || s.duration > 0;
            weight += if keep { s.data.len() } else { 0 };
            keep
        });
        self.weight = weight;
    }

    /// Adds one packet. `earlier` says it comes from the reader that fetches what came just
    /// before a jump: the two may alternate.
    pub fn add_packet(&mut self, data: &[u8], start_ms: i64, duration_ms: i64, earlier: bool) {
        if data.is_empty() {
            return;
        }
        // DivX writes the times into the packet: an AVI file has no place for them.
        let (start_ms, duration_ms) = match self.kind {
            Kind::Xsub => xsub_times(data).unwrap_or((start_ms, duration_ms)),
            _ => (start_ms, duration_ms),
        };
        if self.kind != Kind::Pgs {
            let fresh = self.kind != Kind::Dvb || dvb_starts_afresh(data);
            return self.keep(data.to_vec(), start_ms, duration_ms, fresh, false, earlier);
        }
        // Blu-ray subtitles come whole in an MKV, and piece by piece in an M2TS or a .sup file:
        // a set begins with its description and ends with an end mark.
        let mut rest = data;
        while rest.len() >= 3 {
            let size = 3 + usize::from(u16::from_be_bytes([rest[1], rest[2]]));
            let (piece, after) = rest.split_at(size.min(rest.len()));
            rest = after;
            if piece[0] == PGS_DESCRIPTION {
                self.finish_set(earlier); // (one whose end mark is missing)
                let reader = &mut self.readers[usize::from(earlier)];
                (reader.start, reader.duration) = (start_ms, duration_ms);
            } else if self.readers[usize::from(earlier)].pieces.is_empty() {
                continue; // the middle of a set whose beginning wasn't read
            }
            let reader = &mut self.readers[usize::from(earlier)];
            if reader.pieces.len() + piece.len() > KEPT / 4 {
                reader.pieces.clear();
                continue;
            }
            reader.pieces.extend_from_slice(piece);
            if piece[0] == PGS_END {
                self.finish_set(earlier);
            }
        }
    }

    fn finish_set(&mut self, earlier: bool) {
        let reader = &mut self.readers[usize::from(earlier)];
        let mut data = std::mem::take(&mut reader.pieces);
        let (start, duration) = (reader.start, reader.duration);
        // The description: size, rate and number, then its state and how many pictures it shows.
        if data.len() < 14 {
            return;
        }
        let (fresh, clears) = (data[10] != 0, data[13] == 0);
        if data[data.len() - 3..] != [PGS_END, 0, 0] {
            data.extend_from_slice(&[PGS_END, 0, 0]);
        }
        self.keep(data, start, duration, fresh || clears, clears, earlier);
    }

    fn keep(
        &mut self,
        data: Vec<u8>,
        start: i64,
        duration: i64,
        fresh: bool,
        clears: bool,
        earlier: bool,
    ) {
        let first = self.sets.partition_point(|s| s.key.0 < start);
        let mut at = first;
        let mut known = None;
        while let Some(set) = self.sets.get(at).filter(|s| s.key.0 == start) {
            if set.data == data {
                known = Some(set.key);
                break;
            }
            at += 1;
        }
        let before = self.readers[usize::from(earlier)].last;
        let key = known.unwrap_or((start, self.count));
        if known.is_none() {
            self.count += 1;
            self.weight += data.len();
            self.sets.insert(
                at,
                Set {
                    key,
                    duration,
                    data,
                    fresh,
                    clears,
                    before,
                    until: None,
                },
            );
        }
        if let Some(before) = before
            && before < key
            && let Some(i) = self.find(before)
        {
            self.sets[i].until = Some(start);
        }
        self.readers[usize::from(earlier)].last = Some(key);
        while self.weight > KEPT && self.sets.len() > 1 {
            // The end farthest from what's showing goes first.
            let last = self.sets.len() - 1;
            let far = |i: usize| (self.sets[i].key.0 - self.now).abs();
            let gone = self.sets.remove(if far(0) >= far(last) { 0 } else { last });
            self.weight -= gone.data.len();
        }
    }

    fn find(&self, key: Key) -> Option<usize> {
        self.sets.binary_search_by(|s| s.key.cmp(&key)).ok()
    }

    /// Each picture's start and end in the file's own time, in seconds, as far as they're known.
    pub fn cue_times(&self) -> Vec<(f64, f64)> {
        self.sets
            .iter()
            .filter(|s| !s.clears)
            .map(|s| {
                let end = s.until.unwrap_or(s.key.0 + s.duration);
                (s.key.0 as f64 / 1000.0, end.max(s.key.0) as f64 / 1000.0)
            })
            .collect()
    }

    /// What's on screen at `time_ms` on the film's clock, and whether that's different from
    /// the last time this was asked.
    pub fn render(&mut self, time_ms: i64) -> (bool, Option<&Caption>) {
        let time = ((time_ms as f64 - self.offset_ms) / self.scale).round() as i64;
        self.now = time;
        let showing = self.showing(time);
        if self.drawn == Some(showing) {
            return (false, self.caption.as_ref());
        }
        self.drawn = Some(showing);
        self.caption = showing
            .and(self.page.as_ref())
            .and_then(|page| draw(page, self.video, self.shape, self.frame));
        (true, self.caption.as_ref())
    }

    /// The set on screen at `time`, decoded into `page`; `None` when nothing is.
    fn showing(&mut self, time: i64) -> Option<Key> {
        let i = self
            .sets
            .partition_point(|s| s.key.0 <= time)
            .checked_sub(1)?;
        let set = &self.sets[i];
        let (key, known_end) = (
            set.key,
            match (set.until, set.duration) {
                (Some(until), d) if d > 0 => until.min(key_end(set.key, d)),
                (Some(until), _) => until,
                (None, d) if d > 0 => key_end(set.key, d),
                (None, _) => i64::MAX,
            },
        );
        if set.clears || time >= known_end {
            return None;
        }
        if self.page.as_ref().is_none_or(|p| p.key != key) {
            self.decode_up_to(i);
        }
        let page = self.page.as_ref()?;
        (page.key == key && !page.parts.is_empty() && (page.from..page.until).contains(&time))
            .then_some(key)
    }

    /// Decodes set `i`, and first the ones it builds on.
    fn decode_up_to(&mut self, i: usize) {
        let follows = |k: usize| k > 0 && self.sets[k].before == Some(self.sets[k - 1].key);
        let decoded = self.page.as_ref().map(|p| p.key);
        let mut from = i;
        let mut carry_on = false;
        while !self.sets[from].fresh && follows(from) && i - from < LONGEST_CHAIN {
            from -= 1;
            if Some(self.sets[from].key) == decoded {
                (from, carry_on) = (from + 1, true); // the decoder is there already
                break;
            }
        }
        if !carry_on && self.kind == Kind::Dvb && self.start_decoder().is_err() {
            self.page = None;
            return;
        }
        for k in from..=i {
            self.decode(k);
        }
    }

    /// Decodes one set into `page`. One without a picture of its own (part of a TV page, or
    /// damage) leaves the last one up.
    fn decode(&mut self, k: usize) {
        let set = &self.sets[k];
        let key = set.key;
        let mut data = Vec::with_capacity(set.data.len() + PADDING);
        data.extend_from_slice(&set.data);
        data.resize(set.data.len() + PADDING, 0);
        let kept = self.page.take();
        if self.ctx.is_null() {
            return;
        }
        let mut page = Page {
            key,
            from: key.0,
            until: i64::MAX,
            canvas: (0, 0),
            parts: Vec::new(),
        };
        // FFmpeg's DivX decoder counts a packet's time in microseconds, whatever it's told.
        let unit = if self.kind == Kind::Xsub { 1000 } else { 1 };
        // SAFETY: the packet borrows `data` only for this call; what the decoder returns is
        // copied before it's freed.
        let shown = unsafe {
            let mut subtitle: ff::AVSubtitle = std::mem::zeroed();
            let mut got = 0;
            (*self.packet).data = data.as_mut_ptr();
            (*self.packet).size = (data.len() - PADDING) as i32;
            (*self.packet).pts = key.0.saturating_mul(unit);
            (*self.packet).dts = (*self.packet).pts;
            let rc = ff::avcodec_decode_subtitle2(self.ctx, &mut subtitle, &mut got, self.packet);
            (*self.packet).data = ptr::null_mut();
            (*self.packet).size = 0;
            let shown = rc >= 0 && got != 0;
            if shown {
                page.from = key_end(key, i64::from(subtitle.start_display_time));
                // Blu-ray gives no end, and a DVD may leave it out: then the next one ends it.
                let end = subtitle.end_display_time;
                if end != u32::MAX && end > subtitle.start_display_time {
                    page.until = key_end(key, i64::from(end));
                }
                page.canvas = ((*self.ctx).width, (*self.ctx).height);
                page.parts = parts(&subtitle, self.colours_known);
            }
            if got != 0 {
                ff::avsubtitle_free(&mut subtitle);
            }
            shown
        };
        self.page = Some(match kept {
            Some(mut kept) if !shown && self.kind == Kind::Dvb => {
                kept.key = key;
                kept
            }
            _ => page,
        });
    }
}

impl Drop for Captions {
    fn drop(&mut self) {
        // SAFETY: each was allocated by FFmpeg for this value, and is freed once (null is fine).
        unsafe {
            ff::avcodec_free_context(&mut self.ctx);
            ff::avcodec_parameters_free(&mut self.parameters);
            ff::av_packet_free(&mut self.packet);
        }
    }
}

const PGS_DESCRIPTION: u8 = 0x16;
const PGS_END: u8 = 0x80;

fn key_end(key: Key, length: i64) -> i64 {
    key.0.saturating_add(length)
}

/// `time` in a stream's own units, in milliseconds.
pub fn milliseconds(time: i64, base: (i32, i32)) -> i64 {
    let ms = i128::from(time) * i128::from(base.0) * 1000 / i128::from(base.1.max(1));
    ms.clamp(i128::from(i64::MIN / 4), i128::from(i64::MAX / 4)) as i64
}

/// Start and length, in milliseconds, of a DivX subtitle: `[00:00:02.000-00:00:05.000]`.
fn xsub_times(data: &[u8]) -> Option<(i64, i64)> {
    let time = |at: usize| -> Option<i64> {
        let digits: Vec<i64> = data
            .get(at..at + 12)?
            .iter()
            .filter(|b| b.is_ascii_digit())
            .map(|b| i64::from(b - b'0'))
            .collect();
        let [h1, h2, m1, m2, s1, s2, a, b, c] = digits[..] else {
            return None;
        };
        let minutes = (h1 * 10 + h2) * 60 + m1 * 10 + m2;
        Some((minutes * 60 + s1 * 10 + s2) * 1000 + a * 100 + b * 10 + c)
    };
    let (start, end) = (time(1)?, time(14)?);
    (data[0] == b'[' && end > start).then_some((start, end - start))
}

/// Whether a TV subtitle packet starts a page from nothing: its first page description says so.
fn dvb_starts_afresh(data: &[u8]) -> bool {
    let mut rest = data;
    while rest.len() >= 6 && rest[0] == 0x0F {
        let size = 6 + usize::from(u16::from_be_bytes([rest[4], rest[5]]));
        if rest[1] == 0x10 {
            return rest.get(7).is_some_and(|b| (b >> 2) & 3 != 0);
        }
        rest = rest.get(size..).unwrap_or_default();
    }
    false
}

/// Whether the text FFmpeg keeps beside a DVD's subtitles (an .idx file's head) lists their colours.
///
/// # Safety
/// `parameters` must be a stream's own.
unsafe fn has_palette(parameters: *const ff::AVCodecParameters) -> bool {
    // SAFETY: `extradata` holds `extradata_size` bytes, or is null.
    unsafe {
        let (data, size) = ((*parameters).extradata, (*parameters).extradata_size);
        !data.is_null()
            && size > 0
            && std::slice::from_raw_parts(data, size as usize)
                .windows(8)
                .any(|w| w == b"palette:")
    }
}

/// The decoded rectangles, in colour, without their empty edges.
///
/// # Safety
/// `subtitle` must be what `avcodec_decode_subtitle2` just filled in.
unsafe fn parts(subtitle: &ff::AVSubtitle, colours_known: bool) -> Vec<Part> {
    let mut parts = Vec::new();
    if subtitle.rects.is_null() {
        return parts;
    }
    for i in 0..subtitle.num_rects as usize {
        // SAFETY: `rects` holds `num_rects` pointers.
        let Some(rect) = (unsafe { (*subtitle.rects.add(i)).as_ref() }) else {
            continue;
        };
        let (w, h, stride) = (rect.w, rect.h, rect.linesize[0]);
        if rect.type_ != ff::SUBTITLE_BITMAP
            || !(1..=LARGEST).contains(&w)
            || !(1..=LARGEST).contains(&h)
            || stride < w
            || rect.data[0].is_null()
            || rect.data[1].is_null()
        {
            continue;
        }
        // SAFETY: a bitmap has `h` rows of `linesize` bytes (the last at least `w` long), and a
        // palette of 256 colours whatever `nb_colors` says (AVPALETTE_SIZE).
        let (indices, palette) = unsafe {
            (
                std::slice::from_raw_parts(
                    rect.data[0],
                    stride as usize * (h as usize - 1) + w as usize,
                ),
                std::slice::from_raw_parts(rect.data[1] as *const [u8; 4], 256),
            )
        };
        let mut palette = palette.to_vec();
        if !colours_known && rect.nb_colors <= 4 {
            guess_colours(indices, w as usize, stride as usize, &mut palette);
        }
        let colours: Vec<[u8; 4]> = palette
            .iter()
            .map(|c| {
                // 0xAARRGGBB in the Mac's byte order: blue, green, red, alpha in memory.
                let [b, g, r, a] = *c;
                let k = |v: u8| ((u32::from(v) * u32::from(a) + 127) / 255) as u8;
                [k(b), k(g), k(r), a]
            })
            .collect();
        let rows = || indices.chunks(stride as usize).map(|r| &r[..w as usize]);
        let seen = |i: &u8| colours[usize::from(*i)][3] != 0;
        let Some(top) = rows().position(|r| r.iter().any(seen)) else {
            continue;
        };
        let bottom = h as usize - rows().rev().position(|r| r.iter().any(seen)).unwrap_or(0);
        let left = rows().filter_map(|r| r.iter().position(seen)).min();
        let right = rows().filter_map(|r| r.iter().rposition(seen)).max();
        let (Some(left), Some(right)) = (left, right) else {
            continue;
        };
        let (width, height) = (right + 1 - left, bottom - top);
        let mut pixels = Vec::with_capacity(width * height * 4);
        for row in rows().skip(top).take(height) {
            for i in &row[left..=right] {
                pixels.extend_from_slice(&colours[usize::from(*i)]);
            }
        }
        parts.push(Part {
            x: rect.x.clamp(-LARGEST, LARGEST) + left as i32,
            y: rect.y.clamp(-LARGEST, LARGEST) + top as i32,
            width: width as i32,
            height: height as i32,
            pixels,
        });
    }
    parts
}

/// Colours for a DVD's subtitles whose own are missing (the disc keeps them in another file than
/// the film): the colour that most touches the see-through part is the outline, so it's black;
/// the one that touches it least is the writing, so it's white; any other lies between.
/// `palette` holds blue, green, red and alpha, and the alphas are right already.
fn guess_colours(indices: &[u8], width: usize, stride: usize, palette: &mut [[u8; 4]]) {
    let rows: Vec<&[u8]> = indices.chunks(stride).map(|r| &r[..width]).collect();
    let clear = |i: u8| palette[usize::from(i)][3] == 0;
    let mut pixels = [0u32; 4];
    let mut touching = [0u32; 4];
    for (y, row) in rows.iter().enumerate() {
        for (x, &i) in row.iter().enumerate() {
            if i > 3 || clear(i) {
                continue;
            }
            pixels[usize::from(i)] += 1;
            let edge = x == 0 || y == 0 || x + 1 == width || y + 1 == rows.len();
            if edge
                || clear(row[x - 1])
                || clear(row[x + 1])
                || clear(rows[y - 1][x])
                || clear(rows[y + 1][x])
            {
                touching[usize::from(i)] += 1;
            }
        }
    }
    let mut used: Vec<usize> = (0..4).filter(|&i| pixels[i] > 0).collect();
    let share = |i: usize| f64::from(touching[i]) / f64::from(pixels[i]);
    used.sort_by(|&a, &b| {
        let inner = share(b).total_cmp(&share(a));
        inner.then(pixels[a].cmp(&pixels[b])) // there's more writing than soft edge
    });
    for (place, &i) in used.iter().enumerate() {
        let light = if used.len() == 1 {
            255
        } else {
            (255 * place / (used.len() - 1)) as u8
        };
        palette[i] = [light, light, light, palette[i][3]];
    }
}

/// Where a subtitle track's own canvas lies on the film's picture. The canvas is the disc's
/// whole picture; the film's file may have had its black bars cut off, or been made smaller.
#[derive(Debug, Clone, Copy, PartialEq)]
struct Placing {
    /// The part of the canvas the film's picture covers: left, top, width and height.
    left: f64,
    top: f64,
    width: f64,
    height: f64,
}

fn placing(canvas: (i32, i32), video: (i32, i32), shape: f64) -> Placing {
    let (w, h) = (f64::from(canvas.0), f64::from(canvas.1));
    let canvas_shape = if canvas == video {
        shape
    } else if canvas.0 <= 768 && [240, 288, 480, 576].contains(&canvas.1) {
        // A DVD's or a TV channel's: its pixels aren't square, and it's 4:3 or 16:9 on screen.
        if shape < 1.5 { 4.0 / 3.0 } else { 16.0 / 9.0 }
    } else {
        w / h
    };
    // The film covers the canvas from side to side, or from top to bottom, in the middle.
    let (across, down) = if shape >= canvas_shape {
        (1.0, canvas_shape / shape)
    } else {
        (shape / canvas_shape, 1.0)
    };
    Placing {
        left: (1.0 - across) / 2.0 * w,
        top: (1.0 - down) / 2.0 * h,
        width: across * w,
        height: down * h,
    }
}

/// Puts a page's pictures together, and works out where they go on a frame of `frame` pixels.
fn draw(page: &Page, video: (i32, i32), shape: f64, frame: (u32, u32)) -> Option<Caption> {
    let canvas = if page.canvas.0 > 0 && page.canvas.1 > 0 {
        page.canvas
    } else if video.1 <= 576 {
        (720, if video.1 > 480 { 576 } else { 480 })
    } else {
        (1920, 1080)
    };
    let on = placing(canvas, video, shape);

    // Lines in the black bars that were cut off move into the picture: the lower ones together,
    // and the upper ones together, so two lines never run into each other.
    let margin = MARGIN * on.height;
    let middle = f64::from(canvas.1) / 2.0;
    let is_low = |p: &Part| f64::from(p.y) + f64::from(p.height) / 2.0 >= middle;
    let lowest = page
        .parts
        .iter()
        .filter(|p| is_low(p))
        .map(|p| p.y + p.height)
        .max();
    let highest = page.parts.iter().filter(|p| !is_low(p)).map(|p| p.y).min();
    let up = lowest.map_or(0.0, |y| (f64::from(y) - (on.top + on.height)).max(0.0));
    let down = highest.map_or(0.0, |y| (on.top - f64::from(y)).max(0.0));
    let shift = |p: &Part| -> i32 {
        let by = if is_low(p) {
            if up > 0.0 { -(up + margin) } else { 0.0 }
        } else if down > 0.0 {
            down + margin
        } else {
            0.0
        };
        p.y + by.round() as i32
    };

    let x0 = page.parts.iter().map(|p| p.x).min()?;
    let y0 = page.parts.iter().map(shift).min()?;
    let x1 = page.parts.iter().map(|p| p.x + p.width).max()?;
    let y1 = page.parts.iter().map(|p| shift(p) + p.height).max()?;
    let (width, height) = ((x1 - x0) as usize, (y1 - y0) as usize);
    if width > LARGEST as usize || height > LARGEST as usize {
        return None;
    }
    let mut pixels = vec![0u8; width * height * 4];
    for part in &page.parts {
        let across = part.width as usize * 4;
        for (row, source) in part.pixels.chunks_exact(across).enumerate() {
            let at = ((shift(part) - y0) as usize + row) * width * 4 + (part.x - x0) as usize * 4;
            let (outs, _) = pixels[at..at + across].as_chunks_mut::<4>();
            for (out, new) in outs.iter_mut().zip(source.as_chunks::<4>().0) {
                let keep = 255 - u32::from(new[3]);
                for (o, n) in out.iter_mut().zip(new) {
                    *o = (u32::from(*n) + (u32::from(*o) * keep + 127) / 255).min(255) as u8;
                }
            }
        }
    }

    let (kx, ky) = (
        f64::from(frame.0) / on.width,
        f64::from(frame.1) / on.height,
    );
    let place = |v: i32, from: f64, k: f64| ((f64::from(v) - from) * k).round() as i32;
    let (x, y) = (place(x0, on.left, kx), place(y0, on.top, ky));
    Some(Caption {
        x,
        y,
        width: (place(x1, on.left, kx) - x).max(1) as u32,
        height: (place(y1, on.top, ky) - y).max(1) as u32,
        pixel_width: width as u32,
        pixel_height: height as u32,
        pixels,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn part(x: i32, y: i32, width: i32, height: i32) -> Part {
        Part {
            x,
            y,
            width,
            height,
            pixels: vec![255; (width * height * 4) as usize],
        }
    }

    fn page(canvas: (i32, i32), parts: Vec<Part>) -> Page {
        Page {
            key: (0, 0),
            from: 0,
            until: i64::MAX,
            canvas,
            parts,
        }
    }

    fn drawn(
        page: &Page,
        video: (i32, i32),
        shape: f64,
        frame: (u32, u32),
    ) -> (i32, i32, u32, u32) {
        let c = draw(page, video, shape, frame).expect("something to draw");
        (c.x, c.y, c.width, c.height)
    }

    #[test]
    fn missing_colours_are_guessed_from_the_shape() {
        // 0 see-through, 3 the outline, 1 the writing, 2 the soft step between them.
        #[rustfmt::skip]
        let letter = [
            0, 0, 0, 0, 0, 0, 0, 9,
            0, 3, 3, 3, 3, 3, 0, 9,
            0, 3, 2, 1, 2, 3, 0, 9,
            0, 3, 1, 1, 1, 3, 0, 9,
            0, 3, 1, 1, 1, 3, 0, 9,
            0, 3, 3, 3, 3, 3, 0, 9,
            0, 0, 0, 0, 0, 0, 0,
        ];
        let mut palette = vec![[7, 7, 7, 255]; 256];
        palette[0][3] = 0;
        palette[3][3] = 200;
        guess_colours(&letter, 7, 8, &mut palette);
        assert_eq!(
            palette[3],
            [0, 0, 0, 200],
            "the outline, as solid as it was"
        );
        assert_eq!(palette[1], [255, 255, 255, 255], "the writing");
        assert_eq!(palette[2], [127, 127, 127, 255], "the step between them");
        assert_eq!(palette[0][3], 0);
        assert_eq!(
            palette[9],
            [7, 7, 7, 255],
            "what lies past the row isn't looked at"
        );
        let mut one = vec![[0, 0, 0, 255]; 256];
        one[0][3] = 0;
        guess_colours(&[0, 1, 1, 0], 4, 4, &mut one);
        assert_eq!(
            one[1],
            [255, 255, 255, 255],
            "writing without an outline is white"
        );
    }

    #[test]
    fn a_blu_ray_line_scales_with_the_picture() {
        let line = page((1920, 1080), vec![part(660, 960, 600, 60)]);
        let hd = 16.0 / 9.0;
        assert_eq!(
            drawn(&line, (1920, 1080), hd, (1920, 1080)),
            (660, 960, 600, 60)
        );
        assert_eq!(
            drawn(&line, (3840, 2160), hd, (3840, 2160)),
            (1320, 1920, 1200, 120)
        );
        assert_eq!(
            drawn(&line, (1280, 720), hd, (1280, 720)),
            (440, 640, 400, 40)
        );
    }

    #[test]
    fn lines_in_bars_that_were_cut_off_move_into_the_picture() {
        // Two lines, one below the other, of a film cut from 1920 × 1080 to 1920 × 800.
        let two = page(
            (1920, 1080),
            vec![part(660, 880, 600, 50), part(660, 950, 600, 50)],
        );
        let (_, y, _, height) = drawn(&two, (1920, 800), 2.4, (1920, 800));
        assert_eq!(height, 120, "both keep their distance");
        assert_eq!(
            y + height as i32,
            800 - 20,
            "and end a little above the bottom"
        );
        // One that was inside the picture stays where it was.
        let inside = page((1920, 1080), vec![part(660, 800, 600, 50)]);
        assert_eq!(
            drawn(&inside, (1920, 800), 2.4, (1920, 800)),
            (660, 660, 600, 50)
        );
        // One at the top comes down.
        let top = page((1920, 1080), vec![part(660, 60, 600, 50)]);
        assert_eq!(drawn(&top, (1920, 800), 2.4, (1920, 800)).1, 20);
    }

    #[test]
    fn dvd_pixels_are_stretched_as_the_film_is() {
        // A widescreen DVD: 720 × 480 pixels shown 16:9, on a 1280 × 720 frame.
        let line = page((720, 480), vec![part(180, 420, 360, 30)]);
        let wide = 16.0 / 9.0;
        assert_eq!(
            drawn(&line, (720, 480), wide, (1280, 720)),
            (320, 630, 640, 45)
        );
        // The same with the film made anew in square pixels, or with its bars cut off.
        assert_eq!(drawn(&line, (854, 480), 854.0 / 480.0, (1280, 720)).2, 640);
        let (x, y, width, height) = drawn(&line, (720, 304), 720.0 / 304.0, (720, 304));
        assert_eq!((x, width), (180, 360));
        assert!(
            y >= 0 && y + height as i32 <= 304,
            "inside the picture: {y} + {height}"
        );
        // An old 4:3 one.
        assert_eq!(
            drawn(&line, (640, 480), 4.0 / 3.0, (640, 480)),
            (160, 420, 320, 30)
        );
    }

    #[test]
    fn divx_times_come_from_the_packet() {
        let times = |s: &str| xsub_times(s.as_bytes());
        assert_eq!(
            times("[00:01:02.250-01:00:00.000]..."),
            Some((62_250, 3_537_750))
        );
        assert_eq!(times("[00:00:05.000-00:00:02.000]"), None);
        assert_eq!(times("[00:00:05"), None);
        assert_eq!(times(""), None);
    }

    #[test]
    fn a_tv_page_says_when_it_starts_afresh() {
        let page = |state: u8| [0x0F, 0x10, 0, 1, 0, 2, 5, state << 2];
        assert!(!dvb_starts_afresh(&page(0)));
        assert!(dvb_starts_afresh(&page(1)) && dvb_starts_afresh(&page(2)));
        assert!(!dvb_starts_afresh(&[0x0F, 0x10, 0]) && !dvb_starts_afresh(&[]));
    }
}
