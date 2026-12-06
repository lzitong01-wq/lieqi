"""生成《黑白棋》项目所需的美术资源（全部程序化绘制，无外部素材）。

输出：
  assets/art/bg_menu.png     1080x1920 主菜单背景
  assets/art/bg_game.png     1080x1920 对局背景
  assets/art/disc_black.png  256x256  黑棋
  assets/art/disc_white.png  256x256  白棋
  assets/art/glow.png        192x192  光圈（系统提示用）
  icon.png                   512x512  应用图标
  assets/art/icons/*.svg     线性图标（可被 modulate 染色）

用法：python tools/gen_art.py
"""
from __future__ import annotations

import math
import os
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
ART = ROOT / "assets" / "art"
ICONS = ART / "icons"


# ---------------------------------------------------------------- 基础工具
def smoothstep(edge0: float, edge1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - edge0) / max(edge1 - edge0, 1e-9), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def vertical_gradient(w: int, h: int, top: tuple, bottom: tuple) -> np.ndarray:
    y = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None, None]
    top_arr = np.array(top, dtype=np.float32)[None, None, :]
    bot_arr = np.array(bottom, dtype=np.float32)[None, None, :]
    img = top_arr * (1.0 - y) + bot_arr * y
    return np.repeat(img, w, axis=1)


def add_glow(img: np.ndarray, cx: float, cy: float, radius: float,
             color: tuple, strength: float, aspect: float = 1.0) -> None:
    h, w, _ = img.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.sqrt(((xx - cx) / aspect) ** 2 + (yy - cy) ** 2) / max(radius, 1.0)
    falloff = np.clip(1.0 - d, 0.0, 1.0) ** 2.4
    col = np.array(color, dtype=np.float32)
    img += falloff[..., None] * col[None, None, :] * strength


def add_vignette(img: np.ndarray, strength: float = 0.45, power: float = 2.2) -> None:
    h, w, _ = img.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    nx = (xx - w / 2.0) / (w / 2.0)
    ny = (yy - h / 2.0) / (h / 2.0)
    r = np.sqrt(nx * nx + ny * ny) / 1.414
    factor = 1.0 - strength * np.clip(r, 0.0, 1.0) ** power
    img *= factor[..., None]


def add_grain(img: np.ndarray, amount: float = 1.8, seed: int = 20261118) -> None:
    rng = np.random.default_rng(seed)
    noise = rng.normal(0.0, amount, size=img.shape[:2])[..., None]
    img += noise


def finish(img: np.ndarray, path: Path) -> None:
    out = np.clip(img, 0.0, 255.0).astype(np.uint8)
    Image.fromarray(out, "RGB").save(path, optimize=True)
    print(f"  {path.name}: {out.shape[1]}x{out.shape[0]}  {path.stat().st_size/1024:.0f} KB")


# ---------------------------------------------------------------- 背景
def disc_overlay(size: tuple[int, int], discs: list[dict]) -> Image.Image:
    """在透明层上画柔和的棋子剪影，用于背景装饰。"""
    w, h = size
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for spec in discs:
        cx, cy, r = spec["x"], spec["y"], spec["r"]
        color = spec.get("color", (255, 255, 255, 40))
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=color)
    return layer.filter(ImageFilter.GaussianBlur(spec_blur(discs)))


def spec_blur(discs: list[dict]) -> float:
    return float(discs[0].get("blur", 28)) if discs else 0.0


def make_bg_menu(path: Path) -> None:
    w, h = 1080, 1920
    img = vertical_gradient(w, h, (9, 20, 30), (16, 52, 60))
    add_glow(img, w * 0.78, h * 0.16, h * 0.42, (32, 120, 132), 0.55)
    add_glow(img, w * 0.12, h * 0.62, h * 0.35, (24, 78, 96), 0.45)
    add_glow(img, w * 0.5, h * 0.98, h * 0.30, (96, 74, 32), 0.22)

    discs = [
        {"x": w * 0.86, "y": h * 0.10, "r": 260, "color": (255, 255, 255, 12), "blur": 40},
        {"x": w * 0.10, "y": h * 0.28, "r": 190, "color": (0, 0, 0, 70), "blur": 36},
        {"x": w * 0.18, "y": h * 0.90, "r": 300, "color": (255, 255, 255, 9), "blur": 46},
    ]
    layer = disc_overlay((w, h), discs)
    base = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    base.alpha_composite(layer)

    # 细网格：呼应棋盘
    grid = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    gd = ImageDraw.Draw(grid)
    step = 135
    for x in range(0, w + step, step):
        gd.line([(x, 0), (x, h)], fill=(255, 255, 255, 8), width=2)
    for y in range(0, h + step, step):
        gd.line([(0, y), (w, y)], fill=(255, 255, 255, 8), width=2)
    grid = grid.filter(ImageFilter.GaussianBlur(1.2))
    base.alpha_composite(grid)

    arr = np.array(base.convert("RGB"), dtype=np.float32)
    add_vignette(arr, 0.55, 2.0)
    add_grain(arr, 1.6)
    finish(arr, path)


