#!/usr/bin/env python3
from __future__ import annotations

import math
import subprocess
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent

COLOR_BG_TOP_LEFT = (0xFC, 0xE3, 0xA8)
COLOR_BG_BOTTOM_RIGHT = (0xF4, 0xB8, 0x60)
COLOR_BODY = (0xFF, 0xFD, 0xF7, 0xFF)
COLOR_LEAF = (0x5B, 0xB9, 0x8C, 0xFF)
COLOR_BOLT = (0x2D, 0x2A, 0x24, 0xFF)

LEAF_CURVE_TOP = (
    (0.0, -25.0 / 26.0),
    (0.0, -33.0 / 26.0),
    (9.0 / 26.0, -37.0 / 26.0),
    (15.0 / 26.0, -34.0 / 26.0),
)
LEAF_CURVE_BOTTOM = (
    (15.0 / 26.0, -34.0 / 26.0),
    (13.0 / 26.0, -27.0 / 26.0),
    (6.0 / 26.0, -24.0 / 26.0),
    (0.0, -25.0 / 26.0),
)
BOLT_POINTS = (
    (3.2 / 26.0, -15.0 / 26.0),
    (-9.2 / 26.0, 1.5 / 26.0),
    (-0.6 / 26.0, 1.5 / 26.0),
    (-3.2 / 26.0, 15.0 / 26.0),
    (9.2 / 26.0, -1.5 / 26.0),
    (0.6 / 26.0, -1.5 / 26.0),
)
FULL_BLEED_RADIUS_RATIO = 0.295


def sample_cubic(
    p0: tuple[float, float],
    p1: tuple[float, float],
    p2: tuple[float, float],
    p3: tuple[float, float],
    steps: int = 128,
) -> list[tuple[float, float]]:
    pts = []
    for i in range(steps + 1):
        t = i / steps
        mt = 1.0 - t
        x = mt**3 * p0[0] + 3 * mt**2 * t * p1[0] + 3 * mt * t**2 * p2[0] + t**3 * p3[0]
        y = mt**3 * p0[1] + 3 * mt**2 * t * p1[1] + 3 * mt * t**2 * p2[1] + t**3 * p3[1]
        pts.append((x, y))
    return pts


def compute_pomelo_y_offset_per_r() -> float:
    leaf_top_y = min(y for _, y in sample_cubic(*LEAF_CURVE_TOP, steps=512))
    body_bottom_y = 1.0
    return -(leaf_top_y + body_bottom_y) / 2.0


POMELO_Y_OFFSET_PER_R = compute_pomelo_y_offset_per_r()


def make_gradient_background(size: int) -> Image.Image:
    ys = np.linspace(0.0, 1.0, size, dtype=np.float32)[:, None]
    xs = np.linspace(0.0, 1.0, size, dtype=np.float32)[None, :]
    sx, sy = 14.0 / 108.0, 10.0 / 108.0
    ex, ey = 96.0 / 108.0, 100.0 / 108.0
    dx, dy = ex - sx, ey - sy
    denom = dx * dx + dy * dy
    t = np.clip(((xs - sx) * dx + (ys - sy) * dy) / denom, 0.0, 1.0)
    rgb = np.empty((size, size, 4), dtype=np.uint8)
    for c in range(3):
        rgb[:, :, c] = np.round(
            COLOR_BG_TOP_LEFT[c] * (1.0 - t) + COLOR_BG_BOTTOM_RIGHT[c] * t
        ).astype(np.uint8)
    rgb[:, :, 3] = 255
    return Image.fromarray(rgb, mode="RGBA")


def squircle_polygon(
    x0: float, y0: float, x1: float, y1: float, corner_radius: float, steps: int = 48
) -> list[tuple[float, float]]:
    c = corner_radius * 1.22
    k = corner_radius * 0.55
    pts: list[tuple[float, float]] = []
    pts.extend(
        sample_cubic((x1 - c, y0), (x1 - k, y0), (x1, y0 + k), (x1, y0 + c), steps)
    )
    pts.extend(
        sample_cubic((x1, y1 - c), (x1, y1 - k), (x1 - k, y1), (x1 - c, y1), steps)
    )
    pts.extend(
        sample_cubic((x0 + c, y1), (x0 + k, y1), (x0, y1 - k), (x0, y1 - c), steps)
    )
    pts.extend(
        sample_cubic((x0, y0 + c), (x0, y0 + k), (x0 + k, y0), (x0 + c, y0), steps)
    )
    return pts


