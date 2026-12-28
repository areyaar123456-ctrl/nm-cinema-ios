#!/usr/bin/env python3
"""Generate deterministic iOS Assets.xcassets (1024x1024 AppIcon + dusk fallback)."""
import json
import os
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "NMCinema", "Assets.xcassets")


def write_png(path, width, height, pixel_fn):
    rows = []
    for y in range(height):
        row = bytearray([0])
        for x in range(width):
            r, g, b = pixel_fn(x, y, width, height)
            row.extend((r, g, b))
        rows.append(bytes(row))
    raw = b"".join(rows)

    def chunk(tag, data):
        return (
            struct.pack(">I", len(data))
            + tag
            + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        )

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def app_icon_px(x, y, w, h):
    nx = (x - w / 2) / (w / 2)
    ny = (y - h / 2) / (h / 2)
    glow = max(0.0, 1.0 - (nx * nx + ny * ny) * 1.4)
    in_y = 220 <= y <= 804
    left_bar = in_y and 270 <= x <= 390
    right_bar = in_y and 634 <= x <= 754
    diag_center = 330 + (y - 220) * (364 / 584.0)
    diag = in_y and abs(x - diag_center) <= 64
    if diag:
        return (229, 9, 20)
    if left_bar or right_bar:
        return (178, 7, 16)
    return (int(8 + glow * 26), int(8 + glow * 4), int(12 + glow * 6))


def dusk_px(x, y, w, h):
    nx = x / max(1, w - 1)
    ny = y / max(1, h - 1)
    horizon = max(0.0, 1.0 - abs(ny - 0.62) * 3.0) * (0.4 + 0.6 * (1.0 - abs(nx - 0.5) * 1.4))
    horizon = max(0.0, horizon)
    r = min(255, int(10 + ny * 10 + horizon * 34))
    g = min(255, int(12 + ny * 8 + horizon * 12))
    b = min(255, int(20 + (1.0 - ny) * 16 + horizon * 18))
    return (r, g, b)


def main():
    icon_dir = os.path.join(ASSETS, "AppIcon.appiconset")
    dusk_dir = os.path.join(ASSETS, "dusk.imageset")
    os.makedirs(icon_dir, exist_ok=True)
    os.makedirs(dusk_dir, exist_ok=True)

    with open(os.path.join(ASSETS, "Contents.json"), "w") as f:
        json.dump({"info": {"author": "xcode", "version": 1}}, f, indent=2)
    with open(os.path.join(icon_dir, "Contents.json"), "w") as f:
        json.dump(
            {
                "images": [{"filename": "AppIcon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
                "info": {"author": "xcode", "version": 1},
            },
            f,
            indent=2,
        )
    with open(os.path.join(dusk_dir, "Contents.json"), "w") as f:
        json.dump(
            {
                "images": [{"filename": "dusk.png", "idiom": "universal", "scale": "1x"}],
                "info": {"author": "xcode", "version": 1},
            },
            f,
            indent=2,
        )

    write_png(os.path.join(icon_dir, "AppIcon-1024.png"), 1024, 1024, app_icon_px)
    write_png(os.path.join(dusk_dir, "dusk.png"), 480, 270, dusk_px)
    print("Generated iOS assets successfully.")


if __name__ == "__main__":
    main()
