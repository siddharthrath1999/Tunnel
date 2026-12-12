//! Finding the stretch of sound a season's episodes share: the intro when
//! searching their openings, the credits when searching their endings.
//!
//! The method is the one Plex and Jellyfin's Intro Skipper describe: compare
//! the fingerprints of episodes from one season and keep the longest stretch
//! they have in common, between 15 seconds and 2 minutes long.

/// A stretch two fingerprints share, in prints.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Shared {
    pub a_start: usize,
    pub b_start: usize,
    pub length: usize,
    /// Mean differing bits over the matched prints (of 32).
    pub distance: f32,
}

/// Over half a second, prints of the same sound differ in fewer bits than this
/// on average; unrelated sounds differ in about 16 of 32, and averaging makes a
/// chance match vanishingly rare.
const MATCH_MEAN: f64 = 11.0;
/// Half a second, in prints.
const WINDOW: usize = 10;
/// Unmatched prints allowed inside a stretch (a glitch, a door slam): 0.5 s.
const GAP: usize = 10;
/// Each episode is compared with the next few.
const PARTNERS: usize = 3;

/// The longest stretch `a` and `b` share, if any is at least `min_length` prints.
pub fn longest_shared(a: &[u32], b: &[u32], min_length: usize) -> Option<Shared> {
    let (na, nb) = (a.len() as isize, b.len() as isize);
    let mut best: Option<Shared> = None;
    let mut sums: Vec<u32> = Vec::with_capacity(a.len().min(b.len()) + 1);
    for offset in -(na - 1)..nb {
        // b index = a index + offset; diagonal position k is a index first + k.
        let first = (-offset).max(0);
        let last = na.min(nb - offset);
        if last - first < min_length as isize {
            continue;
        }
        sums.clear();
        sums.push(0);
        let mut total = 0;
        for i in first..last {
            total += (a[i as usize] ^ b[(i + offset) as usize]).count_ones();
            sums.push(total);
        }
        let length = (last - first) as usize;
        let mean = |from: usize, to: usize| f64::from(sums[to] - sums[from]) / (to - from) as f64;
        let mut consider = |start: usize, end: usize| {
            let run = end - start + 1;
            if run >= min_length && best.is_none_or(|b| run > b.length) {
                let distance = mean(start, end + 1);
                if distance <= MATCH_MEAN {
                    let a_start = first as usize + start;
                    best = Some(Shared {
                        a_start,
                        b_start: (a_start as isize + offset) as usize,
                        length: run,
                        distance: distance as f32,
                    });
                }
            }
        };
        let mut run: Option<(usize, usize)> = None;
        for k in 0..length {
            let (lo, hi) = (k.saturating_sub(WINDOW / 2), (k + WINDOW / 2).min(length));
            if mean(lo, hi) > MATCH_MEAN {
                continue;
            }
            run = match run {
                Some((start, previous)) if k - previous <= GAP + 1 => Some((start, k)),
                Some((start, previous)) => {
                    consider(start, previous);
                    Some((k, k))
                }
                None => Some((k, k)),
            };
        }
        if let Some((start, previous)) = run {
            consider(start, previous);
        }
    }
    best
}

/// For each episode, the stretch (start, length in prints) it shares with the
/// others in its season, or None. Each episode is compared with the next
/// three; it keeps the stretch most of its matches agree on, with the median
/// start and end of those matches.
pub fn season_shared(
    prints: &[&[u32]],
    min_length: usize,
    max_length: usize,
) -> Vec<Option<(usize, usize)>> {
    let n = prints.len();
    let mut found: Vec<Vec<(usize, usize)>> = vec![Vec::new(); n];
    for i in 0..n {
        for j in i + 1..n.min(i + 1 + PARTNERS) {
            if let Some(s) =
                longest_shared(prints[i], prints[j], min_length).filter(|s| s.length <= max_length)
            {
                found[i].push((s.a_start, s.a_start + s.length));
                found[j].push((s.b_start, s.b_start + s.length));
            }
        }
    }
    found
        .iter()
        .map(|candidates| {
            let agree_with =
                |x: &(usize, usize)| candidates.iter().filter(|y| overlap(x, y) > 0.5).count();
            let best = candidates.iter().max_by_key(|x| agree_with(x))?;
            let agreeing: Vec<&(usize, usize)> = candidates
                .iter()
                .filter(|y| overlap(best, y) > 0.5)
                .collect();
            let start = median(agreeing.iter().map(|x| x.0).collect());
            let end = median(agreeing.iter().map(|x| x.1).collect());
            Some((start, end.saturating_sub(start)))
        })
        .collect()
}

/// How much two stretches overlap, as a share of the shorter.
fn overlap(x: &(usize, usize), y: &(usize, usize)) -> f64 {
    let shared = x.1.min(y.1).saturating_sub(x.0.max(y.0));
    shared as f64 / (x.1 - x.0).min(y.1 - y.0).max(1) as f64
}

fn median(mut values: Vec<usize>) -> usize {
    values.sort_unstable();
    values[values.len() / 2]
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::fingerprint::{RATE, fingerprint, tests::tune};

    /// An "episode": its own sounds, with `theme` placed at `at` seconds.
    fn episode(seed: u64, seconds: f64, theme: Option<(&[f32], f64)>) -> Vec<f32> {
        let mut audio = tune(seconds, seed);
        if let Some((theme, at)) = theme {
            let start = (at * f64::from(RATE)) as usize;
            audio[start..start + theme.len()].copy_from_slice(theme);
        }
        audio
    }

    #[test]
    fn finds_the_shared_theme_wherever_it_sits() {
        let theme = tune(30.0, 99);
        let offsets = [0.0, 20.0, 47.3, 5.0];
        let episodes: Vec<Vec<f32>> = offsets
            .iter()
            .enumerate()
            .map(|(i, &at)| episode(i as u64 + 10, 100.0, Some((&theme, at))))
            .collect();
        let prints: Vec<Vec<u32>> = episodes
            .iter()
            .enumerate()
            .map(|(i, e)| fingerprint(e, i as u32))
            .collect();
        let slices: Vec<&[u32]> = prints.iter().map(Vec::as_slice).collect();
        let found = season_shared(&slices, 300, 2_400);
        for (i, at) in offsets.iter().enumerate() {
            let (start, length) = found[i].expect("theme found");
            let (start, length) = (start as f64 * 0.05, length as f64 * 0.05);
            assert!(
                (start - at).abs() < 0.5,
                "episode {i}: start {start} vs {at}"
            );
            assert!((length - 30.0).abs() < 1.0, "episode {i}: length {length}");
        }
    }

    #[test]
    fn an_episode_without_the_theme_gets_none() {
        let theme = tune(30.0, 99);
        let episodes = [
            episode(1, 100.0, Some((&theme, 10.0))),
            episode(2, 100.0, Some((&theme, 30.0))),
            episode(3, 100.0, None),
        ];
        let prints: Vec<Vec<u32>> = episodes
            .iter()
            .enumerate()
            .map(|(i, e)| fingerprint(e, i as u32))
            .collect();
        let slices: Vec<&[u32]> = prints.iter().map(Vec::as_slice).collect();
        let found = season_shared(&slices, 300, 2_400);
        assert!(found[0].is_some() && found[1].is_some());
        assert_eq!(found[2], None);
    }
}
