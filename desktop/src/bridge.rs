//! The window: a Tauri webview showing `ui/` (HTML, CSS, JS), and the
//! commands that page calls. Everything here is a thin layer over `Shared`;
//! the page asks for a [`Snapshot`] whenever the `changed` event fires.
//!
//! The camera preview is served as the newest JPEG at `rabt://localhost/camera`
//! (`http://rabt.localhost/camera` on Windows), so frames never pass through
//! JSON.

use std::collections::HashMap;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::time::{Duration, Instant};

use serde::{Deserialize, Serialize};
use tauri::{Emitter, Manager};

use crate::i18n::{self, tmsg};
use crate::state::SharedRef;
use crate::{audio, config, vcam, vmic};

type Shared<'a> = tauri::State<'a, SharedRef>;

// ---------------------------------------------------------------- snapshot

#[derive(Serialize)]
pub struct Snapshot {
    name: String,
    version: &'static str,
    os: &'static str,
    port: u16,
    fingerprint: String,
    dir: String,
    arabic: bool,
    config: ConfigView,
    pair_code: String,
    locked: bool,
    addrs: Vec<String>,
    devices: Vec<DeviceView>,
    paired: Vec<PairedView>,
    approval: Option<ApprovalView>,
    mic: MicView,
    camera: CameraView,
    usb_status: String,
    signin: Option<SigninView>,
    logs: Vec<String>,
    perf: Vec<PerfRow>,
    merged: u64,
    scheduling: Vec<String>,
}

#[derive(Serialize)]
struct ConfigView {
    theme: String,
    language: String,
    autostart: bool,
    start_minimized: bool,
    adb_reverse: bool,
    discovery: bool,
    mic_gain: f32,
}

#[derive(Serialize)]
struct DeviceView {
    device_id: String,
    name: String,
    platform: String,
    /// Round trip in ms per link; `None` inside means "connected, not measured yet".
    usb: Option<Option<u32>>,
    wifi: Option<Option<u32>>,
    /// Link each service uses ("USB" / "Wi-Fi"), when in use.
    input: Option<&'static str>,
    mic: Option<&'static str>,
    camera: Option<&'static str>,
}

#[derive(Serialize)]
struct PairedView {
    device_id: String,
    name: String,
    platform: String,
    last_seen: u64,
    online: bool,
}

#[derive(Serialize)]
struct ApprovalView {
    id: u64,
    name: String,
    platform: String,
    addr: String,
}

#[derive(Serialize)]
struct MicView {
    active: bool,
    /// Name apps see for the virtual microphone, if it is set up.
    app_name: Option<String>,
    needs_rename: bool,
    setup: Option<String>,
    setup_running: bool,
}

#[derive(Serialize)]
struct CameraView {
    active: bool,
    fps: u32,
    total: u64,
    seq: u64,
    width: usize,
    height: usize,
    /// `ready`, `busy`, `setup` or `unsupported`.
    vcam: &'static str,
    vcam_text: String,
}

#[derive(Serialize)]
struct SigninView {
    /// `running`, `stopped`, `outdated`, `not_installed`, `busy` or `failed`.
    status: &'static str,
    message: String,
}

#[derive(Serialize)]
struct PerfRow {
    name: String,
    count: u64,
    p50: u64,
    p95: u64,
    p99: u64,
    max: u64,
}

