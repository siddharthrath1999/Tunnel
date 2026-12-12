//! Finding speech: one yes-or-no per 10 ms of mono 16 kHz audio, the "speech
//! mask" ffsubsync aligns subtitles against. Tunnel's detector looks at the
//! energy where voices carry (300-3,400 Hz) against a noise floor measured
//! every 30 s, then closes short gaps and drops blips.

pub const RATE: u32 = 16_000;
/// 10 ms.
pub const FRAME: usize = 160;
pub const SECONDS_PER_FRAME: f64 = FRAME as f64 / RATE as f64;
/// 30 s blocks for the noise floor.
const BLOCK: usize = 3_000;

/// Takes audio in pieces of any size; `finish` gives the mask.
pub struct SpeechDetector {
    high_pass: Biquad,
    low_pass: Biquad,
    energy: f64,
    filled: usize,
    /// Band energy per 10 ms, in dB.
    levels: Vec<f32>,
}

impl Default for SpeechDetector {
    fn default() -> Self {
        Self::new()
    }
}

impl SpeechDetector {
    pub fn new() -> Self {
        SpeechDetector {
            high_pass: Biquad::high_pass(300.0, f64::from(RATE)),
            low_pass: Biquad::low_pass(3_400.0, f64::from(RATE)),
            energy: 0.0,
            filled: 0,
            levels: Vec::new(),
        }
    }

    /// 10 ms frames seen so far.
    pub fn frames(&self) -> usize {
        self.levels.len()
    }

    pub fn push(&mut self, samples: &[f32]) {
        for &sample in samples {
            let y = self.low_pass.run(self.high_pass.run(f64::from(sample)));
            self.energy += y * y;
            self.filled += 1;
            if self.filled == FRAME {
                self.levels
                    .push((10.0 * (self.energy / FRAME as f64 + 1e-12).log10()) as f32);
                self.energy = 0.0;
                self.filled = 0;
            }
        }
    }

    /// 1 where someone is speaking, per 10 ms.
    pub fn finish(&self) -> Vec<u8> {
        let mut mask = vec![0u8; self.levels.len()];
        for (b, block) in self.levels.chunks(BLOCK).enumerate() {
            let mut sorted = block.to_vec();
            sorted.sort_by(f32::total_cmp);
            let floor = sorted[sorted.len() / 5];
            let loud = sorted[sorted.len() * 95 / 100];
            let threshold = floor + 10f32.max((loud - floor) * 0.35);
            for (i, &level) in block.iter().enumerate() {
                mask[b * BLOCK + i] = u8::from(level > threshold && level > -60.0);
            }
        }
        fill_runs(&mut mask, 0, 15); // gaps under 150 ms
        fill_runs(&mut mask, 1, 8); // blips under 80 ms
        mask
    }
}

/// Turns runs of `value` shorter than `shorter_than` into the other value.
fn fill_runs(mask: &mut [u8], value: u8, shorter_than: usize) {
    let mut i = 0;
    while i < mask.len() {
        if mask[i] != value {
            i += 1;
            continue;
        }
        let start = i;
        while i < mask.len() && mask[i] == value {
            i += 1;
        }
        let inside = start > 0 && i < mask.len();
        if inside && i - start < shorter_than {
            mask[start..i].fill(1 - value);
        }
    }
}

/// A second-order filter (Robert Bristow-Johnson's cookbook formulas).
struct Biquad {
    b0: f64,
    b1: f64,
    b2: f64,
    a1: f64,
    a2: f64,
    z1: f64,
    z2: f64,
}

impl Biquad {
    fn new(b: [f64; 3], a: [f64; 3]) -> Self {
        Biquad {
            b0: b[0] / a[0],
            b1: b[1] / a[0],
            b2: b[2] / a[0],
            a1: a[1] / a[0],
            a2: a[2] / a[0],
            z1: 0.0,
            z2: 0.0,
        }
    }

    fn low_pass(hz: f64, rate: f64) -> Self {
        let (cos, alpha) = Self::shape(hz, rate);
        Self::new(
            [(1.0 - cos) / 2.0, 1.0 - cos, (1.0 - cos) / 2.0],
            [1.0 + alpha, -2.0 * cos, 1.0 - alpha],
        )
    }

    fn high_pass(hz: f64, rate: f64) -> Self {
        let (cos, alpha) = Self::shape(hz, rate);
        Self::new(
            [(1.0 + cos) / 2.0, -(1.0 + cos), (1.0 + cos) / 2.0],
            [1.0 + alpha, -2.0 * cos, 1.0 - alpha],
        )
    }

    fn shape(hz: f64, rate: f64) -> (f64, f64) {
        let w = 2.0 * std::f64::consts::PI * hz / rate;
        (w.cos(), w.sin() / (2.0 * std::f64::consts::FRAC_1_SQRT_2))
    }

    fn run(&mut self, x: f64) -> f64 {
        let y = self.b0 * x + self.z1;
        self.z1 = self.b1 * x - self.a1 * y + self.z2;
        self.z2 = self.b2 * x - self.a2 * y;
        y
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn marks_the_loud_voice_band_and_not_the_quiet_hum() {
        // 2 s of faint hum, 1 s of a "voice" (a 700 Hz tone wobbling in level), 2 s of hum.
        let rate = f64::from(RATE);
        let samples: Vec<f32> = (0..(5.0 * rate) as usize)
            .map(|i| {
                let t = i as f64 / rate;
                let hum = 0.002 * (2.0 * std::f64::consts::PI * 120.0 * t).sin();
                let voice = if (2.0..3.0).contains(&t) {
                    0.3 * (2.0 * std::f64::consts::PI * 700.0 * t).sin()
                        * (0.6 + 0.4 * (2.0 * std::f64::consts::PI * 4.0 * t).sin())
                } else {
                    0.0
                };
                (hum + voice) as f32
            })
            .collect();
        let mut detector = SpeechDetector::new();
        for piece in samples.chunks(1_000) {
            detector.push(piece);
        }
        let mask = detector.finish();
        assert_eq!(mask.len(), 500);
        let speech: usize = mask.iter().map(|&m| m as usize).sum();
        assert!((90..=110).contains(&speech), "speech frames: {speech}");
        assert!(mask[150..190].iter().all(|&m| m == 0) && mask[210..290].iter().all(|&m| m == 1));
    }
}
