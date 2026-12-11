# Performance

How Rabt keeps latency low and stays light in the background, what was
measured, and how to measure it yourself.

All numbers below were measured on one setup: a **Pixel 7** (Android) connected
by **USB tethering** to a **16-core Windows 11 laptop**, release builds of both
apps. Nothing here was measured on iPhone, iPad, macOS or Linux yet.

## How to measure

| What | Where |
| --- | --- |
| Round-trip time of a link (P50/P95/P99/worst/lost) | Phone: **Settings → Connection diagnostics → Test**. Sends 200 small messages 20 ms apart over the same socket input uses; input reaches the computer in about half the round trip. |
| Time each step takes on the computer | Desktop: **Activity → Performance**. Live P50/P95/P99/max for input queueing, input injection, camera decode, camera → virtual camera, and buffered microphone audio. Histograms are lock-free counters (≈9 % bucket error), so measuring costs nothing noticeable. |
| Which thread priorities were applied | Same card, "Scheduling" line. |
| Phone CPU per thread | `adb shell cat /proc/<pid>/task/*/stat` deltas, or `simpleperf record --app io.github.rabt.rabt_mobile` (the release APK is `profileable`). |

## Data flow

```
Trackpad / keyboard  →  JSON message  →  TLS WebSocket (USB or Wi-Fi)  →  session task
                                                                         →  input queue (stale moves merged)
                                                                         →  input thread (high priority) → OS injection
Microphone           →  PCM16 20 ms   →  same socket                  →  ring buffer → audio thread (MMCSS) → virtual cable
Camera (Android)     →  CameraX → keep-latest analyzer → NV21 rotate/crop → JPEG (2 workers)
                     →  Dart (finished JPEG only) → same socket      →  decode thread (normal priority, latest frame only)
                                                                         →  preview + Windows virtual camera
```

## Measured results

### Input latency while the camera streams (the main fix)

Before, the Android camera went through the Flutter camera plugin. Every raw
frame (~1.4 MB) was copied into Dart, then copied again into the native encoder,
on the app's main thread. Trackpad messages share that thread and waited behind
the copies.

Now the camera never hands raw frames to Dart (`NativeCamera.kt`). Frames we
can't keep up with are dropped before they are copied, and Dart only receives
finished JPEGs (~50–100 KB).

USB link, 200 round trips per run, camera on at 1080×1920:

| | P50 | P95 | P99 | Worst | Lost |
| --- | --- | --- | --- | --- | --- |
| Camera off (reference) | 4.8–5.0 ms | 6.5–6.7 ms | 7.7–10.2 ms | 10.3–11.9 ms | 0 |
| Camera on, **before** | 24.8–27.0 ms | 69.4–85.7 ms | 83.2–106.6 ms | 103–128 ms | 0 |
| Camera on, **after** | **2.8–3.4 ms** | **11.2–11.7 ms** | **15.3–16.0 ms** | 16.7–19.0 ms | 0 |

(3 runs each. The camera-off and after runs were done minutes apart, so a few
percent of the difference is noise.)

Phone CPU with the camera on: **2.3 cores → 1.3 cores**. The main thread went
from ~0.7 of a core (60 % of it copying memory) to 0.3. Frame rate on the
computer stayed at 28–30 fps.

### Wi‑Fi

Same phone and laptop on a 5 GHz Wi‑Fi 6 network (signal −40 dBm).

The phone's Wi‑Fi radio dozes between packets to save battery. Anything the
computer sends after a quiet moment waits for the next wake-up. Rabt now asks
Android for its low-latency Wi‑Fi mode (`WIFI_MODE_FULL_LOW_LATENCY`), but only
while a Wi‑Fi link is up **and** the trackpad, keyboard, microphone or camera is
in use. Leaving those screens releases it (verified: no lock held afterwards).

Plain ping from the computer to the phone, 40 pings 1 s apart:

| | Average | Worst |
| --- | --- | --- |
| Rabt home screen (mode off) | 50 ms | 122 ms |
| Trackpad screen open (mode on) | **8 ms** | 54 ms |

Rabt's own round-trip test (200 messages, 20 ms apart, which keeps the radio
awake by itself):

