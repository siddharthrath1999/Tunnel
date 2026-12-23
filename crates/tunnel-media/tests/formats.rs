//! Films as TS, M2TS and AVI store them, read the way the app reads them: every picture there, in
//! a form Apple's decoder takes, timed from zero, and jumps landing on a full picture. The films
//! are testdata/formats (scripts/make-format-clips.sh); each is skipped when it isn't there.
//! `scripts/check-formats.sh` checks the same films on screen.

use std::path::{Path, PathBuf};

use tunnel_media::{Demuxer, MediaKind, NO_TIMESTAMP};

/// Each film, how many pictures it has, and how often one is full.
const FILMS: &[(&str, usize, f64)] = &[
    ("H.264 in MKV.mkv", 288, 2.0),
    ("H.264 in TS, AAC.ts", 288, 2.0),
    ("Blu-ray M2TS.m2ts", 288, 2.0),
    ("HEVC in TS.ts", 288, 2.0),
    ("H.264 in AVI.avi", 288, 2.0),
    ("TS with a clock that wraps.ts", 288, 2.0),
    ("interlaced TS.ts", 144, 2.0),
    ("TS in two fields.ts", 200, 1.0),
    ("TS cut mid-scene.ts", 228, 2.5),
    ("TS that changes size.ts", 288, 2.0),
];

fn film(name: &str) -> Option<PathBuf> {
    let path = Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("../../testdata/formats")
        .join(format!("plays - {name}"));
    if !path.exists() {
        eprintln!("skipped: {name} not found");
        return None;
    }
    Some(path)
}

/// One stream's index, and its ticks' length in seconds.
fn stream(film: &Demuxer, kind: MediaKind) -> Option<(usize, f64)> {
    let index = film.streams().iter().position(|s| s.kind == kind)?;
    let (num, den) = film.streams()[index].time_base;
    Some((index, f64::from(num) / f64::from(den)))
}

/// Units with 4-byte lengths before each, as Apple wants them, and nothing left over.
fn is_length_prefixed(mut data: &[u8]) -> bool {
    while let Some((length, rest)) = data.split_first_chunk::<4>() {
        let length = u32::from_be_bytes(*length) as usize;
        if length == 0 || length > rest.len() {
            return false;
        }
        data = &rest[length..];
    }
    data.is_empty()
}

#[test]
fn every_picture_comes_ready_for_apple() {
    for &(name, expected, _) in FILMS {
        let Some(path) = film(name) else { continue };
        let mut film = Demuxer::open(&path).expect(name);
        let (video, tick) = stream(&film, MediaKind::Video).expect(name);
        assert!(!film.streams()[video].extradata.is_empty(), "{name}: setup");
        let mut times = Vec::new();
        while let Some(packet) = film.read().expect(name) {
            if packet.stream_index != video {
                continue;
            }
            assert!(!times.is_empty() || packet.keyframe, "{name}: starts full");
            assert!(is_length_prefixed(packet.data), "{name}: lengths");
            assert_ne!(packet.pts, NO_TIMESTAMP, "{name}: a time for each");
            times.push(packet.pts as f64 * tick);
        }
        assert_eq!(times.len(), expected, "{name}: every picture");
        times.sort_by(f64::total_cmp);
        assert!(
            (-0.01..0.3).contains(&times[0]),
            "{name}: from {}",
            times[0]
        );
        let end = film.duration_seconds();
        let last = times[times.len() - 1];
        assert!((end - 0.2..=end).contains(&last), "{name}: {last} of {end}");
        if name != "TS that changes size.ts" {
            // (Its two halves overlap a little.)
            let longest = times.windows(2).map(|w| w[1] - w[0]).fold(0.0, f64::max);
            let shortest = times.windows(2).map(|w| w[1] - w[0]).fold(1.0, f64::min);
            assert!(longest - shortest < 0.002, "{name}: evenly spaced");
        }
    }
}

#[test]
fn jumps_land_on_a_full_picture_just_before() {
    for &(name, _, group) in FILMS {
        let Some(path) = film(name) else { continue };
        let mut film = Demuxer::open(&path).expect(name);
        let (video, tick) = stream(&film, MediaKind::Video).expect(name);
        // On, back, to the start and to the end.
        for target in [7.0, 3.3, 5.05, 0.0, film.duration_seconds() - 0.5] {
            film.seek(target).expect(name);
            let first = loop {
                let packet = film.read().expect(name).expect(name);
                if packet.stream_index == video {
                    break (packet.pts as f64 * tick, packet.keyframe);
                }
            };
            assert!(first.1, "{name}: a jump to {target} starts full");
            assert!(
                first.0 <= target.max(0.3) && first.0 > target - group - 0.6,
                "{name}: a jump to {target} starts at {}",
                first.0
            );
        }
    }
}

#[test]
fn sound_alone_can_be_read_from_anywhere() {
    for &(name, _, _) in FILMS {
        let Some(path) = film(name) else { continue };
        let mut film = Demuxer::open(&path).expect(name);
        let Some((audio, tick)) = stream(&film, MediaKind::Audio) else {
            continue;
        };
        film.read_only(audio);
        for target in [6.0, 2.0] {
            film.seek(target).expect(name);
            // (The picture's full pictures come too: they say how far reading has got.)
            let from = loop {
                let packet = film.read().expect(name).expect(name);
                if packet.stream_index == audio {
                    break packet.pts as f64 * tick;
                }
            };
            assert!(
                from <= target + 0.1 && from > target - 4.0,
                "{name}: sound from {target} starts at {from}"
            );
        }
    }
}
