//! Decodes the audio Apple can't take from these containers (TrueHD, DTS
//! including DTS-HD, FLAC, Opus, Vorbis, Windows Media Audio, PCM and the rest
//! `scripts/build-ffmpeg.sh` lists) to interleaved 32-bit float,
//! keeping FFmpeg's channel order and positions so the app can label every
//! channel for Apple's renderer and spatial audio (prototype 4). Dolby Atmos
//! in TrueHD becomes its 7.1 bed: the objects can only be rendered by Dolby.

use std::ptr;

use tunnel_ffmpeg_sys as ff;

use crate::{Demuxer, Error, NO_TIMESTAMP};

/// One decoded block of audio, borrowed from the decoder until the next call.
#[derive(Debug)]
pub struct AudioFrame<'a> {
    /// Interleaved samples, `frames * channels` of them.
    pub samples: &'a [f32],
    pub frames: usize,
    pub channels: usize,
    pub sample_rate: u32,
    /// FFmpeg's channel bits (the same as WAVE's and Core Audio's channel
    /// bitmap for the first 18), in the order the samples are interleaved.
    pub channel_mask: u64,
    /// In the stream's time base; `NO_TIMESTAMP` when unknown.
    pub pts: i64,
}

/// An FFmpeg audio decoder for one stream of an open file.
pub struct AudioDecoder {
    ctx: *mut ff::AVCodecContext,
    frame: *mut ff::AVFrame,
    stream: usize,
    samples: Vec<f32>,
}

// SAFETY: the codec context and frame belong to this value alone and are
// only used through `&mut self`.
unsafe impl Send for AudioDecoder {}

impl AudioDecoder {
    /// Opens a decoder for `stream`, using the codec settings FFmpeg read.
    pub fn open(demuxer: &Demuxer, stream: usize) -> Result<Self, Error> {
        let st = demuxer
            .av_stream(stream)
            .ok_or_else(|| Error::other("no such stream"))?;
        // SAFETY: the stream belongs to the open demuxer; every allocation is
        // checked and freed on the error paths or in Drop.
        unsafe {
            let par = (*st).codecpar;
            let codec = ff::avcodec_find_decoder((*par).codec_id);
            if codec.is_null() {
                return Err(Error::other(
                    "no decoder for this audio format in Tunnel's FFmpeg",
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
                samples: Vec::new(),
            })
        }
    }

    pub fn stream(&self) -> usize {
        self.stream
    }

    /// Sends the packet `demuxer.read()` just returned. It must belong to
    /// this decoder's stream; the demuxer's own packet goes in, side data and
    /// all (Opus needs its skip markers).
    pub fn send_current(&mut self, demuxer: &Demuxer) -> Result<(), Error> {
        let packet = demuxer.current_packet();
        // SAFETY: both are valid; FFmpeg takes its own reference to the packet.
        let rc = unsafe {
            if (*packet).stream_index as usize != self.stream {
                return Err(Error::other("packet from another stream"));
            }
            // An empty packet would tell FFmpeg the film is over.
            if (*packet).size <= 0 || (*packet).data.is_null() {
                return Ok(());
            }
            ff::avcodec_send_packet(self.ctx, packet)
        };
        // A full decoder (EAGAIN) means frames are waiting; the caller drains
        // them with `receive` and the next packet goes in then.
        if rc < 0 && rc != crate::averror_eagain() {
            return Err(Error::from_av(rc));
        }
        Ok(())
    }

    /// The next decoded frame, or `None` when the decoder needs another packet.
    pub fn receive(&mut self) -> Result<Option<AudioFrame<'_>>, Error> {
        // SAFETY: the frame is unreferenced before reuse; its planes are read
        // only within the bounds FFmpeg reports.
        unsafe {
            ff::av_frame_unref(self.frame);
            let rc = ff::avcodec_receive_frame(self.ctx, self.frame);
            if rc == crate::averror_eagain() || rc == crate::AVERROR_EOF {
                return Ok(None);
            }
            if rc < 0 {
                return Err(Error::from_av(rc));
            }
            let f = &*self.frame;
            let frames = f.nb_samples.max(0) as usize;
            let channels = f.ch_layout.nb_channels.max(0) as usize;
            interleave(f, frames, channels, &mut self.samples)?;
            Ok(Some(AudioFrame {
                samples: &self.samples,
                frames,
                channels,
                sample_rate: f.sample_rate.max(0) as u32,
                channel_mask: channel_mask(&f.ch_layout),
                pts: if f.pts != NO_TIMESTAMP {
                    f.pts
                } else {
                    f.best_effort_timestamp
                },
            }))
        }
    }

