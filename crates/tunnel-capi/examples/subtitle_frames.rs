//! Renders a file's first text subtitle track at the given times into TGA
//! images (1920x1080, over mid grey), for checking fonts and layout by eye.
//!   cargo run --release -p tunnel-capi --example subtitle_frames -- <file> <out-prefix> <seconds>...
//! Set TUNNEL_LIBASS_LOG=4 to see libass's font choices.

use std::fs;
use std::path::Path;

use tunnel_media::{Codec, Demuxer, MediaKind};
use tunnel_subtitles::{Format, Subtitles};

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let [_, file, prefix, times @ ..] = args.as_slice() else {
        eprintln!("usage: subtitle_frames <file> <out-prefix> <seconds>...");
        std::process::exit(2);
    };
    let mut demuxer = Demuxer::open(Path::new(file)).expect("open");
    let track = demuxer
        .streams()
        .iter()
        .find(|s| s.kind == MediaKind::Subtitle && matches!(s.codec, Codec::Ass | Codec::Srt))
        .expect("a text subtitle track")
        .clone();
    let format = if track.codec == Codec::Ass {
        Format::Ass
    } else {
        Format::Srt
    };
    let mut subs = Subtitles::new(format, &track.extradata).expect("renderer");
    let (width, height) = (1920u32, 1080u32);
    subs.set_frame_size((width, height), (width, height));
    let (num, den) = track.time_base;
    let ms = |t: i64| t * 1000 * num as i64 / den as i64;
    while let Some(p) = demuxer.read().expect("read") {
        if p.stream_index == track.index {
            subs.add_packet(p.data, ms(p.pts), ms(p.duration));
        }
    }
    if times.first().map(String::as_str) == Some("--bench") {
        // Renders 20 s at 60 renders a second, like a display link at 1280x720.
        subs.set_frame_size((1280, 720), (1920, 1080));
        let (mut changed, mut unchanged) = (std::time::Duration::ZERO, std::time::Duration::ZERO);
        let mut changes = 0;
        for step in 0..1200 {
            let started = std::time::Instant::now();
            let r = subs.render(step * 1000 / 60);
            if r.changed {
                changes += 1;
                changed += started.elapsed();
            } else {
                unchanged += started.elapsed();
            }
        }
        println!(
            "{changes} changed renders: {:.2} ms each; {} unchanged: {:.3} ms each; total {:.0} ms for 20 s",
            changed.as_secs_f64() * 1000.0 / changes.max(1) as f64,
            1200 - changes,
            unchanged.as_secs_f64() * 1000.0 / (1200 - changes).max(1) as f64,
            (changed + unchanged).as_secs_f64() * 1000.0
        );
        return;
    }
    for time in times {
        let seconds: f64 = time.parse().expect("seconds");
        let mut canvas = vec![128u8; (width * height * 4) as usize];
        if let Some(b) = subs.render((seconds * 1000.0) as i64).bitmap {
            for row in 0..b.height {
                for col in 0..b.width {
                    let (x, y) = (b.x + col as i32, b.y + row as i32);
                    if x < 0 || y < 0 || x >= width as i32 || y >= height as i32 {
                        continue;
                    }
                    let s = ((row * b.width + col) * 4) as usize;
                    let d = ((y as u32 * width + x as u32) * 4) as usize;
                    let a = b.pixels[s + 3] as u32;
                    for c in 0..3 {
                        canvas[d + c] =
                            (b.pixels[s + c] as u32 + canvas[d + c] as u32 * (255 - a) / 255) as u8;
                    }
                }
            }
        }
        for px in canvas.as_chunks_mut::<4>().0 {
            px[3] = 255;
        }
        // Uncompressed 32-bit TGA, rows top to bottom.
        let mut tga = vec![0u8; 18];
        tga[2] = 2;
        tga[12..14].copy_from_slice(&(width as u16).to_le_bytes());
        tga[14..16].copy_from_slice(&(height as u16).to_le_bytes());
        tga[16] = 32;
        tga[17] = 0x28; // top-left origin, 8 alpha bits
        tga.extend_from_slice(&canvas);
        let out = format!("{prefix}-{time}.tga");
        fs::write(&out, tga).expect("write");
        println!("{out}");
    }
}
