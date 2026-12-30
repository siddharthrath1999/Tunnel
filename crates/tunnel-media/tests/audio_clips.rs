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

/// FFmpeg's real surround and Atmos files, from `scripts/fetch-audio-samples.sh`.
fn sample(name: &str) -> Option<PathBuf> {
    let path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../testdata/samples/ffmpeg-fate-audio")
        .join(name);
    if path.exists() {
        Some(path)
    } else {
        eprintln!("skipped: {name} not found; run scripts/fetch-audio-samples.sh");
        None
    }
}

#[test]
fn real_truehd_and_dts_files_decode_with_their_layouts() {
    for (name, mask, rate, atmos) in [
        ("atmos.mkv", 0x63F, 48_000, true), // TrueHD Atmos: its 7.1 bed
        ("master_audio_7.1_24bit.mkv", 0xFF, 48_000, false), // DTS-HD MA 7.1 (wide)
        ("dtsx_7.1.4_24bit.mkv", 0x63F, 48_000, false), // DTS:X: its 7.1
        ("x96_xxch_71_24_96_3840.mkv", 0x63F, 96_000, false), // DTS-HD HRA at 96 kHz
    ] {
        let Some(path) = sample(name) else { continue };
        let mut demuxer = Demuxer::open(&path).expect("open");
        let stream = demuxer.streams()[0].index;
        let mut decoder = AudioDecoder::open(&demuxer, stream).expect("decoder");
        let mut seen = None;
        let mut frames = 0;
        while let Some(packet) = demuxer.read().expect("read") {
            if packet.stream_index != stream {
                continue;
            }
            decoder.send_current(&demuxer).expect("send");
            while let Some(frame) = decoder.receive().expect("receive") {
                seen = Some((frame.channel_mask, frame.sample_rate, frame.channels));
                frames += frame.frames;
                assert!(frame.samples.iter().all(|s| s.is_finite()), "{name}");
            }
        }
        let (got_mask, got_rate, channels) = seen.unwrap_or_else(|| panic!("{name}: no audio"));
        assert_eq!((got_mask, got_rate, channels), (mask, rate, 8), "{name}");
        assert!(frames > 1_000, "{name}: decoded {frames} frames");
        assert_eq!(decoder.is_atmos(), atmos, "{name}: Atmos");
    }
}

#[test]
fn dolby_digital_plus_from_mp4_brings_its_dec3_box() {
    let Some(path) = sample("the_great_wall_7.1.mp4") else {
        return;
    };
    let demuxer = Demuxer::open(&path).expect("open");
    let audio = &demuxer.streams()[0];
    // FFmpeg reads the dec3 box FFmpeg 9.0 wrote, but sees only its 5.1 core
    // (or less): the true layout comes from the frame headers (test above).
    assert!(
        audio.extradata.len() >= 5,
        "dec3 kept: {} bytes",
        audio.extradata.len()
    );
}

/// Reads the first packet of a file's first audio stream and describes it.
fn first_eac3_packet(path: &std::path::Path) -> Option<tunnel_media::eac3::Eac3Info> {
    let mut demuxer = Demuxer::open(path).expect("open");
    let stream = demuxer
        .streams()
        .iter()
        .find(|s| s.kind == MediaKind::Audio)?
        .index;
    while let Some(packet) = demuxer.read().expect("read") {
        if packet.stream_index == stream {
            return tunnel_media::eac3::describe(packet.data);
        }
    }
    None
}

#[test]
fn dolby_digital_plus_headers_give_the_true_layout_and_atmos() {
    if let Some(path) = sample("the_great_wall_7.1.mkv") {
        let info = first_eac3_packet(&path).expect("E-AC-3");
        assert_eq!(
            (info.channels, info.channel_mask, info.sample_rate),
            (8, 0x63F, 48_000),
            "7.1"
        );
        assert!(info.atmos, "Dolby Atmos (joint object coding)");
        // Known as soon as the file is open, from every kind of file, and no packet is lost by it.
        for name in ["the_great_wall_7.1.mkv", "the_great_wall_7.1.mp4"] {
            let mut demuxer = Demuxer::open(&sample(name).expect(name)).expect("open");
            let sound = demuxer
                .streams()
                .iter()
                .find(|s| s.kind == MediaKind::Audio);
            let sound = sound.map(|s| (s.channels, s.channel_mask));
            assert_eq!(sound, Some((8, 0x63F)), "{name}");
            let first = demuxer.read().expect("read").expect("a packet");
            assert_eq!(first.pts, 0, "{name} begins with its first packet");
        }
        // dec3: an AC-3 core (bsid 6), 3/2 + LFE, one dependent substream
        // adding Lrs/Rrs (chan_loc bit 1), then the Atmos flag.
        assert_eq!(info.dec3.len(), 8, "dec3 {:02x?}", info.dec3);
        assert_eq!(
            &info.dec3[2..6],
            &[0x0c, 0x0f, 0x02, 0x02],
            "dec3 {:02x?}",
            info.dec3
        );
        assert_eq!(info.dec3[6], 0x01, "flag_ec3_extension_type_a");
        eprintln!("Atmos complexity index {}", info.atmos_complexity);
    }
    if let Some(path) = clip("p4-eac3-51-tones.mkv") {
        let info = first_eac3_packet(&path).expect("E-AC-3");
        assert_eq!((info.channels, info.channel_mask), (6, 0x60F), "5.1 (side)");
        assert!(!info.atmos);
        assert_eq!(info.dec3.len(), 5);
        let demuxer = Demuxer::open(&path).expect("open");
        let sound = demuxer
            .streams()
            .iter()
            .find(|s| s.kind == MediaKind::Audio);
        assert_eq!(sound.map(|s| s.channels), Some(6), "as the file has it");
    }
}
