"""Generate every app icon from assets/brand/icon-source.jpeg.

Usage:  python tools/generate_icons.py      (needs Pillow: pip install pillow)

Outputs
  assets/brand/icon-1024.png                     master
  mobile/android/.../mipmap-*/ic_launcher*.png   legacy + round icons
  mobile/android/.../mipmap-*/ic_launcher_background.png + mipmap-anydpi-v26  adaptive icon
  mobile/ios/.../AppIcon.appiconset/*.png        iPhone, iPad, App Store
  desktop/assets/icon-256.png                    window icon (embedded in the binary)
  desktop/assets/rabt.ico                        Windows exe icon
  desktop/packaging/macos/Rabt.icns              macOS app bundle
  desktop/packaging/linux/rabt.png               Linux (.desktop) icon
"""
import json
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "assets/brand/icon-source.jpeg"
BG = (17, 19, 24)  # matches the artwork background


def save(img, path, size):
    path.parent.mkdir(parents=True, exist_ok=True)
    img.resize((size, size), Image.LANCZOS).save(path)


def rounded(img, size, radius_ratio=0.225):
    """Squircle-ish rounded square with transparent corners (desktop/Android legacy)."""
    im = img.resize((size, size), Image.LANCZOS).convert("RGBA")
    mask = Image.new("L", (size * 4, size * 4), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, size * 4 - 1, size * 4 - 1), radius=int(size * 4 * radius_ratio), fill=255
    )
    im.putalpha(mask.resize((size, size), Image.LANCZOS))
    return im


def circle(img, size):
    im = img.resize((size, size), Image.LANCZOS).convert("RGBA")
    mask = Image.new("L", (size * 4, size * 4), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, size * 4 - 1, size * 4 - 1), fill=255)
    im.putalpha(mask.resize((size, size), Image.LANCZOS))
    return im


def main():
    master = Image.open(SRC).convert("RGB")
    w, h = master.size
    s = min(w, h)
    master = master.crop(((w - s) // 2, (h - s) // 2, (w + s) // 2, (h + s) // 2))
    master = master.resize((1024, 1024), Image.LANCZOS)
    master.save(ROOT / "assets/brand/icon-1024.png")

    # ---------------- Android
    res = ROOT / "mobile/android/app/src/main/res"
    densities = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
    for name, f in densities.items():
        d = res / f"mipmap-{name}"
        d.mkdir(parents=True, exist_ok=True)
        rounded(master, int(48 * f), 0.18).save(d / "ic_launcher.png")
        circle(master, int(48 * f)).save(d / "ic_launcher_round.png")
        # Adaptive icon: the full-bleed artwork is the background layer (108dp);
        # the launcher's mask crops it to the device's shape.
        save(master, d / "ic_launcher_background.png", int(108 * f))
        Image.new("RGBA", (int(108 * f),) * 2, (0, 0, 0, 0)).save(d / "ic_launcher_foreground.png")
    anydpi = res / "mipmap-anydpi-v26"
    anydpi.mkdir(exist_ok=True)
    xml = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
</adaptive-icon>
"""
    (anydpi / "ic_launcher.xml").write_text(xml)
    (anydpi / "ic_launcher_round.xml").write_text(xml)

    # ---------------- iOS / iPadOS (opaque, square: iOS applies the mask)
    iconset = ROOT / "mobile/ios/Runner/Assets.xcassets/AppIcon.appiconset"
    for img in json.loads((iconset / "Contents.json").read_text())["images"]:
        px = round(float(img["size"].split("x")[0]) * int(img["scale"][0]))
        save(master, iconset / img["filename"], px)

    # ---------------- Desktop
    dassets = ROOT / "desktop/assets"
    dassets.mkdir(exist_ok=True)
    rounded(master, 256).save(dassets / "icon-256.png")
    rounded(master, 256).save(
        dassets / "rabt.ico", sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)]
    )
    rounded(master, 1024).save(ROOT / "desktop/packaging/macos/Rabt.icns")
    rounded(master, 512).save(ROOT / "desktop/packaging/linux/rabt.png")
    print("icons generated")


if __name__ == "__main__":
    main()
