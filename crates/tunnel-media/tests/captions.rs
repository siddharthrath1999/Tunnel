//! Subtitles kept as pictures, read the way the app reads them: which line shows when, where it
//! lies on the picture, and that a jump brings back the line already on screen. The films are
//! testdata/disc-subs (scripts/make-disc-subtitle-clips.sh; what shows when is written in
//! scripts/disc-subtitles.swift); each is skipped when it isn't there.

use std::path::{Path, PathBuf};

use tunnel_media::captions::{Caption, Captions, milliseconds};
use tunnel_media::{Demuxer, MediaKind, NO_TIMESTAMP};

/// The film's rectangle on screen, 16:9 or as the film is.
const FRAME: (u32, u32) = (1920, 1080);

/// Each film, and its frame.
const FILMS: &[(&str, (u32, u32))] = &[
    ("Blu-ray.mkv", FRAME),
    ("Blu-ray.m2ts", FRAME),
    ("Blu-ray without its bars.mkv", (1920, 800)),
    ("DVD.mkv", FRAME),
    ("DVD.vob", FRAME),
    ("TV.ts", FRAME),
    ("DivX.avi", FRAME),
];

fn clip(name: &str) -> Option<PathBuf> {
    let path = Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("../../testdata/disc-subs")
        .join(name);
    path.exists().then_some(path)
}

fn subtitle_stream(film: &Demuxer) -> usize {
    let found = film
        .streams()
        .iter()
        .position(|s| s.kind == MediaKind::Subtitle);
    found.expect("a subtitle stream")
}

/// Hands over every subtitle packet that starts in `from..until` (seconds).
fn feed(film: &mut Demuxer, captions: &mut Captions, from: f64, until: f64, earlier: bool) {
    feed_stream(film, subtitle_stream(film), captions, from, until, earlier);
}

fn feed_stream(
    film: &mut Demuxer,
    stream: usize,
    captions: &mut Captions,
    from: f64,
    until: f64,
    earlier: bool,
) {
    let base = film.streams()[stream].time_base;
    while let Ok(Some(packet)) = film.read() {
        if packet.stream_index != stream || packet.pts == NO_TIMESTAMP {
            continue;
        }
        let start = milliseconds(packet.pts, base);
        let seconds = start as f64 / 1000.0;
        if seconds > until {
            break;
        }
        if seconds >= from {
            let length = milliseconds(packet.duration.max(0), base);
            captions.add_packet(packet.data, start, length, earlier);
        }
    }
}

/// What shows at `seconds`.
fn at(captions: &mut Captions, seconds: f64) -> Option<Caption> {
    captions.render((seconds * 1000.0) as i64).1.cloned()
}

/// The strongest a line's pixels get, 0 to 255: how far a fade has come.
fn strength(caption: &Caption) -> u8 {
    caption
        .pixels
        .iter()
        .skip(3)
        .step_by(4)
        .copied()
        .max()
        .unwrap_or(0)
}

/// Checks the whole track against what the clips are made with.
fn check(name: &str, captions: &mut Captions, frame: (u32, u32)) {
    let (width, height) = (frame.0 as i32, frame.1 as i32);
    for empty in [1.0, 8.5, 9.7, 14.5, 15.8, 20.5, 23.0] {
        assert!(
            at(captions, empty).is_none(),
            "{name}: nothing at {empty} s"
        );
    }
    let mut widths = Vec::new();
    for time in [2.1, 3.5, 4.8, 5.2, 7.8, 17.0, 19.8] {
        let line = at(captions, time).unwrap_or_else(|| panic!("{name}: a line at {time} s"));
        let middle = line.x + line.width as i32 / 2;
        assert!(
            (middle - width / 2).abs() <= width / 60,
            "{name}: in the middle at {time} s: {middle}"
        );
        let bottom = line.y + line.height as i32;
        assert!(
            line.y > height * 3 / 4 && bottom <= height,
            "{name}: low down at {time} s: {} to {bottom}",
            line.y
        );
        widths.push(line.width as i32);
    }
    assert!(
        widths[..3].iter().all(|w| *w == widths[0]),
        "{name}: one line until 5 s: {widths:?}"
    );
    assert!(
        widths[3] == widths[4] && widths[3] > widths[0] * 5 / 4,
        "{name}: then the longer one: {widths:?}"
    );
    if name == "DivX.avi" {
        return; // one picture at a time is all it holds
    }
    let both = at(captions, 12.0).unwrap_or_else(|| panic!("{name}: two lines at 12 s"));
    let bottom = both.y + both.height as i32;
    assert!(
        (0..height / 6).contains(&both.y) && bottom > height * 3 / 4 && bottom <= height,
        "{name}: one line at the top, one low down: {} to {bottom}",
        both.y
    );
}

