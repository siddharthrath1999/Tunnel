//! Decodes a film's picture as the app would, and says how it went: frames, their times, the
//! layout, and the speed. `cargo run --release -p tunnel-media --example decode -- FILM...`
//! With `--raw FILM` the frames themselves go to standard output instead (NV12, P010 and their
//! kin), to compare with `ffmpeg -i FILM -f rawvideo -pix_fmt nv12 -`.

use std::io::Write;
use std::time::Instant;

use tunnel_media::video::{Chroma, VideoDecoder};
use tunnel_media::{Demuxer, MediaKind};

fn main() {
    let mut out = std::io::BufWriter::new(std::io::stdout().lock());
    let raw = std::env::args().any(|a| a == "--raw");
    for path in std::env::args().skip(1).filter(|a| a != "--raw") {
        let name = path.rsplit('/').next().unwrap_or(&path).to_owned();
        let mut film = match Demuxer::open(path.as_ref()) {
            Ok(film) => film,
            Err(error) => {
                say(raw, format!("{name}: {error}"));
                continue;
            }
        };
        let Some(info) = film.streams().iter().find(|s| s.kind == MediaKind::Video) else {
            say(raw, format!("{name}: no picture"));
            continue;
        };
        let (index, base, codec) = (info.index, info.time_base, info.codec_name.clone());
        let rate = f64::from(info.frame_rate.0) / f64::from(info.frame_rate.1.max(1));
        let mut decoder = match VideoDecoder::open(&film, index, false) {
            Ok(decoder) => decoder,
            Err(error) => {
                say(raw, format!("{name}: {codec}: {error}"));
                continue;
            }
        };
        let started = Instant::now();
        let (mut times, mut errors, mut last) = (Vec::new(), 0, None);
        let (mut luma, mut chroma) = (Vec::new(), Vec::new());
        let mut more = true;
        while more {
            match film.read() {
                Ok(Some(packet)) if packet.stream_index != index => continue,
                Ok(Some(_)) => decoder.send_current(&film).expect("a packet"),
                _ => {
                    decoder.finish();
                    more = false;
                }
            }
            loop {
                match decoder.receive() {
                    Ok(Some(frame)) => {
                        let stride = frame.width * 4;
                        luma.resize(stride * frame.height, 0);
                        chroma.resize(stride * frame.height, 0);
                        decoder
                            .copy(&mut luma, stride, &mut chroma, stride)
                            .expect("a copy");
                        if raw {
                            let across = frame.width * usize::from(frame.bit_depth).div_ceil(8);
                            for row in luma.chunks(stride).take(frame.height) {
                                out.write_all(&row[..across]).expect("standard output");
                            }
                            let (rows, across) = match frame.chroma {
                                Chroma::C420 => (frame.height / 2, across),
                                Chroma::C422 => (frame.height, across),
                                Chroma::C444 => (frame.height, across * 2),
                            };
                            for row in chroma.chunks(stride).take(rows) {
                                out.write_all(&row[..across]).expect("standard output");
                            }
                        }
                        times.push(frame.pts as f64 * f64::from(base.0) / f64::from(base.1));
                        last = Some(frame);
                    }
                    Ok(None) => break,
                    Err(_) => errors += 1,
                }
            }
        }
        let took = started.elapsed().as_secs_f64();
        let steps: Vec<f64> = times.windows(2).map(|w| w[1] - w[0]).collect();
        let longest = steps.iter().copied().fold(f64::MIN, f64::max);
        let shortest = steps.iter().copied().fold(f64::MAX, f64::min);
        let Some(frame) = last else {
            say(raw, format!("{name}: {codec}: no frames ({errors} errors)"));
            continue;
        };
        say(
            raw,
            format!(
                "{name}: {codec} {}x{} {:?} {} bit{} shape {:?} colours {}/{}/{}: {} frames of {:.0} s, {:.3} to {:.3} s, steps {:.3}-{:.3} s, {} errors, {:.0} fps ({:.0}x)",
                frame.width,
                frame.height,
                frame.chroma,
                frame.bit_depth,
                if frame.full_range { " full" } else { "" },
                frame.sample_aspect_ratio,
                frame.color_primaries,
                frame.color_transfer,
                frame.color_matrix,
                times.len(),
                film.duration_seconds(),
                times[0],
                times[times.len() - 1],
                shortest,
                longest,
                errors,
                times.len() as f64 / took,
                times.len() as f64 / took / rate.max(1.0),
            ),
        );
    }
}

/// Where the report goes: beside the frames, not among them.
fn say(raw: bool, text: String) {
    if raw {
        eprintln!("{text}");
    } else {
        println!("{text}");
    }
}
