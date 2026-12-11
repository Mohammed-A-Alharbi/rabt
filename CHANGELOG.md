# Changelog

Rabt has two independently versioned releases: **Desktop** (`desktop-vX.Y.Z` tags)
and **Mobile** (`mobile-vX.Y.Z` tags). Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versions follow
[Semantic Versioning](https://semver.org/).

`tools/package_release.py` copies the matching `## [Desktop x.y.z]` or
`## [Mobile x.y.z]` section into each release's `RELEASE_NOTES.md`.

## [Unreleased]

## [Desktop 0.1.1] - 2026-12-12

### Added
- Tray icon (menu bar on macOS). Once a phone is paired, Rabt starts hidden in the tray,
  at sign-in or when launched by hand; click the icon or choose **Open Rabt** to open the
  window. Closing the window hides it there and phones stay connected; **Quit Rabt** in the
  tray menu ends it. Launching Rabt again brings the running copy forward.

## [Desktop 0.1.0] - 2026-12-11

### Added
- Microphone volume boost (100–400 %), saved between runs.
- Trackpad and keyboard input from the phone, with shortcuts adapted to Windows, macOS
  or Linux.
- Phone microphone as a computer microphone ("Rabt Microphone" through a virtual
  audio cable).
- Phone camera with a live preview. On Windows 11 a built-in virtual camera
  ("Rabt – <phone> (USB/Wi‑Fi)") appears in Zoom, Meet and Teams without OBS.
- USB and Wi‑Fi links, also both at once. USB needs nothing installed: the phone shares
  its connection over the cable (USB tethering / Personal Hotspot); `adb reverse` remains an
  option for developers. "Connect via Wi‑Fi"
  links a USB-connected phone over Wi‑Fi in one click.
- Devices page: phones connected now, the services each one uses, and all paired phones.
- Microphone test (record and play back) and camera test (fps, resolution,
  virtual camera).
- Light and dark themes, start at sign-in (on by default), reset to defaults.
- English and Arabic, with the whole window laid out right to left in Arabic
  (Settings → Language: System / English / العربية).
- The window is now a Tauri webview (HTML/CSS/JS in `desktop/ui/`, no npm step) with the
  same design; the camera preview streams the phone's JPEGs instead of decoding them.
- Activity → Performance: live P50/P95/P99 timings for input, camera and microphone.
- Optional "Sign-in screen" setting (Windows): the trackpad and keyboard also work on the
  PIN / password screen while the PC is locked, through a small service (one admin
  prompt). Input errors are no longer logged hundreds of times per second.
- Input thread runs at high priority without power throttling; waiting pointer moves are
  merged so a backlog never replays as a slow trail. Microphone audio uses MMCSS.

### Fixed
- Settings saved by another editor with a UTF-8 byte-order mark (e.g. PowerShell) were
  ignored and later overwritten with defaults.

### Security
- New phones must be allowed on the computer even with the right pairing code.
- Handshake timeouts, connection limits and message size limits for unauthenticated
  peers.

## [Mobile 0.1.0] - unreleased

### Added
- Trackpad: tap, two-finger right-click and scroll, drag, scroll strip, custom
  shortcut buttons.
- Keyboard with live typing and modifier keys matching the computer's OS.
- Microphone and camera as one feature: either or both, mute and hide video without
  disconnecting.
- Camera at 30 fps with a native encoder, HD, front/back, rotation in 90° steps,
  portrait or landscape, mirror.
- USB link on Android and iPhone over USB tethering / Personal Hotspot (no adb needed).
- Pair by QR code, nearby computers or code; USB and Wi‑Fi links with per-feature
  routing.
- Light and dark themes, four text sizes, settings for each feature, reset to defaults.
- Android camera captured and encoded natively: trackpad latency while the camera
  streams dropped from ~25 ms to ~3 ms (median) and CPU use from 2.3 to 1.3 cores.
- Settings → Connection diagnostics: round-trip test with P50/P95/P99.
- Low-latency Wi‑Fi while the trackpad, keyboard, mic or camera is in use: computer → phone
  delay on Wi‑Fi dropped from 50 ms to 8 ms on average.
- Lower idle battery use (discovery only when needed, fewer redraws).
- Arabic and English, with a right-to-left layout in Arabic (Settings → Language: System,
  English or العربية). Trackpad buttons, keys and media controls keep their physical order.
