//! Opens the synthetic clips made by `scripts/make-test-clips.sh` and
//! `scripts/make-dv-clips.sh`, and the free samples from
//! `scripts/fetch-dv-samples.sh`. Each test is skipped (with a note) when its
//! file isn't there.

use std::path::PathBuf;

use tunnel_media::{Codec, Demuxer, MediaKind, dovi, ffmpeg_license, hevc};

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

/// The free samples from `scripts/fetch-dv-samples.sh`, under testdata/samples/.
fn sample(name: &str) -> Option<PathBuf> {
    let path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../testdata/samples")
        .join(name);
    if path.exists() {
        Some(path)
    } else {
        eprintln!("skipped: {name} not found; run scripts/fetch-dv-samples.sh");
        None
    }
}

/// Splits a packet's 4-byte length-prefixed NAL units and returns their types.
fn nal_types(data: &[u8]) -> Vec<u8> {
    hevc::split_length_prefixed(data, 4)
        .expect("packet splits into NAL units")
        .iter()
        .filter_map(|u| hevc::nal_type(u))
        .collect()
}

#[test]
fn dolby_vision_profile_7_is_converted_to_8_1() {
    for (name, frames) in [
        ("djnice-fel12bit/set2/P7_FEL_12bit_gray2.mkv", 48),
        ("ffmpeg-fate/dovi-p7-hvce.mkv", 1),
        ("ffmpeg-fate/dovi-p7-hvce.mp4", 1),
    ] {
        let Some(path) = sample(name) else { continue };
        let mut demuxer = Demuxer::open(&path).expect("open");
        let video = demuxer
            .streams()
            .iter()
            .find(|s| s.kind == MediaKind::Video)
            .expect("video")
            .clone();

        let source = video.dolby_vision_source.expect("source record kept");
        assert_eq!(
            (source.profile, source.bl_signal_compatibility_id),
            (7, 6),
            "{name}"
        );
        let dv = video.dolby_vision.expect("converted record");
        assert_eq!(
            (dv.profile, dv.bl_signal_compatibility_id),
            (8, 1),
            "{name}"
        );
        assert!(dv.rpu_present && dv.bl_present && !dv.el_present, "{name}");
        assert_eq!(
            (video.color_primaries, video.color_transfer),
            (9, 16),
            "{name}: BT.2020 PQ"
        );

        let mut seen = 0;
        while seen < frames {
            let Some(packet) = demuxer.read().expect("read") else {
                break;
            };
            if packet.stream_index != video.index {
                continue;
            }
            let types = nal_types(packet.data);
            assert!(
                !types.contains(&hevc::nal::UNSPEC63),
                "{name}: enhancement layer dropped"
            );
            let rpus: Vec<&[u8]> = hevc::split_length_prefixed(packet.data, 4)
                .unwrap()
                .into_iter()
                .filter(|u| hevc::nal_type(u) == Some(hevc::nal::UNSPEC62))
                .collect();
            assert_eq!(rpus.len(), 1, "{name}: one RPU per frame");
            let info = dovi::rpu_info(rpus[0]).expect("converted RPU parses");
            assert_eq!(info.profile, 8, "{name}");
            seen += 1;
        }
        assert_eq!(seen, frames, "{name}");
        assert_eq!(
            demuxer.dolby_vision_enhancement_layer(video.index),
            Some(dovi::EnhancementLayer::Full),
            "{name}: the source RPUs describe a full enhancement layer"
        );
    }
}

#[test]
fn colour_comes_from_the_video_when_the_container_is_silent() {
    // djnice's files were muxed with mkvmerge, which wrote no colour tags.
    if let Some(path) = sample("djnice-fel12bit/set2/P8_10bit_gray2.mkv") {
        let demuxer = Demuxer::open(&path).expect("open");
        let video = &demuxer.streams()[0];
        assert_eq!(
            (
                video.color_primaries,
                video.color_transfer,
                video.color_matrix,
                video.color_range
            ),
            (9, 16, 9, 1),
            "BT.2020, PQ, BT.2020 matrix, limited range"
        );
        assert!(video.dolby_vision_source.is_none(), "8.1 isn't converted");
    }
    // Profile 5 is IPT: its tags stay unknown however the stream is coded.
    if let Some(path) = sample("jellyfin/Test Jellyfin 1080p DV P5.mp4") {
        let demuxer = Demuxer::open(&path).expect("open");
        let video = &demuxer.streams()[0];
        assert_eq!(video.dolby_vision.map(|dv| dv.profile), Some(5));
        assert_eq!((video.color_primaries, video.color_transfer), (2, 2));
    }
}

/// The second reader Tunnel uses to catch up on subtitle lines after a seek (#4): it reads only
/// the subtitle track, and a seek puts it where an ordinary reader would be, picture index and all.
#[test]
fn one_track_reader_seeks_like_the_ordinary_one() {
    let Some(path) = clip("p3-sdr-srt.mkv") else {
        return;
    };
    let mut ordinary = Demuxer::open(&path).expect("open");
    let subtitle = ordinary
        .streams()
        .iter()
        .position(|s| s.kind == MediaKind::Subtitle)
        .expect("a subtitle track");
    let mut one = Demuxer::open(&path).expect("open again");
    one.read_only(subtitle);
    let picture = one.seek_stream().expect("seeks go by the picture");
    let mut keyframes = 0;
    for at in [0.0, 12.0, 25.0] {
        ordinary.seek(at).expect("seek");
        one.seek(at).expect("seek the one-track reader");
        let mut first_ordinary = None;
        while let Some(packet) = ordinary.read().expect("read") {
            if packet.stream_index == subtitle {
                first_ordinary = Some(packet.pts);
                break;
            }
        }
        let mut seen = 0;
        let mut first_one = None;
        while let Some(packet) = one.read().expect("read") {
            if packet.stream_index == picture {
                assert!(packet.keyframe, "the picture's keyframes only");
                keyframes += 1;
                continue;
            }
            assert_eq!(
                packet.stream_index, subtitle,
                "only the subtitle track and the picture's keyframes come out"
            );
            first_one.get_or_insert(packet.pts);
            seen += 1;
            if seen == 5 {
                break;
            }
        }
        assert!(first_one.is_some(), "subtitle lines after a seek to {at} s");
        assert_eq!(
            first_one, first_ordinary,
            "both readers start at the same line after a seek to {at} s"
        );
    }
    assert!(
        keyframes > 0,
        "the picture's keyframes say how far reading has got"
    );
}
