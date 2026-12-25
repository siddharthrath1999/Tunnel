//! Damaged files: real test films and subtitle files, broken in thousands of small random ways
//! (bytes flipped, a stretch overwritten, zeroed, repeated or cut out, the file cut short), then
//! read through every part of the engine the app uses: opening, every packet, seeking, sound
//! and picture decoding, E-AC-3 and HEVC parsing, Dolby Vision conversion, subtitle rendering and the lines
//! Sync to the Speech reads. Nothing may panic: a damaged file should fail to play, not close
//! Tunnel. A crash inside FFmpeg or libass stops the test, which is the point too.
//!
//! Each file is skipped when it isn't there (scripts/make-test-clips.sh and its kin make them).
//! TUNNEL_DAMAGE_ROUNDS sets the broken copies per file (default 60; 250 before a release);
//! TUNNEL_DAMAGE_DIR where they're written (default: the Mac's own temporary folder, since an
//! external drive makes this ten times slower); TUNNEL_DAMAGE_SEED a run.

use std::panic::{AssertUnwindSafe, catch_unwind};
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use std::sync::atomic::{AtomicUsize, Ordering};

use tunnel_media::audio::AudioDecoder;
use tunnel_media::captions::Captions;
use tunnel_media::video::{Chroma, VideoDecoder};
use tunnel_media::{Codec, Demuxer, MediaKind, eac3, hevc};
use tunnel_subtitles::{Format, Lines, Subtitles, plain_from_ass, plain_from_srt, srt_to_ass_text};

const FILMS: &[&str] = &[
    "p4-opus-71-voice.mkv",
    "p4-aac-71-voice.mkv",
    "p4-ac3-51-tones.mkv",
    "p4-eac3-51-tones.mkv",
    "p4-flac-71-voice.mkv",
    "p4-truehd-51-tones.mkv",
    "p4-dts-51-tones.mkv",
    "p4-pcm-71-tones.mkv",
    "sound-mp3-44k.avi",
    "sound-he-aac.mp4",
    "sound-alac.mkv",
    "sound-wma.mkv",
    "p2-dv81-1080p24.mkv",
    "p2-dv81-1080p24.mp4",
    "p2-dv84-1080p24.mkv",
    "p3-dv81-ass.mkv",
    "p3-sdr-srt.mkv",
    "app-multi-track.mkv",
    "formats/plays - H.264 in TS, AAC.ts",
    "formats/plays - Blu-ray M2TS.m2ts",
    "formats/plays - HEVC in TS.ts",
    "formats/plays - H.264 in AVI.avi",
    "formats/plays - TS in two fields.ts",
    "formats/plays - TS that changes size.ts",
    "formats/plays - Blu-ray LPCM.m2ts",
    "formats/plays - H.264 in FLV.flv",
    "formats/plays - VP9 WebM.webm",
    "formats/plays - VP9 in 10 bits.webm",
    "formats/plays - VP8 WebM.webm",
    "formats/plays - Xvid AVI.avi",
    "formats/plays - DivX 3 AVI.avi",
    "formats/plays - Motion JPEG AVI.avi",
    "formats/plays - MPEG-2 TS.ts",
    "formats/plays - DVD VOB.vob",
    "formats/plays - MPEG-1 MPG.mpg",
    "formats/plays - Windows Media 8.wmv",
    "formats/plays - Windows Media 7.wmv",
    "formats/plays - Flash FLV.flv",
    "formats/plays - ProRes.mov",
    "formats/plays - ProRes 4444.mov",
    "formats/plays - AV1.mkv",
    "formats/plays - AV1 in 10 bits.mp4",
    "disc-subs/Blu-ray.mkv",
    "disc-subs/Blu-ray.m2ts",
    "disc-subs/DVD.vob",
    "disc-subs/TV.ts",
    "disc-subs/DivX.avi",
    "disc-subs/Text.mp4",
    "disc-subs/Beside.en.sup",
    "samples/windows-media/SA10143.mkv",
    "samples/windows-media/ilaced_twomv.mkv",
    "samples/windows-media/SMM0015.wmv",
    "samples/windows-media/wmv8_x8intra.wmv",
];
const SUBTITLE_FILES: [&str; 2] = ["p3-subs.srt", "p3-subs.ass"];
/// Enough of a film to reach its headers, its first seconds and a seek or two.
const PACKETS: usize = 2_500;

