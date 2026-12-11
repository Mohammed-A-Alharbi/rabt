//! "Start Rabt when I sign in" for Windows, macOS and Linux. Uses only
//! per-user locations, so no administrator rights are needed.

use anyhow::Result;

/// Command-line flag added when Rabt is started at sign-in.
pub const FLAG: &str = "--autostart";

/// Brings the OS setting in line with `enabled` (and the current exe path).
pub fn apply(enabled: bool) -> Result<()> {
    let exe = std::env::current_exe()?;
    if enabled { enable(&exe) } else { disable() }
}

#[cfg(windows)]
const RUN_KEY: &str = r"Software\Microsoft\Windows\CurrentVersion\Run";

#[cfg(windows)]
fn enable(exe: &std::path::Path) -> Result<()> {
    use windows::Win32::System::Registry::*;
    use windows::core::PCWSTR;
    let key: Vec<u16> = RUN_KEY.encode_utf16().chain(Some(0)).collect();
    let name: Vec<u16> = "Rabt".encode_utf16().chain(Some(0)).collect();
    let value: Vec<u16> = format!("\"{}\" {FLAG}", exe.display())
        .encode_utf16()
        .chain(Some(0))
        .collect();
    unsafe {
        let bytes = std::slice::from_raw_parts(value.as_ptr() as *const u8, value.len() * 2);
        RegSetKeyValueW(
            HKEY_CURRENT_USER,
            PCWSTR(key.as_ptr()),
            PCWSTR(name.as_ptr()),
            REG_SZ.0,
            Some(bytes.as_ptr() as *const _),
            bytes.len() as u32,
        )
        .ok()?;
    }
    Ok(())
}

#[cfg(windows)]
fn disable() -> Result<()> {
    use windows::Win32::System::Registry::*;
    use windows::core::PCWSTR;
    let key: Vec<u16> = RUN_KEY.encode_utf16().chain(Some(0)).collect();
    let name: Vec<u16> = "Rabt".encode_utf16().chain(Some(0)).collect();
    unsafe {
        let _ = RegDeleteKeyValueW(
            HKEY_CURRENT_USER,
            PCWSTR(key.as_ptr()),
            PCWSTR(name.as_ptr()),
        );
    }
    Ok(())
}

#[cfg(target_os = "macos")]
fn plist_path() -> Option<std::path::PathBuf> {
    directories::BaseDirs::new().map(|d| {
        d.home_dir()
            .join("Library/LaunchAgents/io.github.rabt.desktop.plist")
    })
}

#[cfg(target_os = "macos")]
fn enable(exe: &std::path::Path) -> Result<()> {
    let path = plist_path().ok_or_else(|| anyhow::anyhow!("no home folder"))?;
    std::fs::create_dir_all(path.parent().unwrap())?;
    std::fs::write(
        &path,
        format!(
            r#"<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>io.github.rabt.desktop</string>
  <key>ProgramArguments</key><array><string>{}</string><string>{FLAG}</string></array>
  <key>RunAtLoad</key><true/>
</dict></plist>
"#,
            exe.display()
        ),
    )?;
    Ok(())
}

#[cfg(target_os = "macos")]
fn disable() -> Result<()> {
    if let Some(p) = plist_path() {
        let _ = std::fs::remove_file(p);
    }
    Ok(())
}

#[cfg(all(unix, not(target_os = "macos")))]
fn desktop_path() -> Option<std::path::PathBuf> {
    directories::BaseDirs::new().map(|d| d.config_dir().join("autostart/rabt.desktop"))
}

#[cfg(all(unix, not(target_os = "macos")))]
fn enable(exe: &std::path::Path) -> Result<()> {
    let path = desktop_path().ok_or_else(|| anyhow::anyhow!("no config folder"))?;
    std::fs::create_dir_all(path.parent().unwrap())?;
    std::fs::write(
        &path,
        format!(
            "[Desktop Entry]\nType=Application\nName=Rabt\nExec=\"{}\" {FLAG}\nIcon=rabt\n\
             X-GNOME-Autostart-enabled=true\n",
            exe.display()
        ),
    )?;
    Ok(())
}

#[cfg(all(unix, not(target_os = "macos")))]
fn disable() -> Result<()> {
    if let Some(p) = desktop_path() {
        let _ = std::fs::remove_file(p);
    }
    Ok(())
}
