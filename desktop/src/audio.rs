//! Microphone sink: plays PCM received from the phone into an output
//! device. Pointing that output at a virtual cable (VB-CABLE on Windows,
//! BlackHole on macOS, a PipeWire/PulseAudio null sink on Linux) makes it
//! appear as a microphone to every app. See `docs/virtual-devices.md`.

use std::collections::VecDeque;
use std::sync::Arc;
use std::sync::atomic::{AtomicU32, Ordering};
use std::sync::mpsc;
use std::thread;

use cpal::traits::{DeviceTrait, HostTrait, StreamTrait};
use parking_lot::Mutex;
use tracing::{info, warn};

/// Names of well-known virtual audio cables, matched case-insensitively.
const VIRTUAL_HINTS: &[&str] = &["cable input", "blackhole", "rabt", "virtual"];

/// Max buffered audio before we drop old samples (keeps latency bounded).
const MAX_BUFFER_MS: usize = 150;

pub const MIN_GAIN: f32 = 1.0;
pub const MAX_GAIN: f32 = 4.0;

/// Multiplies 16-bit PCM by `gain`. Loud peaks are rounded off smoothly
/// instead of clipped hard, so a strong boost does not crackle.
fn amplify(pcm16: &[u8], gain: f32) -> Vec<u8> {
    const KNEE: f32 = 0.8;
    let mut out = Vec::with_capacity(pcm16.len());
    for c in pcm16.as_chunks::<2>().0 {
        let x = i16::from_le_bytes(*c) as f32 / 32768.0 * gain;
        let a = x.abs();
        let y = if a <= KNEE {
            x
        } else {
            let over = (a - KNEE) / (1.0 - KNEE);
            (KNEE + (1.0 - KNEE) * over.tanh()).copysign(x)
        };
        out.extend_from_slice(&((y * 32767.0) as i16).to_le_bytes());
    }
    out
}

struct Ring {
    buf: VecDeque<f32>,
    /// Device sample rate and channel count.
    out_rate: u32,
    out_channels: u16,
    /// Incoming sample rate (from `audio_start`).
    in_rate: u32,
    /// Resampler state.
    pos: f64,
    last: f32,
    /// Wait for a little audio before starting playback, to absorb jitter.
    primed: bool,
    /// Keep everything (test playback) instead of trimming to low latency.
    unbounded: bool,
}

impl Ring {
    fn push_pcm16(&mut self, bytes: &[u8]) {
        if self.out_rate == 0 || self.in_rate == 0 {
            return;
        }
        let step = self.in_rate as f64 / self.out_rate as f64;
        let samples = bytes
            .as_chunks::<2>()
            .0
            .iter()
            .map(|c| i16::from_le_bytes([c[0], c[1]]) as f32 / 32768.0);
        for s in samples {
            // Linear interpolation between the previous and current sample.
            while self.pos < 1.0 {
                let v = self.last + (s - self.last) * self.pos as f32;
                for _ in 0..self.out_channels {
                    self.buf.push_back(v);
                }
                self.pos += step;
            }
            self.pos -= 1.0;
            self.last = s;
        }
        let max = self.out_rate as usize * self.out_channels as usize * MAX_BUFFER_MS / 1000;
        if !self.unbounded && self.buf.len() > max {
            let excess = self.buf.len() - max / 2;
            self.buf.drain(..excess);
        }
    }
}

enum Cmd {
    Start {
        rate: u32,
    },
    Stop,
    SetDevice(Option<String>),
    /// Plays recorded test audio on the speakers.
    PlayTest(Vec<u8>),
}

#[derive(Clone)]
pub struct AudioHandle {
    tx: mpsc::Sender<Cmd>,
    ring: Arc<Mutex<Ring>>,
    /// Peak level of recent audio, 0..1 (f32 bits).
    level: Arc<AtomicU32>,
    /// Volume boost applied to the phone's microphone (f32 bits).
    gain: Arc<AtomicU32>,
    /// While Some, incoming audio is also recorded here (microphone test).
    test: Arc<Mutex<Option<Vec<u8>>>>,
    /// Name of the device currently playing, if any.
    pub active_sink: Arc<Mutex<Option<String>>>,
}