def draw_pomelo_motif(
    draw: ImageDraw.ImageDraw,
    cx: float,
    cy: float,
    radius: float,
) -> None:
    draw.ellipse((cx - radius, cy - radius, cx + radius, cy + radius), fill=COLOR_BODY)

    top_pts = sample_cubic(*LEAF_CURVE_TOP, steps=160)
    bot_pts = sample_cubic(*LEAF_CURVE_BOTTOM, steps=160)[1:]
    leaf_poly = [(cx + x * radius, cy + y * radius) for x, y in (top_pts + bot_pts)]
    draw.polygon(leaf_poly, fill=COLOR_LEAF)

    bolt_poly = [(cx + x * radius, cy + y * radius) for x, y in BOLT_POINTS]
    draw.polygon(bolt_poly, fill=COLOR_BOLT)


def render_full_bleed_master(size: int = 1024, supersample: int = 4) -> Image.Image:
    hi = size * supersample
    canvas = make_gradient_background(hi)
    draw = ImageDraw.Draw(canvas, "RGBA")
    r = hi * FULL_BLEED_RADIUS_RATIO
    cx = hi * 0.5
    cy = hi * (0.5 + POMELO_Y_OFFSET_PER_R * FULL_BLEED_RADIUS_RATIO)
    draw_pomelo_motif(draw, cx, cy, r)
    return canvas.resize((size, size), Image.Resampling.LANCZOS)


def render_squircle_icon(
    size: int,
    inset_ratio: float,
    corner_ratio: float,
    with_shadow: bool = False,
    with_sheen: bool = False,
    supersample: int = 4,
) -> Image.Image:
    hi = size * supersample
    inset = hi * inset_ratio
    tile_size = hi - 2 * inset
    corner_r = tile_size * corner_ratio

    tile_bg = make_gradient_background(hi)
    tile_draw = ImageDraw.Draw(tile_bg, "RGBA")
    r = tile_size * FULL_BLEED_RADIUS_RATIO
    cx = hi * 0.5
    cy = inset + tile_size * (0.5 + POMELO_Y_OFFSET_PER_R * FULL_BLEED_RADIUS_RATIO)
    draw_pomelo_motif(tile_draw, cx, cy, r)

    if with_sheen:
        ys = np.linspace(0.0, 1.0, hi, dtype=np.float32)[:, None]
        tile_y = np.clip((ys * hi - inset) / tile_size, 0.0, 1.0)
        sheen_alpha = np.maximum(0.0, 1.0 - tile_y / 0.45) ** 1.8 * 0.16
        sheen = np.zeros((hi, hi, 4), dtype=np.uint8)
        sheen[:, :, :3] = 255
        sheen[:, :, 3] = np.round(sheen_alpha * 255.0).astype(np.uint8)
        tile_bg = Image.alpha_composite(tile_bg, Image.fromarray(sheen, mode="RGBA"))

    mask = Image.new("L", (hi, hi), 0)
    mask_draw = ImageDraw.Draw(mask)
    poly = squircle_polygon(inset, inset, hi - inset, hi - inset, corner_r)
    mask_draw.polygon(poly, fill=255)

    clipped = Image.new("RGBA", (hi, hi), (0, 0, 0, 0))
    clipped.paste(tile_bg, (0, 0), mask)

    if with_sheen:
        rim = Image.new("RGBA", (hi, hi), (0, 0, 0, 0))
        rim_draw = ImageDraw.Draw(rim)
        rim_draw.polygon(poly, outline=(255, 255, 255, 76), width=max(2, round(hi * 0.004)))
        clipped = Image.alpha_composite(clipped, rim)
        reclipped = Image.new("RGBA", (hi, hi), (0, 0, 0, 0))
        reclipped.paste(clipped, (0, 0), mask)
        clipped = reclipped

    if with_shadow:
        shadow_layer = Image.new("RGBA", (hi, hi), (0, 0, 0, 0))
        shadow_mask = Image.new("L", (hi, hi), 0)
        shadow_offset_y = max(1, round(hi * 0.014))
        shadow_poly = [(x, y + shadow_offset_y) for x, y in poly]
        ImageDraw.Draw(shadow_mask).polygon(shadow_poly, fill=56)
        shadow_mask = shadow_mask.filter(ImageFilter.GaussianBlur(radius=hi * 0.018))
        shadow_layer.paste((40, 26, 8, 255), (0, 0), shadow_mask)
        out_hi = Image.alpha_composite(shadow_layer, clipped)
    else:
        out_hi = clipped

    return out_hi.resize((size, size), Image.Resampling.LANCZOS)