#[tauri::command]
fn snapshot(shared: Shared<'_>) -> Snapshot {
    let inner = shared.inner.lock();
    let mut devices: Vec<DeviceView> = Vec::new();
    for s in &inner.sessions {
        let i = match devices.iter().position(|d| d.device_id == s.device_id) {
            Some(i) => i,
            None => {
                devices.push(DeviceView {
                    device_id: s.device_id.clone(),
                    name: s.name.clone(),
                    platform: s.platform.clone(),
                    usb: None,
                    wifi: None,
                    input: None,
                    mic: None,
                    camera: None,
                });
                devices.len() - 1
            }
        };
        let d = &mut devices[i];
        if s.is_usb() {
            d.usb = Some(s.rtt_ms);
        } else {
            d.wifi = Some(s.rtt_ms);
        }
        if s.input_active() {
            d.input = Some(s.transport());
        }
        if s.audio {
            d.mic = Some(s.transport());
        }
        if s.camera {
            d.camera = Some(s.transport());
        }
    }
    let online: Vec<&str> = inner
        .sessions
        .iter()
        .map(|s| s.device_id.as_str())
        .collect();
    let paired = inner
        .trusted
        .iter()
        .map(|d| PairedView {
            device_id: d.device_id.clone(),
            name: d.name.clone(),
            platform: d.platform.clone(),
            last_seen: d.last_seen,
            online: online.contains(&d.device_id.as_str()),
        })
        .collect();
    let approval = inner.pending_approvals.first().map(|p| ApprovalView {
        id: p.id,
        name: p.name.clone(),
        platform: p.platform.clone(),
        addr: p.addr.clone(),
    });
    let setup = inner.mic_setup.clone();
    let (vcam_kind, vcam_text) = match vcam::status() {
        vcam::VcamStatus::Ready(name) => ("ready", name),
        vcam::VcamStatus::Busy(m) => ("busy", tmsg(&m)),
        vcam::VcamStatus::NeedsSetup(m) => ("setup", tmsg(&m)),
        vcam::VcamStatus::Unsupported(m) => ("unsupported", tmsg(&m)),
    };
    let (seq, width, height) = inner
        .camera
        .as_ref()
        .map(|f| (f.seq, f.width, f.height))
        .unwrap_or_default();
    let cfg = &inner.config;
    Snapshot {
        name: shared.name.clone(),
        version: env!("CARGO_PKG_VERSION"),
        os: std::env::consts::OS,
        port: shared.port,
        fingerprint: shared.fingerprint[..16].to_string(),
        dir: shared.dir.display().to_string(),
        arabic: i18n::rtl(),
        config: ConfigView {
            theme: cfg.theme.clone(),
            language: cfg.language.clone(),
            autostart: cfg.autostart,
            start_minimized: cfg.start_minimized,
            adb_reverse: cfg.adb_reverse,
            discovery: cfg.discovery,
            mic_gain: shared.audio.gain(),
        },
        pair_code: inner.pair_code.clone(),
        locked: inner.locked_until.is_some_and(|t| t > Instant::now()),
        addrs: crate::state::Shared::lan_addrs()
            .iter()
            .map(|a| a.to_string())
            .collect(),
        devices,
        paired,
        approval,
        mic: MicView {
            active: inner.sessions.iter().any(|s| s.audio),
            app_name: vmic::app_facing_name(),
            needs_rename: vmic::needs_rename(),
            setup_running: setup.as_deref().is_some_and(|s| s.ends_with('…')),
            setup: setup.map(|s| tmsg(&s)),
        },
        camera: CameraView {
            active: inner.sessions.iter().any(|s| s.camera),
            fps: inner.camera_fps,
            total: inner.camera_total,
            seq,
            width,
            height,
            vcam: vcam_kind,
            vcam_text,
        },
        usb_status: tmsg(&inner.usb_status),
        signin: signin_view(),
        logs: inner.logs.iter().rev().cloned().collect(),
        perf: crate::perf::all()
            .iter()
            .map(|h| {
                let s = h.snapshot();
                PerfRow {
                    name: tmsg(s.name),
                    count: s.count,
                    p50: s.p50_us,
                    p95: s.p95_us,
                    p99: s.p99_us,
                    max: s.max_us,
                }
            })
            .collect(),
        merged: crate::perf::INPUT_MERGED.load(Ordering::Relaxed),
        scheduling: crate::priority::applied(),
    }
}

#[cfg(windows)]
fn signin_view() -> Option<SigninView> {
    use crate::secure_input::{Status, status};
    let (status, message) = match status() {
        Status::Running => ("running", String::new()),
        Status::Stopped => ("stopped", String::new()),
        Status::Outdated => ("outdated", String::new()),
        Status::NotInstalled => ("not_installed", String::new()),
        Status::Busy(m) => ("busy", tmsg(&m)),
        Status::Failed(m) => ("failed", m),
    };
    Some(SigninView { status, message })
}