impl AudioHandle {
    pub fn start(&self, rate: u32) {
        let _ = self.tx.send(Cmd::Start { rate });
    }
    pub fn stop(&self) {
        let _ = self.tx.send(Cmd::Stop);
    }
    pub fn set_device(&self, name: Option<String>) {
        let _ = self.tx.send(Cmd::SetDevice(name));
    }
    /// Sets the microphone volume boost (1.0 = unchanged).
    pub fn set_gain(&self, gain: f32) {
        let g = gain.clamp(MIN_GAIN, MAX_GAIN);
        self.gain.store(g.to_bits(), Ordering::Relaxed);
    }
    pub fn gain(&self) -> f32 {
        f32::from_bits(self.gain.load(Ordering::Relaxed))
    }
    /// Recent peak level (0..1) for the meter; decays when no audio arrives.
    pub fn level(&self) -> f32 {
        f32::from_bits(self.level.load(Ordering::Relaxed))
    }
    pub fn decay_level(&self) {
        let l = self.level() * 0.85;
        self.level.store(l.to_bits(), Ordering::Relaxed);
    }
    /// Starts recording the incoming audio for a test.
    pub fn start_test(&self) {
        *self.test.lock() = Some(Vec::new());
    }

    /// Stops the test recording, plays it back on the speakers and returns
    /// its peak level (0..1), or None if nothing arrived.
    pub fn finish_test(&self) -> Option<f32> {
        let rec = self.test.lock().take()?;
        if rec.is_empty() {
            return None;
        }
        let peak = rec
            .as_chunks::<2>()
            .0
            .iter()
            .map(|c| (i16::from_le_bytes(*c) as f32 / 32768.0).abs())
            .fold(0.0f32, f32::max);
        let _ = self.tx.send(Cmd::PlayTest(rec));
        Some(peak)
    }

    pub fn push(&self, pcm16: &[u8]) {
        let boosted;
        let gain = self.gain();
        let pcm16 = if (gain - 1.0).abs() > 0.01 {
            boosted = amplify(pcm16, gain);
            &boosted[..]
        } else {
            pcm16
        };
        if let Some(rec) = self.test.lock().as_mut()
            && rec.len() < 48_000 * 2 * 10
        {
            rec.extend_from_slice(pcm16);
        }
        let peak = pcm16
            .as_chunks::<2>()
            .0
            .iter()
            .map(|c| (i16::from_le_bytes(*c) as f32 / 32768.0).abs())
            .fold(0.0f32, f32::max);
        let shown = peak.max(self.level() * 0.8);
        self.level.store(shown.to_bits(), Ordering::Relaxed);
        self.ring.lock().push_pcm16(pcm16);
    }
}

pub fn output_device_names() -> Vec<String> {
    let host = cpal::default_host();
    host.output_devices()
        .map(|it| it.map(|d| d.to_string()).collect())
        .unwrap_or_default()
}

/// Recording devices (what video apps list as microphones).
pub fn input_device_names() -> Vec<String> {
    let host = cpal::default_host();
    host.input_devices()
        .map(|it| it.map(|d| d.to_string()).collect())
        .unwrap_or_default()
}

pub fn looks_virtual(name: &str) -> bool {
    let n = name.to_lowercase();
    VIRTUAL_HINTS.iter().any(|h| n.contains(h))
}

