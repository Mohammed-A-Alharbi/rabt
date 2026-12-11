# Rabt Desktop

The Rust companion app for Windows, macOS and Linux. It pairs with [Rabt Mobile](../mobile),
injects pointer/keyboard input, plays the phone's microphone into a (virtual) audio device and
shows the phone's camera.

```bash
cargo run                 # window
cargo run -- --headless   # terminal only, prints the pairing QR code
cargo test
```

- Code map: [docs/architecture.md](../docs/architecture.md#rabt-desktop-desktopsrc)
- Build requirements per OS: [docs/building.md](../docs/building.md)
- Released as `desktop-vX.Y.Z` — see [docs/releasing.md](../docs/releasing.md)
