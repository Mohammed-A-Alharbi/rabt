//! Virtual camera: makes the phone camera selectable in Zoom, Meet, Teams…
//!
//! Windows 11: Rabt ships `rabt_vcam.dll`, a Media Foundation camera source
//! (see `vcam-win/`). A one-time, administrator-approved setup registers it;
//! after that Rabt creates the camera with `MFCreateVirtualCamera` whenever it
//! runs, named after the connected phone ("Rabt – Pixel 7 (USB)"), and feeds
//! frames through shared memory. Other platforms report what to use instead.

use crate::state::SharedRef;

#[derive(Clone)]
#[allow(dead_code)] // Not every platform uses every variant.
pub enum VcamStatus {
    /// Ready: apps can choose a camera with this name.
    Ready(String),
    /// Installed but needs a one-time setup step.
    NeedsSetup(String),
    /// Working on it (setup running, camera starting).
    Busy(String),
    /// Not available on this system, with the reason.
    Unsupported(String),
}

#[cfg(windows)]
pub use win::{elevated_setup, push_frame, run_elevated, spawn, start_setup, status, wants_frames};

#[cfg(not(windows))]
mod other {
    use super::*;

    pub fn spawn(_shared: SharedRef) {}
    pub fn push_frame(_rgba: &image::RgbaImage, _w: u32, _h: u32) {}
    pub fn wants_frames() -> bool {
        false
    }
    pub fn start_setup(_shared: SharedRef) {}
    pub fn status() -> VcamStatus {
        #[cfg(target_os = "macos")]
        let msg = "A built-in macOS camera extension is on the roadmap. The preview above shows the live feed.";
        #[cfg(not(target_os = "macos"))]
        let msg = "Linux: load v4l2loopback (sudo modprobe v4l2loopback card_label=Rabt) — built-in support is on the roadmap.";
        VcamStatus::Unsupported(msg.into())
    }
}
#[cfg(not(windows))]
pub use other::*;

/// Name shown in video apps, e.g. "Rabt – Pixel 7 (USB)", for the phone
/// sending video now; None while no phone sends video.
#[cfg(windows)]
pub fn camera_name(shared: &SharedRef) -> Option<String> {
    let inner = shared.inner.lock();
    let s = inner.sessions.iter().find(|s| s.camera)?;
    Some(format!("Rabt \u{2013} {} ({})", s.name, s.transport()))
}

// Layout shared with the camera plugin DLL. The path is relative to this file, so it
// also resolves on Linux/macOS (where `rustfmt --check` still reads it).
#[cfg(windows)]
#[path = "../vcam-win/src/shared.rs"]
#[allow(dead_code)]
mod shared;

#[cfg(windows)]
mod win {
    use super::*;
    use std::ffi::c_void;
    use std::sync::atomic::Ordering;
    use std::time::Duration;

    use parking_lot::Mutex;
    use windows::Win32::Foundation::{CloseHandle, HANDLE, HMODULE};
    use windows::Win32::Media::MediaFoundation::*;
    use windows::Win32::System::Com::{COINIT_MULTITHREADED, CoInitializeEx};
    use windows::Win32::System::LibraryLoader::{GetProcAddress, LoadLibraryW};
    use windows::Win32::System::Memory::*;
    use windows::Win32::System::Registry::*;
    use windows::core::{GUID, HRESULT, Interface, PCWSTR, s};

    use super::shared;

    fn w(s: &str) -> Vec<u16> {
        s.encode_utf16().chain(std::iter::once(0)).collect()
    }

    struct Writer {
        handle: HANDLE,
        view: MEMORY_MAPPED_VIEW_ADDRESS,
    }
    unsafe impl Send for Writer {}