/// The virtual-cable inputs the phone's microphone may go to, best first.
///
/// Never a real speaker: the phone's microphone played on speakers it can
/// hear feeds back into itself and howls louder and louder. With no cable
/// installed the audio goes nowhere (the window says how to set one up).
fn cable_candidates(preferred: &Option<String>) -> Vec<cpal::Device> {
    let Ok(devices) = cpal::default_host().output_devices() else {
        return Vec::new();
    };
    let mut cables: Vec<(u16, cpal::Device)> = devices
        .filter(|d| looks_virtual(&d.to_string()))
        .map(|d| {
            let ch = d
                .default_output_config()
                .map(|c| c.channels())
                .unwrap_or(99);
            (ch, d)
        })
        .collect();
    // The plain stereo input first (VB-CABLE also has a 16-channel one).
    cables.sort_by_key(|(ch, d)| (Some(d.to_string()) != *preferred, *ch));
    cables.into_iter().map(|(_, d)| d).collect()
}

/// Opens the first cable input that works (one may be held by another app).
fn open_cable(
    preferred: &Option<String>,
    rate: u32,
    ring: &Arc<Mutex<Ring>>,
    active_sink: &Arc<Mutex<Option<String>>>,
) -> Option<cpal::Stream> {
    let found = cable_candidates(preferred)
        .into_iter()
        .find_map(|d| open(Some(d), rate, ring, active_sink));
    if found.is_none() {
        warn!("no virtual audio cable available: the phone's microphone is not routed");
        *active_sink.lock() = None;
    }
    found
}

fn new_ring() -> Arc<Mutex<Ring>> {
    Arc::new(Mutex::new(Ring {
        buf: VecDeque::new(),
        out_rate: 0,
        out_channels: 1,
        in_rate: 48_000,
        pos: 0.0,
        last: 0.0,
        primed: false,
        unbounded: false,
    }))
}

pub fn spawn(preferred: Option<String>) -> AudioHandle {
    let (tx, rx) = mpsc::channel::<Cmd>();
    let ring = new_ring();
    let active_sink = Arc::new(Mutex::new(None));
    let handle = AudioHandle {
        tx,
        ring: ring.clone(),
        level: Arc::new(AtomicU32::new(0)),
        gain: Arc::new(AtomicU32::new(1.0f32.to_bits())),
        test: Arc::new(Mutex::new(None)),
        active_sink: active_sink.clone(),
    };

    thread::Builder::new()
        .name("rabt-audio".into())
        .spawn(move || {
            let mut preferred = preferred;
            let mut stream: Option<cpal::Stream> = None;
            let mut test_stream: Option<cpal::Stream> = None;
            let mut rate = 48_000;
            let no_name = Arc::new(Mutex::new(None));
            for cmd in rx {
                match cmd {
                    Cmd::Start { rate: r } => {
                        rate = r;
                        stream = open_cable(&preferred, r, &ring, &active_sink);
                    }
                    Cmd::Stop => {
                        stream = None;
                        *active_sink.lock() = None;
                        ring.lock().buf.clear();
                    }
                    Cmd::SetDevice(name) => {
                        preferred = name;
                        if stream.is_some() {
                            stream = open_cable(&preferred, rate, &ring, &active_sink);
                        }
                    }
                    Cmd::PlayTest(pcm) => {
                        // The recorded test, played once on the speakers.
                        let ring = new_ring();
                        ring.lock().unbounded = true;
                        let dev = cpal::default_host().default_output_device();
                        let s = open(dev, rate, &ring, &no_name);
                        ring.lock().push_pcm16(&pcm);
                        test_stream = s;
                    }
                }
            }
            drop((stream, test_stream));
        })
        .expect("spawn audio thread");
    handle
}

