# Rabt — Engineering Review (December 2026)

Scope: Rabt Desktop (Rust, `desktop/`, including the Windows virtual-camera DLL
`desktop/vcam-win/`) and Rabt Mobile (Flutter, `mobile/`). Method: static review
of the actual code paths, three independent passes (desktop core, mobile app,
security/protocol), then each high-impact finding re-read against the code
before fixing. Nothing here was load-tested or fuzzed; "verified" means the code
path was traced, not that the failure was reproduced at runtime.

Status legend: **Fixed** (changed in this review) · **Open**.

---

## A. Executive summary

Rabt is in good shape for continued development. The architecture is small and
coherent, the hot paths (input, audio, video) are bounded, and the cryptographic
basics are sound: pinned certificates, 256-bit tokens stored only as SHA-256,
constant-time comparisons, no auth-free handlers.

The serious problems were in **pairing trust**, **server robustness** and
**connection lifecycle**, not in the crypto:

- **Pairing:** a correct 6-digit code was enough to pair. Any LAN peer could
  relay it through a forged Nearby entry or a malicious app on the phone, or
  slowly brute-force it, and gain permanent keyboard and mouse control.
  **Fixed:** every new pairing now needs an explicit **Allow** on the computer.
- **Server:** one `accept()` error stopped the server for good, and
  unauthenticated peers could hold unlimited half-open handshakes with 64 MiB
  messages. **Fixed.**
- **Phone reconnects:** a reconnect attempt could attach after the user pressed
  Disconnect or switched computers, leaking sockets. **Fixed.**
- **Biggest open performance risk:** the shared socket has no backpressure
  (M-1). HD video on weak Wi‑Fi can queue up and delay trackpad input. This
  needs a small protocol addition (frame acknowledgements).

There is no Flutter–Rust FFI in this codebase: the phone and the PC talk only
over the network. The FFI section of the brief does not apply.

## B. Architecture (as found)

```
Phone (Flutter)                                    PC (Rust)
──────────────                                     ─────────
RabtConnection ─ Link(Wi‑Fi) ─┐   WSS :47800   ┌─ server.rs (tokio, per-session task + writer task)
               └ Link(USB)  ──┼── TLS, pinned ─┤     ├─ input.rs   (thread, OS injection)
LinkRoute per feature         │  JSON + binary │     ├─ audio.rs   (cpal thread, resampling ring → VB-CABLE)
Trackpad / Keyboard ──────────┤  0x01 PCM16    │     ├─ video.rs   (thread, latest-frame slot, JPEG decode)
MicService (record) ──────────┤  0x02 JPEG     │     │     └─ vcam.rs → shared memory NV12 → rabt_vcam.dll
CameraService → native JPEG ──┘                │     │                       (Media Foundation, Frame Server)
Discovery (UDP :47801 beacons) ◄───────────────┤  discovery.rs
adb reverse (Android USB) ◄────────────────────┤  usb.rs
                                               └─ bridge.rs + ui/ (Tauri window; egui before Dec 2026), state.rs (Shared, parking_lot Mutex)
```

## C. Critical and high-severity findings

| ID | Sev | Finding | Status |
|---|---|---|---|
| S-1 | High | A pairing code could be relayed: a forged Nearby beacon (fingerprint prefix not authenticated; empty prefix accepted any cert) or the trust-on-first-use Manual tab let a LAN attacker pair with the PC | **Fixed:** desktop approval prompt |
| S-2 | High | A malicious phone app listening on `127.0.0.1:47800` could capture USB pairing codes | **Fixed:** desktop approval prompt |
| S-3 | Med/High | Code always live and brute-forceable at 5 tries per 30 s (≈1.4 %/day, ≈50 % in 48 days) with no user involvement | **Fixed:** a correct code no longer pairs without approval |
| R-1 | High | `listener.accept().await?` — one accept error ended the server until restart (`server.rs` accept loop) | **Fixed:** log and continue |
| R-2 / S-5 | Med/High | No timeout on TLS/WebSocket handshake, no connection cap, 64 MiB messages accepted before auth | **Fixed:** 10 s timeout, 16 pending handshakes max, 4 MiB messages |
| M-1 | High | No backpressure: video frames buffer without limit in Dart's `WebSocket.add` and delay input and pings, which can cause reconnect loops | Open (P1) |
| M-2 | High | Stale reconnect: generation not re-checked after the handshake, so Disconnect didn't stick, duplicate sockets appeared, and input could briefly reach the previous computer | **Fixed** |

