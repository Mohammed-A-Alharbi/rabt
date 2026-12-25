<div align="center">

<img src="assets/brand/icon-1024.png" alt="Rabt logo" width="112" height="112" />

# Rabt

**Your phone, as part of your computer.**

Turn an iPhone, iPad or Android phone into a **trackpad**, **keyboard**, **microphone** and
**camera** for Windows, macOS or Linux, over Wi‑Fi or USB, encrypted, with no cloud and no
account.

![License: MIT](https://img.shields.io/badge/license-MIT-2e9e5b)
![Desktop: Windows · macOS · Linux](https://img.shields.io/badge/desktop-Windows%20·%20macOS%20·%20Linux-16221c)
![Mobile: Android · iPhone · iPad](https://img.shields.io/badge/mobile-Android%20·%20iPhone%20·%20iPad-16221c)
![Languages: English · Arabic](https://img.shields.io/badge/languages-English%20·%20Arabic-5e6b64)

[Download](#download) · [Quick start](#quick-start) · [Features](#features) ·
[Docs](docs/) · [Contributing](CONTRIBUTING.md)

</div>

---

## Why Rabt

You already carry a great touchpad, a good microphone and a sharp camera. Rabt makes them
work as real devices on your computer: the cursor moves the moment your finger does, and
Zoom, Meet and Teams list *“Rabt – Pixel 7 (USB)”* as a camera.

- **Local-first.** Phone and computer talk directly over your network or cable. Nothing goes
  through a server, and there is no telemetry.
- **Pair once.** Scan a QR code, allow the phone on the computer, and from then on it
  reconnects by itself.
- **Fast.** Median trackpad round trip of about 3 ms over USB and 9 ms over Wi‑Fi, even
  while the camera streams ([measurements](docs/performance.md)).
- **Any phone, any computer.** An iPhone can drive a Windows PC, an Android phone a Mac. The
  phone shows the keys of *that* computer: Ctrl/Alt/Win on Windows, ⌘/⌥ on a Mac.
- **English and Arabic.** Both apps are fully translated, with a right-to-left layout in
  Arabic.

## Features

| | |
| --- | --- |
| **Trackpad** | Pointer acceleration; tap, two-finger tap and three-finger tap for left, right and middle click; two-finger scroll and a scroll strip; hold to drag; physical-style **Left** and **Right** buttons. Optionally also works on the Windows sign-in screen. |
| **Keyboard** | Live typing that works with autocorrect, swipe and any language; special keys, arrows, F1–F12; sticky modifiers; a shortcut grid that follows the computer's OS. |
| **Shortcuts** | Your own buttons (e.g. *Switch app*, *Copy*), media keys and a modifier bar. |
| **Microphone** | The phone's mic appears as **Rabt Microphone**. Mute without disconnecting, boost the volume up to 400 %, and test it (record and play back) on the computer. |
| **Camera** | 30 fps, front or back, HD, rotation in 90° steps, portrait or landscape, mirror, hide (sends black). On Windows 11 it is a built-in virtual camera, no OBS needed. |
| **Connection** | Wi‑Fi with automatic discovery, or a USB cable (USB tethering on Android, Personal Hotspot on iPhone; nothing to install on the computer). Both links can run at once, and each feature uses the better one. |
| **Security** | TLS 1.3 with certificate pinning, one-time pairing codes, approval on the computer, per-phone tokens and brute-force lockout. See [security.md](docs/security.md). |

## Download

Rabt is two apps, released separately. Get them from the [Releases](../../releases) page:

| App | Runs on | Files | Tag |
| --- | --- | --- | --- |
| **Rabt Desktop** | Windows 10/11, macOS 12+, Linux x86‑64 and ARM64 | `rabt-desktop-windows-x64.zip`, `rabt-desktop-macos-arm64.zip` / `-x64.zip`, `rabt-desktop-linux-x64.tar.gz` / `-arm64.tar.gz` | `desktop-vX.Y.Z` |
| **Rabt Mobile** | Android 7+, iPhone and iPad with iOS / iPadOS 15+ | `rabt-mobile-android.apk`, `rabt-mobile-ios-unsigned.ipa` | `mobile-vX.Y.Z` |

The iOS build is unsigned until Rabt is on the App Store: sideload it or build it with Xcode
(see [installing.md](docs/installing.md)).

## Quick start

1. **Start Rabt Desktop.** It shows a QR code and a 6-digit code.
   - *Windows:* allow Rabt on **private** networks when the firewall asks.
   - *macOS:* allow Rabt under **System Settings → Privacy & Security → Accessibility**.
2. **Open Rabt on the phone**, tap the QR icon and scan the code (or type the 6 digits).
3. **Click Allow** on the computer. Next time the phone reconnects by itself.

To use the phone in video apps, open **Mic & Camera** on the computer and follow the one-time
setup ([virtual-devices.md](docs/virtual-devices.md)).

## How it works

```
┌──────────── Rabt Mobile (Flutter) ─────────────┐
│  Trackpad · Keyboard · Microphone · Camera      │
└───────────────────────┬─────────────────────────┘
                        │  TLS 1.3 WebSocket, pinned certificate
                        │  JSON control + binary audio/video frames
                        │  Wi‑Fi (LAN discovery) and/or USB cable
┌───────────────────────┴───── Rabt Desktop (Rust) ┐
│  Pairing & trust · Input injection (enigo)        │
│  Audio sink (cpal) · Virtual camera (Windows 11)  │
│  Window: Tauri webview, HTML/CSS/JS in desktop/ui │
└───────────────────────────────────────────────────┘
```

| Part | Built with |
| --- | --- |
| Phone app | Flutter (Android, iOS, iPadOS), with a native CameraX encoder on Android |
| Computer app | Rust, Tokio and rustls; a [Tauri 2](https://tauri.app) window in plain HTML/CSS/JS (no npm) |
| Protocol | WebSocket over TLS, documented in [protocol.md](docs/protocol.md) |

More in [architecture.md](docs/architecture.md).

## Documentation

| Doc | For |
| --- | --- |
| [installing.md](docs/installing.md) | Installing both apps on every platform |
| [virtual-devices.md](docs/virtual-devices.md) | The phone as a system microphone and webcam |
| [usb.md](docs/usb.md) | Wired connection |
| [troubleshooting.md](docs/troubleshooting.md) | When something doesn't work |
| [architecture.md](docs/architecture.md) | How the code is organized; languages and right to left |
| [performance.md](docs/performance.md) | Latency and resource measurements |
| [protocol.md](docs/protocol.md) | Wire protocol v1 |
| [security.md](docs/security.md) | Threat model and pairing design |
| [building.md](docs/building.md) | Building from source |
| [releasing.md](docs/releasing.md) | Cutting the two releases |
| [roadmap.md](docs/roadmap.md) | What's next |

## Building from source

```bash
# Computer app (Rust; no Node.js needed)
cd desktop && cargo run

# Phone app (Flutter)
cd mobile && flutter run
```

System packages for each OS are listed in [building.md](docs/building.md).

## Status

Rabt is at **v0.1**. Trackpad, keyboard, shortcuts, pairing and both connection types are the
most complete parts. The microphone works through a virtual audio cable; the camera is a
built-in virtual webcam on Windows 11 and a live preview elsewhere. macOS and Linux webcams
are on the [roadmap](docs/roadmap.md).

## Contributing

Bug reports, translations and pull requests are welcome; start with
[CONTRIBUTING.md](CONTRIBUTING.md). Please report security issues privately as described in
[SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE) © Rabt contributors. The bundled Noto Sans Arabic font is under the
[SIL Open Font License](desktop/ui/fonts/OFL.txt).