    impl Writer {
        fn open() -> Option<Self> {
            for name in [shared::MAPPING_GLOBAL, shared::MAPPING_LOCAL] {
                let n = w(name);
                unsafe {
                    let Ok(handle) = OpenFileMappingW(
                        FILE_MAP_WRITE.0 | FILE_MAP_READ.0,
                        false,
                        PCWSTR(n.as_ptr()),
                    ) else {
                        continue;
                    };
                    let view = MapViewOfFile(
                        handle,
                        FILE_MAP_WRITE | FILE_MAP_READ,
                        0,
                        0,
                        shared::MAPPING_BYTES,
                    );
                    if view.Value.is_null() {
                        let _ = CloseHandle(handle);
                        continue;
                    }
                    let wr = Writer { handle, view };
                    if wr.header().magic.load(Ordering::Acquire) == shared::MAGIC {
                        return Some(wr);
                    }
                }
            }
            None
        }
        fn header(&self) -> &shared::Header {
            unsafe { &*(self.view.Value as *const shared::Header) }
        }
        #[allow(clippy::mut_from_ref)] // Shared memory owned by the mapping, not by `self`.
        fn data(&self) -> &mut [u8] {
            unsafe {
                std::slice::from_raw_parts_mut(
                    (self.view.Value as *mut u8).add(shared::HEADER_BYTES),
                    shared::FRAME_BYTES,
                )
            }
        }
        /// An app pulled a frame recently (the camera is in use).
        fn in_use(&self) -> bool {
            let last = self.header().consumer_ms.load(Ordering::Relaxed);
            last > 0 && shared::now_ms().saturating_sub(last) < 3_000
        }
    }

    impl Drop for Writer {
        fn drop(&mut self) {
            unsafe {
                let _ = UnmapViewOfFile(self.view);
                let _ = CloseHandle(self.handle);
            }
        }
    }

    struct State {
        status: VcamStatus,
        writer: Option<Writer>,
    }

    static STATE: Mutex<State> = Mutex::new(State {
        status: VcamStatus::Busy(String::new()),
        writer: None,
    });

    pub fn status() -> VcamStatus {
        match &STATE.lock().status {
            VcamStatus::Busy(s) if s.is_empty() => {
                VcamStatus::Busy("Starting the virtual camera…".into())
            }
            s => s.clone(),
        }
    }

    /// Set by a successful setup: the loop retries creating the camera.
    static RETRY: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

    fn set_status(s: VcamStatus) {
        STATE.lock().status = s;
    }

    /// Letterboxes the frame into 1280×720 NV12 in shared memory.
    pub fn push_frame(rgba: &image::RgbaImage, sw: u32, sh: u32) {
        let st = STATE.lock();
        let Some(wr) = st.writer.as_ref() else { return };
        if !wr.in_use() || sw == 0 || sh == 0 {
            return;
        }
        let (dw, dh) = (shared::WIDTH as usize, shared::HEIGHT as usize);
        let scale = (dw as f32 / sw as f32).min(dh as f32 / sh as f32);
        // Even sizes and offsets keep the 2×2 chroma blocks aligned.
        let tw = (((sw as f32 * scale) as usize).min(dw)) & !1;
        let th = (((sh as f32 * scale) as usize).min(dh)) & !1;
        let ox = ((dw - tw) / 2) & !1;
        let oy = ((dh - th) / 2) & !1;
        let xmap: Vec<usize> = (0..tw)
            .map(|x| ((x as f32 / scale) as usize).min(sw as usize - 1))
            .collect();
        let src = rgba.as_raw();
        let stride = sw as usize * 4;

        // Build the frame privately, then publish it with one quick copy
        // inside the seqlock, so the camera never reads a half-drawn frame.
        thread_local! {
            static SCRATCH: std::cell::RefCell<Vec<u8>> = const { std::cell::RefCell::new(Vec::new()) };
        }
        SCRATCH.with_borrow_mut(|scratch| {
            scratch.resize(shared::FRAME_BYTES, 0);
            let (ys, uvs) = scratch.split_at_mut(dw * dh);
            if tw < dw || th < dh {
                // The phone sent a different shape (e.g. portrait): fill the
                // sides with a soft, dimmed blur of the picture instead of bars.
                paint_blur_background(src, sw as usize, sh as usize, ys, uvs, dw, dh);
            }
            for y in 0..th {
                let sy = ((y as f32 / scale) as usize).min(sh as usize - 1);
                let srow = &src[sy * stride..];
                let yrow = &mut ys[(oy + y) * dw + ox..];
                let chroma = y % 2 == 0;
                let uvrow_start = ((oy + y) / 2) * dw + ox;
                for (x, &sx) in xmap.iter().enumerate() {
                    let p = &srow[sx * 4..sx * 4 + 3];
                    let (r, g, b) = (p[0] as i32, p[1] as i32, p[2] as i32);
                    yrow[x] = (((66 * r + 129 * g + 25 * b + 128) >> 8) + 16) as u8;
                    if chroma && x % 2 == 0 {
                        let u = ((-38 * r - 74 * g + 112 * b + 128) >> 8) + 128;
                        let v = ((112 * r - 94 * g - 18 * b + 128) >> 8) + 128;
                        uvs[uvrow_start + x] = u.clamp(0, 255) as u8;
                        uvs[uvrow_start + x + 1] = v.clamp(0, 255) as u8;
                    }
                }
            }
            let h = wr.header();
            h.seq.fetch_add(1, Ordering::AcqRel);
            wr.data()[..shared::FRAME_BYTES].copy_from_slice(scratch);
            h.seq.fetch_add(1, Ordering::AcqRel);
            h.frame_ms.store(shared::now_ms(), Ordering::Release);
        });
    }

