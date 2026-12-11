//! On-disk state: settings, TLS identity and trusted devices.
//!
//! Everything lives in the per-user config directory and is generated on
//! first run. Nothing secret is ever shipped with the source code.

use std::fs;
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

use anyhow::{Context, Result};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

use crate::protocol::DEFAULT_PORT;

pub fn config_dir() -> Result<PathBuf> {
    // Override for portable installs and tests.
    if let Some(dir) = std::env::var_os("RABT_CONFIG_DIR") {
        let dir = PathBuf::from(dir);
        fs::create_dir_all(&dir)?;
        return Ok(dir);
    }
    let dirs = directories::ProjectDirs::from("io.github", "rabt", "Rabt")
        .context("could not determine a config directory")?;
    let dir = dirs.config_dir().to_path_buf();
    fs::create_dir_all(&dir)?;
    Ok(dir)
}

pub fn now_secs() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0)
}

pub fn sha256_hex(data: &[u8]) -> String {
    hex::encode(Sha256::digest(data))
}

/// Writes a file that only the current user may read (on Unix).
/// Atomic: a crash mid-write never leaves a half-written file.
fn write_private(path: &Path, data: &[u8]) -> Result<()> {
    let tmp = path.with_extension("tmp");
    fs::write(&tmp, data)?;
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        fs::set_permissions(&tmp, fs::Permissions::from_mode(0o600))?;
    }
    fs::rename(&tmp, path)?;
    Ok(())
}

// ---------------------------------------------------------------- settings

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct Config {
    pub port: u16,
    /// Name shown to phones. Defaults to the hostname.
    pub device_name: Option<String>,
    /// Output device that receives the phone's microphone audio.
    /// `None` = pick a known virtual cable automatically.
    pub audio_output: Option<String>,
    /// Volume boost for the phone's microphone: 1.0 = as recorded, up to 4.0.
    pub mic_gain: f32,
    /// Run `adb reverse` automatically so Android phones can connect over USB.
    pub adb_reverse: bool,
    /// Broadcast discovery beacons on the local network.
    pub discovery: bool,
    /// Start Rabt when the user signs in.
    pub autostart: bool,
    /// Start hidden in the tray (once a phone has been paired, or at sign-in).
    pub start_minimized: bool,
    /// `system`, `light` or `dark`.
    pub theme: String,
    /// Window language: `system` (follow the OS), `en` or `ar`.
    pub language: String,
}

impl Default for Config {
    fn default() -> Self {
        Self {
            port: DEFAULT_PORT,
            device_name: None,
            audio_output: None,
            mic_gain: 1.0,
            adb_reverse: true,
            discovery: true,
            autostart: true,
            start_minimized: true,
            theme: "system".into(),
            language: "system".into(),
        }
    }
}

impl Config {
    pub fn load(dir: &Path) -> Config {
        // A file saved by Notepad or PowerShell may start with a UTF-8 byte
        // order mark, which serde_json rejects; skip it.
        fs::read(dir.join("config.json"))
            .ok()
            .and_then(|b| {
                let b = b.strip_prefix(b"\xEF\xBB\xBF").unwrap_or(&b);
                serde_json::from_slice(b).ok()
            })
            .unwrap_or_default()
    }

    pub fn save(&self, dir: &Path) -> Result<()> {
        write_private(&dir.join("config.json"), &serde_json::to_vec_pretty(self)?)?;
        Ok(())
    }

    pub fn display_name(&self) -> String {
        self.device_name.clone().unwrap_or_else(|| {
            hostname::get()
                .ok()
                .and_then(|h| h.into_string().ok())
                .unwrap_or_else(|| "My computer".into())
        })
    }
}

// ---------------------------------------------------------------- identity

/// Self-signed TLS identity. Phones pin the SHA-256 fingerprint of the
/// certificate (delivered in the pairing QR code), so no CA is involved.
pub struct Identity {
    pub cert_der: Vec<u8>,
    pub key_der: Vec<u8>,
    pub fingerprint: String,
}

impl Identity {
    pub fn load_or_create(dir: &Path) -> Result<Identity> {
        let cert_path = dir.join("identity.cert.der");
        let key_path = dir.join("identity.key.der");
        let (cert_der, key_der) = match (fs::read(&cert_path), fs::read(&key_path)) {
            (Ok(c), Ok(k)) => (c, k),
            _ => {
                let ck = rcgen::generate_simple_self_signed(vec!["rabt.local".to_string()])?;
                let cert = ck.cert.der().to_vec();
                let key = ck.signing_key.serialize_der();
                write_private(&cert_path, &cert)?;
                write_private(&key_path, &key)?;
                (cert, key)
            }
        };
        let fingerprint = sha256_hex(&cert_der);
        Ok(Identity {
            cert_der,
            key_der,
            fingerprint,
        })
    }

    /// Deletes the identity; a new one (and new fingerprint) is created on
    /// next start, which forces every phone to pair again.
    pub fn reset(dir: &Path) -> Result<()> {
        let _ = fs::remove_file(dir.join("identity.cert.der"));
        let _ = fs::remove_file(dir.join("identity.key.der"));
        let _ = fs::remove_file(dir.join("trusted.json"));
        Ok(())
    }
}

// ---------------------------------------------------------------- trust

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TrustedDevice {
    pub device_id: String,
    pub name: String,
    pub platform: String,
    /// SHA-256 of the session token. The token itself is never stored here.
    pub token_sha256: String,
    pub paired_at: u64,
    pub last_seen: u64,
}

pub fn load_trusted(dir: &Path) -> Vec<TrustedDevice> {
    fs::read(dir.join("trusted.json"))
        .ok()
        .and_then(|b| serde_json::from_slice(&b).ok())
        .unwrap_or_default()
}

pub fn save_trusted(dir: &Path, list: &[TrustedDevice]) -> Result<()> {
    write_private(&dir.join("trusted.json"), &serde_json::to_vec_pretty(list)?)
}

/// Constant-time comparison of two equal-length strings.
pub fn ct_eq(a: &str, b: &str) -> bool {
    let (a, b) = (a.as_bytes(), b.as_bytes());
    if a.len() != b.len() {
        return false;
    }
    a.iter().zip(b).fold(0u8, |acc, (x, y)| acc | (x ^ y)) == 0
}

pub fn new_token() -> String {
    hex::encode(rand::random::<[u8; 32]>())
}

pub fn new_pair_code() -> String {
    format!("{:06}", rand::random_range(0..1_000_000u32))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pair_code_is_six_digits() {
        for _ in 0..100 {
            let c = new_pair_code();
            assert_eq!(c.len(), 6);
            assert!(c.chars().all(|ch| ch.is_ascii_digit()));
        }
    }

    #[test]
    fn ct_eq_works() {
        assert!(ct_eq("abc", "abc"));
        assert!(!ct_eq("abc", "abd"));
        assert!(!ct_eq("abc", "abcd"));
    }
}
