//! Decodes the pictures Apple can't on this Mac (VP8, VP9, AV1 before the M3, MPEG-1, MPEG-2,
//! MPEG-4, Windows Media, Flash, ProRes, Motion JPEG) and copies them straight into the
//! two-plane buffers Apple's renderer takes: brightness, then colour as interleaved Cb and Cr,
//! in 8 bits, or in 10 bits kept at the top of 16.
//!
//! Packets wait here compressed, and are only decoded when a frame is asked for: reading ahead
//! for the sound's sake (old AVI files keep the two far apart) costs little memory.

use std::collections::VecDeque;
use std::ptr;

use tunnel_ffmpeg_sys as ff;

use crate::h264::Fields;
use crate::{AV_PKT_FLAG_KEY, Demuxer, Error, KeptPacket, NO_TIMESTAMP, one_frame};

const AV_CODEC_FLAG_LOW_DELAY: i32 = 1 << 19;
const AV_FRAME_FLAG_INTERLACED: i32 = 1 << 3;
const AV_FRAME_FLAG_TOP_FIELD_FIRST: i32 = 1 << 4;
const FF_THREAD_FRAME: i32 = 1;
const FF_THREAD_SLICE: i32 = 2;
/// After opening or a jump, decoding starts at a full picture; a stream that never marks one
/// starts anyway after this many packets.
const MOST_SKIPPED: u32 = 300;

/// How much colour detail a picture keeps, next to its brightness.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Chroma {
    /// Half across and half down, as nearly every film.
    C420,
    /// Half across.
    C422,
    /// All of it.
    C444,
}

impl Chroma {
    /// How many times a width and a height are halved, as shifts.
    fn shifts(self) -> (u32, u32) {
        match self {
            Chroma::C420 => (1, 1),
            Chroma::C422 => (1, 0),
            Chroma::C444 => (0, 0),
        }
    }
}

/// A decoded picture. Its pixels stay in the decoder until the next `receive`: see
/// [`VideoDecoder::copy`].
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct VideoFrame {
    /// In the stream's time base; `NO_TIMESTAMP` when unknown.
    pub pts: i64,
    pub duration: i64,
    /// Always even: a last odd column or row is left out.
    pub width: usize,
    pub height: usize,
    pub sample_aspect_ratio: (i32, i32),
    /// ITU-T H.273 code points (FFmpeg's `AVCOL_*` values), the picture's own or its file's.
    pub color_primaries: i32,
    pub color_transfer: i32,
    pub color_matrix: i32,
    pub full_range: bool,
    /// What `copy` writes: 8 bits, or 10 at the top of 16.
    pub bit_depth: u8,
    pub chroma: Chroma,
    pub fields: Fields,
}

/// Where a decoded frame's samples are, in FFmpeg's terms.
#[derive(Debug, Clone, Copy)]
struct Source {
    depth: u32,
    /// The picture's own colour detail, as shifts: 4:1:1 and 4:4:0 exist too.
    shifts: (u32, u32),
    grey: bool,
}

/// An FFmpeg picture decoder for one stream of an open file.
pub struct VideoDecoder {
    ctx: *mut ff::AVCodecContext,
    frame: *mut ff::AVFrame,
    stream: usize,
    waiting: VecDeque<KeptPacket>,
    /// No more packets are coming: hand out what the decoder holds back.
    finishing: bool,
    drained: bool,
    /// Packets passed over since the start or the last jump; `None` once decoding began.
    skipped: Option<u32>,
    /// The file gives only the order packets are decoded in (AVI, and AVI's way inside
    /// Matroska): how long one frame lasts there.
    untimed: Option<i64>,
    may_be_untimed: bool,
    frame_length: i64,
    /// Where the next frame starts, for frames that don't say.
    next: i64,
    /// The file's word on the pixels' shape and colours, for pictures that don't say.
    shape: (i32, i32),
    file_shape_wins: bool,
    colours: (i32, i32, i32),
    current: Option<(VideoFrame, Source)>,
}

// SAFETY: the codec context, frame and kept packets belong to this value alone and are only
// used through `&mut self` (or `&self` for reading the current frame).
unsafe impl Send for VideoDecoder {}