    /// Whether a video app is reading the camera right now.
    pub fn wants_frames() -> bool {
        STATE
            .lock()
            .writer
            .as_ref()
            .map(|w| w.in_use())
            .unwrap_or(false)
    }

    /// Cover-scales the picture into a 32×18 grid of averaged, dimmed
    /// colors and stretches it smoothly over the whole frame (a cheap blur).
    fn paint_blur_background(
        src: &[u8],
        sw: usize,
        sh: usize,
        ys: &mut [u8],
        uvs: &mut [u8],
        dw: usize,
        dh: usize,
    ) {
        const GW: usize = 32;
        const GH: usize = 18;
        let cs = (dw as f32 / sw as f32).max(dh as f32 / sh as f32);
        let offx = (dw as f32 - sw as f32 * cs) / 2.0;
        let offy = (dh as f32 - sh as f32 * cs) / 2.0;
        let mut grid = [[0f32; 3]; GW * GH];
        for gy in 0..GH {
            for gx in 0..GW {
                let (mut r, mut g, mut b) = (0u32, 0u32, 0u32);
                for k in 0..16 {
                    let dx = (gx as f32 + (k % 4) as f32 / 4.0 + 0.125) * dw as f32 / GW as f32;
                    let dy = (gy as f32 + (k / 4) as f32 / 4.0 + 0.125) * dh as f32 / GH as f32;
                    let sx = (((dx - offx) / cs) as usize).min(sw - 1);
                    let sy = (((dy - offy) / cs) as usize).min(sh - 1);
                    let i = (sy * sw + sx) * 4;
                    r += src[i] as u32;
                    g += src[i + 1] as u32;
                    b += src[i + 2] as u32;
                }
                let (r, g, b) = (r as f32 / 16.0, g as f32 / 16.0, b as f32 / 16.0);
                let dim = 0.45;
                grid[gy * GW + gx] = [
                    (16.0 + (0.257 * r + 0.504 * g + 0.098 * b)) * dim + 16.0 * (1.0 - dim),
                    128.0 + (-0.148 * r - 0.291 * g + 0.439 * b) * dim,
                    128.0 + (0.439 * r - 0.368 * g - 0.071 * b) * dim,
                ];
            }
        }
        let sample = |x: f32, y: f32, c: usize| -> f32 {
            let fx = (x * GW as f32 - 0.5).clamp(0.0, (GW - 1) as f32);
            let fy = (y * GH as f32 - 0.5).clamp(0.0, (GH - 1) as f32);
            let (x0, y0) = (fx as usize, fy as usize);
            let (x1, y1) = ((x0 + 1).min(GW - 1), (y0 + 1).min(GH - 1));
            let (tx, ty) = (fx - x0 as f32, fy - y0 as f32);
            let a = grid[y0 * GW + x0][c] * (1.0 - tx) + grid[y0 * GW + x1][c] * tx;
            let b = grid[y1 * GW + x0][c] * (1.0 - tx) + grid[y1 * GW + x1][c] * tx;
            a * (1.0 - ty) + b * ty
        };
        for y in 0..dh {
            let fy = (y as f32 + 0.5) / dh as f32;
            for x in 0..dw {
                ys[y * dw + x] = sample((x as f32 + 0.5) / dw as f32, fy, 0) as u8;
            }
        }
        for y in 0..dh / 2 {
            let fy = (y as f32 * 2.0 + 1.0) / dh as f32;
            for x in (0..dw).step_by(2) {
                let fx = (x as f32 + 1.0) / dw as f32;
                uvs[y * dw + x] = sample(fx, fy, 1) as u8;
                uvs[y * dw + x + 1] = sample(fx, fy, 2) as u8;
            }
        }
    }

