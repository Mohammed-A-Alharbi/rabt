//! State shared between the network tasks and the UI.

use std::collections::VecDeque;
use std::net::IpAddr;
use std::path::PathBuf;
use std::sync::Arc;
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::{Duration, Instant};

use parking_lot::Mutex;
use tokio::sync::Notify;

use crate::audio::AudioHandle;
use crate::config::{self, Config, TrustedDevice};
use crate::input::InputSender;

pub struct SessionInfo {
    pub id: u64,
    pub device_id: String,
    pub name: String,
    pub platform: String,
    /// Came over the USB cable (adb, USB tethering or Personal Hotspot).
    pub usb: bool,
    pub rtt_ms: Option<u32>,
    pub audio: bool,
    pub camera: bool,
    /// Unix ms of the last trackpad/keyboard event on this link. Atomic, so
    /// input never takes the shared lock.
    pub input_ms: Arc<std::sync::atomic::AtomicU64>,
    pub kick: Arc<Notify>,
    /// Sends a message to this phone.
    pub out: tokio::sync::mpsc::Sender<crate::protocol::ServerMsg>,
}

impl SessionInfo {
    /// Trackpad or keyboard used in the last 20 seconds.
    pub fn input_active(&self) -> bool {
        let last = self.input_ms.load(std::sync::atomic::Ordering::Relaxed);
        crate::config::now_secs() * 1000 < last + 20_000
    }

    pub fn is_usb(&self) -> bool {
        self.usb
    }

    pub fn transport(&self) -> &'static str {
        if self.usb { "USB" } else { "Wi-Fi" }
    }
}

pub struct CameraFrame {
    pub seq: u64,
    pub width: usize,
    pub height: usize,
    /// The frame as the phone sent it; the window shows it as is.
    pub jpeg: Arc<Vec<u8>>,
}

/// A phone that entered the right code and waits for the person at this
/// computer to allow it.
pub struct PendingApproval {
    pub id: u64,
    pub name: String,
    pub platform: String,
    pub addr: String,
    pub reply: Option<tokio::sync::oneshot::Sender<bool>>,
}

pub struct Inner {
    pub pending_approvals: Vec<PendingApproval>,
    pub config: Config,
    pub pair_code: String,
    pub failed_attempts: u32,
    pub locked_until: Option<Instant>,
    pub trusted: Vec<TrustedDevice>,
    pub sessions: Vec<SessionInfo>,
    pub logs: VecDeque<String>,
    pub camera: Option<CameraFrame>,
    pub usb_status: String,
    /// Camera frames received per second (measured on this computer).
    pub camera_fps: u32,
    /// Camera frames received since start (for the camera test).
    pub camera_total: u64,
    camera_count: u32,
    camera_window: Option<Instant>,
    camera_seq: u64,
    /// Progress text of the virtual microphone setup, if running.
    pub mic_setup: Option<String>,
}

impl Inner {
    /// Stores the newest camera frame for the preview.
    pub fn put_camera_frame(&mut self, width: usize, height: usize, jpeg: Arc<Vec<u8>>) {
        self.camera_seq += 1;
        self.camera = Some(CameraFrame {
            seq: self.camera_seq,
            width,
            height,
            jpeg,
        });
    }

    /// Counts a received camera frame (fps shown in the UI).
    pub fn count_camera_frame(&mut self) {
        self.camera_total += 1;
        let now = Instant::now();
        let start = *self.camera_window.get_or_insert(now);
        self.camera_count += 1;
        if now.duration_since(start).as_secs_f32() >= 1.0 {
            self.camera_fps = self.camera_count;
            self.camera_count = 0;
            self.camera_window = Some(now);
        }
    }
}

pub struct Shared {
    pub dir: PathBuf,
    pub name: String,
    pub fingerprint: String,
    pub port: u16,
    pub inner: Mutex<Inner>,
    pub input: InputSender,
    pub audio: AudioHandle,
    repaint: Mutex<Option<Box<dyn Fn() + Send + Sync>>>,
    next_id: AtomicU64,
}

pub type SharedRef = Arc<Shared>;

impl Shared {
    pub fn new(
        dir: PathBuf,
        config: Config,
        fingerprint: String,
        input: InputSender,
        audio: AudioHandle,
    ) -> SharedRef {
        let trusted = config::load_trusted(&dir);
        Arc::new(Shared {
            name: config.display_name(),
            port: config.port,
            dir,
            fingerprint,
            inner: Mutex::new(Inner {
                config,
                pending_approvals: Vec::new(),
                pair_code: config::new_pair_code(),
                failed_attempts: 0,
                locked_until: None,
                trusted,
                sessions: Vec::new(),
                logs: VecDeque::new(),
                camera: None,
                usb_status: "Idle".into(),
                camera_fps: 0,
                camera_total: 0,
                camera_count: 0,
                camera_window: None,
                camera_seq: 0,
                mic_setup: None,
            }),
            input,
            audio,
            repaint: Mutex::new(None),
            next_id: AtomicU64::new(1),
        })
    }