impl VideoDecoder {
    /// Whether the engine can decode this kind of stream.
    pub(crate) fn exists_for(codec: ff::AVCodecID) -> bool {
        // SAFETY: a lookup in FFmpeg's own table.
        !unsafe { ff::avcodec_find_decoder(codec) }.is_null()
    }

    /// Opens a decoder for `stream`. `single`: for one full picture at a time (previews), so
    /// nothing is held back; otherwise for playing, with several frames under way at once.
    pub fn open(demuxer: &Demuxer, stream: usize, single: bool) -> Result<Self, Error> {
        let st = demuxer
            .av_stream(stream)
            .ok_or_else(|| Error::other("no such stream"))?;
        let info = &demuxer.streams()[stream];
        // SAFETY: the stream belongs to the open demuxer; every allocation is
        // checked and freed on the error paths or in Drop.
        unsafe {
            let par = (*st).codecpar;
            if (*par).codec_type != ff::AVMEDIA_TYPE_VIDEO {
                return Err(Error::other("not a picture stream"));
            }
            let codec = ff::avcodec_find_decoder((*par).codec_id);
            if codec.is_null() {
                return Err(Error::other(
                    "no decoder for this picture format in Tunnel's FFmpeg",
                ));
            }
            let mut ctx = ff::avcodec_alloc_context3(codec);
            if ctx.is_null() {
                return Err(Error::other("out of memory"));
            }
            let rc = ff::avcodec_parameters_to_context(ctx, par);
            if rc < 0 {
                ff::avcodec_free_context(&mut ctx);
                return Err(Error::from_av(rc));
            }
            (*ctx).pkt_timebase = (*st).time_base;
            if single {
                (*ctx).flags |= AV_CODEC_FLAG_LOW_DELAY;
                (*ctx).thread_type = FF_THREAD_SLICE;
                (*ctx).thread_count = 4;
            } else {
                (*ctx).thread_type = FF_THREAD_FRAME | FF_THREAD_SLICE;
                (*ctx).thread_count = 0; // as many as the Mac has cores
            }
            let rc = ff::avcodec_open2(ctx, codec, ptr::null_mut());
            if rc < 0 {
                ff::avcodec_free_context(&mut ctx);
                return Err(Error::from_av(rc));
            }
            let frame = ff::av_frame_alloc();
            if frame.is_null() {
                ff::avcodec_free_context(&mut ctx);
                return Err(Error::other("out of memory"));
            }
            Ok(Self {
                ctx,
                frame,
                stream,
                waiting: VecDeque::new(),
                finishing: false,
                drained: false,
                skipped: Some(0),
                untimed: None,
                may_be_untimed: demuxer.may_be_untimed(),
                frame_length: one_frame(info.frame_rate, info.time_base),
                next: NO_TIMESTAMP,
                shape: info.sample_aspect_ratio,
                file_shape_wins: !demuxer.broadcast,
                colours: (info.color_primaries, info.color_transfer, info.color_matrix),
                current: None,
            })
        }
    }

    pub fn stream(&self) -> usize {
        self.stream
    }

    /// Takes the packet `demuxer.read()` just returned, for later. It must belong to this
    /// decoder's stream.
    pub fn send_current(&mut self, demuxer: &Demuxer) -> Result<(), Error> {
        // SAFETY: the demuxer's packet is valid; the clone shares its bytes, counted.
        unsafe {
            let packet = &*demuxer.current_packet();
            if packet.stream_index as usize != self.stream {
                return Err(Error::other("packet from another stream"));
            }
            // An empty packet would tell FFmpeg the film is over. AVI files keep them where a
            // frame just stays on screen.
            if packet.size <= 0 || packet.data.is_null() {
                return Ok(());
            }
            let kept = ff::av_packet_clone(packet);
            if kept.is_null() {
                return Err(Error::other("out of memory"));
            }
            self.waiting.push_back(KeptPacket(kept));
        }
        Ok(())
    }

    /// How many packets wait to be decoded.
    pub fn waiting(&self) -> usize {
        self.waiting.len()
    }

    /// The film has no more packets: from now on `receive` also hands out the frames the
    /// decoder held back to put them in order.
    pub fn finish(&mut self) {
        self.finishing = true;
    }