#[test]
fn every_kind_shows_its_lines_when_and_where_they_belong() {
    for (name, frame) in FILMS {
        let Some(path) = clip(name) else { continue };
        let mut film = Demuxer::open(&path).expect("the film opens");
        let mut captions = Captions::open(&film, subtitle_stream(&film)).expect("the track opens");
        captions.set_frame_size(*frame);
        feed(&mut film, &mut captions, 0.0, 99.0, false);
        check(name, &mut captions, *frame);
        // The same picture is drawn once, and drawn again for a new size.
        assert!(
            captions.render(3_000).0 && !captions.render(3_100).0,
            "{name}: drawn once"
        );
        captions.set_frame_size((960, 540));
        assert!(
            captions.render(3_200).0,
            "{name}: drawn again for a new size"
        );
        captions.set_timing(1.0, 2.0);
        assert!(
            at(&mut captions, 3.0).is_none() && at(&mut captions, 6.5).is_some(),
            "{name}: moved by 2 s"
        );
    }
}

#[test]
fn a_blu_ray_line_fades_in() {
    for name in ["Blu-ray.mkv", "Blu-ray.m2ts"] {
        let Some(path) = clip(name) else { continue };
        let mut film = Demuxer::open(&path).expect("the film opens");
        let mut captions = Captions::open(&film, subtitle_stream(&film)).expect("the track opens");
        feed(&mut film, &mut captions, 0.0, 99.0, false);
        let steps = [16.1, 16.3, 17.0].map(|t| strength(&at(&mut captions, t).expect("a line")));
        assert!(
            steps[0] < steps[1] && steps[1] < steps[2] && steps[2] > 250,
            "{name}: {steps:?}"
        );
        // The colours alone say nothing without the picture before them, whichever way time goes.
        let back =
            [17.0, 16.3, 12.0, 16.3].map(|t| strength(&at(&mut captions, t).expect("a line")));
        assert_eq!(
            (back[0], back[1], back[3]),
            (steps[2], steps[1], steps[1]),
            "{name}: going back"
        );
    }
}

/// A jump, as the app does it: the film's reader starts at the full picture before the target,
/// and a second one hands over what came in the ten seconds before.
#[test]
fn a_jump_brings_back_the_line_on_screen() {
    for (name, frame) in FILMS {
        let Some(path) = clip(name) else { continue };
        let mut film = Demuxer::open(&path).expect("the film opens");
        let stream = subtitle_stream(&film);
        let mut captions = Captions::open(&film, stream).expect("the track opens");
        captions.set_frame_size(*frame);
        let mut second = Demuxer::open(&path).expect("the film opens twice");
        second.read_only(stream);
        for (target, shows) in [
            (18.5, true),
            (4.5, true),
            (21.0, false),
            (13.0, true),
            (9.0, false),
            (19.0, true),
        ] {
            captions.restart();
            film.seek(target).expect("a jump");
            feed(&mut film, &mut captions, target - 0.5, target + 0.5, false);
            second.seek(f64::max(0.0, target - 10.0)).expect("a jump");
            feed(&mut second, &mut captions, 0.0, target, true);
            let showing = at(&mut captions, target);
            assert_eq!(showing.is_some(), shows, "{name}: at {target} s");
            if target > 18.0 && shows {
                let strong = strength(&showing.expect("a line"));
                assert!(strong > 250, "{name}: faded in at {target} s: {strong}");
            }
        }
    }
}

/// A film's subtitle packets, as either reader hands them over: start, length (ms) and bytes.
fn packets(film: &mut Demuxer, stream: usize) -> Vec<(i64, i64, Vec<u8>)> {
    let base = film.streams()[stream].time_base;
    let mut all = Vec::new();
    while let Ok(Some(p)) = film.read() {
        if p.stream_index == stream && p.pts != NO_TIMESTAMP {
            let length = milliseconds(p.duration.max(0), base);
            all.push((milliseconds(p.pts, base), length, p.data.to_vec()));
        }
    }
    all
}

