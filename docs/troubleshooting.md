# Troubleshooting

## The phone can't find or reach the computer

- Both devices must be on the **same network**. Guest Wi-Fi and some office networks isolate
  devices from each other ("client isolation"); use USB or a hotspot instead.
- **Windows:** the network must be *Private*, and Rabt must be allowed in Windows Defender Firewall
  (Allow an app → rabt-desktop → Private).
- **Linux:** open TCP 47800 and UDP 47801 (see [installing.md](installing.md)).
- **iPhone/iPad:** Settings → Privacy & Security → **Local Network** → enable Rabt.
- VPNs on either device can block local traffic. Pause them.
- The *Nearby* list may stay empty on iOS (Apple restricts broadcast reception). Scan the QR code instead.

## "This computer no longer trusts this phone"

The phone was forgotten on the computer, or the computer's identity was reset. Forget the
computer in the phone app and pair again.

## "The computer's identity did not match"

The certificate is different from the one the phone pinned. Either Rabt Desktop's identity was
reset (pair again), or something is impersonating your computer — don't continue on that network.

## The trackpad doesn't move the pointer

- **macOS:** grant Accessibility (System Settings → Privacy & Security → Accessibility). If it is
  already on, remove Rabt from the list, add it again and restart Rabt.
- **Linux Wayland:** Rabt needs permission to create a virtual keyboard and mouse. Do the one-time
  setup in [installing.md](installing.md), then restart. Without it only XWayland apps react.
- **Windows:** Rabt cannot control windows of apps running as administrator unless Rabt also runs
  as administrator (Windows UIPI). The secure desktop (UAC prompts, Ctrl+Alt+Del) cannot be controlled.

## Typing produces wrong characters

`text` is sent as Unicode and should work in any layout. Shortcuts (`key` with modifiers) use the
computer's keyboard layout. If a shortcut misbehaves on a non-US layout, please open an issue
with your layout.

## Microphone: apps don't see it

Install a virtual cable — see [virtual-devices.md](virtual-devices.md). Check that the Rabt
window's *Microphone* card says *Streaming into "CABLE Input"* (or BlackHole / rabt_mic).

## Microphone: crackles or delay

Rabt keeps at most ~150 ms of audio buffered. Crackles usually mean Wi-Fi packet loss: move closer
to the router, use 5 GHz, or connect over USB.

## Camera is slow

Turn off **HD** in the phone's camera screen, or use USB. The phone encodes JPEG in software,
so older phones reach ~10–15 fps.

## Logs

- Desktop: open the **Activity** card and tick *Show log*. For more detail run from a terminal
  with `RUST_LOG=rabt_desktop=debug rabt-desktop`.
- Mobile: run with `flutter run` and watch the console.

Include both when filing a bug (remove anything private first).
