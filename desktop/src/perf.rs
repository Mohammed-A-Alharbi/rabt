//! Built-in latency measurement.
//!
//! Each pipeline stage records its duration into a fixed histogram of
//! atomic counters: recording is a couple of relaxed atomic adds, with no
//! allocation, locking or logging, so measuring does not change what is
//! measured. The Activity page shows P50 / P95 / P99 / max per stage.

use std::sync::atomic::{AtomicU64, Ordering};
use std::time::Duration;

/// Log-linear buckets: 8 per power of two from 1 µs to ~68 s, so any
/// percentile is reported within ~9 % of the true value.
const SUB: usize = 8;
const OCTAVES: usize = 26;
const BUCKETS: usize = SUB * OCTAVES;

pub struct Hist {
    name: &'static str,
    buckets: [AtomicU64; BUCKETS],
    count: AtomicU64,
    max_us: AtomicU64,
}

impl Hist {
    const fn new(name: &'static str) -> Self {
        Hist {
            name,
            buckets: [const { AtomicU64::new(0) }; BUCKETS],
            count: AtomicU64::new(0),
            max_us: AtomicU64::new(0),
        }
    }

    pub fn record(&self, d: Duration) {
        self.record_us(d.as_micros().min(u64::MAX as u128) as u64);
    }

    pub fn record_us(&self, us: u64) {
        self.buckets[bucket(us)].fetch_add(1, Ordering::Relaxed);
        self.count.fetch_add(1, Ordering::Relaxed);
        self.max_us.fetch_max(us, Ordering::Relaxed);
    }

    pub fn reset(&self) {
        for b in &self.buckets {
            b.store(0, Ordering::Relaxed);
        }
        self.count.store(0, Ordering::Relaxed);
        self.max_us.store(0, Ordering::Relaxed);
    }

    pub fn snapshot(&self) -> Summary {
        let counts: Vec<u64> = self
            .buckets
            .iter()
            .map(|b| b.load(Ordering::Relaxed))
            .collect();
        let n: u64 = counts.iter().sum();
        let pct = |p: f64| -> u64 {
            if n == 0 {
                return 0;
            }
            let target = ((n as f64) * p).ceil().max(1.0) as u64;
            let mut seen = 0;
            for (i, c) in counts.iter().enumerate() {
                seen += c;
                if seen >= target {
                    return upper_bound(i);
                }
            }
            upper_bound(BUCKETS - 1)
        };
        Summary {
            name: self.name,
            count: n,
            p50_us: pct(0.50),
            p95_us: pct(0.95),
            p99_us: pct(0.99),
            max_us: self.max_us.load(Ordering::Relaxed),
        }
    }
}

fn bucket(us: u64) -> usize {
    if us < SUB as u64 {
        return us as usize;
    }
    let octave = 63 - us.leading_zeros() as usize; // floor(log2)
    let shift = octave - 3; // SUB = 2^3
    let sub = ((us >> shift) as usize) & (SUB - 1);
    ((octave - 2) * SUB + sub).min(BUCKETS - 1)
}

/// Largest value that falls in bucket `i` (what percentiles report).
fn upper_bound(i: usize) -> u64 {
    if i < SUB {
        return i as u64;
    }
    let octave = i / SUB + 2;
    let sub = (i % SUB) as u64;
    let shift = octave - 3;
    (((SUB as u64 + sub) + 1) << shift) - 1
}

#[derive(Clone, Debug)]
pub struct Summary {
    pub name: &'static str,
    pub count: u64,
    pub p50_us: u64,
    pub p95_us: u64,
    pub p99_us: u64,
    pub max_us: u64,
}

/// Phone input arriving at the computer → handed to the OS (queue wait).
pub static INPUT_QUEUE: Hist = Hist::new("Input: wait before injection");
/// Time the OS call that moves the pointer / presses a key takes.
pub static INPUT_INJECT: Hist = Hist::new("Input: injection call");
/// Moves merged because newer ones were already waiting.
pub static INPUT_MERGED: AtomicU64 = AtomicU64::new(0);
/// JPEG camera frame → decoded picture.
pub static VIDEO_DECODE: Hist = Hist::new("Camera: decode frame");
/// Decoded picture → virtual camera (colour conversion + copy).
pub static VIDEO_VCAM: Hist = Hist::new("Camera: to virtual camera");
/// Audio waiting in the playback buffer when the sound card asks for more.
pub static AUDIO_BUFFERED: Hist = Hist::new("Microphone: buffered audio");

pub fn all() -> [&'static Hist; 5] {
    [
        &INPUT_QUEUE,
        &INPUT_INJECT,
        &VIDEO_DECODE,
        &VIDEO_VCAM,
        &AUDIO_BUFFERED,
    ]
}

pub fn reset_all() {
    for h in all() {
        h.reset();
    }
    INPUT_MERGED.store(0, Ordering::Relaxed);
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn buckets_are_monotonic_and_tight() {
        let mut last = 0;
        for us in [
            0u64, 1, 7, 8, 9, 15, 16, 100, 1_000, 33_333, 1_000_000, 60_000_000,
        ] {
            let b = bucket(us);
            assert!(b >= last, "{us}");
            last = b;
            let hi = upper_bound(b);
            assert!(hi >= us, "{us} -> {hi}");
            assert!(hi as f64 <= us.max(8) as f64 * 1.13 + 1.0, "{us} -> {hi}");
        }
    }

    #[test]
    fn percentiles() {
        let h = Hist::new("t");
        for us in 1..=1000 {
            h.record_us(us);
        }
        let s = h.snapshot();
        assert_eq!(s.count, 1000);
        assert!((480..=560).contains(&s.p50_us), "{s:?}");
        assert!((940..=1050).contains(&s.p95_us), "{s:?}");
        assert_eq!(s.max_us, 1000);
    }
}