    /// Drops every packet and frame, after a jump.
    pub fn flush(&mut self) {
        self.waiting.clear();
        self.finishing = false;
        self.drained = false;
        self.skipped = Some(0);
        self.next = NO_TIMESTAMP;
        self.current = None;
        // SAFETY: the context is open.
        unsafe { ff::avcodec_flush_buffers(self.ctx) };
    }

    /// The next frame in display order, decoding as many waiting packets as it takes, or `None`
    /// when it needs more of them (after `finish`: when the film is over). An error is one
    /// damaged packet: ask again for the frames after it.
    pub fn receive(&mut self) -> Result<Option<VideoFrame>, Error> {
        self.current = None;
        loop {
            // SAFETY: the context and frame are valid for the decoder's lifetime.
            let rc = unsafe {
                ff::av_frame_unref(self.frame);
                ff::avcodec_receive_frame(self.ctx, self.frame)
            };
            if rc >= 0 {
                let (frame, source) = self.describe()?;
                self.current = Some((frame, source));
                return Ok(Some(frame));
            }
            if rc == crate::AVERROR_EOF {
                return Ok(None);
            }
            if rc != crate::averror_eagain() {
                return Err(Error::from_av(rc));
            }
            let Some(kept) = self.waiting.pop_front() else {
                if !self.finishing || self.drained {
                    return Ok(None);
                }
                self.drained = true;
                // SAFETY: no packet at all asks for the frames held back.
                let rc = unsafe { ff::avcodec_send_packet(self.ctx, ptr::null()) };
                if rc < 0 {
                    return Err(Error::from_av(rc));
                }
                continue;
            };
            // SAFETY: a kept packet is valid until it's dropped.
            let packet = unsafe { &*kept.0 };
            if !self.may_start_with(packet) {
                continue;
            }
            // SAFETY: as above; FFmpeg takes its own reference. The decoder just said it needs
            // a packet, so it can't be full.
            let rc = unsafe { ff::avcodec_send_packet(self.ctx, kept.0) };
            if rc < 0 {
                return Err(Error::from_av(rc));
            }
        }
    }

    /// Passes over the packets before the first full picture: a recording that starts between
    /// two would otherwise start with a smear.
    fn may_start_with(&mut self, packet: &ff::AVPacket) -> bool {
        let Some(skipped) = &mut self.skipped else {
            return true;
        };
        if packet.flags & AV_PKT_FLAG_KEY == 0 && *skipped < MOST_SKIPPED {
            *skipped += 1;
            return false;
        }
        self.skipped = None;
        if self.may_be_untimed && packet.pts == NO_TIMESTAMP && packet.dts != NO_TIMESTAMP {
            self.untimed = Some(self.frame_length);
        }
        true
    }

