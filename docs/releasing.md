# Releasing

Rabt has **two independent releases**. Each is triggered by pushing a tag; GitHub Actions builds
everything and publishes a GitHub Release with checksums.

| Release | Tag | Workflow | Artifacts |
| --- | --- | --- | --- |
| Rabt Desktop | `desktop-vX.Y.Z` | `.github/workflows/release-desktop.yml` | Windows zip, macOS arm64/x64 `.app` zips, Linux tar.gz |
| Rabt Mobile | `mobile-vX.Y.Z` | `.github/workflows/release-mobile.yml` | Android APK + AAB, unsigned iOS IPA |

Both workflows can also be run by hand (*Actions → Run workflow*) to produce artifacts without
publishing a release.

## Repository layout for releases

```
CHANGELOG.md                     # notes per app: "## [Desktop x.y.z]" / "## [Mobile x.y.z]"
releases/                        # local packages (git-ignored except README.md)
  desktop/vX.Y.Z/                #   zip/tar.gz + RELEASE_NOTES.md + SHA256SUMS.txt
  mobile/vX.Y.Z/                 #   apk/aab + RELEASE_NOTES.md + SHA256SUMS.txt
tools/package_release.py         # builds and fills releases/ (same file names as CI)
.github/workflows/release-*.yml  # official builds, published to GitHub Releases
.github/ISSUE_TEMPLATE/, PULL_REQUEST_TEMPLATE.md, dependabot.yml
```

Local package: `python tools/package_release.py desktop|mobile|all [--no-build]`.

## Versioning

- Semantic versioning per app. The apps don't need matching versions.
- Compatibility is defined by the **protocol version** ([protocol.md](protocol.md)), not the app
  version. Bump `PROTOCOL_VERSION` in both apps only for breaking wire changes, and say so in both
  release notes.

## Desktop release

1. Update `version` in `desktop/Cargo.toml`, run `cargo build` (updates `Cargo.lock`), move the
   `Unreleased` notes in `CHANGELOG.md` to `## [Desktop X.Y.Z] - YYYY-MM-DD`, commit.
2. `git tag desktop-v0.2.0 && git push origin desktop-v0.2.0`

## Mobile release

1. Update `version:` in `mobile/pubspec.yaml` (the build number is set by CI), move the notes to
   `## [Mobile X.Y.Z] - YYYY-MM-DD` in `CHANGELOG.md`, commit.
2. `git tag mobile-v0.2.0 && git push origin mobile-v0.2.0`

## Signing (secrets — never in the repo)

No signing material is stored in this repository. Everything comes from GitHub **repository
secrets** (*Settings → Secrets and variables → Actions*).

### Android

Create a keystore once and keep it safe (if lost, users can't upgrade the app):

```bash
keytool -genkey -v -keystore rabt-release.jks -keyalg RSA -keysize 4096 -validity 10000 -alias rabt
base64 -w0 rabt-release.jks   # value for ANDROID_KEYSTORE_BASE64
```

| Secret | Value |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | base64 of the `.jks` file |
| `ANDROID_KEYSTORE_PASSWORD` | keystore password |
| `ANDROID_KEY_ALIAS` | `rabt` |
| `ANDROID_KEY_PASSWORD` | key password |

Without these secrets the workflow still succeeds but signs with a debug key and prints a warning.

For local release builds, create `mobile/android/key.properties` (git-ignored):

```properties
storeFile=/absolute/path/rabt-release.jks
storePassword=…
keyAlias=rabt
keyPassword=…
```

### iOS

The workflow produces an **unsigned** IPA for sideloading. App Store / TestFlight distribution
requires an Apple Developer account; add a signing step (e.g. `fastlane match`) with credentials
stored as secrets when the project has one.

### Desktop

Binaries are currently not code-signed. macOS bundles get an ad-hoc signature only. Adding
Windows Authenticode and Apple notarization is on the [roadmap](roadmap.md); their certificates
must also live only in secrets.

## App icons

All icons are generated from `assets/brand/icon-source.jpeg`:

```bash
pip install pillow
python tools/generate_icons.py
```

This rewrites Android (legacy, round and adaptive), iOS/iPadOS, Windows `.ico`, macOS `.icns`,
Linux PNG and the desktop window icon. Commit the results.

## Checklist

- [ ] CI green on `main`
- [ ] Version bumped and CHANGELOG section added
- [ ] `python tools/package_release.py all` works locally
- [ ] Tested pairing + trackpad + keyboard on at least one phone/computer pair
- [ ] Protocol change? Both apps updated and release notes say so
- [ ] Tag pushed, release notes reviewed on GitHub