#[cfg(not(windows))]
fn signin_view() -> Option<SigninView> {
    None
}

/// English → Arabic for the page; it translates its own text with this.
#[tauri::command]
fn strings() -> HashMap<&'static str, &'static str> {
    i18n::table()
}

/// The pairing QR code as SVG (black on white, or white on black in dark mode).
#[tauri::command]
fn qr(shared: Shared<'_>, dark: bool) -> String {
    let Ok(code) = qrcode::QrCode::new(shared.pairing_uri().as_bytes()) else {
        return String::new();
    };
    let (fg, bg) = if dark {
        ("#ffffff", "#000000")
    } else {
        ("#000000", "#ffffff")
    };
    code.render::<qrcode::render::svg::Color>()
        .quiet_zone(true)
        .dark_color(qrcode::render::svg::Color(fg))
        .light_color(qrcode::render::svg::Color(bg))
        .build()
}

/// Microphone level 0..1 for the meter.
#[tauri::command]
fn mic_level(shared: Shared<'_>) -> f32 {
    shared.audio.decay_level();
    shared.audio.level()
}

/// The page shows the camera preview; keep frames coming for 600 ms.
#[tauri::command]
fn preview_visible() {
    crate::video::preview_visible();
}

// ---------------------------------------------------------------- actions

#[tauri::command]
fn rotate_code(shared: Shared<'_>) {
    shared.rotate_pair_code();
}

#[tauri::command]
fn approve(shared: Shared<'_>, id: u64, allow: bool) {
    let mut inner = shared.inner.lock();
    if let Some(p) = inner.pending_approvals.iter_mut().find(|p| p.id == id)
        && let Some(tx) = p.reply.take()
    {
        let _ = tx.send(allow);
    }
    inner.pending_approvals.retain(|p| p.id != id);
    drop(inner);
    shared.repaint();
}

#[tauri::command]
fn disconnect(shared: Shared<'_>, device_id: String) {
    for s in shared.inner.lock().sessions.iter() {
        if s.device_id == device_id {
            s.kick.notify_one();
        }
    }
}

#[tauri::command]
fn forget(shared: Shared<'_>, device_id: String) {
    let mut inner = shared.inner.lock();
    inner.trusted.retain(|d| d.device_id != device_id);
    for s in inner.sessions.iter().filter(|s| s.device_id == device_id) {
        s.kick.notify_one();
    }
    drop(inner);
    shared.save_trusted();
    shared.log("Removed a paired phone");
}

/// One-time Wi-Fi link: tells a phone on USB this computer's Wi-Fi address.
#[tauri::command]
fn connect_wifi(shared: Shared<'_>, device_id: String) {
    let out = shared
        .inner
        .lock()
        .sessions
        .iter()
        .find(|s| s.device_id == device_id && s.is_usb())
        .map(|s| s.out.clone());
    if let Some(out) = out {
        let _ = out.try_send(crate::server::hosts_msg(&shared, true));
    }
}

/// Settings the page may change; absent fields stay as they are.
#[derive(Deserialize)]
struct ConfigPatch {
    theme: Option<String>,
    language: Option<String>,
    autostart: Option<bool>,
    start_minimized: Option<bool>,
    adb_reverse: Option<bool>,
    discovery: Option<bool>,
}