    /// What the frame just decoded is, and when it shows.
    fn describe(&mut self) -> Result<(VideoFrame, Source), Error> {
        // SAFETY: `frame` holds a decoded picture; FFmpeg describes every pixel format it uses.
        let (f, format) = unsafe {
            let f = &*self.frame;
            (f, ff::av_pix_fmt_desc_get(f.format).as_ref())
        };
        let source = format
            .and_then(Source::of)
            .ok_or_else(|| Error::other(format!("unexpected pixel format {}", f.format)))?;
        let (width, height) = (f.width.max(0) as usize & !1, f.height.max(0) as usize & !1);
        if width == 0 || height == 0 {
            return Err(Error::other("a picture without a size"));
        }
        let guess = f.best_effort_timestamp;
        let pts = if let Some(length) = self.untimed {
            // Every frame comes out as late as the decoder has frames in hand to put in order.
            // SAFETY: the context is open.
            let held = i64::from(unsafe { (*self.ctx).has_b_frames });
            if guess == NO_TIMESTAMP {
                self.next
            } else {
                guess.saturating_sub(held.saturating_mul(length))
            }
        } else if f.pts != NO_TIMESTAMP {
            f.pts
        } else if self.next != NO_TIMESTAMP {
            self.next
        } else {
            guess
        };
        let duration = if f.duration > 0 {
            f.duration
        } else {
            self.frame_length
        };
        self.next = if pts == NO_TIMESTAMP {
            NO_TIMESTAMP
        } else {
            pts.saturating_add(duration)
        };
        let own_shape = (f.sample_aspect_ratio.num, f.sample_aspect_ratio.den);
        let known = |shape: (i32, i32)| shape.0 > 0 && shape.1 > 0;
        let shape = if known(own_shape) && !(self.file_shape_wins && known(self.shape)) {
            own_shape
        } else {
            self.shape
        };
        // 2 is "unspecified", and 0 is reserved (for the matrix it's RGB, which isn't one here).
        let either = |own: u32, file: i32| {
            if matches!(own, 0 | 2) {
                file
            } else {
                own as i32
            }
        };
        let frame = VideoFrame {
            pts,
            duration,
            width,
            height,
            sample_aspect_ratio: shape,
            color_primaries: either(f.color_primaries, self.colours.0),
            color_transfer: either(f.color_trc, self.colours.1),
            color_matrix: either(f.colorspace, self.colours.2),
            full_range: f.color_range == ff::AVCOL_RANGE_JPEG,
            bit_depth: if source.depth > 8 { 10 } else { 8 },
            chroma: source.chroma(),
            fields: match (
                f.flags & AV_FRAME_FLAG_INTERLACED != 0,
                f.flags & AV_FRAME_FLAG_TOP_FIELD_FIRST != 0,
            ) {
                (false, _) => Fields::Whole,
                (true, true) => Fields::TopFirst,
                (true, false) => Fields::BottomFirst,
            },
        };
        Ok((frame, source))
    }

    /// Copies the frame `receive` just returned: its brightness into `luma` and its colour
    /// into `chroma`, whose rows are the given number of bytes apart.
    pub fn copy(
        &self,
        luma: &mut [u8],
        luma_stride: usize,
        chroma: &mut [u8],
        chroma_stride: usize,
    ) -> Result<(), Error> {
        let (frame, source) = self
            .current
            .ok_or_else(|| Error::other("no frame to copy"))?;
        let deep = source.depth > 8;
        let bytes = if deep { 2 } else { 1 };
        let (right, down) = frame.chroma.shifts();
        let (across, rows) = (frame.width >> right, frame.height >> down);
        if luma_stride < frame.width * bytes
            || chroma_stride < across * 2 * bytes
            || luma.len() < luma_stride * (frame.height - 1) + frame.width * bytes
            || chroma.len() < chroma_stride * (rows - 1) + across * 2 * bytes
        {
            return Err(Error::other("the buffer is too small for the picture"));
        }
        // SAFETY: `current` is only set while `frame` holds that picture.
        let f = unsafe { &*self.frame };
        let row = |plane: usize, y: usize, samples: usize| -> &[u8] {
            // SAFETY: FFmpeg's planes hold every row of the picture, `linesize` bytes apart
            // (backwards when it's negative), each at least as wide as the picture.
            unsafe {
                let start = f.data[plane].offset(y as isize * f.linesize[plane] as isize);
                std::slice::from_raw_parts(start, samples * bytes)
            }
        };
        let planes = if source.grey { 1 } else { 3 };
        if f.data[..planes].iter().any(|p| p.is_null()) {
            return Err(Error::other("a picture without its pixels"));
        }
        for (y, out) in luma.chunks_mut(luma_stride).take(frame.height).enumerate() {
            let from = row(0, y, frame.width);
            let out = &mut out[..frame.width * bytes];
            if deep {
                widen(from, out, source.depth);
            } else {
                out.copy_from_slice(from);
            }
        }
        // How the picture's own colour samples line up with the ones wanted.
        let (own_right, own_down) = source.shifts;
        for (y, out) in chroma.chunks_mut(chroma_stride).take(rows).enumerate() {
            let out = &mut out[..across * 2 * bytes];
            if source.grey {
                if deep {
                    out.as_chunks_mut::<2>().0.fill(0x8000u16.to_ne_bytes());
                } else {
                    out.fill(0x80);
                }
                continue;
            }
            let own_y = (y << down) >> own_down;
            if own_right == right {
                let (cb, cr) = (row(1, own_y, across), row(2, own_y, across));
                if deep {
                    interleave_deep(cb, cr, out, source.depth);
                } else {
                    interleave(cb, cr, out);
                }
            } else {
                let own_across = frame.width >> own_right;
                let (cb, cr) = (row(1, own_y, own_across), row(2, own_y, own_across));
                let last = own_across.saturating_sub(1);
                for x in 0..across {
                    let own_x = ((x << right) >> own_right).min(last);
                    for (i, plane) in [cb, cr].into_iter().enumerate() {
                        let to = (x * 2 + i) * bytes;
                        if deep {
                            let from = &plane[own_x * 2..own_x * 2 + 2];
                            widen(from, &mut out[to..to + 2], source.depth);
                        } else {
                            out[to] = plane[own_x];
                        }
                    }
                }
            }
        }
        Ok(())
    }
}

