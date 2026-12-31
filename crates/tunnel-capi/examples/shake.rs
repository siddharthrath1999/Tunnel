//! Feeds the engine broken films: takes real ones, changes a few of their bytes, and opens, plays
//! and jumps about in what's left, over and over. Nothing is looked at but whether it's still
//! alive: a crash leaves the film that caused it, and a film that takes too long is one too.
//!   cargo run --release -p tunnel-capi --example shake -- <seconds> <seed> <folder for the film> <films…>
//! `scripts/shake-engine.sh` runs it on short pieces of the test films, several at once, some of
//! them with macOS's guard around every piece of memory.

use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::{Duration, Instant};

use tunnel_media::audio::AudioDecoder;
use tunnel_media::captions::Captions;
use tunnel_media::video::{Chroma, VideoDecoder};
use tunnel_media::{Codec, Demuxer, MediaKind, NO_TIMESTAMP};
use tunnel_subtitles::{Format, Subtitles};

/// Chance that can be had again (xorshift).
struct Dice(u64);

impl Dice {
    fn roll(&mut self) -> u64 {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 7;
        self.0 ^= self.0 << 17;
        self.0
    }
    fn below(&mut self, end: usize) -> usize {
        (self.roll() % end.max(1) as u64) as usize
    }
}

/// Numbers that sizes and counts go wrong with.
const AWKWARD: [u64; 9] = [
    0,
    1,
    0x7f,
    0xff,
    0x7fff,
    0xffff,
    0x7fff_ffff,
    0xffff_ffff,
    u64::MAX,
];

/// The film with a few things wrong with it: more of them near its beginning, where it says what it is.
fn shake(film: &[u8], other: &[u8], dice: &mut Dice) -> Vec<u8> {
    let mut film = film.to_vec();
    for _ in 0..1 + dice.below(24) {
        if film.len() < 16 {
            break;
        }
        let near = if dice.below(2) == 0 {
            film.len().min(4096)
        } else {
            film.len()
        };
        let at = dice.below(near - 8);
        let long = 1 + dice.below(512.min(film.len() - at));
        match dice.below(12) {
            0..=3 => film[at] ^= 1 << dice.below(8),
            4 | 5 => film[at] = dice.roll() as u8,
            6 | 7 => {
                let (value, bytes) = (AWKWARD[dice.below(9)], 1 << dice.below(4));
                let whole = if dice.below(2) == 0 {
                    (value << (64 - 8 * bytes)).to_be_bytes()
                } else {
                    value.to_le_bytes()
                };
                film[at..at + bytes].copy_from_slice(&whole[..bytes]);
            }
            8 => drop(film.drain(at..at + long)),
            9 => {
                let again = film[at..at + long].to_vec();
                film.splice(at..at, again);
            }
            10 => {
                let from = dice.below(other.len());
                let piece = &other[from..(from + long).min(other.len())];
                let end = (at + piece.len()).min(film.len());
                film[at..end].copy_from_slice(&piece[..end - at]);
            }
            _ if dice.below(6) == 0 => film.truncate(at.max(16)),
            _ => film[at..at + long].fill(dice.roll() as u8),
        }
    }
    film
}

