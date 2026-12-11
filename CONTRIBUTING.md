# Contributing to Rabt

Thanks for helping! Rabt is MIT licensed; by contributing you agree your work is released under
the same license.

## Getting started

See [docs/building.md](docs/building.md) to build both apps, and
[docs/architecture.md](docs/architecture.md) for a map of the code.

## Ground rules

- **No secrets in the repository.** No keystores, certificates, API keys, Team IDs, passwords or
  personal data — not even in tests. Generated identities live in the user's config folder.
- **Keep it local-first.** No network calls outside the user's LAN, no analytics, no telemetry.
- **Protocol changes** must update `desktop/src/protocol.rs`, `mobile/lib/core/protocol.dart`
  and [docs/protocol.md](docs/protocol.md) together. Breaking changes bump `PROTOCOL_VERSION`.
- **Platform-adaptive UI:** anything showing keys or shortcuts must use `TargetOs` so Windows,
  macOS and Linux users each see their own conventions.
- Keep the desktop app lightweight: think twice before adding dependencies.

## Text and translations

Rabt ships in **English and Arabic**, and every screen must work right to left.

- **Desktop window** (`desktop/ui/app.js`): write English inside `t("…")` or `tf("… {} …", value)`
  and add the Arabic to the table in `desktop/src/i18n.rs`. `cargo test` fails if one is missing.
  Use CSS logical properties (`margin-inline-start`, `inset-inline-end`, `text-align: start`),
  never `left`/`right`, and wrap names, numbers and addresses in `<bdi>`.
- **Phone app**: add the string to `mobile/lib/l10n/app_en.arb` **and** `app_ar.arb`, then use
  `context.l10n.yourKey`. `flutter test` checks that both files match. Use `EdgeInsetsDirectional`,
  `AlignmentDirectional` and `start`/`end`. Physical controls (trackpad, left/right click,
  arrow keys, camera preview) stay left to right.
- Keep product and technical names in Latin letters in Arabic: Rabt, USB, Wi‑Fi, fps, Zoom.
- Adding a language: add the ARB file and a column to `i18n.rs`, plus the option in both
  Settings pages.

## Before opening a pull request

```bash
# desktop
cd desktop && cargo fmt && cargo clippy --all-targets -- -D warnings && cargo test
# mobile
cd mobile && dart format -l 100 lib test && flutter analyze && flutter test
```

CI runs the same checks on Windows, macOS and Linux.

## Commit and PR style

- Small, focused PRs with a clear description of *what* and *why*.
- Mention which phone(s) and computer OS(es) you tested on.
- Screenshots or a short clip for UI changes, in English and Arabic for layout changes.

## Reporting bugs

Open an issue with: app versions, phone model + OS version, computer OS, connection type
(Wi-Fi/USB), steps to reproduce, and logs (see [docs/troubleshooting.md](docs/troubleshooting.md)).
Security issues: see [SECURITY.md](SECURITY.md).