impl Drop for VideoDecoder {
    fn drop(&mut self) {
        // SAFETY: both were allocated in `open` and are freed exactly once.
        unsafe {
            ff::av_frame_free(&mut self.frame);
            ff::avcodec_free_context(&mut self.ctx);
        }
    }
}

impl Source {
    /// Planar YCbCr or grey, 8 to 16 bits, in the Mac's byte order: all these decoders use.
    fn of(format: &ff::AVPixFmtDescriptor) -> Option<Self> {
        let not = ff::AV_PIX_FMT_FLAG_RGB
            | ff::AV_PIX_FMT_FLAG_BE
            | ff::AV_PIX_FMT_FLAG_PAL
            | ff::AV_PIX_FMT_FLAG_HWACCEL
            | ff::AV_PIX_FMT_FLAG_BITSTREAM
            | ff::AV_PIX_FMT_FLAG_FLOAT;
        let grey = format.nb_components < 3;
        let depth = u32::try_from(format.comp[0].depth).ok()?;
        let step = if depth > 8 { 2 } else { 1 };
        let planes = if grey { 1 } else { 3 };
        let own_planes = format.comp[..planes]
            .iter()
            .enumerate()
            .all(|(i, c)| c.plane == i as i32 && c.step == step && c.shift == 0);
        let shifts = (
            u32::from(format.log2_chroma_w),
            u32::from(format.log2_chroma_h),
        );
        (format.flags & u64::from(not) == 0
            && own_planes
            && (8..=16).contains(&depth)
            && shifts.0 <= 2
            && shifts.1 <= 2)
            .then_some(Self {
                depth,
                shifts,
                grey,
            })
    }

    /// The nearest layout Apple has.
    fn chroma(self) -> Chroma {
        match self.shifts {
            _ if self.grey => Chroma::C420,
            (0, 0) => Chroma::C444,
            (_, 0) => Chroma::C422,
            _ => Chroma::C420,
        }
    }
}

/// Samples of `depth` bits (in 16) moved to the top of theirs, keeping 10.
fn widen(from: &[u8], out: &mut [u8], depth: u32) {
    let up = 16 - depth;
    for (o, i) in out
        .as_chunks_mut::<2>()
        .0
        .iter_mut()
        .zip(from.as_chunks::<2>().0)
    {
        *o = ((u16::from_ne_bytes(*i) << up) & 0xFFC0).to_ne_bytes();
    }
}

fn interleave(cb: &[u8], cr: &[u8], out: &mut [u8]) {
    for ((o, &b), &r) in out.as_chunks_mut::<2>().0.iter_mut().zip(cb).zip(cr) {
        *o = [b, r];
    }
}

fn interleave_deep(cb: &[u8], cr: &[u8], out: &mut [u8], depth: u32) {
    let up = 16 - depth;
    let top = |v: &[u8; 2]| ((u16::from_ne_bytes(*v) << up) & 0xFFC0).to_ne_bytes();
    let pairs = cb.as_chunks::<2>().0.iter().zip(cr.as_chunks::<2>().0);
    for (o, (b, r)) in out.as_chunks_mut::<4>().0.iter_mut().zip(pairs) {
        let ([b0, b1], [r0, r1]) = (top(b), top(r));
        *o = [b0, b1, r0, r1];
    }
}
