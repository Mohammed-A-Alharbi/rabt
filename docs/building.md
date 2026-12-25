# Building from source

## Desktop (Rust)

Requirements: [Rust](https://rustup.rs) (stable, edition 2024). The window is a
[Tauri 2](https://tauri.app) webview, but there is **no Node.js or npm step**: the page in
`desktop/ui/` is plain HTML, CSS and JavaScript, embedded into the binary by `cargo build`.

| OS | Extra packages |
| --- | --- |
| Windows | Visual Studio Build Tools (C++ workload). WebView2 ships with Windows 11 and current Windows 10. |
| macOS | Xcode Command Line Tools (`xcode-select --install`) |
| Debian/Ubuntu | `sudo apt install pkg-config libasound2-dev libxkbcommon-dev libx11-dev libxi-dev libxtst-dev libxdo-dev libwebkit2gtk-4.1-dev libgtk-3-dev librsvg2-dev libsoup-3.0-dev` |
| Fedora | `sudo dnf install alsa-lib-devel libxkbcommon-devel libX11-devel libXi-devel libXtst-devel libxdo-devel webkit2gtk4.1-devel gtk3-devel librsvg2-devel libsoup3-devel` |

```bash
cd desktop
cargo run                    # debug build with window
cargo run -- --headless      # terminal only
cargo test
cargo clippy --all-targets -- -D warnings
cargo build --release        # target/release/rabt-desktop
```

Changing the window: edit `desktop/ui/` (index.html, style.css, app.js) and run again.
Right-click → *Inspect* is available in debug builds.

Useful environment variables:

| Variable | Effect |
| --- | --- |
| `RUST_LOG=rabt_desktop=debug` | Verbose logs |
| `RABT_CONFIG_DIR=/some/dir` | Use another config folder (portable mode, testing several instances) |

## Mobile (Flutter)

Requirements: [Flutter](https://docs.flutter.dev/get-started/install) stable (Dart ≥ 3.13),
Android Studio / Android SDK for Android, Xcode 16+ on a Mac for iOS.

```bash
cd mobile
flutter pub get
flutter analyze
flutter test
flutter run                  # on a connected phone
flutter build apk --release  # Android
flutter build ios --release  # iOS (needs signing, see below)
```

### iOS signing

Open `mobile/ios/Runner.xcworkspace` in Xcode → *Runner* target → *Signing & Capabilities* →
choose your Team. Xcode stores this in your local project settings; please don't commit your
Team ID. To receive LAN discovery broadcasts on iOS you also need Apple's
`com.apple.developer.networking.multicast` entitlement; without it, use QR pairing.

### Android signing

Debug builds and contributor release builds are signed with the debug key automatically.
For a real release key see [releasing.md](releasing.md).

## Developing on more than one computer

Rabt is developed on Windows and on a 64-bit Raspberry Pi. What is released must not depend on which one was used:

- Use Flutter 3.47.8, the version in `.github/workflows/ci.yml`, and Rust from [rustup](https://rustup.rs), not from the Linux distribution.
- Commit `Cargo.lock` and `pubspec.lock`, and build releases with `--locked`.
- Linux means x86-64 and ARM64. Do not write one processor into paths, packages or downloads.
- File names differ by capitals on Linux. Do not use paths of one computer.
- On a Raspberry Pi with 4 GB, build with `CARGO_BUILD_JOBS=2`.
- Release the phone app only where the release key is. Phones refuse an update signed with another key.
  A build without it uses the debug key of whichever computer made it: 0.1.0 and 0.2.0 were signed
  with two different ones, so 0.2.0 does not install over 0.1.0. Create the release key before the
  next release ([releasing.md](releasing.md)).

## Running both locally

1. `cargo run` in `desktop/`.
2. `flutter run` in `mobile/` with your phone on the same Wi-Fi (or USB + `adb reverse tcp:47800 tcp:47800`).
3. Scan the QR code shown in the desktop window.

An Android emulator can reach the host through `10.0.2.2`: use *Manual* pairing with that address.
