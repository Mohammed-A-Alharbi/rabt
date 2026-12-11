# Roadmap

Rabt stays small on purpose: each item is optional and should not bloat the core.

## Next

- **Native virtual webcam on macOS and Linux** — Camera Extension (macOS) and a v4l2loopback
  writer (Linux). Windows 11 already has it built in.
- **Hardware video encoding** on the phone (H.264 via platform encoders) for higher frame rates.
- **iOS USB transport** through `usbmuxd` (desktop connects to the phone over the cable).
- **Tray / menu-bar icon** (Tauri has this built in) with start-minimized and start-at-login options.
- **Wayland input** through libei / the RemoteDesktop portal.
- **Signed builds**: Windows Authenticode, macOS notarization, store releases.
- **Background microphone** on Android (foreground service).

## Later

- QUIC transport (Quinn) with unreliable datagrams for pointer input, benchmarked against the
  current WebSocket transport on all three desktop OSes.
- Multiple computers at once, and switching between them from the phone.
- Presentation remote mode (laser pointer, next/previous slide).
- Clipboard sync, file transfer, notification relay.
- Custom control surfaces (grids of buttons/sliders per app), shareable as JSON.
- Plugin-style peripheral extensions.
- Localization (Arabic first) and right-to-left layouts in both apps.
