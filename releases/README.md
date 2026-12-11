# releases/

Local release packages. **Binaries in this folder are never committed.** Only this
README is tracked (see `.gitignore`). Official downloads are on the project's
**GitHub Releases** page, built by CI from tags.

```
releases/
├── desktop/
│   └── v0.1.0/
│       ├── rabt-desktop-windows-x64.zip      # rabt-desktop.exe + rabt_vcam.dll + LICENSE + README
│       ├── rabt-desktop-linux-x64.tar.gz     # when packaged on Linux
│       ├── RELEASE_NOTES.md                  # from CHANGELOG.md
│       └── SHA256SUMS.txt
└── mobile/
    └── v0.1.0/
        ├── rabt-mobile-android.apk           # sideload
        ├── rabt-mobile-android.aab           # Google Play upload
        ├── RELEASE_NOTES.md
        └── SHA256SUMS.txt
```

Desktop and mobile are **two independent releases** with their own versions.
They are compatible as long as they share the protocol version
([docs/protocol.md](../docs/protocol.md)).

## Make a local package

```bash
python tools/package_release.py desktop      # builds and packages for this computer's OS
python tools/package_release.py mobile       # Android APK + AAB
python tools/package_release.py all --no-build
```

File names match the CI artifacts exactly, so a local package can be checked
against an official one.

## Publish an official release

See [docs/releasing.md](../docs/releasing.md):

1. Bump the version (`desktop/Cargo.toml` or `mobile/pubspec.yaml`).
2. Move the `Unreleased` notes in [CHANGELOG.md](../CHANGELOG.md) under the new
   version.
3. Push the tag `desktop-vX.Y.Z` or `mobile-vX.Y.Z`. CI builds every platform
   and publishes the GitHub Release with checksums.

## Verify a download

```bash
sha256sum -c SHA256SUMS.txt                      # Linux / macOS
Get-FileHash rabt-desktop-windows-x64.zip        # Windows PowerShell; compare with SHA256SUMS.txt
```