    fn registered_path() -> Option<String> {
        let key = w(&format!(
            "Software\\Classes\\CLSID\\{}\\InprocServer32",
            shared::CLSID_STR
        ));
        let mut buf = [0u16; 1024];
        let mut len = (buf.len() * 2) as u32;
        unsafe {
            RegGetValueW(
                HKEY_LOCAL_MACHINE,
                PCWSTR(key.as_ptr()),
                PCWSTR::null(),
                RRF_RT_REG_SZ,
                None,
                Some(buf.as_mut_ptr() as *mut c_void),
                Some(&mut len),
            )
            .ok()
            .ok()?;
        }
        let n = buf.iter().position(|&c| c == 0).unwrap_or(0);
        let path = String::from_utf16_lossy(&buf[..n]);
        std::path::Path::new(&path).exists().then_some(path)
    }

    type CreateFn = unsafe extern "system" fn(
        MFVirtualCameraType,
        MFVirtualCameraLifetime,
        MFVirtualCameraAccess,
        PCWSTR,
        PCWSTR,
        *const GUID,
        u32,
        *mut *mut c_void,
    ) -> HRESULT;

    /// Loaded at runtime so Rabt still starts on Windows 10.
    fn create_fn() -> Option<CreateFn> {
        unsafe {
            let lib: HMODULE = LoadLibraryW(windows::core::w!("mfsensorgroup.dll")).ok()?;
            let f = GetProcAddress(lib, s!("MFCreateVirtualCamera"))?;
            Some(std::mem::transmute::<
                unsafe extern "system" fn() -> isize,
                CreateFn,
            >(f))
        }
    }

    fn create_camera(create: CreateFn, name: &str) -> windows::core::Result<IMFVirtualCamera> {
        let name = w(name);
        let clsid = w(shared::CLSID_STR);
        let mut raw = std::ptr::null_mut();
        unsafe {
            create(
                MFVirtualCameraType_SoftwareCameraSource,
                MFVirtualCameraLifetime_Session,
                MFVirtualCameraAccess_CurrentUser,
                PCWSTR(name.as_ptr()),
                PCWSTR(clsid.as_ptr()),
                std::ptr::null(),
                0,
                &mut raw,
            )
            .ok()?;
            let cam = IMFVirtualCamera::from_raw(raw);
            cam.Start(None)?;
            Ok(cam)
        }
    }

    pub fn spawn(shared: SharedRef) {
        std::thread::Builder::new()
            .name("rabt-vcam".into())
            .spawn(move || run(shared))
            .expect("spawn vcam thread");
    }

