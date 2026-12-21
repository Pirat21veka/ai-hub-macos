#!/usr/bin/env python3
"""Рисует новую иконку AI Hub: типографика AI / HUB, орбита узлов и lime-бейдж.

Требуются Pillow, numpy, системный шрифт SFNS (macOS) и iconutil.
"""

from __future__ import annotations

import math
import subprocess
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont


ROOT = Path(__file__).resolve().parent.parent
ICNS_OUTPUT = ROOT / "Resources" / "AppIcon.icns"
PNG_PREVIEW = ROOT / "Resources" / "AppIcon.png"

S = 2048
FINALS = 1024
SCALE = S / 1024.0
C = S / 2

FONT_PATH = Path("/System/Library/Fonts/SFNS.ttf")
FALLBACK_FONT_PATH = Path("/System/Library/Fonts/Supplemental/Arial Bold.ttf")


def make_font(size: float, weight: str = "Black") -> ImageFont.FreeTypeFont:
    path = FONT_PATH if FONT_PATH.exists() else FALLBACK_FONT_PATH
    font = ImageFont.truetype(str(path), int(round(size * SCALE)))
    if FONT_PATH.exists():
        try:
            font.set_variation_by_name(weight)
        except Exception:
            pass
    return font


def superellipse_mask(half: float, exponent: float = 5.2) -> np.ndarray:
    """Squircle в духе macOS: мягкие «непрерывные» углы вместо обычного скругления."""
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    u = np.abs((xx - C) / half)
    v = np.abs((yy - C) / half)
    return (u ** exponent + v ** exponent) <= 1.0


def rgba(rgb: np.ndarray, alpha: np.ndarray) -> Image.Image:
    arr = np.zeros((S, S, 4), dtype=np.float32)
    arr[..., :3] = rgb
    arr[..., 3] = alpha
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")


def aurora_background() -> np.ndarray:
    """Тёмный фиолетово-бирюзовый фон с мягкими световыми пятнами и лёгким зерном."""
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    xn = (xx - C) / C
    yn = (yy - C) / C
    t = np.clip((xn * 0.65 + yn * 0.8 + 1) / 2, 0, 1)

    violet = np.array([0x52, 0x37, 0xE8], np.float32)
    indigo = np.array([0x24, 0x24, 0x82], np.float32)
    teal = np.array([0x06, 0x5C, 0x75], np.float32)

    lo = np.clip(t / 0.55, 0, 1)[..., None]
    hi = np.clip((t - 0.55) / 0.45, 0, 1)[..., None]
    rgb = violet * (1 - lo) + indigo * lo
    rgb = rgb * (1 - hi) + teal * hi

    # Бирюзовое свечение снизу справа и малиновое — сверху справа.
    glow_bottom = np.exp(-(((xn - 0.68) / 0.9) ** 2 + ((yn - 0.78) / 0.75) ** 2))[..., None]
    rgb = rgb + glow_bottom * np.array([18, 68, 62], np.float32)
    glow_top = np.exp(-(((xn - 0.85) / 0.7) ** 2 + ((yn + 0.72) / 0.8) ** 2))[..., None]
    rgb = rgb + glow_top * np.array([46, 16, 50], np.float32)

    radius = np.sqrt(xn * xn + yn * yn)
    vignette = np.clip(1 - np.maximum(radius - 0.68, 0) * 0.5, 0.5, 1)[..., None]
    rgb = rgb * vignette

    # Лёгкий глянцевый блик в верхней части и мелкое зерно против бандинга.
    sheen = (np.clip((yn + 1) / 0.5, 0, 1) ** 3 * 0.08)[..., None]
    rgb = rgb + sheen * 255
    rng = np.random.default_rng(7)
    rgb += rng.normal(0, 1.1, (S, S, 1)).astype(np.float32)
    return np.clip(rgb, 0, 255).astype(np.uint8)


def tracked_text_mask(font: ImageFont.FreeTypeFont, text: str, center_x: float, top_y: float, tracking: float) -> Image.Image:
    """Рисует текст с ручным межбуквенным интервалом; возвращает L-маску."""
    probe = Image.new("L", (10, 10), 0)
    draw = ImageDraw.Draw(probe)
    boxes = [draw.textbbox((0, 0), ch, font=font) for ch in text]
    widths = [box[2] - box[0] for box in boxes]
    total = sum(widths) + tracking * (len(text) - 1)

    mask = Image.new("L", (S, S), 0)
    mask_draw = ImageDraw.Draw(mask)
    x = center_x - total / 2
    for ch, box, width in zip(text, boxes, widths):
        mask_draw.text((x - box[0], top_y - box[1]), ch, font=font, fill=255)
        x += width + tracking
    return mask


def soft_shadow(mask: Image.Image, blur: float, offset_y: int, opacity: float) -> Image.Image:
    shadow = ImageChops.offset(mask, 0, offset_y).filter(ImageFilter.GaussianBlur(blur))
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    layer.putalpha(shadow.point(lambda value: int(value * opacity)))
    return layer


