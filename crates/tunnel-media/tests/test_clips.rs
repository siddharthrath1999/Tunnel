//! Opens the synthetic clips made by `scripts/make-test-clips.sh`.
//! Each test is skipped (with a note) when its clip hasn't been generated.

use std::path::PathBuf;

use tunnel_media::{Codec, Demuxer, MediaKind, ffmpeg_license};

fn clip(name: &str) -> Option<PathBuf> {
    let path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../testdata")
        .join(name);
    if path.exists() {
        Some(path)
    } else {
        eprintln!("skipped: {name} not found; run scripts/make-test-clips.sh");
        None
    }
}

#[test]
fn ffmpeg_is_lgpl() {
    assert!(ffmpeg_license().starts_with("LGPL"), "{}", ffmpeg_license());
}

#[test]
fn hdr10_hevc_eac3_mkv() {
    let Some(path) = clip("p1-hdr10-hevc-eac3-2160p24.mkv") else {
        return;
    };
    let mut demuxer = Demuxer::open(&path).expect("open");
    let streams = demuxer.streams().to_vec();

    let video = streams
        .iter()
        .find(|s| s.kind == MediaKind::Video)
        .expect("video");
    assert_eq!(video.codec, Codec::Hevc);
    assert_eq!((video.width, video.height), (3840, 2160));
    assert!(!video.extradata.is_empty(), "hvcC record expected");
    assert_eq!(video.color_primaries, 9, "BT.2020 primaries");
    assert_eq!(video.color_transfer, 16, "PQ transfer");

    let audio = streams
        .iter()
        .find(|s| s.kind == MediaKind::Audio)
        .expect("audio");
    assert_eq!(audio.codec, Codec::Eac3);
    assert_eq!(audio.channels, 6);

    assert!((demuxer.duration_seconds() - 60.0).abs() < 1.0);

    let (mut video_packets, mut audio_packets, mut keyframes) = (0, 0, 0);
    while let Some(packet) = demuxer.read().expect("read") {
        if packet.stream_index == video.index {
            video_packets += 1;
            keyframes += packet.keyframe as usize;
        } else if packet.stream_index == audio.index {
            audio_packets += 1;
        }
    }
    assert!(
        video_packets > 1400,
        "60 s at 23.976 fps, got {video_packets}"
    );
    assert!(keyframes >= 1);
    assert!(
        audio_packets > 1800,
        "60 s of 32 ms E-AC-3 frames, got {audio_packets}"
    );

    demuxer.seek(30.0).expect("seek");
    let packet = demuxer.read().expect("read after seek").expect("a packet");
    let tb = streams[packet.stream_index].time_base;
    let seconds = packet.pts as f64 * tb.0 as f64 / tb.1 as f64;
    assert!((20.0..=30.5).contains(&seconds), "landed at {seconds}s");
}

#[test]
fn sdr_h264_aac_mp4() {
    let Some(path) = clip("p1-sdr-h264-aac-1080p24.mp4") else {
        return;
    };
    let demuxer = Demuxer::open(&path).expect("open");
    let video = demuxer
        .streams()
        .iter()
        .find(|s| s.kind == MediaKind::Video)
        .expect("video");
    assert_eq!(video.codec, Codec::H264);
    assert_eq!(video.color_primaries, 1, "BT.709 primaries");
    let audio = demuxer
        .streams()
        .iter()
        .find(|s| s.kind == MediaKind::Audio)
        .expect("audio");
    assert_eq!(audio.codec, Codec::Aac);
    assert!(!audio.extradata.is_empty(), "AudioSpecificConfig expected");
}

#[test]
fn dolby_vision_clips() {
    for (name, compat) in [
        ("p2-dv81-1080p24.mkv", 1),
        ("p2-dv81-1080p24.mp4", 1),
        ("p2-dv84-1080p24.mkv", 4),
    ] {
        let Some(path) = clip(name) else { continue };
        let demuxer = Demuxer::open(&path).expect("open");
        let video = demuxer
            .streams()
            .iter()
            .find(|s| s.kind == MediaKind::Video)
            .expect("video");
        let dv = video
            .dolby_vision
            .unwrap_or_else(|| panic!("{name}: no Dolby Vision record"));
        assert_eq!(
            (dv.profile, dv.bl_signal_compatibility_id),
            (8, compat),
            "{name}"
        );
        assert!(dv.rpu_present && dv.bl_present && !dv.el_present, "{name}");
        assert_eq!(dv.box_type(), *b"dvvC", "{name}");
    }
    if let Some(path) = clip("p2-hdr10-1080p24.mkv") {
        let demuxer = Demuxer::open(&path).expect("open");
        assert!(demuxer.streams().iter().all(|s| s.dolby_vision.is_none()));
    }
}
