//! Decodes the tone clips from `scripts/make-audio-clips.sh` and checks every
//! channel lands where its position says: each speaker plays its own
//! frequency, so the strongest frequency in a channel names its position.
//! Skipped (with a note) when the clips haven't been made.

use std::path::PathBuf;

use tunnel_media::audio::AudioDecoder;
use tunnel_media::{Demuxer, MediaKind};

/// Channel bit (FFmpeg/WAVE) and the frequency the clips give it.
const TONES: [(u64, f64); 8] = [
    (0x1, 300.0),    // front left
    (0x2, 400.0),    // front right
    (0x4, 500.0),    // centre
    (0x8, 60.0),     // LFE
    (0x10, 700.0),   // back left
    (0x20, 800.0),   // back right
    (0x200, 900.0),  // side left
    (0x400, 1000.0), // side right
];

fn clip(name: &str) -> Option<PathBuf> {
    let path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../testdata")
        .join(name);
    if path.exists() {
        Some(path)
    } else {
        eprintln!("skipped: {name} not found; run scripts/make-audio-clips.sh");
        None
    }
}

/// The power of one frequency in a signal (Goertzel).
fn power(samples: &[f32], rate: f64, hz: f64) -> f64 {
    let w = 2.0 * std::f64::consts::PI * hz / rate;
    let (mut s1, mut s2) = (0.0, 0.0);
    for &x in samples {
        let s = f64::from(x) + 2.0 * w.cos() * s1 - s2;
        s2 = s1;
        s1 = s;
    }
    s1 * s1 + s2 * s2 - 2.0 * w.cos() * s1 * s2
}

/// Decodes a second of a clip; returns each channel's samples, the channel
/// mask and the sample rate.
fn decode_second(name: &str) -> Option<(Vec<Vec<f32>>, u64, f64)> {
    let mut demuxer = Demuxer::open(&clip(name)?).expect("open");
    let stream = demuxer
        .streams()
        .iter()
        .find(|s| s.kind == MediaKind::Audio)
        .expect("audio")
        .index;
    let mut decoder = AudioDecoder::open(&demuxer, stream).expect("decoder");
    let (mut channels, mut mask, mut rate) = (Vec::<Vec<f32>>::new(), 0, 0.0);
    'reading: while let Some(packet) = demuxer.read().expect("read") {
        if packet.stream_index != stream {
            continue;
        }
        decoder.send_current(&demuxer).expect("send");
        while let Some(frame) = decoder.receive().expect("receive") {
            if channels.is_empty() {
                channels = vec![Vec::new(); frame.channels];
                mask = frame.channel_mask;
                rate = f64::from(frame.sample_rate);
            }
            for (i, sample) in frame.samples.iter().enumerate() {
                channels[i % frame.channels].push(*sample);
            }
            if channels[0].len() >= 48_000 + 4_800 {
                break 'reading;
            }
        }
    }
    assert!(!decoder.is_atmos(), "{name}: not Atmos");
    Some((channels, mask, rate))
}

#[test]
fn every_channel_is_where_its_position_says() {
    for (name, layout) in [
        ("p4-pcm-71-tones.mkv", 0x63F),
        ("p4-flac-71-tones.mkv", 0x63F),
        ("p4-opus-71-tones.mkv", 0x63F),
        ("p4-truehd-51-tones.mkv", 0x60F),
        ("p4-dts-51-tones.mkv", 0x60F),
    ] {
        let Some((channels, mask, rate)) = decode_second(name) else {
            continue;
        };
        assert_eq!(mask, layout, "{name}: channel mask");
        assert_eq!(rate, 48_000.0, "{name}");
        // The bits of the mask, lowest first, are the channels in order.
        let bits: Vec<u64> = (0..64)
            .map(|b| 1u64 << b)
            .filter(|b| mask & b != 0)
            .collect();
        assert_eq!(bits.len(), channels.len(), "{name}");
        for (samples, bit) in channels.iter().zip(&bits) {
            // Skip the first 0.1 s, where codecs settle.
            let window = &samples[4_800..4_800 + 48_000];
            let strongest = TONES
                .iter()
                .max_by(|a, b| power(window, rate, a.1).total_cmp(&power(window, rate, b.1)))
                .unwrap();
            assert_eq!(
                strongest.0, *bit,
                "{name}: channel {bit:#x} plays {} Hz",
                strongest.1
            );
        }
    }
}
