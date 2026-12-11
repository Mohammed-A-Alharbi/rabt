# Rabt protocol v1

This is the contract between **Rabt Mobile** and **Rabt Desktop**. The two apps are released
separately, so any breaking change must bump `PROTOCOL_VERSION` in both
`desktop/src/protocol.rs` and `mobile/lib/core/protocol.dart`.

## Transport

| Item | Value |
| --- | --- |
| Session | WebSocket over TLS 1.2/1.3 (`wss://HOST:47800`) |
| Server certificate | Self-signed, generated on first run; the phone pins its SHA-256 |
| Discovery | UDP broadcast beacons to port **47801**, once per second |
| USB (Android) | `adb reverse tcp:47800 tcp:47800`, phone connects to `127.0.0.1` |
| Control messages | WebSocket **text** frames, one JSON object each, tagged by `"t"` |
| Media | WebSocket **binary** frames, first byte = media kind |

TCP `NODELAY` is on at both ends and WebSocket compression is off, so small input messages leave immediately.

## Handshake

The first message from the phone must be `hello`, within 10 seconds.

```json
{"t":"hello","v":1,"device_id":"9f1c…","name":"Pixel 8","platform":"android",
 "token":"<64 hex, if already paired>","code":"<6 digits, when pairing>"}
```

The desktop replies with exactly one of:

```json
{"t":"welcome","v":1,"name":"Studio PC","os":"windows","token":"<only after pairing>"}
{"t":"error","code":"pair_required|bad_code|locked|not_trusted|version","message":"…"}
```

`os` is `windows`, `macos` or `linux`; the phone uses it to choose modifier labels and shortcuts.

## Phone → desktop

| `t` | Fields | Meaning |
| --- | --- | --- |
| `move` | `dx`, `dy` (int, pixels) | Relative pointer move |
| `button` | `b`: `left`/`right`/`middle`, `action`: `click`/`down`/`up`, `mods`? | Mouse button |
| `scroll` | `dx`, `dy` (int, wheel notches) | Positive `dy` scrolls **down**, positive `dx` **right** |
| `key` | `k` (key name), `mods`?, `action`? | Key press; `mods` are held around a `click` |
| `text` | `s` (≤ 4096 bytes) | Type Unicode text; `\n` is sent as Enter |
| `ping` | `ts` (ms), `rtt`? (last measured ms) | Latency probe; desktop answers `pong` |
| `audio_start` | `rate` (Hz), `ch` (1) | Microphone stream begins |
| `audio_stop` | — | Microphone stream ends |
| `camera_start` / `camera_stop` | — | Camera stream begins / ends |
| `bye` | — | Clean disconnect |

`mods` is a list of `ctrl`, `shift`, `alt`, `meta`. `meta` is the Windows key on Windows,
Command on macOS and Super on Linux. `action` defaults to `click`.

### Key names

- Any single character: `a`, `7`, `/`, `` ` ``, …
- `enter`, `tab`, `escape`, `backspace`, `delete`, `space`, `insert`*, `printscreen`*, `capslock`
- `up`, `down`, `left`, `right`, `home`, `end`, `pageup`, `pagedown`
- `f1` … `f12`
- `ctrl`, `shift`, `alt`, `meta`
- Media: `play_pause`, `next`, `prev`, `mute`, `vol_up`, `vol_down`

\* not on macOS.

## Desktop → phone

| `t` | Fields | Meaning |
| --- | --- | --- |
| `pong` | `ts` | Echo of the `ping` timestamp |
| `audio_status` | `ok`, `sink`? | Whether an audio output was opened, and which |
| `error` | `code`, `message` | e.g. `revoked` when the user clicks *Disconnect* on the computer |

## Media frames

| First byte | Payload |
| --- | --- |
| `0x01` | Audio: signed 16-bit little-endian PCM, mono, at the `audio_start` rate |
| `0x02` | Video: one JPEG image (already rotated upright) |

## Liveness

The phone pings every 2 s. With no `pong` for 7 s it drops the socket and reconnects
(1, 2, 3, 5, 8, 10 s back-off). The desktop closes sessions idle for 20 s and releases any
keys or buttons the session left pressed.

## Discovery beacon

```json
{"rabt":1,"name":"Studio PC","os":"windows","port":47800,"fp":"<first 16 hex of cert SHA-256>"}
```

The beacon never contains the pairing code. The fingerprint prefix lets the phone verify the
certificate when pairing from the *Nearby* list, and find a paired computer whose IP changed.

## Pairing QR code

```
rabt://pair?v=1&n=<name>&h=<ip1>,<ip2>&p=<port>&fp=<64 hex>&c=<6 digits>
```
