//! Audio fingerprints for finding the stretches episodes share.
//!
//! One 32-bit value per 50 ms of mono 8 kHz audio. Bit m says whether the
//! energy difference between frequency bands m and m+1 grew since the previous
//! frame: the energy-difference fingerprint published by Haitsma and Kalker
//! ("A Highly Robust Audio Fingerprinting System", ISMIR 2002), with Tunnel's
//! own bands and timing. The same sound gives nearly the same bits however it
//! was encoded; unrelated sounds differ in about half of them.

use crate::fft::{Complex, Fft};
use std::f64::consts::PI;

pub const RATE: u32 = 8_000;
/// 50 ms between prints.
pub const HOP: usize = 400;
/// Each print looks at 256 ms, so prints overlap and survive small time shifts.
pub const FRAME: usize = 2_048;
pub const SECONDS_PER_PRINT: f64 = HOP as f64 / RATE as f64;
const BANDS: usize = 33;
const LOW_HZ: f64 = 250.0;
const HIGH_HZ: f64 = 3_500.0;
/// Quieter than -60 dBFS counts as silence, which mustn't match other silence.
const QUIET_RMS: f64 = 0.001;

/// Fingerprints `samples` (mono, 8 kHz). Print n covers the 256 ms from
/// n × 50 ms. `salt` keeps one file's silences from matching another's.
pub fn fingerprint(samples: &[f32], salt: u32) -> Vec<u32> {
    if samples.len() < FRAME {
        return Vec::new();
    }
    let fft = Fft::new(FRAME);
    let window: Vec<f64> = (0..FRAME)
        .map(|i| 0.5 - 0.5 * (2.0 * PI * i as f64 / FRAME as f64).cos())
        .collect();
    let bin_hz = RATE as f64 / FRAME as f64;
    let edges: Vec<usize> = (0..=BANDS)
        .map(|b| {
            (LOW_HZ * (HIGH_HZ / LOW_HZ).powf(b as f64 / BANDS as f64) / bin_hz).round() as usize
        })
        .collect();
    let count = (samples.len() - FRAME) / HOP + 1;
    let mut prints = Vec::with_capacity(count);
    let mut buffer = vec![Complex::default(); FRAME];
    let mut previous = [0.0f64; BANDS];
    for n in 0..count {
        let frame = &samples[n * HOP..n * HOP + FRAME];
        let mut power = 0.0;
        for ((slot, &sample), w) in buffer.iter_mut().zip(frame).zip(&window) {
            let v = f64::from(sample);
            power += v * v;
            *slot = Complex { re: v * w, im: 0.0 };
        }
        fft.run(&mut buffer, false);
        let mut bands = [0.0f64; BANDS];
        for (b, band) in bands.iter_mut().enumerate() {
            let end = edges[b + 1].max(edges[b] + 1);
            *band = buffer[edges[b]..end]
                .iter()
                .map(|c| c.re * c.re + c.im * c.im)
                .sum();
        }
        let quiet = (power / FRAME as f64).sqrt() < QUIET_RMS;
        let print = if quiet || n == 0 {
            scramble(n as u32 ^ salt.rotate_left(16))
        } else {
            (0..32).fold(0u32, |bits, m| {
                let grew = (bands[m] - bands[m + 1]) - (previous[m] - previous[m + 1]) > 0.0;
                bits | (u32::from(grew) << m)
            })
        };
        previous = bands;
        prints.push(print);
    }
    prints
}

/// An integer hash: bits no other file's silence will share.
fn scramble(x: u32) -> u32 {
    let mut z = x.wrapping_add(0x9E37_79B9);
    z = (z ^ (z >> 16)).wrapping_mul(0x85EB_CA6B);
    z = (z ^ (z >> 13)).wrapping_mul(0xC2B2_AE35);
    z ^ (z >> 16)
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;

    /// A tune-like test signal: notes with harmonics, set by `seed`.
    pub fn tune(seconds: f64, seed: u64) -> Vec<f32> {
        let mut state = seed.wrapping_mul(6_364_136_223_846_793_005).wrapping_add(1);
        let mut next = move || {
            state = state
                .wrapping_mul(6_364_136_223_846_793_005)
                .wrapping_add(1_442_695_040_888_963_407);
            (state >> 33) as f64 / (1u64 << 31) as f64
        };
        let rate = f64::from(RATE);
        let mut out = Vec::new();
        while (out.len() as f64) < seconds * rate {
            let freq = 220.0 * 2f64.powf((next() * 24.0).floor() / 12.0);
            let length = (0.15 + next() * 0.35) * rate;
            for i in 0..length as usize {
                let t = i as f64 / rate;
                let envelope = (1.0 - i as f64 / length).powf(0.5);
                let v = (2.0 * PI * freq * t).sin()
                    + 0.5 * (4.0 * PI * freq * t).sin()
                    + 0.25 * (6.0 * PI * freq * t).sin();
                out.push((0.2 * envelope * v) as f32);
            }
        }
        out.truncate((seconds * rate) as usize);
        out
    }

    #[test]
    fn same_sound_same_bits_other_sound_other_bits() {
        let a = tune(10.0, 1);
        // The same tune, quieter, with a little noise and shifted by 12.5 ms.
        let mut noise = 12_345u32;
        let b: Vec<f32> = std::iter::repeat_n(0.0, 100)
            .chain(a.iter().map(|&s| {
                noise = noise.wrapping_mul(1_103_515_245).wrapping_add(12_345);
                0.7 * s + ((noise >> 16) as f32 / 65_536.0 - 0.5) * 0.004
            }))
            .collect();
        let c = tune(10.0, 2);
        let (pa, pb, pc) = (fingerprint(&a, 1), fingerprint(&b, 2), fingerprint(&c, 3));
        let mean = |x: &[u32], y: &[u32]| {
            x.iter()
                .zip(y)
                .skip(1)
                .map(|(p, q)| (p ^ q).count_ones())
                .sum::<u32>() as f64
                / (x.len().min(y.len()) - 1) as f64
        };
        assert!(
            mean(&pa, &pb) < 8.0,
            "same tune differs in {} bits",
            mean(&pa, &pb)
        );
        assert!(
            mean(&pa, &pc) > 13.0,
            "different tunes differ in only {} bits",
            mean(&pa, &pc)
        );
    }

    #[test]
    fn silence_does_not_match_silence() {
        let silence = vec![0.0f32; 8_000 * 5];
        let (a, b) = (fingerprint(&silence, 1), fingerprint(&silence, 2));
        let mean = a
            .iter()
            .zip(&b)
            .map(|(p, q)| (p ^ q).count_ones())
            .sum::<u32>() as f64
            / a.len() as f64;
        assert!(mean > 12.0);
    }
}