#[tauri::command]
fn set_config(app: tauri::AppHandle, shared: Shared<'_>, patch: ConfigPatch) {
    let mut inner = shared.inner.lock();
    let cfg = &mut inner.config;
    let before_autostart = cfg.autostart;
    if let Some(v) = patch
        .theme
        .filter(|v| ["system", "light", "dark"].contains(&v.as_str()))
    {
        cfg.theme = v;
    }
    if let Some(v) = patch
        .language
        .filter(|v| ["system", "en", "ar"].contains(&v.as_str()))
    {
        i18n::set_arabic(i18n::resolve(&v));
        cfg.language = v;
        if let Some(menu) = app.try_state::<TrayMenu>() {
            menu.retranslate();
        }
    }
    if let Some(v) = patch.autostart {
        cfg.autostart = v;
    }
    if let Some(v) = patch.start_minimized {
        cfg.start_minimized = v;
    }
    if let Some(v) = patch.adb_reverse {
        cfg.adb_reverse = v;
    }
    if let Some(v) = patch.discovery {
        cfg.discovery = v;
    }
    let autostart = cfg.autostart;
    drop(inner);
    if autostart != before_autostart
        && let Err(e) = crate::autostart::apply(autostart)
    {
        shared.log(format!("Could not change start at sign-in: {e:#}"));
    }
    shared.save_config();
    shared.repaint();
}

/// Volume boost (1.0 = as recorded). Saved when `save` is set, so a slider
/// drag only writes the file once it is let go.
#[tauri::command]
fn set_mic_gain(shared: Shared<'_>, gain: f32, save: bool) {
    shared
        .audio
        .set_gain(gain.clamp(audio::MIN_GAIN, audio::MAX_GAIN));
    if save {
        shared.inner.lock().config.mic_gain = shared.audio.gain();
        shared.save_config();
    }
}

#[tauri::command]
fn reset_defaults(shared: Shared<'_>) {
    let mut inner = shared.inner.lock();
    let port = inner.config.port;
    inner.config = config::Config {
        port,
        ..Default::default()
    };
    let cfg = inner.config.clone();
    drop(inner);
    shared.save_config();
    shared.audio.set_device(None);
    shared.audio.set_gain(cfg.mic_gain);
    i18n::set_arabic(i18n::resolve(&cfg.language));
    let _ = crate::autostart::apply(cfg.autostart);
    shared.log("Settings reset to defaults");
    shared.repaint();
}

#[tauri::command]
fn reset_identity(shared: Shared<'_>) {
    let _ = config::Identity::reset(&shared.dir);
    shared.inner.lock().trusted.clear();
    shared.save_trusted();
    shared.log("Identity reset. Restart Rabt to apply.");
}

#[tauri::command]
fn mic_test_start(shared: Shared<'_>) {
    shared.audio.start_test();
}

/// Peak level of the 4-second recording (played back now), or none.
#[tauri::command]
fn mic_test_finish(shared: Shared<'_>) -> Option<f32> {
    shared.audio.finish_test()
}

#[tauri::command]
fn vmic_setup(shared: Shared<'_>) {
    vmic::start_setup(shared.inner().clone());
}

#[tauri::command]
fn vmic_rename(shared: Shared<'_>) {
    vmic::start_rename(shared.inner().clone());
}

#[tauri::command]
fn vmic_refresh() {
    vmic::refresh();
}

#[tauri::command]
fn vcam_setup(shared: Shared<'_>) {
    vcam::start_setup(shared.inner().clone());
}

#[tauri::command]
fn open_camera_app() {
    #[cfg(windows)]
    let _ = std::process::Command::new("cmd")
        .args(["/C", "start", "microsoft.windows.camera:"])
        .spawn();
}

/// Turns the sign-in screen service on or off (one administrator prompt).
#[tauri::command]
fn signin_set(shared: Shared<'_>, on: bool) {
    #[cfg(windows)]
    {
        let s = shared.inner().clone();
        let done = move || {
            s.log(if on {
                "Sign-in screen input turned on"
            } else {
                "Sign-in screen input turned off"
            });
            s.repaint();
        };
        if on {
            crate::secure_input::install(done);
        } else {
            crate::secure_input::uninstall(done);
        }
    }
    #[cfg(not(windows))]
    let _ = (shared, on);
}

#[tauri::command]
fn perf_reset() {
    crate::perf::reset_all();
}

// ---------------------------------------------------------------- window

/// Set from any thread by `Shared::repaint`; turned into at most one
/// `changed` event per 100 ms.
static DIRTY: AtomicBool = AtomicBool::new(true);
static SHOWN_APPROVAL: AtomicU64 = AtomicU64::new(0);

