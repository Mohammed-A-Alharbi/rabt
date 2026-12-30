//! Rabt Desktop — turns your phone into a trackpad, keyboard, microphone
//! and camera for this computer.
//!
//! Run with `--headless` to skip the window and print the pairing QR code
//! in the terminal instead.

// Hide the console window on Windows release builds.
#![cfg_attr(all(windows, not(debug_assertions)), windows_subsystem = "windows")]

mod audio;
mod autostart;
mod bridge;
mod config;
mod discovery;
mod i18n;
mod input;
mod perf;
mod priority;
mod protocol;
mod secure_input;
mod server;
mod state;
#[cfg(target_os = "linux")]
mod uinput;
mod usb;
mod vcam;
mod video;
mod vmic;

use anyhow::Result;

use crate::state::Shared;

struct Args {
    headless: bool,
    port: Option<u16>,
    /// Started by the OS at sign-in.
    autostart: bool,
}

fn parse_args() -> Args {
    let mut args = Args {
        headless: false,
        port: None,
        autostart: false,
    };
    let mut it = std::env::args().skip(1);
    while let Some(a) = it.next() {
        match a.as_str() {
            "--headless" => args.headless = true,
            "--port" => args.port = it.next().and_then(|p| p.parse().ok()),
            autostart::FLAG => args.autostart = true,
            "--version" | "-V" => {
                println!("rabt-desktop {}", env!("CARGO_PKG_VERSION"));
                std::process::exit(0);
            }
            "--help" | "-h" => {
                println!(
                    "rabt-desktop {}\n\nUSAGE: rabt-desktop [--headless] [--port N]\n\n  \
                     --headless   run without a window, print pairing info to the terminal\n  \
                     --port N     listen on port N (default {})",
                    env!("CARGO_PKG_VERSION"),
                    protocol::DEFAULT_PORT
                );
                std::process::exit(0);
            }
            other => eprintln!("ignoring unknown argument {other}"),
        }
    }
    args
}

/// Logs to the console and to `rabt.log` in the settings folder (release
/// builds on Windows have no console). The file is trimmed at startup.
fn init_logging() {
    use tracing_subscriber::prelude::*;
    let filter = || {
        tracing_subscriber::EnvFilter::try_from_default_env()
            .unwrap_or_else(|_| "rabt_desktop=info".into())
    };
    let file = config::config_dir().ok().and_then(|dir| {
        let path = dir.join("rabt.log");
        if std::fs::metadata(&path)
            .map(|m| m.len() > 2_000_000)
            .unwrap_or(false)
        {
            let _ = std::fs::rename(&path, dir.join("rabt.old.log"));
        }
        std::fs::OpenOptions::new()
            .create(true)
            .append(true)
            .open(path)
            .ok()
    });
    let file_layer = file.map(|f| {
        tracing_subscriber::fmt::layer()
            .with_ansi(false)
            .with_writer(std::sync::Mutex::new(f))
            .with_filter(filter())
    });
    tracing_subscriber::registry()
        .with(tracing_subscriber::fmt::layer().with_filter(filter()))
        .with(file_layer)
        .init();
}