    pub fn set_repaint(&self, f: impl Fn() + Send + Sync + 'static) {
        *self.repaint.lock() = Some(Box::new(f));
    }

    pub fn repaint(&self) {
        if let Some(f) = self.repaint.lock().as_ref() {
            f();
        }
    }

    pub fn next_session_id(&self) -> u64 {
        self.next_id.fetch_add(1, Ordering::Relaxed)
    }

    pub fn log(&self, msg: impl Into<String>) {
        let msg = msg.into();
        tracing::info!("{msg}");
        let stamp = chrono_like_time();
        {
            let mut inner = self.inner.lock();
            inner.logs.push_back(format!("{stamp}  {msg}"));
            while inner.logs.len() > 300 {
                inner.logs.pop_front();
            }
        }
        self.repaint();
    }

    pub fn rotate_pair_code(&self) {
        let mut inner = self.inner.lock();
        inner.pair_code = config::new_pair_code();
        inner.failed_attempts = 0;
    }

    pub fn save_trusted(&self) {
        // One save at a time, so an older list can never be written last.
        static SAVING: parking_lot::Mutex<()> = parking_lot::Mutex::new(());
        let _g = SAVING.lock();
        let list = self.inner.lock().trusted.clone();
        if let Err(e) = config::save_trusted(&self.dir, &list) {
            tracing::warn!("could not save trusted devices: {e}");
        }
    }

    pub fn save_config(&self) {
        static SAVING: parking_lot::Mutex<()> = parking_lot::Mutex::new(());
        let _g = SAVING.lock();
        let cfg = self.inner.lock().config.clone();
        if let Err(e) = cfg.save(&self.dir) {
            tracing::warn!("could not save config: {e}");
        }
    }

    /// LAN addresses phones can reach us on (IPv4, non-loopback).
    /// Cached for 2 s: the window asks several times per frame.
    pub fn lan_addrs() -> Vec<IpAddr> {
        static CACHE: parking_lot::Mutex<Option<(Instant, Vec<IpAddr>)>> =
            parking_lot::Mutex::new(None);
        let mut c = CACHE.lock();
        if let Some((t, v)) = c.as_ref()
            && t.elapsed() < Duration::from_secs(2)
        {
            return v.clone();
        }
        let v = Self::read_lan_addrs();
        *c = Some((Instant::now(), v.clone()));
        v
    }

    fn read_lan_addrs() -> Vec<IpAddr> {
        let mut out: Vec<IpAddr> = if_addrs::get_if_addrs()
            .unwrap_or_default()
            .into_iter()
            .filter(|i| !i.is_loopback() && !i.is_link_local())
            .map(|i| i.ip())
            .filter(|ip| ip.is_ipv4())
            .collect();
        out.sort();
        out.dedup();
        out
    }

    /// Payload of the pairing QR code. Contains the one-time pairing code,
    /// so it is only ever shown on this computer's screen.
    pub fn pairing_uri(&self) -> String {
        let code = self.inner.lock().pair_code.clone();
        let hosts: Vec<String> = Self::lan_addrs().iter().map(|a| a.to_string()).collect();
        format!(
            "rabt://pair?v=1&n={}&h={}&p={}&fp={}&c={}",
            percent_encode(&self.name),
            hosts.join(","),
            self.port,
            self.fingerprint,
            code
        )
    }
}

fn percent_encode(s: &str) -> String {
    let mut out = String::new();
    for b in s.bytes() {
        if b.is_ascii_alphanumeric() || b"-_.~".contains(&b) {
            out.push(b as char);
        } else {
            out.push_str(&format!("%{b:02X}"));
        }
    }
    out
}

/// HH:MM:SS (UTC) without pulling in a date crate.
fn chrono_like_time() -> String {
    let s = config::now_secs() % 86_400;
    format!("{:02}:{:02}:{:02}", s / 3600, (s / 60) % 60, s % 60)
}

#[cfg(test)]
mod tests {
    use super::percent_encode;

    #[test]
    fn encodes_names() {
        assert_eq!(percent_encode("Mo's PC"), "Mo%27s%20PC");
    }
}