### R-0 (Critical, found after the review) — Fixed: window froze on "Mic & Camera" in light mode

A palette function in `ui.rs` called itself in light mode
(`pal!(video_bg, video_bg(), …)`): a search-and-replace during the theme work
had replaced its own light color with a call to itself. In release builds the
infinite recursion compiles to a tight loop. The empty camera preview box is the
only thing that uses that color, so the window hung as soon as "Mic & Camera"
opened in light mode.

How it was found:
- The frozen-window watchdog logged the `camera_card` stage.
- Sampling the thread's instruction pointer showed a 3-instruction loop that
  re-reads the dark-mode flag.

Fix: a plain color value. A new test, `ui::tests::palette_resolves_in_both_themes`,
evaluates every palette color in both themes and checks text contrast. The
watchdog and `rabt.log` remain, so any future hang leaves a trace.

## D. Complete findings

### Desktop (R-*)

- **R-3 (Medium) — Fixed.** The camera DLL ignored the seqlock, so Zoom/Meet
  could show torn or blur-only frames. The desktop now renders into a private
  buffer and publishes with one memcpy inside the seqlock; the DLL retries if
  the sequence changed.
- **R-4 (Medium) — Fixed.** On "Disconnect", the writer task was aborted before
  the `revoked` message went out, so the phone reconnected straight away. The
  writer now gets 500 ms to flush and close.
- **R-5 (Medium) — Fixed.** After a failed camera creation, re-running setup
  never retried. A successful setup now clears the failure.
- **R-6 (Medium) — Open.** The elevated setup breaks for user paths with spaces
  or `'` (PowerShell `-ArgumentList` joining and quoting). Fix: call
  `ShellExecuteExW("runas")` with properly quoted arguments.
- **R-7 (Medium) — Fixed.** The preview converted full frames while holding the
  global lock, which also blocked input. Frames are now `Arc`-shared and
  converted outside the lock, and only when new.
- **R-8 (Low/Med) — Fixed (main parts).**
  - The Mic & Camera page listed every audio device on each redraw (this was
    the reported freeze). That lookup now runs in the background and is cached.
  - Network adapters were queried up to 4 times per frame; they are now cached
    for 2 s.
- **R-9 (Medium-Low) — Open.** `AudioStart` sleeps 150 ms and guesses the
  result. Fix: reply on a `oneshot` from the audio thread.
- **R-10 / S-14 (Low) — Open.** `ReleaseAll` on any session close also releases
  keys held through the phone's other link. Fix: track held keys per session.
- **R-11 (Low) — Open.** Playback is never reopened after a stream error (device
  removed, sleep/resume).
- **R-12 (Low) — Fixed.** Config and trusted-device writes were not atomic, so a
  crash could unpair every phone. Writes now go to a temp file and are renamed,
  with saves serialized.
- **R-13 (Low) — Fixed.** The DLL leaked its security descriptor and fell back
  to default permissions on failure. It now frees the descriptor and fails
  closed. (Rate-limiting the retry is still open.)
- **R-15 (Low) — Open.** `adb reverse` is not re-applied after
  `adb kill-server`, and adb calls have no timeout.
- **R-16 (Low) — Open, design choice.** The camera name includes phone and link,
  so it is re-created on change. Video apps may forget the selection; consider
  a stable "Rabt Camera" name.
- **R-17 / R-18 (Info).** About 4 copies per video frame; release builds have no
  log file (`windows_subsystem = "windows"`).

### Mobile (M-*)

- **M-3 (Medium) — Fixed.** Sockets leaked on handshake timeout or failure.
- **M-4 (Medium) — Open.** Camera lifecycle races: Stop during reopen (HD or
  flip) can leave the camera running; `initialize` failures leak the
  controller. Fix: serialize start/stop/reopen with a generation counter.