def make_bg_game(path: Path) -> None:
    w, h = 1080, 1920
    img = vertical_gradient(w, h, (7, 15, 22), (12, 36, 44))
    add_glow(img, w * 0.5, h * 0.05, h * 0.30, (24, 96, 110), 0.30)
    add_glow(img, w * 0.5, h * 0.95, h * 0.32, (10, 44, 54), 0.40)
    arr = np.clip(img, 0, 255)
    add_vignette(arr, 0.4, 2.0)
    add_grain(arr, 1.4)
    finish(arr, path)


# ---------------------------------------------------------------- 棋子
def make_disc(path: Path, dark: tuple, light: tuple, rim: tuple,
              spec_strength: float, seed: int = 7) -> None:
    n = 256
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    cx = cy = (n - 1) / 2.0
    r = n * 0.485
    dx = (xx - cx) / r
    dy = (yy - cy) / r
    dist = np.sqrt(dx * dx + dy * dy)
    nz = np.sqrt(np.clip(1.0 - dist * dist, 0.0, 1.0))

    # 左上主光
    lx, ly, lz = -0.42, -0.52, 0.74
    lambert = np.clip(dx * lx + dy * ly + nz * lz, 0.0, 1.0)
    lambert = lambert ** 1.15

    dark_arr = np.array(dark, dtype=np.float32)
    light_arr = np.array(light, dtype=np.float32)
    col = dark_arr[None, None, :] * (1.0 - lambert[..., None]) + light_arr[None, None, :] * lambert[..., None]

    # 边缘反光（rim）
    rim_band = np.exp(-((dist - 0.93) ** 2) / (2 * 0.035 ** 2)) * np.clip(0.35 + 0.65 * (-dx * 0.5 - dy * 0.7), 0.0, 1.0)
    col += np.array(rim, dtype=np.float32)[None, None, :] * rim_band[..., None] * 0.55

    # 镜面高光：一片大而柔的反射 + 一个小而亮的点
    hx, hy = dx + 0.33, dy + 0.37
    spec_broad = np.exp(-(hx * hx + hy * hy) / 0.085)
    spec_point = np.exp(-((dx + 0.36) ** 2 + (dy + 0.41) ** 2) / 0.009)
    col += (spec_broad * 0.20 + spec_point * 0.55)[..., None] * spec_strength * 255.0

    # 背光侧边缘压暗，让棋子更有体积感
    shadow_edge = np.exp(-((dist - 0.93) ** 2) / (2 * 0.045 ** 2)) * np.clip(dx * 0.55 + dy * 0.65, 0.0, 1.0)
    col *= (1.0 - 0.28 * shadow_edge)[..., None]

    alpha = (1.0 - smoothstep(0.985, 1.0, dist)) * 255.0
    rgba = np.dstack([np.clip(col, 0, 255), alpha]).astype(np.uint8)
    Image.fromarray(rgba, "RGBA").save(path, optimize=True)
    print(f"  {path.name}: 256x256  {path.stat().st_size/1024:.0f} KB")


def make_glow(path: Path) -> None:
    n = 192
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    c = (n - 1) / 2.0
    d = np.sqrt((xx - c) ** 2 + (yy - c) ** 2) / (n * 0.5)
    a = np.clip(1.0 - d, 0.0, 1.0) ** 2.6
    rgba = np.dstack([np.full((n, n), 255.0), np.full((n, n), 235.0), np.full((n, n), 150.0), a * 255.0]).astype(np.uint8)
    Image.fromarray(rgba, "RGBA").save(path)
    print(f"  {path.name}: 192x192")