| | P50 | P95 | P99 | Worst | Lost |
| --- | --- | --- | --- | --- | --- |
| Camera off | 10.8–11.3 ms | 13.5–14.6 ms | 15.5–17.9 ms | 17.8–36.2 ms | 0 |
| Camera on (HD, over Wi‑Fi) | 8.4–9.0 ms | 15.5–15.6 ms | 17.9–22.2 ms | 23.2–27.8 ms | 0 |

Camera over Wi‑Fi: 25–26 fps in HD. The camera-on runs are a little faster
because the camera also holds the low-latency mode.

### Computer side, input path

Trackpad strokes driven from the phone, 1,439 events:

| Step | P50 | P95 | P99 | Max |
| --- | --- | --- | --- | --- |
| Wait before injection (queue) | 15 µs | 47 µs | 79 µs | 217 µs |
| Windows injection call | 207 µs | 703 µs | 1.2 ms | 1.6 ms |

So the computer adds at most about a millisecond. The link itself is the larger
part.

### Idle cost

| | Before | After |
| --- | --- | --- |
| Phone, connected, idle (60 s average) | 6.75 % of one core | **1.8 %** |
| Phone, right after the camera is switched off | n/a | 1.8 % (camera released; Android reports no camera client) |
| Computer, connected, idle | 0.07 % of the machine, 102 MB | same |

Phone idle went down because:

- The home screen redrew on every ping. Latency now updates only the widgets that
  show it, and only when it changes by ≥ 2 ms or 20 %.
- Network discovery ran all the time. It now runs only while pairing or while a
  wanted link is down. A start/stop race that left it running was also fixed.

## What changed, by area

**Implemented and measured**

- Native Android camera pipeline (CameraX, keep-latest backpressure, two JPEG
  workers, at most 2 frames in flight, the next frame waits until Dart has handed
  the previous one to the socket). Preview is a GPU texture. Verified that the
  preview matches what the computer receives, for both cameras.
- Input queue on the computer merges pointer moves and scrolls that are already
  waiting, so a backlog is replayed as one jump instead of a slow trail. Clicks
  and key presses are never merged or reordered (unit tested).
- Input thread at high priority with Windows power throttling (EcoQoS) turned off
  for that thread only. The process itself stays at normal priority.
- Audio thread registered with MMCSS "Pro Audio". The camera decode thread stays at
  normal priority so video can never starve input or audio.
- Camera decode thread sleeps until a frame arrives (no polling). Frames only go to
  the virtual camera when an app is actually using it.
- Phone idle work: discovery on demand, fewer redraws.
- Low-latency Wi‑Fi mode on Android, held only while a feature is in use.

**Implemented, not measured on this machine**

- macOS: input thread QoS user-interactive, media thread QoS utility.
- Linux: input thread nice −5 (if permitted), media thread nice +5.
- iPhone/iPad: still use the camera plugin path. The native pipeline above is
  Android only for now.

**Considered and not done**

- Separate UDP channel for input: on USB the whole round trip is now ~3 ms, so a
  second socket would add complexity for little gain. Worth revisiting for busy
  Wi‑Fi.
- H.264 instead of JPEG: lower bandwidth, but needs a decoder on every desktop
  platform and adds encoder buffering. JPEG at 30 fps fits easily in USB and home
  Wi‑Fi.
- Real-time scheduling classes (REALTIME / SCHED_FIFO): not needed for the
  numbers above, and risky for the rest of the system.
- Efficient/Balanced/Performance profiles: the defaults already scale with the
  features in use. A profile switch can be added if a real need shows up.

## Remaining hotspots

- **Rotate/crop pass on the phone** (`rabt-camera` thread, ~0.6 of a core in HD).
  Plain Kotlin byte loop; libyuv or a GPU pass would cut it further.
- **JPEG encoding** (~0.5 of a core in HD). Turning HD off roughly halves both.
- **Wi‑Fi airtime**: about 8–11 ms round trip versus 3 ms on USB. The rest is the
  network itself (router, the laptop's Wi‑Fi adapter). USB is the better choice
  for the camera when latency matters.