fn open(
    device: Option<cpal::Device>,
    in_rate: u32,
    ring: &Arc<Mutex<Ring>>,
    active_sink: &Arc<Mutex<Option<String>>>,
) -> Option<cpal::Stream> {
    let device = device?;
    let name = device.to_string();
    let supported = match device.default_output_config() {
        Ok(c) => c,
        Err(e) => {
            warn!("audio device {name}: {e}");
            return None;
        }
    };
    let config = supported.config();
    {
        let mut r = ring.lock();
        r.buf.clear();
        r.out_rate = config.sample_rate;
        r.out_channels = config.channels;
        r.in_rate = in_rate;
        r.pos = 0.0;
        r.primed = false;
    }
    let ring_cb = ring.clone();
    let err_fn = |e| warn!("audio stream error: {e}");
    let mut boosted = false;
    let mut fill = move |out: &mut dyn FnMut(usize, f32), len: usize| {
        // First callback: register the device thread for real-time audio.
        if !boosted {
            boosted = true;
            crate::priority::promote_audio_thread();
        }
        let mut r = ring_cb.lock();
        let per_ms = (r.out_rate as u64 * r.out_channels as u64 / 1000).max(1);
        crate::perf::AUDIO_BUFFERED.record_us(r.buf.len() as u64 * 1000 / per_ms);
        let prime = r.out_rate as usize * r.out_channels as usize * 40 / 1000;
        if !r.primed && r.buf.len() >= prime {
            r.primed = true;
        }
        for i in 0..len {
            let v = if r.primed { r.buf.pop_front() } else { None };
            if v.is_none() {
                r.primed = false;
            }
            out(i, v.unwrap_or(0.0));
        }
    };
    let stream = match supported.sample_format() {
        cpal::SampleFormat::F32 => device.build_output_stream::<f32, _, _>(
            config,
            move |data, _| {
                let len = data.len();
                fill(&mut |i, v| data[i] = v, len)
            },
            err_fn,
            None,
        ),
        cpal::SampleFormat::I16 => device.build_output_stream::<i16, _, _>(
            config,
            move |data, _| {
                let len = data.len();
                fill(
                    &mut |i, v| data[i] = (v.clamp(-1.0, 1.0) * 32767.0) as i16,
                    len,
                )
            },
            err_fn,
            None,
        ),
        other => {
            warn!("unsupported sample format {other:?} on {name}");
            return None;
        }
    };
    match stream {
        Ok(s) => {
            if let Err(e) = s.play() {
                warn!("could not start audio on {name}: {e}");
                return None;
            }
            info!("microphone audio -> {name}");
            *active_sink.lock() = Some(name);
            Some(s)
        }
        Err(e) => {
            warn!("could not open audio on {name}: {e}");
            None
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn resamples_48k_to_96k_stereo() {
        let mut r = Ring {
            buf: VecDeque::new(),
            out_rate: 96_000,
            out_channels: 2,
            in_rate: 48_000,
            pos: 0.0,
            last: 0.0,
            primed: false,
            unbounded: false,
        };
        let pcm: Vec<u8> = (0..480).flat_map(|_| 1000i16.to_le_bytes()).collect();
        r.push_pcm16(&pcm);
        // 480 input samples -> ~960 output frames * 2 channels.
        assert!((1900..=1940).contains(&r.buf.len()), "{}", r.buf.len());
    }
}

#[cfg(test)]
mod gain_tests {
    use super::amplify;

    fn pcm(v: &[i16]) -> Vec<u8> {
        v.iter().flat_map(|s| s.to_le_bytes()).collect()
    }
    fn samples(b: &[u8]) -> Vec<i16> {
        b.as_chunks::<2>()
            .0
            .iter()
            .map(|c| i16::from_le_bytes(*c))
            .collect()
    }

    #[test]
    fn boosts_quiet_audio_and_never_overflows() {
        let out = samples(&amplify(&pcm(&[1000, -1000, 0]), 2.0));
        assert!((out[0] - 2000).abs() <= 1 && (out[1] + 2000).abs() <= 1 && out[2] == 0);
        // Full-scale input at 4x stays in range and keeps its sign.
        let loud = samples(&amplify(&pcm(&[i16::MAX, i16::MIN, 20000]), 4.0));
        assert!(loud[0] > 30000 && loud[1] < -30000 && loud[2] > 26000);
    }
}
