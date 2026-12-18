//! USB support for Android: `adb reverse tcp:PORT tcp:PORT` makes the
//! phone's `127.0.0.1:PORT` reach this computer over the USB cable.
//!
//! iPhone/iPad over USB is not implemented yet (see docs/usb.md).

use std::path::PathBuf;
use std::process::Command;
use std::time::Duration;

use crate::state::SharedRef;

fn adb_path() -> Option<PathBuf> {
    let exe = if cfg!(windows) { "adb.exe" } else { "adb" };
    let mut candidates: Vec<PathBuf> = std::env::var_os("PATH")
        .map(|p| std::env::split_paths(&p).map(|d| d.join(exe)).collect())
        .unwrap_or_default();
    let mut sdks: Vec<PathBuf> = ["ANDROID_HOME", "ANDROID_SDK_ROOT"]
        .into_iter()
        .filter_map(std::env::var_os)
        .map(PathBuf::from)
        .collect();
    // Where Android Studio installs the SDK. It doesn't add platform-tools
    // to PATH, so without these adb is "not installed" for most people.
    if let Some(local) = std::env::var_os("LOCALAPPDATA") {
        sdks.push(PathBuf::from(local).join("Android").join("Sdk"));
    }
    if let Some(home) = std::env::var_os("HOME").or_else(|| std::env::var_os("USERPROFILE")) {
        let home = PathBuf::from(home);
        sdks.push(home.join("Library").join("Android").join("sdk")); // macOS
        sdks.push(home.join("Android").join("Sdk")); // Linux
    }
    candidates.extend(sdks.into_iter().map(|s| s.join("platform-tools").join(exe)));
    candidates.into_iter().find(|p| p.is_file())
}

fn run(adb: &PathBuf, args: &[&str]) -> Option<String> {
    let mut cmd = Command::new(adb);
    cmd.args(args);
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        const CREATE_NO_WINDOW: u32 = 0x0800_0000;
        cmd.creation_flags(CREATE_NO_WINDOW);
    }
    let out = cmd.output().ok()?;
    out.status
        .success()
        .then(|| String::from_utf8_lossy(&out.stdout).into_owned())
}

/// Background loop; cheap when disabled or when no phone is plugged in.
pub fn spawn(shared: SharedRef) {
    std::thread::Builder::new()
        .name("rabt-usb".into())
        .spawn(move || {
            let mut last_devices = String::new();
            loop {
                std::thread::sleep(Duration::from_secs(3));
                if !shared.inner.lock().config.adb_reverse {
                    set_status(&shared, "Off");
                    last_devices.clear();
                    continue;
                }
                let Some(adb) = adb_path() else {
                    set_status(
                        &shared,
                        "adb not installed (optional; USB tethering needs nothing)",
                    );
                    continue;
                };
                let devices: Vec<String> = run(&adb, &["devices"])
                    .unwrap_or_default()
                    .lines()
                    .skip(1)
                    .filter(|l| l.ends_with("\tdevice"))
                    .map(|l| l.split('\t').next().unwrap_or_default().to_string())
                    .collect();
                if devices.is_empty() {
                    set_status(&shared, "No Android device on USB");
                    last_devices.clear();
                    continue;
                }
                let key = devices.join(",");
                if key != last_devices {
                    let port = format!("tcp:{}", shared.port);
                    for serial in &devices {
                        if run(&adb, &["-s", serial, "reverse", &port, &port]).is_some() {
                            shared.log(format!("USB ready for Android device {serial}"));
                        }
                    }
                    last_devices = key;
                }
                set_status(
                    &shared,
                    &format!("Ready ({} Android device(s))", devices.len()),
                );
            }
        })
        .expect("spawn usb thread");
}

fn set_status(shared: &SharedRef, s: &str) {
    let mut inner = shared.inner.lock();
    if inner.usb_status != s {
        inner.usb_status = s.to_string();
        drop(inner);
        shared.repaint();
    }
}
