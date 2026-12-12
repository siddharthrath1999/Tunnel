//! Lining a downloaded subtitle up with the soundtrack, the method ffsubsync
//! publishes: turn the subtitle into the same 10 ms speech mask as the audio,
//! try the usual frame-rate ratios (a subtitle timed for a 25 fps release
//! drifts against a 23.976 fps one), and find the best offset for each by
//! cross-correlation, done with FFTs.

use crate::fft::{Complex, Fft};
use crate::speech::SECONDS_PER_FRAME;

/// True time = time in the subtitle file × scale + offset.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Alignment {
    pub scale: f64,
    /// Seconds.
    pub offset: f64,
    /// Correlation of the two masks at the best fit (-1 to 1).
    pub score: f64,
    /// The best score any other ratio reached: how clear the choice was.
    pub runner_up: f64,
}

const RATIOS: [f64; 7] = [
    1.0,
    25.0 / 23.976,
    23.976 / 25.0,
    24.0 / 23.976,
    23.976 / 24.0,
    25.0 / 24.0,
    24.0 / 25.0,
];

/// Finds the scale and offset (at most `max_offset` seconds either way) that
/// best line `cues` (start and end, in the subtitle file's seconds) up with
/// the `speech` mask.
pub fn align(speech: &[u8], cues: &[(f64, f64)], max_offset: f64) -> Alignment {
    let frames = speech.len();
    let lag = (max_offset / SECONDS_PER_FRAME).ceil() as usize;
    let n = (frames + lag + 1).next_power_of_two();
    let fft = Fft::new(n);
    let (audio_mean, audio_norm) = mean_and_norm(speech.iter().map(|&s| f64::from(s)), frames);
    let mut audio: Vec<Complex> = speech
        .iter()
        .map(|&s| Complex {
            re: f64::from(s) - audio_mean,
            im: 0.0,
        })
        .collect();
    audio.resize(n, Complex::default());
    fft.run(&mut audio, false);

    let mut results: Vec<(f64, isize, f64)> = Vec::new();
    let mut subtitle = vec![Complex::default(); n];
    for scale in RATIOS {
        let mask = cue_mask(cues, scale, frames);
        let (mask_mean, mask_norm) = mean_and_norm(mask.iter().map(|&s| f64::from(s)), frames);
        if mask_norm == 0.0 || audio_norm == 0.0 {
            continue;
        }
        for (slot, &m) in subtitle
            .iter_mut()
            .zip(mask.iter().chain(std::iter::repeat(&0)))
        {
            *slot = Complex {
                re: f64::from(m) - mask_mean,
                im: 0.0,
            };
        }
        subtitle[frames..].fill(Complex::default());
        fft.run(&mut subtitle, false);
        for (s, a) in subtitle.iter_mut().zip(&audio) {
            // a × conj(s): the inverse gives sum over k of audio[k + d] × subtitle[k].
            *s = Complex {
                re: a.re * s.re + a.im * s.im,
                im: a.im * s.re - a.re * s.im,
            };
        }
        fft.run(&mut subtitle, true);
        let lags = (0..=lag as isize).chain(-(lag as isize)..0);
        let (best_lag, best) = lags
            .map(|d| {
                (
                    d,
                    subtitle[if d >= 0 {
                        d as usize
                    } else {
                        (n as isize + d) as usize
                    }]
                    .re,
                )
            })
            .fold((0, f64::MIN), |acc, x| if x.1 > acc.1 { x } else { acc });
        results.push((scale, best_lag, best / n as f64 / (audio_norm * mask_norm)));
    }
    let Some(&(scale, best_lag, score)) = results.iter().max_by(|x, y| x.2.total_cmp(&y.2)) else {
        return Alignment {
            scale: 1.0,
            offset: 0.0,
            score: 0.0,
            runner_up: 0.0,
        };
    };
    let runner_up = results
        .iter()
        .filter(|r| r.0 != scale)
        .map(|r| r.2)
        .fold(f64::MIN, f64::max);
    Alignment {
        scale,
        offset: best_lag as f64 * SECONDS_PER_FRAME,
        score,
        runner_up,
    }
}

/// The subtitle as a 10 ms mask of `frames` frames, its times multiplied by `scale`.
fn cue_mask(cues: &[(f64, f64)], scale: f64, frames: usize) -> Vec<u8> {
    let mut mask = vec![0u8; frames];
    for &(start, end) in cues {
        let first = ((start * scale / SECONDS_PER_FRAME).round().max(0.0) as usize).min(frames);
        let last = ((end * scale / SECONDS_PER_FRAME).round().max(0.0) as usize).min(frames);
        mask[first..last.max(first)].fill(1);
    }
    mask
}

fn mean_and_norm(values: impl Iterator<Item = f64> + Clone, count: usize) -> (f64, f64) {
    if count == 0 {
        return (0.0, 0.0);
    }
    let mean = values.clone().sum::<f64>() / count as f64;
    let norm = values.map(|v| (v - mean) * (v - mean)).sum::<f64>().sqrt();
    (mean, norm)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Speech in irregular bursts, and cues that match it exactly.
    fn soundtrack(seconds: f64) -> (Vec<u8>, Vec<(f64, f64)>) {
        let mut state = 7u64;
        let mut next = move || {
            state = state
                .wrapping_mul(6_364_136_223_846_793_005)
                .wrapping_add(1_442_695_040_888_963_407);
            (state >> 33) as f64 / (1u64 << 31) as f64
        };
        let mut cues = Vec::new();
        let mut t = 2.0;
        while t < seconds - 10.0 {
            let length = 0.8 + next() * 3.5;
            cues.push((t, t + length));
            t += length + 0.3 + next() * if next() < 0.1 { 40.0 } else { 4.0 };
        }
        let mask = cue_mask(&cues, 1.0, (seconds / SECONDS_PER_FRAME) as usize);
        (mask, cues)
    }

    #[test]
    fn finds_an_offset() {
        let (speech, cues) = soundtrack(1_800.0);
        let shifted: Vec<(f64, f64)> = cues.iter().map(|&(s, e)| (s - 7.3, e - 7.3)).collect();
        let a = align(&speech, &shifted, 60.0);
        assert_eq!(a.scale, 1.0);
        assert!((a.offset - 7.3).abs() < 0.02, "offset {}", a.offset);
    }

    #[test]
    fn finds_a_frame_rate_drift_and_offset() {
        let (speech, cues) = soundtrack(3_600.0);
        // Timed for a 25 fps release: everything runs 4% early, plus 2.5 s.
        let pal: Vec<(f64, f64)> = cues
            .iter()
            .map(|&(s, e)| ((s - 2.5) * 23.976 / 25.0, (e - 2.5) * 23.976 / 25.0))
            .collect();
        let a = align(&speech, &pal, 60.0);
        assert!((a.scale - 25.0 / 23.976).abs() < 1e-9, "scale {}", a.scale);
        assert!((a.offset - 2.5).abs() < 0.05, "offset {}", a.offset);
        assert!(a.score > a.runner_up + 0.2);
    }
}