    /// Drops buffered audio, after a seek.
    pub fn flush(&mut self) {
        // SAFETY: the context is open.
        unsafe { ff::avcodec_flush_buffers(self.ctx) };
    }

    /// Whether the stream carries Dolby Atmos, as far as the decoder has seen.
    pub fn is_atmos(&self) -> bool {
        // SAFETY: the context is open.
        unsafe { (*self.ctx).profile == ff::AV_PROFILE_TRUEHD_ATMOS as i32 }
    }
}

impl Drop for AudioDecoder {
    fn drop(&mut self) {
        // SAFETY: both were allocated in `open` and are freed exactly once.
        unsafe {
            ff::av_frame_free(&mut self.frame);
            ff::avcodec_free_context(&mut self.ctx);
        }
    }
}

/// The channel bits of a layout, falling back to FFmpeg's default layout for
/// that many channels when the stream gives no positions.
fn channel_mask(layout: &ff::AVChannelLayout) -> u64 {
    // SAFETY: `u.mask` is the active union member for native order.
    unsafe {
        if layout.order == ff::AV_CHANNEL_ORDER_NATIVE {
            return layout.u.mask;
        }
        let mut default: ff::AVChannelLayout = std::mem::zeroed();
        ff::av_channel_layout_default(&mut default, layout.nb_channels);
        let mask = if default.order == ff::AV_CHANNEL_ORDER_NATIVE {
            default.u.mask
        } else {
            0
        };
        ff::av_channel_layout_uninit(&mut default);
        mask
    }
}

/// Copies a frame's samples into `out` as interleaved f32.
///
/// # Safety
/// `f` must be a valid decoded audio frame with `frames` samples on
/// `channels` channels.
unsafe fn interleave(
    f: &ff::AVFrame,
    frames: usize,
    channels: usize,
    out: &mut Vec<f32>,
) -> Result<(), Error> {
    out.clear();
    out.resize(frames * channels, 0.0);
    // Planar formats keep one plane per channel; packed ones one plane in all.
    let plane = |c: usize| unsafe { *f.extended_data.add(c) };
    macro_rules! convert {
        ($t:ty, $planar:expr, $scale:expr) => {{
            for c in 0..channels {
                for i in 0..frames {
                    let v: $t = if $planar {
                        unsafe { *(plane(c) as *const $t).add(i) }
                    } else {
                        unsafe { *(plane(0) as *const $t).add(i * channels + c) }
                    };
                    out[i * channels + c] = $scale(v);
                }
            }
        }};
    }
    match f.format {
        x if x == ff::AV_SAMPLE_FMT_FLT => convert!(f32, false, |v: f32| v),
        x if x == ff::AV_SAMPLE_FMT_FLTP => convert!(f32, true, |v: f32| v),
        x if x == ff::AV_SAMPLE_FMT_DBL => convert!(f64, false, |v: f64| v as f32),
        x if x == ff::AV_SAMPLE_FMT_DBLP => convert!(f64, true, |v: f64| v as f32),
        x if x == ff::AV_SAMPLE_FMT_S16 => convert!(i16, false, |v: i16| f32::from(v) / 32_768.0),
        x if x == ff::AV_SAMPLE_FMT_S16P => convert!(i16, true, |v: i16| f32::from(v) / 32_768.0),
        x if x == ff::AV_SAMPLE_FMT_S32 => {
            convert!(i32, false, |v: i32| v as f32 / 2_147_483_648.0)
        }
        x if x == ff::AV_SAMPLE_FMT_S32P => {
            convert!(i32, true, |v: i32| v as f32 / 2_147_483_648.0)
        }
        x if x == ff::AV_SAMPLE_FMT_U8 => {
            convert!(u8, false, |v: u8| (f32::from(v) - 128.0) / 128.0)
        }
        x if x == ff::AV_SAMPLE_FMT_U8P => {
            convert!(u8, true, |v: u8| (f32::from(v) - 128.0) / 128.0)
        }
        other => return Err(Error::other(format!("unexpected sample format {other}"))),
    }
    Ok(())
}