# ---------------------------------------------------------------- 应用图标
def make_icon(path: Path) -> None:
    n = 512
    ss = 2
    big = Image.new("RGBA", (n * ss, n * ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    d.rounded_rectangle([0, 0, n * ss - 1, n * ss - 1], radius=int(96 * ss), fill=(10, 34, 44, 255))
    # 竖向渐变
    grad = np.zeros((n * ss, n * ss, 3), dtype=np.float32)
    for i in range(n * ss):
        t = i / (n * ss - 1)
        grad[i, :, 0] = 12 + 26 * t
        grad[i, :, 1] = 42 + 42 * t
        grad[i, :, 2] = 54 + 34 * t
    grad_img = Image.fromarray(np.clip(grad, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    mask = Image.new("L", (n * ss, n * ss), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, n * ss - 1, n * ss - 1], radius=int(96 * ss), fill=255)
    base = Image.new("RGBA", (n * ss, n * ss), (0, 0, 0, 0))
    base.paste(grad_img, (0, 0), mask)
    big = base

    # 棋盘网格
    grid = Image.new("RGBA", (n * ss, n * ss), (0, 0, 0, 0))
    gd = ImageDraw.Draw(grid)
    inset = int(58 * ss)
    step = (n * ss - inset * 2) / 4
    for k in range(5):
        p = inset + step * k
        gd.line([(inset, p), (n * ss - inset, p)], fill=(255, 255, 255, 26), width=int(2 * ss))
        gd.line([(p, inset), (p, n * ss - inset)], fill=(255, 255, 255, 26), width=int(2 * ss))
    big.alpha_composite(grid)

    # 两枚棋子
    white = Image.open(ART / "disc_white.png").convert("RGBA")
    black = Image.open(ART / "disc_black.png").convert("RGBA")
    size = int(300 * ss)
    white = white.resize((size, size), Image.LANCZOS)
    black = black.resize((size, size), Image.LANCZOS)

    shadow = Image.new("RGBA", (n * ss, n * ss), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.ellipse([int(150 * ss), int(196 * ss), int(150 * ss) + size, int(196 * ss) + size], fill=(0, 0, 0, 90))
    sd.ellipse([int(96 * ss), int(150 * ss), int(96 * ss) + size, int(150 * ss) + size], fill=(0, 0, 0, 90))
    shadow = shadow.filter(ImageFilter.GaussianBlur(int(5 * ss)))
    big.alpha_composite(shadow)
    big.alpha_composite(black, (int(150 * ss), int(196 * ss)))
    big.alpha_composite(white, (int(96 * ss), int(150 * ss)))

    # 金色描边
    ring = Image.new("RGBA", (n * ss, n * ss), (0, 0, 0, 0))
    rd = ImageDraw.Draw(ring)
    rd.rounded_rectangle([int(18 * ss), int(18 * ss), n * ss - int(18 * ss), n * ss - int(18 * ss)],
                         radius=int(82 * ss), outline=(244, 201, 93, 170), width=int(4 * ss))
    big.alpha_composite(ring)

    big = big.resize((n, n), Image.LANCZOS)
    big.save(path)
    print(f"  {path.name}: 512x512  {path.stat().st_size/1024:.0f} KB")


# ---------------------------------------------------------------- SVG 图标
SVG_HEAD = ('<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64" '
            'fill="none" stroke="#FFFFFF" stroke-width="4" stroke-linecap="round" stroke-linejoin="round">')

SVGS = {
    "icon_back": '<path d="M39 13 L20 32 L39 51"/>',
    "icon_close": '<path d="M17 17 L47 47"/><path d="M47 17 L17 47"/>',
    "icon_flag": ('<path d="M20 10 V55"/>'
                  '<path d="M20 13 H47 L38 24 L47 35 H20" fill="#FFFFFF" fill-opacity="0.18"/>'),
    "icon_bulb": ('<path d="M32 8 C23 8 16 15 16 24 C16 30 19 34 23 38 C25 40 26 43 26 46 H38 '
                  'C38 43 39 40 41 38 C45 34 48 30 48 24 C48 15 41 8 32 8 Z"/>'
                  '<path d="M27 51 H37"/><path d="M29 57 H35"/>'),
    "icon_star": '<path d="M32 9 L39 24 L55 26 L43 38 L46 54 L32 46 L18 54 L21 38 L9 26 L25 24 Z" fill="#FFFFFF" fill-opacity="0.22"/>',
    "icon_clock": '<circle cx="32" cy="34" r="20"/><path d="M32 23 V35 L41 40"/>',
    "icon_hammer": ('<path d="M13 51 L34 30"/>'
                    '<path d="M27 23 L41 9 C45 5 52 6 55 12 C57 17 54 22 49 24 L38 34 Z" fill="#FFFFFF" fill-opacity="0.22"/>'),
    "icon_vane": ('<path d="M14 50 C14 30 28 14 50 14 C50 36 36 50 14 50 Z" fill="#FFFFFF" fill-opacity="0.20"/>'
                  '<path d="M14 50 L44 20"/>'),
    "icon_shield": ('<path d="M32 7 L53 15 V32 C53 45 43 54 32 58 C21 54 11 45 11 32 V15 Z" '
                    'fill="#FFFFFF" fill-opacity="0.18"/>'),
    "icon_rock": ('<path d="M12 49 L19 25 L32 15 L46 25 L52 49 Z" fill="#FFFFFF" fill-opacity="0.18"/>'
                  '<path d="M19 25 L32 34 L46 25"/><path d="M32 34 V49"/>'),
    "icon_bomb": ('<circle cx="29" cy="38" r="16" fill="#FFFFFF" fill-opacity="0.18"/>'
                  '<path d="M38 25 C41 17 47 15 51 18"/><path d="M45 14 L53 22"/>'
                  '<path d="M50 12 L55 17"/><path d="M52 21 L57 26"/>'),
    "icon_fixed": ('<rect x="17" y="29" width="30" height="24" rx="5" fill="#FFFFFF" fill-opacity="0.18"/>'
                   '<path d="M24 29 V22 A8 8 0 0 1 40 22 V29"/><path d="M32 38 V44"/>'),
    "icon_swirl": ('<path d="M32 10 C45 10 55 20 55 32 C55 44 45 54 33 54 C23 54 15 46 15 37 '
                   'C15 29 21 23 29 23 C36 23 41 28 41 34 C41 39 37 43 32 43"/>'
                   '<path d="M47 15 L55 13 L53 21"/>'),
    "icon_gear": ('<circle cx="32" cy="32" r="9"/><path d="M32 8 V16 M32 48 V56 M8 32 H16 M48 32 H56 '
                  'M15 15 L21 21 M43 43 L49 49 M49 15 L43 21 M21 43 L15 49"/>'),
    "icon_info": '<circle cx="32" cy="32" r="22"/><path d="M32 29 V45"/><circle cx="32" cy="20" r="1.6" fill="#FFFFFF"/>',
    "icon_play": '<path d="M22 14 L48 32 L22 50 Z" fill="#FFFFFF" fill-opacity="0.24"/>',
    "icon_restart": ('<path d="M52 32 A20 20 0 1 1 42 15"/><path d="M45 8 L44 18 L54 18"/>'),
}


def make_icons() -> None:
    ICONS.mkdir(parents=True, exist_ok=True)
    for name, body in SVGS.items():
        path = ICONS / f"{name}.svg"
        path.write_text(SVG_HEAD + body + "</svg>\n", encoding="utf-8")
    print(f"  icons: {len(SVGS)} 个 SVG")


def main() -> None:
    ART.mkdir(parents=True, exist_ok=True)
    print("[art] 生成背景")
    make_bg_menu(ART / "bg_menu.png")
    make_bg_game(ART / "bg_game.png")
    print("[art] 生成棋子")
    make_disc(ART / "disc_black.png", dark=(10, 11, 15), light=(58, 64, 78), rim=(120, 150, 175), spec_strength=0.85)
    make_disc(ART / "disc_white.png", dark=(196, 202, 210), light=(252, 253, 255), rim=(255, 255, 255), spec_strength=1.0)
    print("[art] 生成光晕")
    make_glow(ART / "glow.png")
    print("[art] 生成图标与 SVG")
    make_icons()
    make_icon(ROOT / "icon.png")
    print("[art] 完成")


if __name__ == "__main__":
    main()
