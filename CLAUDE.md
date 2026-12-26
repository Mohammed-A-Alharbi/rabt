# Working on Rabt

This repository is **public**. No keys, passwords, personal data or paths of one computer in code, docs, commits or release notes.

- Read [CONTRIBUTING.md](CONTRIBUTING.md) first, then [docs/architecture.md](docs/architecture.md). Build steps: [docs/building.md](docs/building.md).
- `desktop/` is Rust, `mobile/` is Flutter. A protocol change updates both and [docs/protocol.md](docs/protocol.md) in one commit.
- Every text in English and Arabic.

## Publish a release

Full steps and checklist: [docs/releasing.md](docs/releasing.md). The two apps are released separately. Pushing the tag publishes, so push one only when the owner asks for a release.

1. CI is green on `main`.
2. Raise the version and move the notes in `CHANGELOG.md`: `desktop/Cargo.toml` (then `cargo build`) or `mobile/pubspec.yaml`. Commit and push.
3. `git tag desktop-vX.Y.Z` or `git tag mobile-vX.Y.Z`, then push that tag. GitHub builds and publishes the files.
4. Check the release page, then install one of the files.

Never replace the files of a version that is out; raise the version. Android updates install over the old app only when the `ANDROID_KEYSTORE_*` secrets are set: without them each build gets a throwaway key.