/// Set once the tray icon exists. Without one (a Linux desktop with no
/// AppIndicator support) closing the window quits and a sign-in start
/// opens minimized, so Rabt is never running with no way back to it.
static HAS_TRAY: AtomicBool = AtomicBool::new(false);

/// The tray menu entries, kept so their text can follow the language setting.
struct TrayMenu {
    open: tauri::menu::MenuItem<tauri::Wry>,
    quit: tauri::menu::MenuItem<tauri::Wry>,
}

impl TrayMenu {
    fn retranslate(&self) {
        let _ = self.open.set_text(tmsg("Open Rabt"));
        let _ = self.quit.set_text(tmsg("Quit Rabt"));
    }
}

pub fn run(
    shared: SharedRef,
    start_hidden: bool,
    start_workers: impl FnOnce(SharedRef) + Send + 'static,
) -> anyhow::Result<()> {
    shared.set_repaint(|| DIRTY.store(true, Ordering::Relaxed));
    let camera_shared = shared.clone();
    let app = tauri::Builder::default()
        // First, so a second launch exits before it starts anything and the
        // running copy shows its window instead.
        .plugin(tauri_plugin_single_instance::init(|app, _args, _cwd| {
            show_main(app);
        }))
        .manage(shared.clone())
        .register_uri_scheme_protocol("rabt", move |_ctx, request| {
            camera_response(&camera_shared, request.uri().path())
        })
        .invoke_handler(tauri::generate_handler![
            snapshot,
            strings,
            qr,
            mic_level,
            preview_visible,
            rotate_code,
            approve,
            disconnect,
            forget,
            connect_wifi,
            set_config,
            set_mic_gain,
            reset_defaults,
            reset_identity,
            mic_test_start,
            mic_test_finish,
            vmic_setup,
            vmic_rename,
            vmic_refresh,
            vcam_setup,
            open_camera_app,
            signin_set,
            perf_reset,
        ])
        .setup(move |app| {
            start_workers(shared.clone());
            match build_tray(app.handle()) {
                Ok(menu) => {
                    app.manage(menu);
                    HAS_TRAY.store(true, Ordering::Relaxed);
                }
                Err(e) => tracing::warn!("no tray icon: {e}"),
            }
            let hidden = start_hidden && HAS_TRAY.load(Ordering::Relaxed);
            let window = tauri::WebviewWindowBuilder::new(
                app,
                "main",
                tauri::WebviewUrl::App("index.html".into()),
            )
            .title("Rabt")
            .inner_size(1040.0, 720.0)
            .min_inner_size(760.0, 520.0)
            .visible(!hidden)
            .build()?;
            if hidden {
                #[cfg(target_os = "macos")]
                let _ = app
                    .handle()
                    .set_activation_policy(tauri::ActivationPolicy::Accessory);
            } else if start_hidden {
                let _ = window.minimize();
            }
            spawn_notifier(app.handle().clone(), shared.clone());
            Ok(())
        })
        .on_window_event(|window, event| {
            // Closing the window keeps Rabt running in the tray, so phones
            // stay connected. "Quit Rabt" in the tray menu ends it.
            if let tauri::WindowEvent::CloseRequested { api, .. } = event
                && HAS_TRAY.load(Ordering::Relaxed)
            {
                api.prevent_close();
                hide_main(window.app_handle());
            }
        })
        .build(tauri::generate_context!())
        .map_err(|e| anyhow::anyhow!("{e}"))?;
    app.run(|_app, _event| {
        // Clicking the Dock icon of a hidden Rabt brings the window back.
        #[cfg(target_os = "macos")]
        if let tauri::RunEvent::Reopen { .. } = _event {
            show_main(_app);
        }
    });
    Ok(())
}