def make_icon() -> Image.Image:
    half = 824.0
    mask = superellipse_mask(half)
    alpha = mask.astype(np.float32) * 255
    rgb = aurora_background()

    mask_image = Image.fromarray(np.clip(alpha, 0, 255).astype(np.uint8), "L")
    canvas = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    canvas.alpha_composite(soft_shadow(mask_image, blur=42, offset_y=26, opacity=0.40))
    canvas.alpha_composite(rgba(rgb, alpha))

    # Тонкие внутренние канты: светлый внешний и тёмный под ним.
    outer = mask.astype(np.float32)
    inner = superellipse_mask(half - 6 * SCALE).astype(np.float32)
    canvas.alpha_composite(rgba(np.array([255, 255, 255], np.float32), np.clip(outer - inner, 0, 1) * 44))
    rim_mask = superellipse_mask(half - 16 * SCALE).astype(np.float32)
    canvas.alpha_composite(rgba(np.array([3, 4, 20], np.float32), np.clip(rim_mask - inner, 0, 1) * 36))

    # Орбита: окружность, окрашенная градиентом от бирюзы к сиреневому.
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    cx, cy = C, C + 8 * SCALE
    radius = 340 * SCALE
    distance = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
    ring_alpha = np.clip(1 - np.abs(distance - radius) / (4.0 * SCALE), 0, 1) * 78
    angle = np.arctan2(yy - cy, xx - cx)
    mix = (np.cos(angle - 0.4) + 1) / 2
    aqua = np.array([96, 226, 255], np.float32)
    lavender = np.array([156, 129, 255], np.float32)
    ring_rgb = aqua * (1 - mix[..., None]) + lavender * mix[..., None]
    canvas.alpha_composite(rgba(ring_rgb, ring_alpha))

    # Три узла-коннектора разных цветов — отсылка к разным AI-провайдерам.
    nodes = [(-146, (112, 255, 221)), (-24, (255, 193, 107)), (98, (170, 149, 255))]
    glow_layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    node_layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    glow_draw = ImageDraw.Draw(glow_layer)
    node_draw = ImageDraw.Draw(node_layer)
    for degrees, color in nodes:
        radians = math.radians(degrees)
        x = cx + math.cos(radians) * radius
        y = cy + math.sin(radians) * radius
        node_radius = 22 * SCALE
        glow_draw.ellipse(
            (x - node_radius * 2.8, y - node_radius * 2.8, x + node_radius * 2.8, y + node_radius * 2.8),
            fill=color + (108,),
        )
        node_draw.ellipse(
            (x - node_radius, y - node_radius, x + node_radius, y + node_radius),
            fill=color + (255,),
        )
        highlight = node_radius * 0.30
        node_draw.ellipse(
            (
                x - node_radius * 0.32 - highlight,
                y - node_radius * 0.32 - highlight,
                x - node_radius * 0.32 + highlight,
                y - node_radius * 0.32 + highlight,
            ),
            fill=(255, 255, 255, 155),
        )
    glow_layer = glow_layer.filter(ImageFilter.GaussianBlur(30 * SCALE))
    canvas.alpha_composite(glow_layer)
    canvas.alpha_composite(node_layer)

    # AI — крупная белая типографика.
    ai_font = make_font(345, "Black")
    ai_mask = tracked_text_mask(ai_font, "AI", C, 268 * SCALE, tracking=-12 * SCALE)
    canvas.alpha_composite(soft_shadow(ai_mask, blur=10 * SCALE, offset_y=int(6 * SCALE), opacity=0.26))
    canvas.alpha_composite(rgba(np.array([250, 250, 255], np.float32), np.asarray(ai_mask, np.float32)))

    # HUB — тёмные буквы на лаймово-мятном бейдже.
    hub_font = make_font(114, "Black")
    hub_mask = tracked_text_mask(hub_font, "HUB", C, 0, tracking=24 * SCALE)
    hub_bbox = hub_mask.getbbox()
    hub_width = hub_bbox[2] - hub_bbox[0]
    pill_width = hub_width + 124 * SCALE
    pill_height = 146 * SCALE
    pill_top = 592 * SCALE
    pill_bottom = pill_top + pill_height

    pill_mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(pill_mask).rounded_rectangle(
        (C - pill_width / 2, pill_top, C + pill_width / 2, pill_bottom),
        radius=pill_height / 2,
        fill=255,
    )
    canvas.alpha_composite(soft_shadow(pill_mask, blur=16 * SCALE, offset_y=int(9 * SCALE), opacity=0.30))

    badge_t = np.clip((yy - pill_top) / (pill_bottom - pill_top), 0, 1)[..., None]
    lime = np.array([225, 252, 142], np.float32)
    mint = np.array([173, 250, 211], np.float32)
    badge_rgb = lime * (1 - badge_t) + mint * badge_t
    canvas.alpha_composite(rgba(badge_rgb, np.asarray(pill_mask, np.float32)))

    hub_centered = tracked_text_mask(hub_font, "HUB", C, 0, tracking=24 * SCALE)
    hub_box = hub_centered.getbbox()
    offset_y = int(round((pill_top + pill_bottom) / 2 - (hub_box[1] + hub_box[3]) / 2))
    hub_final = ImageChops.offset(hub_centered, 0, offset_y)
    canvas.alpha_composite(rgba(np.array([15, 26, 28], np.float32), np.asarray(hub_final, np.float32)))

    return canvas.resize((FINALS, FINALS), Image.Resampling.LANCZOS)


def main() -> None:
    icon = make_icon()
    ICNS_OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    icon.save(PNG_PREVIEW)

    with tempfile.TemporaryDirectory() as temp_dir:
        iconset = Path(temp_dir) / "AppIcon.iconset"
        iconset.mkdir()
        for base in (16, 32, 128, 256, 512):
            icon.resize((base, base), Image.Resampling.LANCZOS).save(iconset / f"icon_{base}x{base}.png")
            if base < 512:
                icon.resize((base * 2, base * 2), Image.Resampling.LANCZOS).save(
                    iconset / f"icon_{base}x{base}@2x.png"
                )
        icon.resize((1024, 1024), Image.Resampling.LANCZOS).save(iconset / "icon_512x512@2x.png")
        subprocess.run(["iconutil", "-c", "icns", str(iconset), "-o", str(ICNS_OUTPUT)], check=True)

    print(f"Иконка: {ICNS_OUTPUT}")
    print(f"Превью: {PNG_PREVIEW}")


if __name__ == "__main__":
    main()
