#!/usr/bin/env python3
"""
Generate simple Mystic Recovery raster branding for the PBRP theme.

This avoids shipping opaque binary art in the repository while replacing the
PBRP splash/logo/button images that would otherwise remain visible.
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

try:
    from PIL import Image, ImageDraw, ImageFont
except ImportError:
    Image = None  # type: ignore[assignment]

BG = (20, 20, 20, 255)
CARD = (30, 30, 34, 255)
ACCENT = (124, 77, 255, 255)
ACCENT_DIM = (90, 55, 190, 255)
WHITE = (245, 245, 245, 255)
MUTED = (180, 180, 190, 255)

FONT_CANDIDATES = (
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
    "/usr/share/fonts/truetype/liberation2/LiberationSans-Bold.ttf",
    "/usr/share/fonts/truetype/freefont/FreeSansBold.ttf",
)


def font(size: int):
    for path in FONT_CANDIDATES:
        if Path(path).is_file():
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


_MEASURE = ImageDraw.Draw(Image.new("RGB", (1, 1))) if Image else None


def fit_font(text: str, size: int, max_width: int | None):
    chosen = font(size)
    if max_width and _MEASURE is not None:
        while size > 12:
            box = _MEASURE.textbbox((0, 0), text, font=chosen)
            if box[2] - box[0] <= max_width:
                break
            size -= 2
            chosen = font(size)
    return chosen


def centered(draw, box, text, size, fill=WHITE, max_width=None):
    x0, y0, x1, y1 = box
    draw.text(
        ((x0 + x1) // 2, (y0 + y1) // 2),
        text,
        font=fit_font(text, size, max_width),
        fill=fill,
        anchor="mm",
    )


def make_mark(size: int):
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    inset = max(2, size // 32)
    d.rounded_rectangle(
        (inset, inset, size - inset - 1, size - inset - 1),
        radius=size // 4,
        fill=BG,
        outline=ACCENT,
        width=max(2, size // 24),
    )
    centered(d, (0, 0, size, size - size // 14), "M", int(size * 0.58), ACCENT)
    d.ellipse(
        (size // 2 - size // 24, size - size // 5,
         size // 2 + size // 24, size - size // 5 + size // 12),
        fill=WHITE,
    )
    return im


def make_splash(size: int = 719):
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    pad = 24
    d.ellipse((pad, pad, size - pad, size - pad), fill=BG, outline=ACCENT, width=10)
    d.ellipse(
        (pad + 34, pad + 34, size - pad - 34, size - pad - 34),
        outline=ACCENT_DIM,
        width=3,
    )
    centered(d, (0, size * 0.25, size, size * 0.60), "MysticRecovery",
             90, WHITE, max_width=size - 120)
    d.line(
        (size * 0.28, size * 0.71, size * 0.72, size * 0.71),
        fill=ACCENT_DIM,
        width=4,
    )
    centered(d, (0, size * 0.68, size, size * 0.93), "SM-T510",
             34, MUTED, max_width=size - 160)
    return im


def make_lock(w: int = 997, h: int = 633):
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((10, 10, w - 10, h - 10), radius=48,
                        fill=(20, 20, 20, 220), outline=ACCENT, width=6)
    centered(d, (0, h * 0.12, w, h * 0.60), "MysticRecovery",
             130, WHITE, max_width=w - 100)
    centered(d, (0, h * 0.60, w, h * 0.90), "SM-T510",
             46, MUTED, max_width=w - 140)
    return im


def make_power_logo(w: int = 940, h: int = 377):
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.line((30, h - 42, w - 30, h - 42), fill=ACCENT_DIM, width=5)
    centered(d, (0, 30, w, h * 0.75), "MysticRecovery",
             110, WHITE, max_width=w - 100)
    return im


def make_slider_touch(w: int = 265, h: int = 175):
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((6, 6, w - 7, h - 7), radius=58,
                        fill=(31, 29, 29, 255))
    d.rounded_rectangle((12, 12, w - 13, h - 13), radius=52,
                        outline=(58, 54, 54, 255), width=2)
    centered(d, (0, 0, w, h), "M", 52, WHITE, max_width=90)
    d.ellipse((w // 2 - 5, h - 26, w // 2 + 5, h - 16), fill=ACCENT)
    return im


def make_reboot_button(w: int = 500, h: int = 210):
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((6, 6, w - 7, h - 7), radius=30,
                        fill=CARD, outline=ACCENT_DIM, width=3)
    d.line((30, h - 24, w - 30, h - 24), fill=ACCENT, width=3)
    return im


def make_mode_fab(label: str, size: int = 175):
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse((6, 6, size - 7, size - 7), fill=(24, 22, 24, 255),
              outline=ACCENT, width=7)
    d.ellipse((18, 18, size - 19, size - 19), outline=ACCENT_DIM, width=2)
    centered(d, (0, 0, size, size), label, 48, WHITE, max_width=size - 34)
    return im


def make_card(w: int = 1080, h: int = 458, label: str = "MYSTIC"):
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((4, 12, w - 5, h - 13), radius=36, fill=CARD, outline=ACCENT_DIM, width=4)
    d.rounded_rectangle((4, 12, 22, h - 13), radius=9, fill=ACCENT)
    centered(d, (60, 0, w - 40, h), label, 96, WHITE, max_width=w - 140)
    return im


def make_tool_icon(kind: str, size: int = 64):
    """Small glyphs for the built-in Tools/Power Tools cards."""
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle(
        (4, 4, size - 5, size - 5), radius=14,
        fill=(20, 20, 20, 235), outline=ACCENT_DIM, width=3)

    if kind == "adb":
        d.line((22, 14, 22, 22), fill=WHITE, width=3)
        d.line((42, 14, 42, 22), fill=WHITE, width=3)
        d.ellipse((16, 20, 48, 50), outline=WHITE, width=3)
        d.ellipse((25, 30, 29, 34), fill=ACCENT)
        d.ellipse((35, 30, 39, 34), fill=ACCENT)
        d.line((24, 43, 40, 43), fill=WHITE, width=3)
    elif kind == "fastboot":
        d.polygon(
            [(35, 10), (20, 35), (30, 35), (26, 54),
             (45, 27), (34, 27), (40, 10)],
            fill=ACCENT, outline=WHITE)
    elif kind == "permissions":
        d.polygon(
            [(32, 10), (50, 17), (48, 38), (32, 54),
             (16, 38), (14, 17)],
            outline=WHITE, width=3)
        d.line((23, 32, 30, 39, 43, 24), fill=ACCENT, width=4, joint="curve")
    elif kind == "mount":
        d.rounded_rectangle((13, 18, 51, 44), radius=7,
                            outline=WHITE, width=3)
        d.line((18, 37, 46, 37), fill=ACCENT_DIM, width=2)
        d.ellipse((43, 40, 51, 48), fill=ACCENT)
    elif kind == "brightness":
        d.ellipse((23, 23, 41, 41), fill=ACCENT, outline=WHITE, width=2)
        for x0, y0, x1, y1 in (
                (30, 9, 34, 17), (30, 47, 34, 55),
                (9, 30, 17, 34), (47, 30, 55, 34),
                (15, 15, 21, 21), (43, 43, 49, 49),
                (43, 15, 49, 21), (15, 43, 21, 49)):
            d.line((x0, y0, x1, y1), fill=WHITE, width=3)
    elif kind == "download":
        d.line((32, 11, 32, 39), fill=WHITE, width=5)
        d.line((32, 39, 21, 28), fill=WHITE, width=5)
        d.line((32, 39, 43, 28), fill=WHITE, width=5)
        d.rounded_rectangle((13, 42, 51, 54), radius=4,
                            fill=ACCENT, outline=WHITE, width=2)
    elif kind == "usb":
        d.rounded_rectangle((18, 24, 46, 43), radius=5,
                            outline=WHITE, width=3)
        d.line((26, 24, 26, 12), fill=WHITE, width=3)
        d.line((38, 24, 38, 12), fill=WHITE, width=3)
        d.rectangle((24, 16, 28, 20), fill=ACCENT)
        d.rectangle((36, 16, 40, 20), fill=ACCENT)
        d.line((24, 37, 40, 37), fill=ACCENT, width=3)
    elif kind == "unmount":
        d.rounded_rectangle((12, 18, 46, 44), radius=7,
                            outline=WHITE, width=3)
        d.line((18, 36, 40, 36), fill=ACCENT_DIM, width=2)
        d.ellipse((39, 38, 47, 46), fill=ACCENT)
        d.line((44, 12, 58, 26), fill=ACCENT, width=4)
        d.line((58, 12, 44, 26), fill=ACCENT, width=4)
    elif kind == "usboff":
        d.rounded_rectangle((15, 26, 43, 45), radius=5,
                            outline=WHITE, width=3)
        d.line((23, 26, 23, 14), fill=WHITE, width=3)
        d.line((35, 26, 35, 14), fill=WHITE, width=3)
        d.line((41, 12, 55, 26), fill=ACCENT, width=4)
        d.line((55, 12, 41, 26), fill=ACCENT, width=4)
    elif kind == "screenoff":
        d.ellipse((20, 20, 44, 44), outline=WHITE, width=3)
        d.line((19, 45, 45, 19), fill=ACCENT, width=5)
    elif kind == "screenon":
        d.ellipse((12, 23, 52, 41), outline=WHITE, width=3)
        d.ellipse((26, 26, 38, 38), fill=ACCENT, outline=WHITE, width=2)
    elif kind == "settings":
        d.ellipse((23, 23, 41, 41), outline=WHITE, width=3)
        for x0, y0, x1, y1 in (
                (30, 8, 34, 17), (30, 47, 34, 56),
                (8, 30, 17, 34), (47, 30, 56, 34),
                (14, 14, 21, 21), (43, 43, 50, 50),
                (43, 14, 50, 21), (14, 43, 21, 50)):
            d.line((x0, y0, x1, y1), fill=ACCENT, width=4)
    else:
        centered(d, (0, 0, size, size), kind[:2].upper(), 22, WHITE,
                 max_width=size - 16)
    return im


def write_if_changed(path: Path, im, dry_run: bool) -> bool:
    if dry_run:
        print(f"[dry-run] would generate asset {path}")
        return True
    path.parent.mkdir(parents=True, exist_ok=True)
    im.save(path)
    print(f"[asset] {path}")
    return True


def main() -> int:
    ap = argparse.ArgumentParser(description="Generate Mystic theme images")
    ap.add_argument("--root", required=True)
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    if Image is None:
        print("error: Pillow is required (install python3-pil)", file=sys.stderr)
        return 2

    root = Path(args.root)
    theme = root / "bootable" / "recovery" / "gui" / "theme" / "portrait_hdpi" / "images"
    if not theme.is_dir():
        print(f"asset skip: {theme} not found")
        return 0

    write_if_changed(theme / "logo.png", make_mark(128), args.dry_run)
    write_if_changed(theme / "pb.png", make_mark(128), args.dry_run)
    write_if_changed(theme / "about.png", make_mark(119), args.dry_run)
    write_if_changed(theme / "splashlogo.png", make_splash(719), args.dry_run)
    write_if_changed(theme / "power_logo.png", make_power_logo(940, 377), args.dry_run)
    write_if_changed(theme / "slider_touch.png", make_slider_touch(), args.dry_run)

    tool_icons = {
        "mystic_tool_adb": "adb",
        "mystic_tool_fastboot": "fastboot",
        "mystic_tool_permissions": "permissions",
        "mystic_tool_mount": "mount",
        "mystic_tool_brightness": "brightness",
        "mystic_tool_download": "download",
        "mystic_tool_usb": "usb",
        "mystic_tool_unmount": "unmount",
        "mystic_tool_usboff": "usboff",
        "mystic_tool_screenoff": "screenoff",
        "mystic_tool_screenon": "screenon",
        "mystic_tool_settings": "settings",
    }
    for name, kind in tool_icons.items():
        write_if_changed(theme / f"{name}.png", make_tool_icon(kind),
                         args.dry_run)

    cards = {
        "main_button_pbrp_about.png": "ABOUT MYSTICRECOVERY",
        "main_button_pbrp_custom.png": "CUSTOMIZE",
        "main_button_pbrp_tools.png": "MYSTICRECOVERY TOOLS",
        "main_button_pbrp_special_settings.png": "SPECIAL SETTINGS",
    }
    for name, label in cards.items():
        if (theme / name).is_file():
            write_if_changed(theme / name, make_card(1080, 458, label), args.dry_run)

    return 0


if __name__ == "__main__":
    sys.exit(main())