- **M-5 (Medium) — Open.** The wakelock is tied to the Media screen, but streams
  keep running elsewhere. On Android the mic records silence in the background
  without a foreground service.
- **M-6 / S-9 (Medium) — Partly fixed.** Tokens were included in Android
  backups; `allowBackup` is now `false`. Moving tokens to Keystore/Keychain
  (`flutter_secure_storage`) is still open.
- **M-7 (Medium) — Fixed.** `resume()` opened links one after another, so USB
  waited 8 s behind an unreachable Wi‑Fi link. They now start in parallel.
- **M-8 (Low/Med) — Open.** Live typing loses sync when sends are dropped during
  a reconnect, and a later backspace can delete unrelated text on the PC.
- **M-9 (Low) — Open.** In HD, hidden-video black frames are 2 px different in
  size from real frames (rounding mismatch Dart vs Kotlin).
- **M-10 (Low) — Open.** Pointer moves are not coalesced (one JSON frame per
  touch event, 120–240 Hz).
- **M-11 (Low) — Fixed.** The saved host list only grew; it is now replaced by
  the computer's current addresses (max 8).
- **M-12 (Low) — Open, trade-off.** The QR scanner swaps controllers every
  2.5 s on Android so it can read the white-on-black code shown in dark mode.
  This makes the preview flicker briefly.
- **M-13 (Low) — Fixed.** A double tap could open two microphone streams.
- **M-14 (Info) — Open.** Every pong rebuilds whole screens; discovery and USB
  retries run while the app is in the background.

### Security (S-*)

- **S-4 (Medium) — Open.** The pairing lockout is global, so a LAN peer can keep
  pairing locked. Fix: track failures per IP.
- **S-6 (Medium; High on shared PCs) — Open.** `C:\ProgramData\Rabt` can be
  pre-created by a standard user. If they then replace `rabt_vcam.dll`, it runs
  as LocalService. Fix: the elevated helper verifies or resets the folder's
  owner and permissions, or installs under Program Files.
- **S-7 (Medium) — Open.** The elevated helper runs a VB-CABLE installer, and
  copies a DLL, from user-writable locations, with the signature checked before
  elevation and not pinned to the VB-Audio signer. Fix: download and verify
  (hash + signer) inside the elevated process, in an admin-only folder.
- **S-8 (Medium) — Partly fixed.** Shared-memory permissions: the low-integrity
  label is removed and permissions fail closed. Any interactive user can still
  open the mapping; restricting it to the session user requires the desktop to
  create the mapping.
- **S-10 (Low) — Open.** PowerShell quoting (same root cause as R-6).
- **S-11, S-12, S-16 (Low) — Open.**
  - The host list from a paired PC is trusted.
  - JPEG decoding has no explicit size limit.
  - Forged beacons can spam the Nearby list.
- **S-13 (Info).** A paired phone can do anything a keyboard can (by design;
  documented).
- **S-15 (Low) — Open.** No explicit permissions on Windows config files.
- **S-17 (Low) — Open.** Linux `.desktop` and macOS plist autostart entries
  don't escape special characters in paths.

### Verified correct

- Nothing runs before authentication except `hello` parsing.
- Codes and tokens are compared in constant time.
- Tokens: 256 bits, stored only as SHA-256.
- QR pairing requires the full 64-character fingerprint.
- Reconnects verify the full fingerprint before sending the token, so
  `127.0.0.1` cannot be impersonated after pairing.
- `kick` uses `notify_one` (permit stored, no lost wakeups).
- No `parking_lot` lock is held across `.await`.
- Log, audio ring and video slot are bounded.
- Kotlin YUV→NV21 stride and rotation handling is correct; the Swift path is
  stride-correct.
- No secrets in the repository.

## E. Performance

- **Fixed:**
  - The UI-thread freeze on the Mic & Camera page (audio device enumeration on
    every redraw).
  - Lock contention between the preview and input (R-7).
  - Per-frame network adapter queries.