fn testdata(name: &str) -> Option<PathBuf> {
    let path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../testdata")
        .join(name);
    if path.exists() {
        Some(path)
    } else {
        eprintln!("skipped: {name} not found");
        None
    }
}

/// xorshift64*: the same broken copies for the same seed, so a failure can be found again.
struct Rng(u64);

impl Rng {
    fn next(&mut self) -> u64 {
        let mut x = self.0;
        x ^= x >> 12;
        x ^= x << 25;
        x ^= x >> 27;
        self.0 = x;
        x.wrapping_mul(0x2545_F491_4F6C_DD1D)
    }

    fn below(&mut self, n: usize) -> usize {
        if n == 0 {
            0
        } else {
            (self.next() % n as u64) as usize
        }
    }

    /// Where to break the file: half the time in its first 64 KB, where the headers are.
    fn spot(&mut self, len: usize) -> usize {
        if self.below(2) == 0 {
            self.below(len.min(65_536))
        } else {
            self.below(len)
        }
    }
}

/// One to three kinds of damage, described for the report.
fn damage(original: &[u8], rng: &mut Rng) -> (Vec<u8>, String) {
    let mut data = original.to_vec();
    let mut what = Vec::new();
    for _ in 0..1 + rng.below(3) {
        let len = data.len();
        let start = rng.spot(len);
        let stretch = (1 + rng.below(4_096)).min(len - start);
        match rng.below(6) {
            0 => {
                let flips = 1 + rng.below(24);
                for _ in 0..flips {
                    let i = rng.spot(len);
                    data[i] ^= 1 << rng.below(8);
                }
                what.push(format!("{flips} bits flipped"));
            }
            1 => {
                for byte in &mut data[start..start + stretch] {
                    *byte = rng.next() as u8;
                }
                what.push(format!("{stretch} bytes at {start} overwritten"));
            }
            2 => {
                data[start..start + stretch].fill(0);
                what.push(format!("{stretch} bytes at {start} zeroed"));
            }
            3 => {
                data.truncate(start.max(1));
                what.push(format!("cut short at {}", start.max(1)));
            }
            4 => {
                let copy = data[start..start + stretch].to_vec();
                let at = rng.below(len);
                data.splice(at..at, copy);
                what.push(format!("{stretch} bytes from {start} repeated at {at}"));
            }
            _ => {
                data.drain(start..start + stretch);
                if data.is_empty() {
                    data.push(0);
                }
                what.push(format!("{stretch} bytes at {start} cut out"));
            }
        }
    }
    (data, what.join(", "))
}

