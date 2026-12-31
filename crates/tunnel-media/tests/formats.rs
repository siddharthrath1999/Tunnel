//! Films as TS, M2TS and AVI store them, read the way the app reads them: every picture there, in
//! a form Apple's decoder takes, timed from zero, and jumps landing on a full picture. The films
//! are testdata/formats (scripts/make-format-clips.sh); each is skipped when it isn't there.
//! Pictures Apple can't take are decoded here, and each frame's number read off its pixels.
//! `scripts/check-formats.sh` checks the same films on screen.

use std::path::{Path, PathBuf};
use std::time::Duration;

use tunnel_media::video::{Chroma, VideoDecoder, VideoFrame};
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
    ("H.264 in FLV.flv", 288, 2.0),
    ("Blu-ray LPCM.m2ts", 288, 2.0),
];

/// A film whose picture the engine decodes: how many pixels, bits and frames, and how far apart
/// its full pictures are.
type Decoded = (&'static str, (usize, usize), u8, usize, f64);
const DECODED: &[Decoded] = &[
    ("VP9 WebM.webm", (640, 360), 8, 288, 6.0),
    ("VP9 in 10 bits.webm", (640, 360), 10, 288, 6.0),
    ("VP8 WebM.webm", (640, 360), 8, 288, 6.0),
    ("Xvid AVI.avi", (640, 360), 8, 288, 2.0),
    ("DivX 3 AVI.avi", (640, 360), 8, 288, 2.0),
    ("Motion JPEG AVI.avi", (640, 360), 8, 288, 0.1),
    ("MPEG-2 TS.ts", (640, 360), 8, 288, 0.6),
    ("DVD VOB.vob", (720, 480), 8, 288, 0.6),
    ("MPEG-1 MPG.mpg", (640, 360), 8, 288, 0.6),
    ("Windows Media 8.wmv", (640, 360), 8, 288, 2.0),
    ("Windows Media 7.wmv", (640, 360), 8, 288, 2.0),
    ("Flash FLV.flv", (640, 360), 8, 288, 2.0),
    ("ProRes.mov", (640, 360), 10, 288, 0.1),
    ("ProRes 4444.mov", (640, 360), 10, 288, 0.1),
    ("AV1.mkv", (640, 360), 8, 288, 2.1),
    ("AV1 in 10 bits.mp4", (640, 360), 10, 288, 2.1),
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

/// Copies the frame just received and reads the number it carries: ten blocks along the top,
/// white for 1, the smallest first. Also its two planes, for a look at the colour.
fn number(decoder: &VideoDecoder, frame: &VideoFrame) -> (usize, Vec<u8>, Vec<u8>) {
    let bytes = usize::from(frame.bit_depth).div_ceil(8);
    let stride = frame.width * bytes + 64; // rows with room to spare, as Apple's buffers have
    let mut luma = vec![0; stride * frame.height];
    let mut chroma = vec![0; stride * 2 * frame.height];
    decoder
        .copy(&mut luma, stride, &mut chroma, stride * 2)
        .expect("a copy");
    let row = 10 * stride;
    let number = (0..10)
        .filter(|i| {
            let x = frame.width * (2 * i + 1) / 20;
            // The brightest byte of a sample is its last.
            luma[row + x * bytes + bytes - 1] > 128
        })
        .map(|i| 1 << i)
        .sum();
    (number, luma, chroma)
}

fn decode_all(decoder: &mut VideoDecoder, mut each: impl FnMut(&VideoDecoder, VideoFrame)) {
    while let Some(frame) = decoder.receive().expect("a frame") {
        each(decoder, frame);
    }
}

#[test]
fn the_engine_decodes_every_picture_in_order() {
    for &(name, size, bits, expected, _) in DECODED {
        let Some(path) = film(name) else { continue };
        let mut film = Demuxer::open(&path).expect(name);
        let (video, tick) = stream(&film, MediaKind::Video).expect(name);
        assert!(film.streams()[video].decodable, "{name}: decodable");
        let mut decoder = VideoDecoder::open(&film, video, false).expect(name);
        let mut seen = Vec::new();
        let mut look = |decoder: &VideoDecoder, frame: VideoFrame| {
            assert_eq!((frame.width, frame.height), size, "{name}");
            assert_eq!(frame.bit_depth, bits, "{name}");
            let expected = match name {
                "ProRes.mov" => Chroma::C422,
                "ProRes 4444.mov" => Chroma::C444,
                _ => Chroma::C420,
            };
            assert_eq!(frame.chroma, expected, "{name}");
            assert_ne!(frame.pts, NO_TIMESTAMP, "{name}: a time for each");
            seen.push((number(decoder, &frame).0, frame.pts as f64 * tick));
        };
        while let Some(packet) = film.read().expect(name) {
            if packet.stream_index == video {
                decoder.send_current(&film).expect(name);
                decode_all(&mut decoder, &mut look);
            }
        }
        decoder.finish();
        decode_all(&mut decoder, &mut look);
        assert_eq!(seen.len(), expected, "{name}: every picture");
        // (DivX 3's writer left out one frame's place, right after the first.)
        let late = if name.starts_with("DivX 3") { 1.0 } else { 0.0 };
        for (i, (number, time)) in seen.iter().enumerate() {
            assert_eq!(*number, i, "{name}: in order");
            let at = (i as f64 + if i > 0 { late } else { 0.0 }) / 24.0;
            assert!(
                (time - at).abs() < 0.05,
                "{name}: picture {i} shows at {time}, not {at}"
            );
        }
    }
}

#[test]
fn the_engine_decodes_the_right_picture_after_a_jump() {
    for &(name, _, _, _, group) in DECODED {
        let Some(path) = film(name) else { continue };
        let mut film = Demuxer::open(&path).expect(name);
        let (video, tick) = stream(&film, MediaKind::Video).expect(name);
        let mut decoder = VideoDecoder::open(&film, video, false).expect(name);
        let mut single = VideoDecoder::open(&film, video, true).expect(name);
        for target in [7.0, 3.3, 5.05, 0.0, film.duration_seconds() - 0.5] {
            // Playing on from there: the frame that's on screen at the target is the right one.
            film.seek(target).expect(name);
            decoder.flush();
            let shown = 'found: loop {
                match film.read().expect(name) {
                    Some(packet) if packet.stream_index == video => {
                        decoder.send_current(&film).expect(name);
                    }
                    Some(_) => continue,
                    None => decoder.finish(),
                }
                while let Some(frame) = decoder.receive().expect(name) {
                    if (frame.pts + frame.duration) as f64 * tick > target {
                        break 'found (number(&decoder, &frame).0, frame.pts as f64 * tick);
                    }
                }
            };
            assert!(
                (shown.0 as f64 / 24.0 - target).abs() < 0.13 && shown.1 < target + 0.09,
                "{name}: a jump to {target} shows picture {} at {}",
                shown.0,
                shown.1
            );
            // A preview: one full picture by itself, from just before.
            film.seek(target).expect(name);
            loop {
                let packet = film.read().expect(name).expect(name);
                if packet.stream_index == video && packet.keyframe {
                    break;
                }
            }
            single.flush();
            single.send_current(&film).expect(name);
            single.finish();
            let frame = single.receive().expect(name).expect(name);
            let time = number(&single, &frame).0 as f64 / 24.0;
            assert!(
                time < target + 0.13 && time > target - group - 0.6,
                "{name}: the preview for {target} is from {time}"
            );
        }
    }
}

#[test]
fn colour_lands_where_it_belongs() {
    // Blue and yellow bars in the test picture have the most and the least blue in them; every
    // layout has to put both in the first of the two colour samples, at the same places.
    let mut seen: Vec<(String, f64, f64)> = Vec::new();
    for &(name, size, _, _, _) in DECODED {
        let Some(path) = film(name) else { continue };
        let mut film = Demuxer::open(&path).expect(name);
        let (video, _) = stream(&film, MediaKind::Video).expect(name);
        let mut decoder = VideoDecoder::open(&film, video, true).expect(name);
        while film.read().expect(name).expect(name).stream_index != video {}
        decoder.send_current(&film).expect(name);
        decoder.finish();
        let frame = decoder.receive().expect(name).expect(name);
        let (_, _, chroma) = number(&decoder, &frame);
        let bytes = usize::from(frame.bit_depth).div_ceil(8);
        let stride = (frame.width * bytes + 64) * 2;
        let (across, rows) = match frame.chroma {
            Chroma::C420 => (size.0 / 2, size.1 / 2),
            Chroma::C422 => (size.0 / 2, size.1),
            Chroma::C444 => size,
        };
        let mean = |which: usize| {
            // The left half's average: enough to tell the two samples apart, and the picture's sides.
            let mut sum = 0u64;
            for y in rows / 4..rows {
                for x in 0..across / 2 {
                    sum += u64::from(chroma[y * stride + (x * 2 + which) * bytes + bytes - 1]);
                }
            }
            sum as f64 / ((rows - rows / 4) * (across / 2)) as f64
        };
        seen.push((name.to_owned(), mean(0), mean(1)));
    }
    let Some((_, cb, cr)) = seen.iter().find(|s| s.0.starts_with("ProRes.mov")).cloned() else {
        return;
    };
    assert!(
        (cb - cr).abs() > 4.0,
        "the test picture tells them apart: {cb} {cr}"
    );
    for (name, own_cb, own_cr) in seen.iter().filter(|s| !s.0.starts_with("Motion")) {
        assert!(
            (own_cb - cb).abs() < 2.5 && (own_cr - cr).abs() < 2.5,
            "{name}: {own_cb} {own_cr}, not {cb} {cr}"
        );
    }
}

/// TV recordings and DVDs (testdata/tv, scripts/make-tv-clips.sh) say which half of each picture
/// comes first; films stored whole say so.
#[test]
fn interlaced_films_say_which_half_comes_first() {
    use tunnel_media::h264::Fields;
    let folder = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../testdata");
    for (name, expected) in [
        ("tv/TV 1080i.ts", Fields::TopFirst),
        ("tv/TV 1080i lower first.mkv", Fields::BottomFirst),
        ("tv/DVD 576i.vob", Fields::TopFirst),
        ("tv/original 50p.mkv", Fields::Whole),
        ("formats/plays - TS in two fields.ts", Fields::TopFirst),
        ("formats/plays - DVD VOB.vob", Fields::Whole),
    ] {
        let path = folder.join(name);
        if !path.exists() {
            eprintln!("skipped: {name} not found");
            continue;
        }
        let mut film = Demuxer::open(&path).expect(name);
        let (video, _) = stream(&film, MediaKind::Video).expect(name);
        let info = &film.streams()[video];
        let engine = info.codec_name == "mpeg2video";
        assert_eq!(
            info.interlaced,
            !engine && expected != Fields::Whole,
            "{name}"
        );
        let mut decoder = engine.then(|| VideoDecoder::open(&film, video, false).expect(name));
        let mut seen = 0;
        while let Some(packet) = film.read().expect(name) {
            if packet.stream_index != video {
                continue;
            }
            let fields = packet.fields;
            if let Some(decoder) = &mut decoder {
                decoder.send_current(&film).expect(name);
                decode_all(decoder, |_, frame| {
                    assert_eq!(frame.fields, expected, "{name}: frame {seen}");
                    seen += 1;
                });
            } else {
                assert_eq!(fields, expected, "{name}: picture {seen}");
                seen += 1;
            }
        }
        assert!(seen > 90, "{name}: {seen} pictures");
    }
}

/// Going by the file's own index of its subtitles finds just the lines that reading everything
/// does, at every moment of the film (testdata/p3-*.mkv, 60 s with lines all through).
#[test]
fn listed_subtitles_are_the_ones_reading_on_finds() {
    let root = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../testdata");
    for name in ["p3-sdr-srt.mkv", "p3-sdr-ass.mkv"] {
        let path = root.join(name);
        if !path.exists() {
            eprintln!("skipped: no {name}");
            continue;
        }
        let open = || {
            let mut demuxer = Demuxer::open(&path).unwrap();
            let is_subtitle = |s: &tunnel_media::StreamInfo| s.kind == MediaKind::Subtitle;
            let info = demuxer.streams().iter().find(|s| is_subtitle(s)).unwrap();
            let (stream, base) = (info.index, info.time_base);
            demuxer.read_only(stream);
            (demuxer, stream, f64::from(base.0) / f64::from(base.1))
        };
        let (mut demuxer, stream, unit) = open();
        let mut all = Vec::new();
        while let Some(packet) = demuxer.read().unwrap() {
            if packet.stream_index == stream {
                all.push((packet.pts as f64 * unit, packet.data.to_vec()));
            }
        }
        assert!(all.len() > 5, "{name}: {} lines", all.len());
        let (mut demuxer, stream, unit) = open();
        for target in 1..62 {
            let (from, to) = (f64::from(target) - 10.0, f64::from(target));
            let expected: Vec<_> = all
                .iter()
                .filter(|(at, _)| *at > from && *at <= to)
                .cloned()
                .collect();
            demuxer.seek_listed(stream, from, to).unwrap();
            let mut found = Vec::new();
            while let Some(packet) = demuxer.read().unwrap() {
                assert_eq!(packet.stream_index, stream);
                found.push((packet.pts as f64 * unit, packet.data.to_vec()));
            }
            assert_eq!(found, expected, "{name}: the lines before {target} s");
        }
    }
}

/// Read ahead by a thread of its own, as from a network drive, a film gives the same packets as
/// read straight from the file: from the start, and after jumps on and back.
#[test]
fn reading_ahead_changes_nothing() {
    let names = FILMS.iter().map(|f| f.0).chain(DECODED.iter().map(|f| f.0));
    for path in names.filter_map(film) {
        let mut plain = Demuxer::open(&path).unwrap();
        let mut ahead = Demuxer::open_ahead(&path, 4 << 20, Duration::from_secs(5)).unwrap();
        for jump in [None, Some(7.0), Some(3.0), Some(0.0)] {
            if let Some(to) = jump {
                assert_eq!(plain.seek(to).is_ok(), ahead.seek(to).is_ok());
            }
            for _ in 0..400 {
                let [one, other] = [&mut plain, &mut ahead].map(|film| {
                    let packet = film.read().unwrap()?;
                    Some((
                        packet.stream_index,
                        packet.pts,
                        packet.dts,
                        packet.data.to_vec(),
                    ))
                });
                assert!(one == other, "{path:?} after {jump:?}");
                if one.is_none() {
                    break;
                }
            }
        }
        assert!(!ahead.buffered().unwrap().gave_up);
    }
}

/// The times a film can be cut at for a TV: every full picture the index lists, and jumps to them
/// land there. None for TV recordings, which have no index.
#[test]
fn keyframes_are_where_the_index_says() {
    for (name, apart) in [
        ("H.264 in MKV.mkv", 2.0),
        ("HEVC in MP4.mp4", 2.0),
        ("H.264 in AVI.avi", 2.0),
        ("AV1.mkv", 2.1),
    ] {
        let Some(path) = film(name) else { continue };
        let mut demuxer = Demuxer::open(&path).expect(name);
        let times = demuxer.keyframes().expect(name);
        assert!((5..=7).contains(&times.len()), "{name}: {times:?}");
        let picture = demuxer
            .streams()
            .iter()
            .position(|s| s.kind == MediaKind::Video)
            .expect(name);
        let (num, den) = demuxer.streams()[picture].time_base;
        for pair in times.windows(2) {
            assert!(pair[1] - pair[0] < apart + 0.2, "{name}: {times:?}");
        }
        for &time in &times {
            demuxer.seek(time + 0.1).expect(name);
            let found = loop {
                let packet = demuxer.read().expect(name).expect(name);
                if packet.stream_index == picture {
                    break packet;
                }
            };
            let unit = num as f64 / den as f64;
            let near = |t: i64| (t as f64 * unit - time).abs() < 0.01;
            assert!(
                found.keyframe && (near(found.pts) || near(found.dts)),
                "{name}: at {time} there is a picture of {} ({})",
                found.pts as f64 * unit,
                found.dts as f64 * unit
            );
        }
    }
    for name in ["H.264 in TS, AAC.ts", "Blu-ray M2TS.m2ts"] {
        let Some(path) = film(name) else { continue };
        assert!(Demuxer::open(&path).expect(name).keyframes().is_none());
    }
}

/// An AVI that claims 600 pictures a second and leaves most of them empty: its 24 are shown one after
/// another, as far apart as they really are. (scripts/make-sound-format-clips.sh)
#[test]
fn an_avi_full_of_empty_pictures_keeps_its_time() {
    let path = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../testdata/sound-mp3-44k.avi");
    if !path.exists() {
        eprintln!("skipped: {} not found", path.display());
        return;
    }
    let mut demuxer = Demuxer::open(&path).expect("opens");
    let (picture, unit) = stream(&demuxer, MediaKind::Video).expect("a picture");
    assert_eq!(demuxer.streams()[picture].frame_rate, (24, 1));
    let mut times = Vec::new();
    while let Some(packet) = demuxer.read().expect("reads") {
        if packet.stream_index == picture {
            times.push(packet.pts as f64 * unit);
            let long = packet.duration as f64 * unit;
            assert!((long - 1.0 / 24.0).abs() < 0.002, "{}: {long}", times.len());
        }
    }
    times.sort_by(f64::total_cmp);
    assert_eq!(times.len(), 720);
    for (i, time) in times.iter().enumerate() {
        assert!(
            (time - times[0] - i as f64 / 24.0).abs() < 0.002,
            "{i}: {time}"
        );
    }
}