- **Biggest open item:** M-1 backpressure. Measure first: log the desktop's
  receive-side frame gap and RTT while streaming HD over 2.4 GHz.
- **Planned remedy:**
  - The desktop acks each video frame's sequence number.
  - The phone encodes only while ≤ 2 frames are unacknowledged, and lowers
    quality or fps when acks slow down.
- **Then:**
  - Coalesce pointer moves per frame (M-10).
  - Avoid the extra frame copies (R-17: `Bytes` payloads, RGB decode, skip RGBA
    when only the virtual camera needs frames).

## F. Reliability

- **Fixed:**
  - A server death on accept errors.
  - The Disconnect message not being delivered.
  - Stale reconnect attempts and leaked sockets.
  - Non-atomic saves.
  - The virtual camera stuck after a failed setup.
  - Torn camera frames.
- **Open:**
  - Camera start/stop races (M-4).
  - Background behaviour on the phone (M-5).
  - Audio device loss after sleep (R-11).
  - `adb kill-server` recovery (R-15).
  - Global `ReleaseAll` (R-10).

## G. Security

- **Threat model:** a LAN peer, a local unprivileged process on the PC, and a
  malicious app on the phone.
- **Fixed:** the LAN-peer takeover paths. Pairing now always requires a human to
  click **Allow** on the PC, which shows the phone's name and its address (IP or
  USB).
- **Next:** the local-privilege items S-6 and S-7. They matter on shared or
  managed PCs.

## H. Testing gaps

**Added:** `server::tests`
- A correct code needs approval and cannot be replayed.
- Five wrong codes lock pairing.
- A token is bound to its device id.

**Recommended next:**
1. Integration test: a WSS client against `server::run`. Cover a hello with a
   bad token, a hello over 4 MiB, a stalled TLS handshake (must close in 10 s),
   and Disconnect delivering `revoked` before close.
2. Dart unit tests for `Link._reconnect` using a fake socket factory: stop
   during handshake, switching computers mid-attempt, and a parallel `resume()`.
3. A camera-service lifecycle test with a fake controller (start, reopen, stop
   in quick succession).
4. A seqlock stress test: writer and reader threads over a heap buffer that
   asserts no torn frames.
5. A soak test: 1 h of HD camera + mic over Wi‑Fi, recording RSS on both sides
   and input latency.

## I. Architecture recommendations (incremental)

- Split `ui.rs` (≈1,700 lines) by page: `ui/devices.rs`, `ui/media.rs`,
  `ui/settings.rs`. No behaviour change.
- Move all Windows elevation into one module that uses `ShellExecuteExW`
  instead of PowerShell strings (fixes R-6 and S-10, and simplifies S-7).
- Give media its own socket or a priority lane once backpressure lands, so
  input can never queue behind video.
- Keep the current no-FFI design: it keeps the phone app pure Dart and the
  protocol testable.

## J. Remediation roadmap

- **P0 (done in this review):** S-1, S-2, S-3, S-5/R-2, R-1, M-2, M-3.
- **P1:**
  - M-1 backpressure.
  - M-4 camera lifecycle.
  - S-6/S-7 elevated-helper hardening.
  - R-6 quoting.
  - M-5 wakelock/foreground service.
  - S-4 per-IP lockout.
  - Tokens in secure storage.
- **P2:** R-9, R-10, R-11, R-15, M-8, the `ui.rs` split, the integration tests
  above.
- **P3:** R-16, R-17 copy reduction, M-10 coalescing, M-14 rebuild trimming,
  release log file.

## K. Overall assessment

**Strengths:**
- Clear ownership: one thread per OS subsystem, bounded queues.
- Careful crypto primitives.
- A deliberately small protocol.
- Native encoders on the phone.
- Good platform-specific UX.

**Weaknesses:**
- Trust decisions relied on a short code alone (now fixed).
- Lifecycle edge cases around reconnects and camera reopening.
- Elevated setup that trusts user-writable files.
- Thin automated tests beyond unit level.

**Maturity:** a solid beta. After the P1 items it is reasonable to ship to
general users.