/// What a player does with a film, in a hurry.
fn play(path: &Path) -> usize {
    let Ok(mut film) = Demuxer::open(path) else {
        return 0;
    };
    let streams = film.streams().to_vec();
    let end = film.duration_seconds();
    let _ = film.chapters();
    let mut pictures: Vec<VideoDecoder> = Vec::new();
    let mut sounds: Vec<AudioDecoder> = Vec::new();
    let mut captions: Vec<(usize, Captions)> = Vec::new();
    let mut words: Vec<(usize, Subtitles)> = Vec::new();
    for stream in &streams {
        let index = stream.index;
        match stream.kind {
            MediaKind::Video if pictures.is_empty() => {
                let _ = film.dolby_vision_enhancement_layer(index);
                pictures.extend(VideoDecoder::open(&film, index, true));
            }
            MediaKind::Audio => sounds.extend(AudioDecoder::open(&film, index)),
            MediaKind::Subtitle => match stream.codec {
                Codec::Ass => words.extend(
                    Subtitles::new(Format::Ass, &stream.extradata)
                        .ok()
                        .map(|s| (index, s)),
                ),
                Codec::Srt => words.extend(
                    Subtitles::new(Format::Srt, &stream.extradata)
                        .ok()
                        .map(|s| (index, s)),
                ),
                _ => captions.extend(Captions::open(&film, index).ok().map(|c| (index, c))),
            },
            _ => {}
        }
    }
    for (_, words) in &mut words {
        words.set_frame_size((640, 360), (640, 360));
    }
    for (_, captions) in &mut captions {
        captions.set_frame_size((640, 360));
    }
    let mut seen = 0;
    let (mut luma, mut chroma) = (Vec::new(), Vec::new());
    for part in 0..4 {
        match part {
            0 => {}
            1 => drop(film.seek(end * 0.6)),
            2 => {
                let _ = film.keyframes();
                let _ = film.seek(end * 0.2);
            }
            _ => drop(film.seek(-1.0)),
        }
        for decoder in &mut pictures {
            decoder.flush();
        }
        for decoder in &mut sounds {
            decoder.flush();
        }
        for _ in 0..if part == 0 { 250 } else { 40 } {
            let (index, start, long, data) = match film.read() {
                Ok(Some(packet)) => (
                    packet.stream_index,
                    packet.pts,
                    packet.duration,
                    packet.data.to_vec(),
                ),
                _ => break,
            };
            seen += 1;
            let ms = |time: i64| {
                let base = film.streams()[index].time_base;
                tunnel_media::captions::milliseconds(
                    if time == NO_TIMESTAMP { 0 } else { time },
                    base,
                )
            };
            let (start, long) = (ms(start), ms(long));
            for decoder in pictures.iter_mut().filter(|d| d.stream() == index) {
                let _ = decoder.send_current(&film);
                while let Ok(Some(frame)) = decoder.receive() {
                    let bytes = if frame.bit_depth > 8 { 2 } else { 1 };
                    let (right, down) = match frame.chroma {
                        Chroma::C420 => (1, 1),
                        Chroma::C422 => (1, 0),
                        Chroma::C444 => (0, 0),
                    };
                    let (row, colour) = (frame.width * bytes, (frame.width >> right) * 2 * bytes);
                    if frame.width * frame.height > 40_000_000 {
                        continue;
                    }
                    luma.resize(row * frame.height, 0);
                    chroma.resize(colour * (frame.height >> down), 0);
                    let _ = decoder.copy(&mut luma, row, &mut chroma, colour);
                }
            }
            for decoder in sounds.iter_mut().filter(|d| d.stream() == index) {
                let _ = decoder.send_current(&film);
                while let Ok(Some(_)) = decoder.receive() {}
            }
            for (_, captions) in captions.iter_mut().filter(|c| c.0 == index) {
                captions.add_packet(&data, start, long, false);
                let _ = captions.render(start.saturating_add(20));
            }
            for (_, words) in words.iter_mut().filter(|w| w.0 == index) {
                words.add_packet(&data, start, long);
                let _ = words.render(start.saturating_add(20));
            }
        }
    }
    seen
}

/// A subtitle file beside a film.
fn read_words(text: &[u8]) -> usize {
    let Ok(mut words) = Subtitles::from_text(&String::from_utf8_lossy(text)) else {
        return 0;
    };
    words.set_frame_size((640, 360), (640, 360));
    let times = words.cue_times();
    for &(start, _) in times.iter().take(40) {
        let _ = words.render((start * 1000.0) as i64 + 20);
    }
    times.len()
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let [_, seconds, seed, folder, films @ ..] = args.as_slice() else {
        eprintln!("usage: shake <seconds> <seed> <folder> <films...>");
        std::process::exit(2);
    };
    let (seconds, seed): (u64, u64) = (
        seconds.parse().expect("seconds"),
        seed.parse().expect("seed"),
    );
    let films: Vec<(PathBuf, Vec<u8>)> = films
        .iter()
        .map(|f| (PathBuf::from(f), std::fs::read(f).expect("a film")))
        .collect();
    // Somebody to notice when a film never ends. Its name is said first: the last one said is the one.
    let began = Instant::now();
    let since = Arc::new(AtomicU64::new(0));
    let watched = since.clone();
    std::thread::spawn(move || {
        loop {
            std::thread::sleep(Duration::from_millis(500));
            let now = began.elapsed().as_millis() as u64;
            if now.saturating_sub(watched.load(Ordering::Relaxed)) > 45_000 {
                println!("STUCK for 45 s");
                std::process::abort();
            }
        }
    });
    let (mut round, mut opened, mut slowest) = (0u64, 0u64, (0u128, String::new()));
    while began.elapsed().as_secs() < seconds {
        for (which, (name, film)) in films.iter().enumerate() {
            let mut dice = Dice((seed << 40) ^ (round << 12) ^ (which as u64 + 1) ^ 0x9e37_79b9);
            let other = &films[dice.below(films.len())].1;
            let broken = if round == 0 {
                film.clone()
            } else {
                shake(film, other, &mut dice)
            };
            let ending = name.extension().and_then(|e| e.to_str()).unwrap_or("");
            let path = Path::new(folder).join(format!("shaken-{seed}.{ending}"));
            std::fs::write(&path, &broken).expect("write");
            println!(
                "round {round}: {}",
                name.file_name().unwrap_or_default().to_string_lossy()
            );
            since.store(began.elapsed().as_millis() as u64, Ordering::Relaxed);
            let start = Instant::now();
            let seen = if ["srt", "ass", "vtt"].contains(&ending) {
                read_words(&broken)
            } else {
                play(&path)
            };
            if seen > 0 {
                opened += 1;
            }
            let took = start.elapsed().as_millis();
            if took > slowest.0 {
                slowest = (took, format!("round {round}, {}", name.display()));
            }
            if began.elapsed().as_secs() >= seconds {
                break;
            }
        }
        round += 1;
    }
    println!(
        "alive after {round} rounds of {} films: {opened} opened, the slowest {} ms ({})",
        films.len(),
        slowest.0,
        slowest.1
    );
}