/// Reads a (damaged) film the way the app does, as far as the engine is concerned.
fn read_film(path: &Path, rng: &mut Rng) {
    let Ok(mut demuxer) = Demuxer::open(path) else {
        return;
    };
    let streams = demuxer.streams().to_vec();
    let _ = (demuxer.chapters(), demuxer.duration_seconds());
    let mut length_size = vec![0usize; streams.len()];
    for stream in &streams {
        if stream.kind == MediaKind::Video && stream.codec == Codec::Hevc {
            if let Some(sps) = hevc::find_sps(&stream.extradata) {
                let _ = hevc::sps_info(sps);
            }
            length_size[stream.index] =
                hevc::Hvcc::parse(&stream.extradata).map_or(4, |config| config.length_size());
            let _ = demuxer.dolby_vision_enhancement_layer(stream.index);
        }
    }
    let mut decoders: Vec<AudioDecoder> = streams
        .iter()
        .filter(|s| s.kind == MediaKind::Audio)
        .filter_map(|s| AudioDecoder::open(&demuxer, s.index).ok())
        .collect();
    let mut pictures: Option<VideoDecoder> = streams
        .iter()
        .find(|s| s.kind == MediaKind::Video && s.decodable)
        .and_then(|s| VideoDecoder::open(&demuxer, s.index, rng.below(3) == 0).ok());
    let mut planes = (Vec::new(), Vec::new());
    let mut renderers: Vec<(usize, Subtitles)> = streams
        .iter()
        .filter_map(|s| {
            let format = match s.codec {
                Codec::Ass => Format::Ass,
                Codec::Srt => Format::Srt,
                _ => return None,
            };
            let mut renderer = Subtitles::new(format, &s.extradata).ok()?;
            renderer.set_frame_size((1920, 1080), (1920, 1080));
            Some((s.index, renderer))
        })
        .collect();
    let mut captions: Vec<(usize, Captions)> = streams
        .iter()
        .filter(|s| s.kind == MediaKind::Subtitle)
        .filter_map(|s| Some((s.index, Captions::open(&demuxer, s.index).ok()?)))
        .collect();
    let mut lines = Lines::new();
    let mut seeks = 0;
    for count in 0..PACKETS {
        if count > 0 && count % 700 == 0 && seeks < 3 {
            seeks += 1;
            let to = (rng.below(1_000) as f64 / 1_000.0) * demuxer.duration_seconds().max(1.0);
            if demuxer.seek(to).is_err() {
                break;
            }
            decoders.iter_mut().for_each(AudioDecoder::flush);
            pictures.iter_mut().for_each(VideoDecoder::flush);
            captions.iter_mut().for_each(|(_, c)| c.restart());
        }
        let (index, data, millis, length) = match demuxer.read() {
            Ok(Some(packet)) => {
                let base = streams
                    .get(packet.stream_index)
                    .map_or((1, 1000), |s| s.time_base);
                let ms = |t: i64| {
                    t.saturating_mul(1_000).saturating_mul(i64::from(base.0))
                        / i64::from(base.1.max(1))
                };
                (
                    packet.stream_index,
                    packet.data.to_vec(),
                    ms(packet.pts),
                    ms(packet.duration),
                )
            }
            Ok(None) | Err(_) => break,
        };
        if let Some(decoder) = pictures.as_mut().filter(|d| d.stream() == index)
            && decoder.send_current(&demuxer).is_ok()
        {
            read_pictures(decoder, &mut planes);
        }
        let Some(stream) = streams.get(index) else {
            continue;
        };
        match stream.kind {
            MediaKind::Video if stream.codec == Codec::Hevc => {
                for unit in
                    hevc::split_length_prefixed(&data, length_size[index]).unwrap_or_default()
                {
                    if hevc::nal_type(unit) == Some(62) {
                        let _ = tunnel_media::dovi::rpu_info(unit);
                    }
                }
            }
            MediaKind::Audio => {
                if matches!(stream.codec, Codec::Eac3 | Codec::Ac3) {
                    let _ = eac3::describe(&data);
                }
                for decoder in decoders.iter_mut().filter(|d| d.stream() == index) {
                    if decoder.send_current(&demuxer).is_ok() {
                        while let Ok(Some(_frame)) = decoder.receive() {}
                    }
                }
            }
            MediaKind::Subtitle => {
                let _ = tunnel_subtitles::timed_text(&data);
                for (_, track) in captions.iter_mut().filter(|(i, _)| *i == index) {
                    track.add_packet(&data, millis, length, rng.below(4) == 0);
                    let _ = track.render(millis.saturating_add(length / 2));
                    let _ = track.render(millis - rng.below(9_000) as i64);
                }
                let ass = stream.codec == Codec::Ass;
                lines.add_packet(ass, millis, millis.saturating_add(length), &data);
                for (_, renderer) in renderers.iter_mut().filter(|(i, _)| *i == index) {
                    renderer.add_packet(&data, millis, length);
                    let _ = renderer.render(millis.saturating_add(length / 2));
                }
            }
            _ => {}
        }
    }
    if let Some(decoder) = &mut pictures {
        decoder.finish();
        read_pictures(decoder, &mut planes);
    }
    let _ = lines.lines().len();
}

/// Copies every frame there is, as the app does: into planes of just the size it takes, so a
/// frame that isn't what it says would be caught.
fn read_pictures(decoder: &mut VideoDecoder, planes: &mut (Vec<u8>, Vec<u8>)) {
    let mut errors = 0;
    loop {
        match decoder.receive() {
            Ok(Some(frame)) => {
                let bytes = usize::from(frame.bit_depth).div_ceil(8);
                let (across, rows) = match frame.chroma {
                    Chroma::C420 => (frame.width, frame.height / 2),
                    Chroma::C422 => (frame.width, frame.height),
                    Chroma::C444 => (frame.width * 2, frame.height),
                };
                planes.0.resize(frame.width * bytes * frame.height, 0);
                planes.1.resize(across * bytes * rows, 0);
                let _ = decoder.copy(
                    &mut planes.0,
                    frame.width * bytes,
                    &mut planes.1,
                    across * bytes,
                );
            }
            Ok(None) => return,
            Err(_) => {
                errors += 1;
                assert!(errors < 10_000, "a damaged picture is passed over once");
            }
        }
    }
}

