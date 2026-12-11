//! Shared-memory frame slot between Rabt Desktop (writer) and the camera
//! source DLL (reader, running inside the Windows Frame Server service).
//! Used by both crates through `#[path]`, so keep it dependency-free.

use std::sync::atomic::{AtomicU32, AtomicU64};

/// Name of the file mapping. The DLL runs in session 0 (Frame Server), so
/// the mapping lives in the Global namespace; `Local\` is a fallback when
/// the source is loaded inside the user's session.
pub const MAPPING_GLOBAL: &str = "Global\\RabtVirtualCamera";
pub const MAPPING_LOCAL: &str = "Local\\RabtVirtualCamera";

pub const MAGIC: u32 = 0x5241_4254; // "RABT"
pub const VERSION: u32 = 1;
pub const WIDTH: u32 = 1280;
pub const HEIGHT: u32 = 720;
pub const FPS: u32 = 30;
pub const FRAME_BYTES: usize = (WIDTH * HEIGHT * 3 / 2) as usize; // NV12

/// The COM class of the camera source.
/// {7A3C1B52-5E1D-4C3B-9F0E-52414254CA4D}
pub const CLSID_STR: &str = "{7A3C1B52-5E1D-4C3B-9F0E-52414254CA4D}";
pub const CLSID_U128: u128 = 0x7a3c1b52_5e1d_4c3b_9f0e_52414254ca4d;

#[repr(C)]
pub struct Header {
    pub magic: AtomicU32,
    pub version: AtomicU32,
    pub width: AtomicU32,
    pub height: AtomicU32,
    /// Seqlock: odd while the desktop is writing a frame.
    pub seq: AtomicU64,
    /// Unix ms of the last frame the desktop wrote.
    pub frame_ms: AtomicU64,
    /// Unix ms of the last frame an app requested (camera in use).
    pub consumer_ms: AtomicU64,
}

pub const HEADER_BYTES: usize = 64;
pub const MAPPING_BYTES: usize = HEADER_BYTES + FRAME_BYTES;

pub fn now_ms() -> u64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}