def generate_ios_icons(master_rgba: Image.Image) -> None:
    appicon_dir = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    master_rgb = master_rgba.convert("RGB")
    specs = [
        ("Icon-App-20x20@1x.png", 20),
        ("Icon-App-20x20@2x.png", 40),
        ("Icon-App-20x20@3x.png", 60),
        ("Icon-App-29x29@1x.png", 29),
        ("Icon-App-29x29@2x.png", 58),
        ("Icon-App-29x29@3x.png", 87),
        ("Icon-App-40x40@1x.png", 40),
        ("Icon-App-40x40@2x.png", 80),
        ("Icon-App-40x40@3x.png", 120),
        ("Icon-App-60x60@2x.png", 120),
        ("Icon-App-60x60@3x.png", 180),
        ("Icon-App-76x76@1x.png", 76),
        ("Icon-App-76x76@2x.png", 152),
        ("Icon-App-83.5x83.5@2x.png", 167),
        ("Icon-App-1024x1024@1x.png", 1024),
    ]
    for filename, px in specs:
        img = master_rgb if px == 1024 else master_rgb.resize((px, px), Image.Resampling.LANCZOS)
        img.save(appicon_dir / filename, format="PNG", optimize=True)


def generate_android_mipmaps() -> None:
    res_dir = ROOT / "android/app/src/main/res"
    master_squircle = render_squircle_icon(
        size=512,
        inset_ratio=8.0 / 192.0,
        corner_ratio=0.225,
        with_shadow=False,
        with_sheen=False,
        supersample=4,
    )
    densities = [
        ("mipmap-mdpi", 48),
        ("mipmap-hdpi", 72),
        ("mipmap-xhdpi", 96),
        ("mipmap-xxhdpi", 144),
        ("mipmap-xxxhdpi", 192),
    ]
    for folder, px in densities:
        img = master_squircle.resize((px, px), Image.Resampling.LANCZOS)
        img.save(res_dir / folder / "ic_launcher.png", format="PNG", optimize=True)


def generate_store_icon(master_rgba: Image.Image) -> None:
    out_path = ROOT / "docs/store/play-icon-512.png"
    master_rgba.resize((512, 512), Image.Resampling.LANCZOS).save(
        out_path, format="PNG", optimize=True
    )