/// Reads a (damaged) subtitle file the way the app does: to show, and for Sync to the Speech.
fn read_subtitles(text: &str) {
    let parsed = tunnel_subtitles::parse(text);
    let _ = format!("{parsed:?}").len();
    if let Ok(mut renderer) = Subtitles::from_text(text) {
        renderer.set_frame_size((1920, 1080), (1920, 1080));
        renderer.set_timing(1.001, -0.5);
        for (start, end) in renderer.cue_times().into_iter().take(200) {
            let _ = renderer.render(((start + end) * 500.0) as i64);
        }
    }
    let mut lines = Lines::new();
    lines.add_file(text);
    let _ = lines.lines().len();
    for line in text.lines().take(2_000) {
        let _ = (
            plain_from_ass(line),
            plain_from_srt(line),
            srt_to_ass_text(line),
        );
    }
}

/// Reads `rounds` broken copies of one file: how many were read, and what panicked.
fn break_and_read(name: &str, rounds: usize, seed: u64, folder: &Path) -> (usize, Vec<String>) {
    let mut panics = Vec::new();
    let Some(path) = testdata(name) else {
        return (0, panics);
    };
    let mut original = std::fs::read(&path).expect("the test file");
    if path.extension().is_some_and(|e| e == "ts") {
        original.truncate(4_000_000); // still a whole film, and quicker to write out
    }
    let copy = folder.join(format!("damaged-{}", name.replace('/', "-")));
    for round in 0..rounds {
        let mut rng =
            Rng(seed ^ (round as u64 + 1).wrapping_mul(0x9E37_79B9_7F4A_7C15) ^ name.len() as u64);
        let (broken, what) = damage(&original, &mut rng);
        let outcome = if SUBTITLE_FILES.contains(&name) {
            let text = String::from_utf8_lossy(&broken).into_owned();
            catch_unwind(AssertUnwindSafe(|| read_subtitles(&text)))
        } else {
            std::fs::write(&copy, &broken).expect("writing a broken copy");
            catch_unwind(AssertUnwindSafe(|| read_film(&copy, &mut rng)))
        };
        if let Err(panic) = outcome {
            let message = panic
                .downcast_ref::<String>()
                .cloned()
                .or_else(|| panic.downcast_ref::<&str>().map(|s| s.to_string()))
                .unwrap_or_default();
            panics.push(format!("{name}, round {round} ({what}): {message}"));
        }
    }
    let _ = std::fs::remove_file(&copy);
    eprintln!("{name}: {rounds} broken copies read");
    (rounds, panics)
}

#[test]
fn damaged_files_never_panic() {
    let rounds: usize = std::env::var("TUNNEL_DAMAGE_ROUNDS")
        .ok()
        .and_then(|r| r.parse().ok())
        .unwrap_or(60);
    let seed: u64 = std::env::var("TUNNEL_DAMAGE_SEED")
        .ok()
        .and_then(|s| s.parse().ok())
        .unwrap_or(0x7E57_1DEA);
    let folder = std::env::var("TUNNEL_DAMAGE_DIR").map_or_else(
        |_| std::env::temp_dir().join("tunnel-damaged-films"),
        PathBuf::from,
    );
    std::fs::create_dir_all(&folder).expect("a folder for the broken copies");
    let quiet = std::panic::take_hook();
    std::panic::set_hook(Box::new(|_| {})); // panics are counted and reported below
    // Four films at a time: most of it is writing the broken copies out.
    let names: Vec<&str> = FILMS.iter().chain(&SUBTITLE_FILES).copied().collect();
    let next = AtomicUsize::new(0);
    let results = Mutex::new((0, Vec::new()));
    std::thread::scope(|scope| {
        for _ in 0..4 {
            scope.spawn(|| {
                while let Some(name) = names.get(next.fetch_add(1, Ordering::Relaxed)) {
                    let found = break_and_read(name, rounds, seed, &folder);
                    let mut results = results.lock().expect("no panic holds this");
                    results.0 += found.0;
                    results.1.extend(found.1);
                }
            });
        }
    });
    let (tried, panics) = results.into_inner().expect("no panic holds this");
    std::panic::set_hook(quiet);
    assert!(
        panics.is_empty(),
        "{} of {tried} broken copies panicked:\n{}",
        panics.len(),
        panics.join("\n")
    );
    eprintln!("{tried} broken copies, none panicked");
}