/// Hundreds of films' worth of jumps, the way they happen in the app: the film's reader is any
/// distance ahead when the viewer jumps, the second one hands its lines over at any moment, and
/// the screen asks for the picture all the while, also before the lines are there.
#[test]
fn any_order_of_jumps_and_reading_shows_the_right_lines() {
    let mut seed = 0x2545_F491_4F6C_DD1Du64;
    let mut below = |n: i64| {
        seed ^= seed << 13;
        seed ^= seed >> 7;
        seed ^= seed << 17;
        (seed % n as u64) as i64
    };
    for (name, _) in FILMS.iter().filter(|(n, _)| *n != "DivX.avi") {
        let Some(path) = clip(name) else { continue };
        let mut film = Demuxer::open(&path).expect("the film opens");
        let stream = subtitle_stream(&film);
        let all = packets(&mut film, stream);
        for round in 0..150 {
            let mut captions = Captions::open(&film, stream).expect("the track opens");
            let mut story = Vec::new();
            for _ in 0..6 {
                let target = 500 + below(21_000);
                let full = target / 6_000 * 6_000; // the full picture reading starts at
                let ahead = target + 1_500 + below(10_000);
                captions.restart();
                let main: Vec<_> = all.iter().filter(|p| p.0 >= full && p.0 <= ahead).collect();
                let earlier: Vec<_> = all
                    .iter()
                    .filter(|p| p.0 >= (target - 10_000).max(0) / 6_000 * 6_000 && p.0 <= target)
                    .collect();
                let handed = below(main.len() as i64 + 1) as usize;
                story.push(format!(
                    "to {target}, read to {ahead}, {handed} of {} first",
                    main.len()
                ));
                for (n, p) in main.iter().enumerate() {
                    if n == handed {
                        for e in &earlier {
                            captions.add_packet(&e.2, e.0, e.1, true);
                            if below(3) == 0 {
                                let _ = captions.render(target);
                            }
                        }
                    }
                    captions.add_packet(&p.2, p.0, p.1, false);
                    if below(3) == 0 {
                        let _ = captions.render(target);
                    }
                }
                if handed == main.len() {
                    for e in &earlier {
                        captions.add_packet(&e.2, e.0, e.1, true);
                    }
                }
                for later in [0, 400, 1_100] {
                    let time = target + later;
                    // The clips' own times; near a change either answer is right.
                    let changes = [
                        2_000, 5_000, 8_000, 10_000, 14_000, 16_000, 16_200, 16_400, 20_000,
                    ];
                    if changes.iter().any(|c| (time - c).abs() < 60) {
                        continue;
                    }
                    let shows = [2_000..8_000, 10_000..14_000, 16_000..20_000]
                        .iter()
                        .any(|r| r.contains(&time));
                    let shown = captions.render(time).1.is_some();
                    assert_eq!(shown, shows, "{name}, round {round}, at {time}: {story:#?}");
                }
            }
        }
    }
}

#[test]
fn files_beside_a_film_are_read_whole() {
    for (name, languages) in [("Beside.en.sup", 1), ("Beside.idx", 2)] {
        let Some(path) = clip(name) else { continue };
        let mut widths = Vec::new();
        for stream in 0..languages {
            let mut file = Demuxer::open(&path).expect("the file opens");
            assert_eq!(file.streams().len(), languages, "{name}");
            let mut captions = Captions::from_file(&mut file, stream, (1920, 1080), 1.0)
                .expect("the file is read");
            check(name, &mut captions, FRAME);
            let cues = captions.cue_times();
            assert!(
                cues.len() >= 6 && cues.windows(2).all(|w| w[0].0 <= w[1].0),
                "{name}: {cues:?}"
            );
            assert!(
                (cues[0].0 - 2.0).abs() < 0.1 && (cues[0].1 - 5.0).abs() < 0.1,
                "{name}: {cues:?}"
            );
            widths.push(at(&mut captions, 6.0).expect("a line").width);
        }
        widths.dedup();
        assert_eq!(
            widths.len(),
            languages,
            "{name}: each language has its own lines"
        );
    }
}