/// The tray (menu bar on macOS) icon: click to open, menu to open or quit.
fn build_tray(app: &tauri::AppHandle) -> Result<TrayMenu, String> {
    use tauri::menu::{Menu, MenuItem, PredefinedMenuItem};
    use tauri::tray::{MouseButton, MouseButtonState, TrayIconBuilder, TrayIconEvent};

    let open = MenuItem::with_id(app, "open", tmsg("Open Rabt"), true, None::<&str>)
        .map_err(|e| e.to_string())?;
    let quit = MenuItem::with_id(app, "quit", tmsg("Quit Rabt"), true, None::<&str>)
        .map_err(|e| e.to_string())?;
    let sep = PredefinedMenuItem::separator(app).map_err(|e| e.to_string())?;
    let menu = Menu::with_items(app, &[&open, &sep, &quit]).map_err(|e| e.to_string())?;
    let mut builder = TrayIconBuilder::with_id("rabt")
        .tooltip("Rabt")
        .menu(&menu)
        .show_menu_on_left_click(false)
        .on_menu_event(|app, event| match event.id().as_ref() {
            "open" => show_main(app),
            "quit" => app.exit(0),
            _ => {}
        })
        .on_tray_icon_event(|tray, event| {
            if let TrayIconEvent::Click {
                button: MouseButton::Left,
                button_state: MouseButtonState::Up,
                ..
            } = event
            {
                show_main(tray.app_handle());
            }
        });
    if let Some(icon) = app.default_window_icon() {
        builder = builder.icon(icon.clone());
    }
    // On Linux the tray needs the AppIndicator library, which panics when it
    // is missing; treat that like any other failure and keep a normal window.
    let app = app.clone();
    std::panic::catch_unwind(std::panic::AssertUnwindSafe(move || builder.build(&app)))
        .map_err(|_| "tray library unavailable".to_string())?
        .map_err(|e| e.to_string())?;
    Ok(TrayMenu { open, quit })
}

/// Brings the window back from the tray, the taskbar or behind other windows.
fn show_main(app: &tauri::AppHandle) {
    #[cfg(target_os = "macos")]
    let _ = app.set_activation_policy(tauri::ActivationPolicy::Regular);
    if let Some(w) = app.get_webview_window("main") {
        let _ = w.unminimize();
        let _ = w.show();
        let _ = w.set_focus();
    }
}

/// Hides the window to the tray (and, on macOS, the Dock icon with it).
fn hide_main(app: &tauri::AppHandle) {
    if let Some(w) = app.get_webview_window("main") {
        let _ = w.hide();
    }
    #[cfg(target_os = "macos")]
    let _ = app.set_activation_policy(tauri::ActivationPolicy::Accessory);
}

/// Tells the page when something changed, and brings the window forward
/// when a phone asks to be allowed.
fn spawn_notifier(app: tauri::AppHandle, shared: SharedRef) {
    std::thread::Builder::new()
        .name("rabt-ui-notify".into())
        .spawn(move || {
            loop {
                std::thread::sleep(Duration::from_millis(100));
                if DIRTY.swap(false, Ordering::Relaxed) {
                    let _ = app.emit("changed", ());
                }
                let pending = shared.inner.lock().pending_approvals.first().map(|p| p.id);
                if let Some(id) = pending
                    && SHOWN_APPROVAL.swap(id, Ordering::Relaxed) != id
                    && let Some(w) = app.get_webview_window("main")
                {
                    show_main(&app);
                    let _ = w.request_user_attention(Some(tauri::UserAttentionType::Critical));
                }
            }
        })
        .expect("spawn ui notifier");
}

/// `GET rabt://localhost/camera`: the newest camera frame as JPEG.
fn camera_response(shared: &SharedRef, path: &str) -> tauri::http::Response<Vec<u8>> {
    let frame: Option<Arc<Vec<u8>>> = if path.starts_with("/camera") {
        shared.inner.lock().camera.as_ref().map(|f| f.jpeg.clone())
    } else {
        None
    };
    let builder = tauri::http::Response::builder()
        .header("Cache-Control", "no-store")
        .header("Access-Control-Allow-Origin", "*");
    match frame {
        Some(jpeg) => builder
            .header("Content-Type", "image/jpeg")
            .body(jpeg.as_ref().clone()),
        None => builder.status(404).body(Vec::new()),
    }
    .unwrap_or_default()
}
