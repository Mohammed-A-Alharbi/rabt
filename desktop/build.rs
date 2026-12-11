//! Tauri build step: embeds the page config, the app icon and version info.
fn main() {
    let windows = tauri_build::WindowsAttributes::new().window_icon_path("assets/rabt.ico");
    tauri_build::try_build(tauri_build::Attributes::new().windows_attributes(windows))
        .expect("tauri build step");
}