def _encode_ico_dib_32bit(img: Image.Image) -> bytes:
    import struct

    rgba = img.convert("RGBA")
    w, h = rgba.size
    arr = np.array(rgba, dtype=np.uint8)
    # BMP DIB stores rows bottom-to-top in BGRA order
    flipped = arr[::-1, :, :]
    bgra = flipped[:, :, [2, 1, 0, 3]].tobytes()

    # 1-bit AND mask (row stride padded to 4 bytes): 1 = transparent, 0 = opaque
    alpha = flipped[:, :, 3]
    row_stride = ((w + 31) // 32) * 4
    and_mask = bytearray(row_stride * h)
    for y in range(h):
        for x in range(w):
            if alpha[y, x] < 128:
                and_mask[y * row_stride + (x >> 3)] |= 0x80 >> (x & 7)

    # BITMAPINFOHEADER (40 bytes), biHeight is doubled (XOR + AND masks)
    header = struct.pack(
        "<IiiHHIIiiII",
        40,
        w,
        h * 2,
        1,
        32,
        0,
        len(bgra) + len(and_mask),
        0,
        0,
        0,
        0,
    )
    return header + bgra + bytes(and_mask)


def _save_windows_ico(frames: list[Image.Image], out_path: Path) -> None:
    import io
    import struct

    payloads: list[tuple[int, int, bytes]] = []
    for frame in frames:
        w, h = frame.size
        if w >= 256 or h >= 256:
            buf = io.BytesIO()
            frame.convert("RGBA").save(buf, format="PNG", optimize=True)
            payloads.append((w, h, buf.getvalue()))
        else:
            payloads.append((w, h, _encode_ico_dib_32bit(frame)))

    out = bytearray()
    out.extend(struct.pack("<HHH", 0, 1, len(payloads)))
    offset = 6 + 16 * len(payloads)
    for w, h, data in payloads:
        out.extend(
            struct.pack(
                "<BBBBHHII",
                0 if w >= 256 else w,
                0 if h >= 256 else h,
                0,
                0,
                1,
                32,
                len(data),
                offset,
            )
        )
        offset += len(data)
    for _, _, data in payloads:
        out.extend(data)
    out_path.write_bytes(bytes(out))


def generate_windows_ico() -> None:
    out_path = ROOT / "windows/runner/resources/app_icon.ico"
    large_master = render_squircle_icon(
        size=512,
        inset_ratio=0.045,
        corner_ratio=0.245,
        with_shadow=True,
        with_sheen=True,
        supersample=4,
    )
    small_master = render_squircle_icon(
        size=256,
        inset_ratio=0.045,
        corner_ratio=0.245,
        with_shadow=False,
        with_sheen=False,
        supersample=4,
    )
    frames = [
        small_master.resize((16, 16), Image.Resampling.LANCZOS),
        small_master.resize((24, 24), Image.Resampling.LANCZOS),
        small_master.resize((32, 32), Image.Resampling.LANCZOS),
        large_master.resize((48, 48), Image.Resampling.LANCZOS),
        large_master.resize((64, 64), Image.Resampling.LANCZOS),
        large_master.resize((128, 128), Image.Resampling.LANCZOS),
        large_master.resize((256, 256), Image.Resampling.LANCZOS),
    ]
    _save_windows_ico(frames, out_path)


def read_pubspec_version() -> str:
    for line in (ROOT / "pubspec.yaml").read_text(encoding="utf-8").splitlines():
        if line.startswith("version:"):
            return line.split(":", 1)[1].strip().split("+", 1)[0]
    return "1.0.0"


def regenerate_macos_icns() -> None:
    icon_src = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png"
    gen_script = ROOT / "macos/scripts/generate_dmg_assets.swift"
    macos_res = ROOT / "macos/Resources"
    if not gen_script.exists():
        return

    with tempfile.TemporaryDirectory() as tmp:
        tmp_path = Path(tmp)
        subprocess.check_call(
            [
                "swift",
                str(gen_script),
                "--source-icon",
                str(icon_src),
                "--version",
                read_pubspec_version(),
                "--out-dir",
                str(tmp_path),
            ]
        )
        for src_name, dst_name in [
            ("AppIcon-macos-1024.png", "AppIcon.icns"),
            ("VolumeIcon-1024.png", "VolumeIcon.icns"),
        ]:
            src_png = tmp_path / src_name
            iconset = tmp_path / f"{dst_name}.iconset"
            iconset.mkdir()
            for name, px in [
                ("icon_16x16.png", 16),
                ("icon_16x16@2x.png", 32),
                ("icon_32x32.png", 32),
                ("icon_32x32@2x.png", 64),
                ("icon_128x128.png", 128),
                ("icon_128x128@2x.png", 256),
                ("icon_256x256.png", 256),
                ("icon_256x256@2x.png", 512),
                ("icon_512x512.png", 512),
                ("icon_512x512@2x.png", 1024),
            ]:
                Image.open(src_png).resize((px, px), Image.Resampling.LANCZOS).save(
                    iconset / name, format="PNG"
                )
            subprocess.check_call(
                ["iconutil", "-c", "icns", str(iconset), "-o", str(macos_res / dst_name)]
            )


def main() -> None:
    master = render_full_bleed_master(size=1024, supersample=4)
    generate_ios_icons(master)
    generate_android_mipmaps()
    generate_store_icon(master)
    generate_windows_ico()
    regenerate_macos_icns()
    print("Regenerated iOS, Android mipmaps, Play Store, Windows ICO, and macOS ICNS icons.")


if __name__ == "__main__":
    main()