    fn run(shared: SharedRef) {
        unsafe {
            let _ = CoInitializeEx(None, COINIT_MULTITHREADED);
            let _ = MFStartup(MF_VERSION, MFSTARTUP_FULL);
        }
        let Some(create) = create_fn() else {
            set_status(VcamStatus::Unsupported(
                "The built-in virtual camera needs Windows 11. The preview above shows the live feed."
                    .into(),
            ));
            return;
        };
        let mut camera: Option<(IMFVirtualCamera, String)> = None;
        let mut failed_name: Option<String> = None;
        // Starting the camera can fail for a moment (the Frame Server
        // restarting, a rename racing an app): retry a few times before
        // asking for setup.
        let mut failures = 0u32;
        let mut retry_at = std::time::Instant::now();
        loop {
            if registered_path().is_none() {
                if let Some((cam, _)) = camera.take() {
                    unsafe {
                        let _ = cam.Remove();
                    }
                }
                if !matches!(STATE.lock().status, VcamStatus::Busy(ref s) if !s.is_empty()) {
                    set_status(VcamStatus::NeedsSetup(
                        "One-time setup adds Rabt as a camera in every app. Windows will ask for \
                         administrator approval once."
                            .into(),
                    ));
                }
                std::thread::sleep(Duration::from_secs(1));
                continue;
            }

            // Renaming removes and re-adds the camera, which apps notice and
            // which can fail, so follow only a phone that is sending video;
            // otherwise keep whatever name the camera has.
            let want = camera_name(&shared)
                .or_else(|| camera.as_ref().map(|(_, n)| n.clone()))
                .unwrap_or_else(|| "Rabt Camera".into());
            let in_use = STATE
                .lock()
                .writer
                .as_ref()
                .map(|w| w.in_use())
                .unwrap_or(false);
            let differs = camera.as_ref().map(|(_, n)| *n != want).unwrap_or(true);
            // Renaming re-creates the camera, so never do it while an app uses it.
            // After a fresh setup, try again even if this name failed before.
            if RETRY.swap(false, Ordering::AcqRel) {
                failed_name = None;
                failures = 0;
            }
            if failed_name.is_some() && failures < 5 && std::time::Instant::now() >= retry_at {
                failed_name = None;
            }
            if differs && !in_use && failed_name.as_deref() != Some(&want) {
                if let Some((cam, _)) = camera.take() {
                    unsafe {
                        let _ = cam.Remove();
                    }
                    STATE.lock().writer = None;
                }
                match create_camera(create, &want) {
                    Ok(cam) => {
                        shared.log(format!("Virtual camera ready: \"{want}\""));
                        set_status(VcamStatus::Ready(want.clone()));
                        camera = Some((cam, want));
                        failed_name = None;
                        failures = 0;
                    }
                    Err(e) => {
                        let msg = format!("Could not start the virtual camera: {}", e.message());
                        shared.log(msg.clone());
                        failures += 1;
                        if failures < 5 {
                            set_status(VcamStatus::Busy("Starting the virtual camera…".into()));
                            retry_at = std::time::Instant::now()
                                + Duration::from_secs(2 * failures as u64);
                        } else {
                            set_status(VcamStatus::NeedsSetup(msg));
                        }
                        failed_name = Some(want);
                    }
                }
            }

            // The source DLL creates the shared frame slot once an app opens
            // the camera; attach to it when it appears.
            {
                let mut st = STATE.lock();
                if st.writer.is_none() && camera.is_some() {
                    st.writer = Writer::open();
                }
            }
            std::thread::sleep(Duration::from_millis(700));
        }
    }

    /// Starts the one-time setup: copies the camera DLL to ProgramData and
    /// registers it, and renames the virtual audio cable to "Rabt
    /// Microphone" — all in one administrator prompt.
    pub fn start_setup(shared: SharedRef) {
        set_status(VcamStatus::Busy(
            "Approve the Windows prompt to finish setup…".into(),
        ));
        std::thread::spawn(move || {
            let result = run_elevated(&["--elevated-setup", "camera", "audio"]);
            match result {
                Ok(()) => {
                    shared.log("Virtual camera installed");
                    RETRY.store(true, Ordering::Release);
                }
                Err(e) => {
                    shared.log(format!("Camera setup failed: {e:#}"));
                    set_status(VcamStatus::NeedsSetup(format!("Setup failed: {e:#}")));
                }
            }
            shared.repaint();
        });
    }

