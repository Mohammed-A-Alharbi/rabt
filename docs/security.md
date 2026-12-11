# Security

Rabt can move your mouse and type on your computer, so the pairing and transport design matters.
This page explains what Rabt protects against and what it does not.

## Goals

- Only phones **you** paired can control your computer.
- Nobody on the same network can read what you type or hear your microphone.
- Nothing leaves your local network. No accounts, servers, analytics or telemetry.
- No secrets in the source code. Every key is generated on the user's own device.

## How it works

### Desktop identity

On first start, Rabt Desktop generates a self-signed TLS certificate and private key
(ECDSA P-256, via `rcgen`) and stores them in its config folder (`identity.*.der`,
owner-only permissions on macOS/Linux). The **SHA-256 fingerprint** of that certificate is
the computer's identity.

### Pairing

1. The desktop shows a QR code with its addresses, port, **full certificate fingerprint**
   and a random **6-digit one-time code**.
2. The phone connects over TLS and accepts the certificate **only** if its SHA-256 matches the
   fingerprint from the QR code. The phone trusts no public certificate authorities at all.
3. The phone sends the code. On success the desktop issues a random 256-bit **token**, bound to
   the phone's device ID, and immediately rotates the pairing code.
4. The desktop stores only `SHA-256(token)`; the phone stores the token and the pinned fingerprint.

Brute-force protection: after 5 wrong codes, pairing is locked for 30 seconds and the code is
replaced. With a million possible codes that are replaced on lockout, guessing is impractical.

**Manual and "Nearby" pairing:** without the QR code the phone cannot know the full fingerprint
in advance. From the *Nearby* list it checks the 64-bit fingerprint prefix from the beacon;
when typing an address it trusts the certificate on first use (TOFU). After that the full
fingerprint is pinned. Prefer the QR code on networks you don't trust.

### Reconnecting

The phone pins the full fingerprint and presents its token. A different certificate (for example
an attacker impersonating the computer) is rejected before anything is sent.

### Revoking

- On the computer: **Trusted devices → Forget** removes the token and disconnects the phone.
- **Reset identity** creates a new certificate; every phone must pair again.
- On the phone: **Your computers → Forget**.

## Hardening details

- Messages are size-limited and clamped (text ≤ 4 KB, moves ±2000 px, scroll ±50 notches).
- Names from the phone are stripped of control characters and truncated.
- Pressed keys/buttons are released when a session ends, so a dropped connection never leaves
  a key stuck down.
- Pairing code and token comparisons are constant-time.
- The discovery beacon contains no secret.

## Sign-in screen service (Windows, optional)

Windows shows the PIN / password screen on a separate "secure desktop" that
normal apps cannot send input to. The optional **Sign-in screen** setting
installs a service, `RabtSignInInput`, running as SYSTEM. It is off by default
and needs one administrator prompt.

- The service runs its own copy of Rabt from `%ProgramData%\Rabt`. It keeps a
  helper running in the signed-in user's session, on the secure desktop.
- The Rabt app forwards input to the helper over the local pipe
  `\\.\pipe\rabt-signin-input`, and only while the secure desktop is showing.
- **Only while locked.** The helper ignores input unless the session is locked.
  UAC prompts also use the secure desktop, but only while the PC is unlocked, so
  the helper can never be used to approve an administrator prompt.
- **Only Rabt.** A pipe client is accepted only if its executable is
  byte-for-byte the same as the service's copy (SHA-256). Remote access to the
  pipe is denied.
- **What it allows:** a paired, allowed phone can do what a person at the
  keyboard can do on the sign-in screen, which is typing the PIN. Windows' own
  PIN lockout still applies.
- Turning the setting off stops and deletes the service and its copy.

## Non-goals and known limits

- **A paired phone is fully trusted.** It can type anything a keyboard can. Only pair your own devices.
- **Local malware** running as your user on the computer can read Rabt's config folder.
  This is the same trust boundary as any other app's data.
- **Phone storage:** the token is kept in the app's private preferences. On a rooted/jailbroken
  phone other apps may read it. Forget the phone on the computer if it is lost.
- Wayland on Linux restricts input injection; see [troubleshooting](troubleshooting.md).

## Reporting vulnerabilities

Please follow [SECURITY.md](../SECURITY.md) — do not open a public issue.
