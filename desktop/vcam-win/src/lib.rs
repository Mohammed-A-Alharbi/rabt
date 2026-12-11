//! Rabt virtual camera source for Windows 11.
//!
//! Rabt Desktop registers this DLL once (HKLM, administrator) and then calls
//! `MFCreateVirtualCamera`, which makes "Rabt – <phone>" appear as a normal
//! webcam in Zoom, Meet, Teams, the Camera app… The Windows Frame Server
//! loads this DLL and pulls frames; we copy the latest NV12 frame Rabt Desktop
//! put in shared memory (see `shared.rs`).
//!
//! Structure follows Microsoft's virtual camera guidance and the MIT-licensed
//! VCamSample by Simon Mourier (https://github.com/smourier/VCamSample).

pub mod shared;

#[cfg(windows)]
mod source;

#[cfg(windows)]
pub use source::*;