    /// Runs this executable again with administrator rights and waits.
    pub fn run_elevated(args: &[&str]) -> anyhow::Result<()> {
        use std::os::windows::process::CommandExt;
        let exe = std::env::current_exe()?;
        let arg_list = args
            .iter()
            .map(|a| format!("'{a}'"))
            .collect::<Vec<_>>()
            .join(",");
        let script = format!(
            "$p = Start-Process -FilePath '{}' -ArgumentList {arg_list} -Verb RunAs -Wait -PassThru -WindowStyle Hidden; exit $p.ExitCode",
            exe.display()
        );
        let reason_file = crate::config::config_dir()
            .ok()
            .map(|d| d.join("setup-error.txt"));
        if let Some(f) = &reason_file {
            let _ = std::fs::remove_file(f);
        }
        let status = std::process::Command::new("powershell")
            .args(["-NoProfile", "-NonInteractive", "-Command", &script])
            .creation_flags(0x0800_0000)
            .status()?;
        if status.success() {
            return Ok(());
        }
        match reason_file.and_then(|f| std::fs::read_to_string(f).ok()) {
            Some(reason) if !reason.trim().is_empty() => anyhow::bail!("{}", reason.trim()),
            _ => anyhow::bail!("setup was cancelled at the Windows prompt"),
        }
    }

    /// Runs inside the elevated process: `--elevated-setup camera audio`.
    pub fn elevated_setup(what: &[String]) -> anyhow::Result<()> {
        if let Some(installer) = what.iter().find_map(|w| w.strip_prefix("vbcable=")) {
            crate::vmic::install_vbcable(installer)?;
        }
        if what.iter().any(|w| w == "camera") {
            install_camera()?;
        }
        if what.iter().any(|w| w == "audio") {
            crate::vmic::rename_endpoints()?;
        }
        Ok(())
    }

    fn install_camera() -> anyhow::Result<()> {
        use anyhow::Context;
        let exe = std::env::current_exe()?;
        let src = exe.with_file_name("rabt_vcam.dll");
        anyhow::ensure!(
            src.exists(),
            "rabt_vcam.dll is missing next to rabt-desktop.exe"
        );
        let dir = std::path::PathBuf::from(
            std::env::var("ProgramData").unwrap_or_else(|_| "C:\\ProgramData".into()),
        )
        .join("Rabt");
        std::fs::create_dir_all(&dir)?;
        // Each build gets its own file name. The DLL already installed is
        // usually loaded (by the Frame Server, by apps, by Rabt itself) and
        // can't be overwritten; a new name never needs to be.
        let bytes = std::fs::read(&src).context("reading rabt_vcam.dll")?;
        let dst = dir.join(format!("rabt_vcam-{:016x}.dll", fnv1a(&bytes)));
        if std::fs::read(&dst).ok().as_deref() != Some(&bytes[..]) {
            std::fs::write(&dst, &bytes).context("copying rabt_vcam.dll")?;
        }
        // The Frame Server runs as LocalService; let it read the DLL.
        let _ = std::process::Command::new("icacls")
            .arg(&dst)
            .args(["/grant", "*S-1-5-19:(RX)", "/grant", "*S-1-15-2-1:(RX)"])
            .status();
        unsafe {
            let p = w(&dst.to_string_lossy());
            let lib = LoadLibraryW(PCWSTR(p.as_ptr())).context("loading rabt_vcam.dll")?;
            let f = GetProcAddress(lib, s!("DllRegisterServer"))
                .context("DllRegisterServer missing")?;
            let register: unsafe extern "system" fn() -> HRESULT = std::mem::transmute(f);
            register().ok().context("registering the camera")?;
        }
        // Older copies: removed once nothing has them loaded any more.
        if let Ok(entries) = std::fs::read_dir(&dir) {
            for e in entries.flatten() {
                let name = e.file_name().to_string_lossy().to_lowercase();
                if name.starts_with("rabt_vcam") && name.ends_with(".dll") && e.path() != dst {
                    let _ = std::fs::remove_file(e.path());
                }
            }
        }
        Ok(())
    }

    /// FNV-1a: a stable fingerprint of the DLL's contents for its file name.
    fn fnv1a(bytes: &[u8]) -> u64 {
        bytes.iter().fold(0xcbf2_9ce4_8422_2325, |h, &b| {
            (h ^ b as u64).wrapping_mul(0x0000_0100_0000_01b3)
        })
    }
}
