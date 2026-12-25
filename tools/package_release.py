"""Build and package Rabt releases into ./releases/<app>/v<version>/.

Same file names as the GitHub release workflows, so a local build and a CI
build look identical. Each version folder gets SHA256SUMS.txt and the
release notes for that version taken from CHANGELOG.md.

    python tools/package_release.py desktop          # build + package this OS
    python tools/package_release.py mobile           # Android APK (+ AAB)
    python tools/package_release.py all --no-build   # package existing builds

Binaries never go into git (see .gitignore); publish them on GitHub
Releases by pushing a tag (docs/releasing.md).
"""

from __future__ import annotations

import argparse
import hashlib
import os
import platform
import re
import shutil
import subprocess
import sys
import tarfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DESKTOP = ROOT / "desktop"
MOBILE = ROOT / "mobile"
RELEASES = ROOT / "releases"


def run(cmd: list[str], cwd: Path) -> None:
    print("+", " ".join(cmd), flush=True)
    # shell=True on Windows so flutter.bat resolves.
    subprocess.run(cmd, cwd=cwd, check=True, shell=sys.platform == "win32")


def desktop_version() -> str:
    text = (DESKTOP / "Cargo.toml").read_text(encoding="utf-8")
    return re.search(r'^version\s*=\s*"([^"]+)"', text, re.M).group(1)


def mobile_version() -> str:
    text = (MOBILE / "pubspec.yaml").read_text(encoding="utf-8")
    return re.search(r"^version:\s*([^+\s]+)", text, re.M).group(1)


def platform_name() -> str:
    arch = {"amd64": "x64", "x86_64": "x64", "arm64": "arm64", "aarch64": "arm64"}.get(
        platform.machine().lower(), platform.machine().lower()
    )
    os_name = {"win32": "windows", "darwin": "macos"}.get(sys.platform, "linux")
    return f"{os_name}-{arch}"


def release_notes(tag_prefix: str, version: str) -> str:
    """The CHANGELOG.md section `## [<prefix> <version>]`, if any."""
    changelog = (ROOT / "CHANGELOG.md").read_text(encoding="utf-8")
    pattern = rf"^## \[{re.escape(tag_prefix)} {re.escape(version)}\].*?(?=^## \[|\Z)"
    m = re.search(pattern, changelog, re.M | re.S)
    return m.group(0).strip() + "\n" if m else f"# {tag_prefix} {version}\n\nNo notes yet.\n"


def finish(folder: Path, notes: str) -> None:
    (folder / "RELEASE_NOTES.md").write_text(notes, encoding="utf-8")
    lines = []
    for f in sorted(folder.iterdir()):
        if f.is_file() and f.name not in ("SHA256SUMS.txt", "RELEASE_NOTES.md"):
            lines.append(f"{hashlib.sha256(f.read_bytes()).hexdigest()}  {f.name}")
    (folder / "SHA256SUMS.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"\nOK {folder.relative_to(ROOT)}")
    for line in lines:
        print("   ", line.split("  ", 1)[1])


def package_desktop(build: bool) -> None:
    version = desktop_version()
    if build:
        run(["cargo", "build", "--release", "--locked", "--workspace"], DESKTOP)
    out = RELEASES / "desktop" / f"v{version}"
    out.mkdir(parents=True, exist_ok=True)
    target = DESKTOP / "target" / "release"
    name = f"rabt-desktop-{platform_name()}"
    docs = [ROOT / "LICENSE", ROOT / "README.md"]

    if sys.platform == "win32":
        exe, dll = target / "rabt-desktop.exe", target / "rabt_vcam.dll"
        with zipfile.ZipFile(out / f"{name}.zip", "w", zipfile.ZIP_DEFLATED) as z:
            z.write(exe, exe.name)
            if dll.exists():  # built-in virtual camera (Windows 11)
                z.write(dll, dll.name)
            for d in docs:
                z.write(d, d.name)
    else:
        binary = target / "rabt-desktop"
        with tarfile.open(out / f"{name}.tar.gz", "w:gz") as t:
            t.add(binary, binary.name)
            for d in docs:
                t.add(d, d.name)
        if sys.platform == "darwin":
            print("note: CI builds the signed-ad-hoc Rabt.app bundle for macOS releases.")
    finish(out, release_notes("Desktop", version))


def package_mobile(build: bool, debug_key: bool) -> None:
    version = mobile_version()
    if build:
        # Without the release key Gradle signs with this computer's own debug
        # key. Phones refuse an update signed on another computer.
        if not debug_key and not (MOBILE / "android" / "key.properties").exists() and not os.environ.get("RABT_KEYSTORE_PATH"):
            sys.exit(
                "The release key is not on this computer. See docs/releasing.md.\n"
                "For testing, --debug-key signs with this computer's own key. Such an app cannot be updated from another computer."
            )
        run(["flutter", "build", "apk", "--release"], MOBILE)
        run(["flutter", "build", "appbundle", "--release"], MOBILE)
    out = RELEASES / "mobile" / f"v{version}"
    out.mkdir(parents=True, exist_ok=True)
    outputs = MOBILE / "build" / "app" / "outputs"
    apk = outputs / "flutter-apk" / "app-release.apk"
    aab = outputs / "bundle" / "release" / "app-release.aab"
    if not apk.exists():
        sys.exit("No APK found: run without --no-build first.")
    shutil.copy2(apk, out / "rabt-mobile-android.apk")
    if aab.exists():
        shutil.copy2(aab, out / "rabt-mobile-android.aab")
    finish(out, release_notes("Mobile", version))


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("app", choices=["desktop", "mobile", "all"])
    ap.add_argument("--no-build", action="store_true", help="package existing build outputs")
    ap.add_argument("--debug-key", action="store_true", help="sign the phone app with this computer's debug key")
    args = ap.parse_args()
    if args.app in ("desktop", "all"):
        package_desktop(not args.no_build)
    if args.app in ("mobile", "all"):
        package_mobile(not args.no_build, args.debug_key)


if __name__ == "__main__":
    main()
