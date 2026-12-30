# Architecture

Rabt is a monorepo with two apps that only share a [protocol](protocol.md).

```
rabt/
├── mobile/            Flutter app (Android, iOS, iPadOS)       → release "mobile-vX.Y.Z"
├── desktop/           Rust app (Windows, macOS, Linux)         → release "desktop-vX.Y.Z"
├── docs/              Documentation
└── .github/workflows  CI + the two release pipelines
```

## Rabt Desktop (`desktop/src`)

| Module | Responsibility |
| --- | --- |
| `main.rs` | Arguments (`--headless`, `--port`), starts the threads, runs the window |
| `protocol.rs` | Message types (serde) — the single source of truth on the desktop side |
| `server.rs` | TLS listener, WebSocket sessions, pairing/auth, message dispatch |
| `config.rs` | Config folder, settings, TLS identity, trusted devices, tokens/codes |
| `state.rs` | State shared between network and UI (sessions, logs, camera frame, pairing URI) |
| `input.rs` | Input injection thread using [`enigo`](https://crates.io/crates/enigo) |
| `audio.rs` | Microphone sink: jitter buffer + resampler + [`cpal`](https://crates.io/crates/cpal) output |
| `discovery.rs` | UDP broadcast beacons |
| `usb.rs` | Runs `adb reverse` for plugged-in Android phones |
| `bridge.rs` | The window: a [Tauri](https://tauri.app) webview, the commands its page calls, the camera preview stream |
| `i18n.rs` | English → Arabic table; translates messages produced in Rust |
| `ui/` (next to `src/`) | The page: `index.html`, `style.css`, `app.js` (plain JS, no build step) |

Threads:

```
main thread ─────── Tauri event loop + webview (required on macOS)
rabt-ui-notify ──── turns state changes into at most 10 `changed` events/s for the page
rabt-net ────────── tokio runtime: TLS server + one task per phone + discovery
rabt-input ──────── owns the OS input handle, receives InputCmd over a channel
rabt-audio ──────── owns the audio output stream
rabt-usb ────────── polls adb every 3 s
```

The page asks for a snapshot (`snapshot` command) when it gets a `changed` event and patches
the DOM, so focus, a dragged slider and the camera image survive updates. Camera frames never
go through JSON: the page loads the newest JPEG from `rabt://localhost/camera`
(`http://rabt.localhost/camera` on Windows), and the computer only decodes a frame when the
virtual camera needs it.

### Languages and right-to-left

Both apps ship in **English and Arabic** (Settings → Language: System / English / العربية).

- **Desktop:** English is the source text. `ui/app.js` calls `t("…")` and the page gets the
  Arabic table from `i18n.rs`; a unit test fails if any `t("…")` in `app.js` has no Arabic.
  Arabic sets `<html dir="rtl">` and the CSS only uses logical properties
  (`margin-inline-start`, …), so the whole window mirrors. Names and numbers are wrapped in
  `<bdi>` so they keep their own direction.
- **Mobile:** Flutter `gen_l10n` with `lib/l10n/app_en.arb` / `app_ar.arb`; tests check that
  both files have the same keys and placeholders. Controls that map to physical things stay
  left-to-right in Arabic: the trackpad, left/right click, arrow keys and the camera preview.

Input runs on its own thread because platform handles are not `Send` everywhere, and so that a
slow OS call never stalls the network.

### Platform notes

| | Windows | macOS | Linux |
| --- | --- | --- | --- |
| Input | `SendInput` | `CGEvent` (needs Accessibility) | X11 XTest; on Wayland a virtual device (`uinput.rs`), else XWayland apps only |
| Mic sink | WASAPI → VB-CABLE | CoreAudio → BlackHole | ALSA/Pulse/PipeWire → `rabt_mic` null sink |
| Config | `%APPDATA%\rabt\Rabt\config` | `~/Library/Application Support/io.github.rabt.Rabt` | `~/.config/rabt` |

Set `RABT_CONFIG_DIR` to use another folder (portable mode, tests).

## Rabt Mobile (`mobile/lib`)

```
lib/
├── main.dart                 starts services, auto-reconnects, runs the app
├── app.dart                  themes (light home, dark control surfaces)
├── services.dart             app-wide singletons + sticky modifier state
├── core/
│   ├── protocol.dart         message builders, pairing link parser
│   ├── connection.dart       TLS pinning, pairing, reconnect, ping, send
│   ├── discovery.dart        UDP beacon listener
│   ├── storage.dart          paired computers, settings, custom buttons
│   ├── target_os.dart        per-OS modifier labels, shortcuts, default buttons
│   └── text_diff.dart        live-typing diff
├── features/
│   ├── home/                 dashboard (connection, features, methods, computers)
│   ├── pair/                 QR scan · nearby · manual
│   ├── trackpad/             touchpad surface, scroll strip, clicks, custom buttons, media, modifiers
│   ├── keyboard/             live typing field, special keys, F-keys, shortcut grid
│   ├── microphone/           mic streaming service + screen
│   ├── camera/               camera preview, frame encoder (isolate), streaming
│   └── settings/
└── widgets/
```

State management is deliberately plain: `ChangeNotifier` + `ListenableBuilder`, no extra packages.

### OS-adaptive UI

`TargetOs` (from the desktop's `welcome.os`) drives everything platform-specific on the phone:

| | Windows | macOS | Linux |
| --- | --- | --- | --- |
| Modifier bar | Ctrl · Shift · Alt · Win | ⌘ Cmd · ⌥ Opt · ⌃ Ctrl · ⇧ Shift | Ctrl · Shift · Alt · Super |
| Primary shortcut key | Ctrl | ⌘ | Ctrl |
| Switch app | Alt+Tab | ⌘+Tab | Alt+Tab |
| Extra shortcuts | Task view, Explorer, Task Manager, Snip, Lock | Spotlight, Mission Control, Force Quit, Screenshot | Activities, Terminal, Screenshot, Lock |

Custom buttons are stored **per OS**, so your Mac buttons and your Windows buttons stay separate.

### Trackpad gestures

| Gesture | Action |
| --- | --- |
| One finger move | Move pointer (with mild acceleration) |
| Tap | Left click |
| Two-finger tap | Right click |
| Three-finger tap | Middle click |
| Two-finger move | Scroll (vertical and horizontal) |
| Hold still ~0.4 s, then move | Drag (left button held) |
| Hold **Left click** button + move on pad | Drag |
| Scroll strip | Scroll |

## Why these technologies

- **Flutter** for one codebase across Android, iPhone and iPad.
- **Rust** for a small, fast, single-binary desktop app with no runtime to install.
- **WebSocket over TLS** instead of QUIC for v1: it works from Dart with no native code,
  is easy to debug, and on a LAN with `NODELAY` input latency is dominated by Wi-Fi, not the
  protocol. The protocol is transport-agnostic so a QUIC/datagram transport can be added
  later (see [roadmap](roadmap.md)) and benchmarked against it.
