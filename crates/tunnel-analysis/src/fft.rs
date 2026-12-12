//! A small radix-2 fast Fourier transform: enough for fingerprints (2,048
//! points) and for correlating two hours of speech (about a million).

use std::f64::consts::PI;

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Complex {
    pub re: f64,
    pub im: f64,
}

pub struct Fft {
    n: usize,
    /// e^(-2πik/n) for k below n/2.
    twiddles: Vec<Complex>,
    reversed: Vec<u32>,
}

impl Fft {
    /// `n` must be a power of two, at least 2.
    pub fn new(n: usize) -> Fft {
        assert!(
            n.is_power_of_two() && n >= 2,
            "FFT size must be a power of two"
        );
        let bits = n.trailing_zeros();
        let reversed = (0..n as u32)
            .map(|i| i.reverse_bits() >> (32 - bits))
            .collect();
        let twiddles = (0..n / 2)
            .map(|k| {
                let angle = -2.0 * PI * k as f64 / n as f64;
                Complex {
                    re: angle.cos(),
                    im: angle.sin(),
                }
            })
            .collect();
        Fft {
            n,
            twiddles,
            reversed,
        }
    }

    pub fn len(&self) -> usize {
        self.n
    }

    pub fn is_empty(&self) -> bool {
        false
    }

    /// Transforms `data` in place. The inverse isn't scaled: divide by `len()`.
    pub fn run(&self, data: &mut [Complex], inverse: bool) {
        assert_eq!(data.len(), self.n);
        for i in 0..self.n {
            let j = self.reversed[i] as usize;
            if i < j {
                data.swap(i, j);
            }
        }
        let mut size = 2;
        while size <= self.n {
            let half = size / 2;
            let step = self.n / size;
            for block in data.chunks_exact_mut(size) {
                let (low, high) = block.split_at_mut(half);
                for (k, (a, b)) in low.iter_mut().zip(high.iter_mut()).enumerate() {
                    let w = self.twiddles[k * step];
                    let w_im = if inverse { -w.im } else { w.im };
                    let t = Complex {
                        re: b.re * w.re - b.im * w_im,
                        im: b.re * w_im + b.im * w.re,
                    };
                    *b = Complex {
                        re: a.re - t.re,
                        im: a.im - t.im,
                    };
                    *a = Complex {
                        re: a.re + t.re,
                        im: a.im + t.im,
                    };
                }
            }
            size *= 2;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn matches_a_direct_transform_and_inverts() {
        let n = 64;
        let input: Vec<Complex> = (0..n)
            .map(|i| Complex {
                re: (i as f64 * 0.3).sin() + 0.1 * i as f64,
                im: (i % 5) as f64,
            })
            .collect();
        let mut fast = input.clone();
        let fft = Fft::new(n);
        fft.run(&mut fast, false);
        for (k, value) in fast.iter().enumerate() {
            let mut direct = Complex::default();
            for (t, x) in input.iter().enumerate() {
                let angle = -2.0 * PI * (k * t) as f64 / n as f64;
                direct.re += x.re * angle.cos() - x.im * angle.sin();
                direct.im += x.re * angle.sin() + x.im * angle.cos();
            }
            assert!((direct.re - value.re).abs() < 1e-9 && (direct.im - value.im).abs() < 1e-9);
        }
        fft.run(&mut fast, true);
        for (x, y) in input.iter().zip(&fast) {
            assert!((x.re - y.re / n as f64).abs() < 1e-9 && (x.im - y.im / n as f64).abs() < 1e-9);
        }
    }
}
