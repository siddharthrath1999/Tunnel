//! Renders the styled subtitles in `scripts/make-sub-clips.sh`'s clips through
//! the engine. Skipped (with a note) when a clip hasn't been made.

use std::path::PathBuf;

use tunnel_media::{Codec, Demuxer, MediaKind};
use tunnel_subtitles::{Format, Subtitles};

fn clip(name: &str) -> Option<PathBuf> {
    let path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../testdata")
        .join(name);
    if path.exists() {
        Some(path)
    } else {
        eprintln!("skipped: {name} not found; run scripts/make-sub-clips.sh");
        None
    }
}

/// Opens a clip, feeds every packet of its subtitle track to a renderer
/// sized for a 1920x1080 frame, and returns the renderer.
fn load(name: &str) -> Option<Subtitles> {
    let mut demuxer = Demuxer::open(&clip(name)?).expect("open");
    let track = demuxer
        .streams()
        .iter()
        .find(|s| s.kind == MediaKind::Subtitle)
        .expect("subtitle stream")
        .clone();
    let format = match track.codec {
        Codec::Ass => Format::Ass,
        Codec::Srt => Format::Srt,
        other => panic!("unexpected {other:?}"),
    };
    let mut subs = Subtitles::new(format, &track.extradata).expect("renderer");
    subs.set_frame_size((1920, 1080), (track.width.max(1920) as u32, 1080));
    let (num, den) = track.time_base;
    let ms = |t: i64| t * 1000 * num as i64 / den as i64;
    while let Some(packet) = demuxer.read().expect("read") {
        if packet.stream_index == track.index {
            subs.add_packet(packet.data, ms(packet.pts), ms(packet.duration));
        }
    }
    Some(subs)
}

#[test]
fn ass_track_draws_every_layer_that_is_on() {
    let Some(mut subs) = load("p3-hdr10-ass.mkv") else {
        return;
    };
    // At 2.7 s: the boxed note at the top, the sign and the reference line.
    let b = subs
        .render(2_700)
        .bitmap
        .expect("subtitles at 2.7 s")
        .clone();
    assert!(b.y < 100, "starts near the top (the note), y {}", b.y);
    assert!(
        b.y + b.height as i32 > 950,
        "reaches the bottom line, ends at {}",
        b.y + b.height as i32
    );
    // At 21 s the next round is on screen: note and reference line again.
    let later = subs
        .render(21_000)
        .bitmap
        .expect("subtitles at 21 s")
        .clone();
    assert!(later.y < 100 && later.y + later.height as i32 > 950);
}

#[test]
fn srt_track_draws_its_cues() {
    let Some(mut subs) = load("p3-sdr-srt.mkv") else {
        return;
    };
    let b = subs.render(12_000).bitmap.expect("cue at 12 s").clone();
    assert!(b.y > 800, "bottom of the frame, y {}", b.y);
    assert!(b.height > 100, "two lines, height {}", b.height);
}