fn main() -> Result<()> {
    init_logging();
    // Panics on the window thread can be swallowed by the windowing library;
    // always record them.
    let default_hook = std::panic::take_hook();
    std::panic::set_hook(Box::new(move |info| {
        tracing::error!(
            "panic on thread {:?}: {info}\n{}",
            std::thread::current().name(),
            std::backtrace::Backtrace::force_capture()
        );
        default_hook(info);
    }));

    // Elevated helper mode (one-time virtual camera / microphone setup).
    #[cfg(windows)]
    {
        let raw: Vec<String> = std::env::args().skip(1).collect();
        if raw.first().map(String::as_str) == Some("--elevated-setup") {
            let r = vcam::elevated_setup(&raw[1..])
                .and_then(|()| secure_input::elevated_setup(&raw[1..]));
            if let Err(e) = r {
                tracing::error!("setup failed: {e:#}");
                // The app that asked waits for this process; it reads the
                // reason from here (an exit code alone says nothing).
                if let Ok(dir) = config::config_dir() {
                    let _ = std::fs::write(dir.join("setup-error.txt"), format!("{e:#}"));
                }
                std::process::exit(1);
            }
            return Ok(());
        }
        // The optional sign-in screen service and its helper (see secure_input.rs).
        match raw.first().map(String::as_str) {
            Some("--service") => return secure_input::run_service(),
            Some("--secure-input") => return secure_input::run_helper(),
            _ => {}
        }
    }

    let args = parse_args();

    #[cfg(target_os = "linux")]
    route_audio_to_virtual_mic();

    let dir = config::config_dir()?;
    let mut cfg = config::Config::load(&dir);
    if let Some(p) = args.port {
        cfg.port = p;
    }
    let identity = config::Identity::load_or_create(&dir)?;
    // Keep the sign-in entry in step with the setting (and the exe path).
    if let Err(e) = autostart::apply(cfg.autostart) {
        tracing::warn!("autostart: {e:#}");
    }
    // Stay in the tray (menu bar on macOS) until asked, whether started at
    // sign-in or by hand. Until a phone has been paired the window opens, so
    // a first run shows the pairing code instead of nothing.
    let paired = !config::load_trusted(&dir).is_empty();
    let start_hidden = cfg.start_minimized && (args.autostart || paired);
    let input = input::spawn();
    let audio = audio::spawn(cfg.audio_output.clone());
    audio.set_gain(cfg.mic_gain);
    i18n::set_arabic(i18n::resolve(&cfg.language));
    let shared = Shared::new(dir, cfg, identity.fingerprint.clone(), input, audio);

    // Network runs on its own runtime thread; the window owns the main
    // thread (required on macOS). In window mode this only runs once the
    // single-instance check has passed, so a second launch does nothing but
    // bring the first one forward.
    let start_workers = move |shared: state::SharedRef| {
        vmic::start_tidy();
        let net_shared = shared.clone();
        std::thread::Builder::new()
            .name("rabt-net".into())
            .spawn(move || {
                let rt = tokio::runtime::Builder::new_multi_thread()
                    .worker_threads(2)
                    .enable_all()
                    .build()
                    .expect("tokio runtime");
                rt.block_on(async move {
                    tokio::spawn(discovery::run(net_shared.clone()));
                    if let Err(e) = server::run(net_shared.clone(), identity).await {
                        net_shared.log(format!("Server stopped: {e:#}"));
                        tracing::error!("server error: {e:#}");
                    }
                });
            })
            .expect("spawn network thread");
        usb::spawn(shared.clone());
        vcam::spawn(shared.clone());
        video::spawn(shared);
    };

    if args.headless {
        start_workers(shared.clone());
        run_headless(shared);
    }

    bridge::run(shared, start_hidden, start_workers)
}

fn run_headless(shared: state::SharedRef) -> ! {
    let mut last_code = String::new();
    loop {
        let code = shared.inner.lock().pair_code.clone();
        if code != last_code {
            let uri = shared.pairing_uri();
            println!(
                "\nRabt is running as \"{}\" on port {}",
                shared.name, shared.port
            );
            if let Ok(qr) = qrcode::QrCode::new(uri.as_bytes()) {
                println!(
                    "{}",
                    qr.render::<qrcode::render::unicode::Dense1x2>()
                        .quiet_zone(true)
                        .build()
                );
            }
            println!("Pairing code: {code}");
            println!("Fingerprint:  {}", shared.fingerprint);
            last_code = code;
        }
        std::thread::sleep(std::time::Duration::from_secs(1));
    }
}

/// Linux: if the `rabt_mic` null sink exists, send microphone audio there.
/// Must run before any other thread starts (it sets an env variable).
#[cfg(target_os = "linux")]
fn route_audio_to_virtual_mic() {
    if std::env::var_os("PULSE_SINK").is_some() {
        return;
    }
    let has_sink = std::process::Command::new("pactl")
        .args(["list", "short", "sinks"])
        .output()
        .map(|o| String::from_utf8_lossy(&o.stdout).contains("rabt_mic"))
        .unwrap_or(false);
    if has_sink {
        // SAFETY: called at the very start of main, before any threads exist.
        unsafe { std::env::set_var("PULSE_SINK", "rabt_mic") };
    }
}

/// Linux: create a null sink plus a remapped source named "Rabt Microphone"
/// with PulseAudio / PipeWire (pipewire-pulse). Lasts until logout.
#[cfg(target_os = "linux")]
pub fn linux_virtual_mic() -> Result<()> {
    let run = |args: &[&str]| -> Result<()> {
        let s = std::process::Command::new("pactl").args(args).status()?;
        anyhow::ensure!(s.success(), "pactl {} failed", args.join(" "));
        Ok(())
    };
    run(&[
        "load-module",
        "module-null-sink",
        "sink_name=rabt_mic",
        "sink_properties=device.description=Rabt-Mic-Sink",
    ])?;
    run(&[
        "load-module",
        "module-remap-source",
        "master=rabt_mic.monitor",
        "source_name=rabt_mic_source",
        "source_properties=device.description=Rabt-Microphone",
    ])?;
    Ok(())
}
