"""《黑白棋 · 侵蚀》第二版美术资源生成器（Pillow，确定性、可重复运行）。

风格延续 assets/art/bg_menu.png：深青绿底色 + 金色强调，现代扁平 / 轻拟物。
所有图形均由代码绘制，不依赖任何外部素材与网络。

输出：
  assets/art/icons/icon_villager.svg    村民半身像（斗笠）
  assets/art/icons/icon_frog.svg        青蛙头
  assets/art/icons/icon_dog.svg         狗头
  assets/art/icons/icon_fox.svg         狐狸头
  assets/art/icons/icon_wolf.svg        狼头
  assets/art/icons/icon_coin.svg        净化之气钱币
  assets/art/icons/icon_shop.svg        商店
  assets/art/icons/icon_mushroom.svg    蘑菇大王
  assets/art/icons/icon_monster.svg     第二幕魔物
  assets/art/bg_story.png               1080x1600 剧情背景·黄昏的村子
  assets/art/bg_story_corrupt.png       1080x1600 剧情背景·侵蚀蔓延
  docs/art_v2_preview.png               人工核对用预览拼图

用法：
  python tools/gen_art_v2.py            # 生成 + 自检
  python tools/gen_art_v2.py --no-check # 只生成

说明：
  * 只写入上面列出的文件，不触碰项目里其它任何资源；
  * 所有随机量都来自固定 SEED，重复运行结果逐字节一致；
  * 不调用 Godot，SVG 由 Godot 导入时按 64x64 viewBox 缩放。
"""
from __future__ import annotations

import math
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
ART = ROOT / "assets" / "art"
ICONS = ART / "icons"
DOCS = ROOT / "docs"

SEED = 20261124
STORY_SIZE = (1080, 1600)          # 剧情背景尺寸（竖屏）

# 与 gen_art.py 完全一致，保证新图标和旧图标同一套描边语言：
# 64x64 viewBox / 白色描边 / stroke-width 4 / round cap & join（可用 modulate 染色）。
SVG_HEAD = ('<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64" '
            'fill="none" stroke="#FFFFFF" stroke-width="4" stroke-linecap="round" stroke-linejoin="round">')


# ================================================================ 基础工具
def smoothstep(edge0: float, edge1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - edge0) / max(edge1 - edge0, 1e-9), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def gradient_stops(h: int, stops: list[tuple[float, tuple]]) -> np.ndarray:
    """按归一化高度取多段色标，返回 (h, 3) 列。"""
    ys = np.linspace(0.0, 1.0, h, dtype=np.float32)
    pos = np.array([s[0] for s in stops], dtype=np.float32)
    cols = np.array([s[1] for s in stops], dtype=np.float32)
    out = np.empty((h, 3), dtype=np.float32)
    for c in range(3):
        out[:, c] = np.interp(ys, pos, cols[:, c])
    return out


def vertical_gradient(w: int, h: int, stops: list[tuple[float, tuple]]) -> np.ndarray:
    col = gradient_stops(h, stops)
    return np.repeat(col[:, None, :], w, axis=1).astype(np.float32)


def add_glow(img: np.ndarray, cx: float, cy: float, radius: float, color: tuple,
             strength: float, aspect: float = 1.0, power: float = 2.4) -> None:
    """叠加柔和的径向光，用于天色、窗光、侵蚀光晕。"""
    h, w = img.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.sqrt(((xx - cx) / aspect) ** 2 + (yy - cy) ** 2) / max(radius, 1.0)
    falloff = np.clip(1.0 - d, 0.0, 1.0) ** power
    img += falloff[..., None] * np.array(color, dtype=np.float32)[None, None, :] * strength


def add_local_glow(img: np.ndarray, cx: float, cy: float, radius: float, color: tuple,
                   strength: float, power: float = 2.2) -> None:
    """只在小范围内叠加光点（省内存，也避免整图 mgrid）。"""
    h, w = img.shape[:2]
    ext = radius * 2.0
    x0, x1 = max(0, int(cx - ext)), min(w, int(cx + ext) + 1)
    y0, y1 = max(0, int(cy - ext)), min(h, int(cy + ext) + 1)
    if x1 <= x0 or y1 <= y0:
        return
    yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    d = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2) / max(radius, 1.0)
    falloff = np.clip(1.0 - d, 0.0, 1.0) ** power
    img[y0:y1, x0:x1] += falloff[..., None] * np.array(color, dtype=np.float32) * strength


def add_vignette(img: np.ndarray, strength: float = 0.45, power: float = 2.2) -> None:
    h, w = img.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    nx = (xx - w / 2.0) / (w / 2.0)
    ny = (yy - h / 2.0) / (h / 2.0)
    r = np.sqrt(nx * nx + ny * ny) / 1.414
    factor = 1.0 - strength * np.clip(r, 0.0, 1.0) ** power
    img *= factor[..., None]


def add_grain(img: np.ndarray, amount: float = 1.7, seed: int = SEED) -> None:
    rng = np.random.default_rng(seed)
    noise = rng.normal(0.0, amount, size=img.shape[:2])[..., None]
    img += noise


def fbm(h: int, w: int, octaves: int = 5, seed: int = SEED, base: int = 4) -> np.ndarray:
    """分形值噪声（0..1），用来做雾、云的有机形状；确定性。"""
    total = np.zeros((h, w), dtype=np.float32)
    amp, norm = 1.0, 0.0
    for o in range(octaves):
        gh = max(2, base * 2 ** o)
        gw = max(2, int(round(gh * w / h)))
        rng = np.random.default_rng(seed + 197 * o)
        small = (rng.random((gh, gw)) * 255.0).astype(np.uint8)
        up = np.asarray(Image.fromarray(small, "L").resize((w, h), Image.BICUBIC), dtype=np.float32) / 255.0
        total += up * amp
        norm += amp
        amp *= 0.52
    return total / norm


class Layer:
    """在 2x 超采样画布上作画的薄封装（坐标为 1x 设计坐标）。"""

    def __init__(self, w: int, h: int, scale: int = 2):
        self.scale = scale
        self.img = Image.new("RGBA", (w * scale, h * scale), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)

    def _pt(self, x: float, y: float) -> tuple[float, float]:
        s = self.scale
        return (x * s, y * s)

    def polygon(self, pts, fill) -> None:
        self.d.polygon([self._pt(x, y) for x, y in pts], fill=fill)

    def line(self, pts, fill, width: float = 1.0, joint: str = "curve") -> None:
        self.d.line([self._pt(x, y) for x, y in pts], fill=fill,
                    width=max(1, int(round(width * self.scale))), joint=joint)

    def rect(self, x0, y0, x1, y1, fill) -> None:
        self.d.rectangle([self._pt(x0, y0), self._pt(x1, y1)], fill=fill)

    def ellipse(self, x0, y0, x1, y1, fill) -> None:
        self.d.ellipse([self._pt(x0, y0), self._pt(x1, y1)], fill=fill)

    def blur(self, radius: float) -> None:
        if radius > 0:
            self.img = self.img.filter(ImageFilter.GaussianBlur(radius * self.scale))
            self.d = ImageDraw.Draw(self.img)


# ================================================================ 一、SVG 图标
# 设计口径：64x64 视觉重心居中，外轮廓留 6~8px 安全边；主轮廓一次性勾完，
# 细节（眼睛/鼻孔）用 1.6~2.6 半径的实心白点，保证 64px 下不糊成一团。
ICON_SVGS: dict[str, str] = {
    # 村民：斗笠（锥形草帽 + 帽檐）+ 头 + 半身，眼睛两个实心点。
    "icon_villager": (
        '<path d="M11 57 C11 48 19.5 43.5 32 43.5 C44.5 43.5 53 48 53 57 Z"'
        ' fill="#FFFFFF" fill-opacity="0.16" stroke="none"/>'
        '<path d="M11 57 C11 48 19.5 43.5 32 43.5 C44.5 43.5 53 48 53 57"/>'
        '<circle cx="32" cy="33.5" r="10" fill="#FFFFFF" fill-opacity="0.16"/>'
        '<path d="M21.5 25 C24 16 27.8 8.5 32 8.5 C36.2 8.5 40 16 42.5 25"/>'
        '<path d="M13 26 C18.5 23.6 25 22.4 32 22.4 C39 22.4 45.5 23.6 51 26"/>'
        '<circle cx="28" cy="34" r="1.8" fill="#FFFFFF" stroke="none"/>'
        '<circle cx="36" cy="34" r="1.8" fill="#FFFFFF" stroke="none"/>'
    ),
    # 青蛙：一整条外轮廓（两只凸起的眼 + 中间凹陷 + 宽下颚），配大嘴弧线。
    "icon_frog": (
        '<path d="M32 53 C21 53 9 48 9 38.5 C9 32 14.5 28.5 21 29.5'
        ' C14 27.5 12 20 16 15.5 C19.8 11.2 26.5 12 29.5 17'
        ' C30.4 18.4 30.8 19.8 30.8 21 C31.2 22.2 32.8 22.2 33.2 21'
        ' C33.2 19.8 33.6 18.4 34.5 17 C37.5 12 44.2 11.2 48 15.5'
        ' C52 20 50 27.5 43 29.5 C49.5 28.5 55 32 55 38.5'
        ' C55 48 43 53 32 53 Z" fill="#FFFFFF" fill-opacity="0.13"/>'
        '<circle cx="21.5" cy="21.5" r="2.1" fill="#FFFFFF" stroke="none"/>'
        '<circle cx="42.5" cy="21.5" r="2.1" fill="#FFFFFF" stroke="none"/>'
        '<path d="M15.5 40 C22 48.5 42 48.5 48.5 40"/>'
    ),
    # 狗：圆头 + 两只垂到脸侧的垂耳 + 眼点 + 小鼻头。
    "icon_dog": (
        '<path d="M19 14.5 C10.5 17 5.5 25 8 34 C10 40.5 15 43 18.5 40"/>'
        '<path d="M45 14.5 C53.5 17 58.5 25 56 34 C54 40.5 49 43 45.5 40"/>'
        '<path d="M32 11 C42 11 49 19 49 29.5 C49 42 41.5 52.5 32 52.5'
        ' C22.5 52.5 15 42 15 29.5 C15 19 22 11 32 11 Z" fill="#FFFFFF" fill-opacity="0.12"/>'
        '<circle cx="24.5" cy="29.5" r="2.1" fill="#FFFFFF" stroke="none"/>'
        '<circle cx="39.5" cy="29.5" r="2.1" fill="#FFFFFF" stroke="none"/>'
        '<path d="M28.8 37.5 C28.8 34.8 35.2 34.8 35.2 37.5 C35.2 40.2 32 42.5 32 42.5'
        ' C32 42.5 28.8 40.2 28.8 37.5 Z" fill="#FFFFFF" fill-opacity="0.9" stroke="none"/>'
    ),
    # 狐狸：长尖耳 + 收窄的尖吻 + 浅色口鼻块。
    "icon_fox": (
        '<path d="M15.5 19 L20.5 6.5 L31 16.5 L33 16.5 L43.5 6.5 L48.5 19'
        ' C48.5 30 44 40 32 56 C20 40 15.5 30 15.5 19 Z" fill="#FFFFFF" fill-opacity="0.12"/>'
        '<path d="M32 45 C30 45 28.2 41 29.4 36.5 C30.2 33.6 33.8 33.6 34.6 36.5'
        ' C35.8 41 34 45 32 45 Z" fill="#FFFFFF" fill-opacity="0.20" stroke="none"/>'
        '<circle cx="23.5" cy="25.5" r="2.1" fill="#FFFFFF" stroke="none"/>'
        '<circle cx="40.5" cy="25.5" r="2.1" fill="#FFFFFF" stroke="none"/>'
        '<circle cx="32" cy="41" r="2.1" fill="#FFFFFF" stroke="none"/>'
    ),
    # 狼：宽头 + 方立耳 + 压向眉心的凶相 + 下颌两侧的颈部毛。
    "icon_wolf": (
        '<path d="M14 19.5 L15 6.5 L28 15 C30.5 14.6 33.5 14.6 36 15 L49 6.5'
        ' L50 19.5 C50 30.5 45 40.5 32 47.5 C19 40.5 14 30.5 14 19.5 Z"'
        ' fill="#FFFFFF" fill-opacity="0.12"/>'
        '<path d="M18 22 L26 24.5"/>'
        '<path d="M46 22 L38 24.5"/>'
        '<circle cx="23.5" cy="28.5" r="2.1" fill="#FFFFFF" stroke="none"/>'
        '<circle cx="40.5" cy="28.5" r="2.1" fill="#FFFFFF" stroke="none"/>'
        '<path d="M28.5 36.5 C28.5 34.5 35.5 34.5 35.5 36.5 C35.5 39.5 32 42 32 42'
        ' C32 42 28.5 39.5 28.5 36.5 Z" fill="#FFFFFF" fill-opacity="0.85" stroke="none"/>'
    ),
    # 净化之气：钱币圆环 + 中心的螺旋气纹。
    "icon_coin": (
        '<circle cx="32" cy="32" r="22" fill="#FFFFFF" fill-opacity="0.12"/>'
        '<path d="M32 16 C41 16 47.5 22.5 47.5 31 C47.5 39.5 41 45.5 33 45.5'
        ' C25.5 45.5 19.5 39.5 19.5 32.5 C19.5 26 24.5 21 30.5 21'
        ' C36 21 39.5 25 39.5 29.5 C39.5 33.5 36.5 36.5 32.5 36.5"/>'
        '<circle cx="32" cy="30" r="2" fill="#FFFFFF" stroke="none"/>'
    ),
    # 商店：山墙 + 遮阳棚（波浪檐）+ 门。
    "icon_shop": (
        '<path d="M17 30 V52 H47 V30"/>'
        '<path d="M11 27.5 L32 9.5 L53 27.5"/>'
        '<path d="M11.5 29.5 H52.5 V33 C52.5 40.5 45.8 40.5 45.8 33'
        ' C45.8 40.5 38.2 40.5 38.2 33 C38.2 40.5 31.5 40.5 31.5 33'
        ' C31.5 40.5 24 40.5 24 33 C24 40.5 17.2 40.5 17.2 33'
        ' C17.2 40.5 11.5 40.5 11.5 33 Z" fill="#FFFFFF" fill-opacity="0.20"/>'
        '<path d="M26.5 52 V42 H37.5 V52"/>'
    ),
    # 蘑菇大王：大伞盖（半椭圆）+ 菌柄 + 眼睛。
    "icon_mushroom": (
        '<path d="M9.5 34.5 C9.5 20 19.5 11.5 32 11.5 C44.5 11.5 54.5 20 54.5 34.5'
        ' L9.5 34.5 Z" fill="#FFFFFF" fill-opacity="0.14"/>'
        '<path d="M24.5 34.5 V48.5 C24.5 52.8 28 55 32 55 C36 55 39.5 52.8 39.5 48.5 V34.5"/>'
        '<circle cx="26.5" cy="25" r="2.2" fill="#FFFFFF" stroke="none"/>'
        '<circle cx="37.5" cy="25" r="2.2" fill="#FFFFFF" stroke="none"/>'
    ),
    # 第二幕魔物：圆团身体（底边起伏）+ 两只向外卷的尖角 + 单只大眼 + 咧嘴。
    "icon_monster": (
        '<path d="M32 14.5 C43.5 14.5 51.5 22.5 51.5 33.5'
        ' C51.5 39.5 49.5 44.5 46 47.5 C43.5 49.5 40 47 36.5 48.5'
        ' C34.5 49.4 33.5 48.5 32 48.5 C30.5 48.5 29.5 49.4 27.5 48.5'
        ' C24 47 20.5 49.5 18 47.5 C14.5 44.5 12.5 39.5 12.5 33.5'
        ' C12.5 22.5 20.5 14.5 32 14.5 Z" fill="#FFFFFF" fill-opacity="0.12"/>'
        '<path d="M26.5 19.5 C28 13 30 8 33.5 4 C34.5 9 35.5 14.5 35.5 19.5 Z"'
        ' fill="#FFFFFF" fill-opacity="0.30"/>'
        '<circle cx="32" cy="34" r="8.5"/>'
        '<circle cx="32" cy="34" r="2.8" fill="#FFFFFF" stroke="none"/>'
        '<path d="M24 44 C27.5 47.5 36.5 47.5 40 44"/>'
    ),
}


def write_icons() -> list[Path]:
    ICONS.mkdir(parents=True, exist_ok=True)
    out = []
    for name, body in ICON_SVGS.items():
        path = ICONS / f"{name}.svg"
        path.write_text(SVG_HEAD + body + "</svg>\n", encoding="utf-8")
        out.append(path)
    return out


# ------------------------------------------------ 极简 SVG 光栅化（仅用于预览图）
# 只支持本脚本用到的图元与指令（M/L/C/Q/Z、path/circle），白色描边 + 白色填充。
_TAG_RE = re.compile(r"<(path|circle)\b([^>]*?)/?>")
_ATTR_RE = re.compile(r'([a-zA-Z:-]+)\s*=\s*"([^"]*)"')
_NUM_RE = re.compile(r"-?\d*\.?\d+")


def _parse_path(d: str) -> list[tuple[list[tuple[float, float]], bool]]:
    """把 path d 摊平成折线；返回 [(点列, 是否闭合)]。"""
    subpaths: list[tuple[list[tuple[float, float]], bool]] = []
    pts: list[tuple[float, float]] = []
    cx = cy = 0.0
    start = (0.0, 0.0)
    i = 0
    tokens = re.findall(r"[MLCQHVmlcqhvzZ]|-?\d*\.?\d+", d)
    cmd = None
    while i < len(tokens):
        tok = tokens[i]
        if tok.isalpha():
            cmd = tok
            i += 1
            if cmd in "Zz":
                if pts:
                    subpaths.append((pts, True))
                pts, cx, cy = [], *start
                continue
            continue

        def take(n: int) -> list[float]:
            nonlocal i
            vals = [float(v) for v in tokens[i:i + n]]
            i += n
            return vals

        rel = cmd.islower()
        c = cmd.upper()
        if c == "M":
            x, y = take(2)
            if rel:
                x, y = cx + x, cy + y
            if pts:
                subpaths.append((pts, False))
            pts = [(x, y)]
            cx, cy = x, y
            start = (x, y)
            cmd = "l" if rel else "L"          # M 之后的坐标对按 L 处理
        elif c == "L":
            x, y = take(2)
            if rel:
                x, y = cx + x, cy + y
            pts.append((x, y))
            cx, cy = x, y
        elif c == "H":
            (x,) = take(1)
            if rel:
                x = cx + x
            pts.append((x, cy))
            cx = x
        elif c == "V":
            (y,) = take(1)
            if rel:
                y = cy + y
            pts.append((cx, y))
            cy = y
        elif c == "C":
            x1, y1, x2, y2, x, y = take(6)
            if rel:
                x1, y1 = cx + x1, cy + y1
                x2, y2 = cx + x2, cy + y2
                x, y = cx + x, cy + y
            x0, y0 = cx, cy
            for k in range(1, 17):
                t = k / 16.0
                mt = 1.0 - t
                pts.append((mt ** 3 * x0 + 3 * mt * mt * t * x1 + 3 * mt * t * t * x2 + t ** 3 * x,
                            mt ** 3 * y0 + 3 * mt * mt * t * y1 + 3 * mt * t * t * y2 + t ** 3 * y))
            cx, cy = x, y
        elif c == "Q":
            x1, y1, x, y = take(4)
            if rel:
                x1, y1 = cx + x1, cy + y1
                x, y = cx + x, cy + y
            x0, y0 = cx, cy
            for k in range(1, 13):
                t = k / 12.0
                mt = 1.0 - t
                pts.append((mt * mt * x0 + 2 * mt * t * x1 + t * t * x,
                            mt * mt * y0 + 2 * mt * t * y1 + t * t * y))
            cx, cy = x, y
        else:
            i += 1
    if pts:
        subpaths.append((pts, False))
    return subpaths


def rasterize_icon(svg_text: str, out_size: int, color: tuple = (255, 255, 255)) -> Image.Image:
    """把本脚本的线性图标渲染成 RGBA 贴图（4x 超采样），供预览拼图使用。"""
    ss = 4
    n = out_size * ss
    k = n / 64.0
    canvas = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(canvas)
    stroke_w = max(1, int(round(4 * k)))
    white = (color[0], color[1], color[2], 255)

    for tag, attr_text in _TAG_RE.findall(svg_text):
        at = dict(_ATTR_RE.findall(attr_text))
        stroke = at.get("stroke", "inherit")
        fill = at.get("fill", "inherit")
        fill_op = float(at.get("fill-opacity", "1"))
        fill_col = None
        if fill.upper() == "#FFFFFF":
            fill_col = (color[0], color[1], color[2], int(round(255 * fill_op)))

        shapes: list[tuple[list[tuple[float, float]], bool]] = []
        if tag == "path":
            shapes = _parse_path(at.get("d", ""))
        elif tag == "circle":
            cxy = (float(at.get("cx", 32)), float(at.get("cy", 32)))
            r = float(at.get("r", 8))
            ring = [(cxy[0] + r * math.cos(a), cxy[1] + r * math.sin(a))
                    for a in np.linspace(0, math.tau, 72, endpoint=False)]
            shapes = [(ring, True)]

        for pts, closed in shapes:
            sp = [(x * k, y * k) for x, y in pts]
            if fill_col is not None and len(sp) >= 3:
                d.polygon(sp, fill=fill_col)
            if stroke.lower() != "none" and len(sp) >= 2:
                seq = sp + [sp[0]] if closed else sp
                d.line(seq, fill=white, width=stroke_w, joint="curve")
                r = stroke_w / 2.0
                step = 1 if len(seq) <= 400 else 3
                for x, y in seq[::step]:
                    d.ellipse([x - r, y - r, x + r, y + r], fill=white)

    return canvas.resize((out_size, out_size), Image.LANCZOS)


# ================================================================ 二、剧情背景
# 构图：上方暗青绿天幕 + 低悬的暖阳，中景两层远山与林线，村舍沿 905 一线排开，
# 下半屏是田埂与栅栏；中间偏下刻意低对比，留给剧情对话框。侵蚀版只改色与雾量。
SKY_STOPS = [
    (0.00, (8, 19, 28)),
    (0.13, (10, 24, 33)),
    (0.24, (13, 33, 42)),
    (0.32, (17, 45, 52)),
    (0.372, (25, 61, 60)),
    (0.400, (34, 72, 66)),
    (0.420, (32, 66, 62)),
    (0.455, (21, 47, 51)),
    (0.520, (16, 37, 43)),
    (0.62, (12, 28, 35)),
    (0.72, (9, 21, 28)),
    (0.86, (7, 16, 22)),
    (1.00, (5, 12, 18)),
]

GROUND_LINE = 905.0      # 村舍落地线
FAR_RIDGE_Y = 706.0
MID_RIDGE_Y = 752.0
TREE_LINE_Y = 800.0
SUN = (0.44, 0.412)      # 落日位置（归一化），正好落在两座房子之间的空隙

HOUSES = [
    {"x": 70, "w": 230, "wall_h": 100, "roof_h": 88, "ground": 905, "rim": True, "door": True,
     "chimney": True,
     "win": [(140, 838, 26, 32), (232, 838, 26, 32)]},
    {"x": 330, "w": 130, "wall_h": 62, "roof_h": 54, "ground": 890, "rim": True,
     "win": [(372, 838, 20, 24)]},
    {"x": 520, "w": 250, "wall_h": 112, "roof_h": 96, "ground": 905, "rim": True,
     "chimney": True,
     "win": [(566, 806, 30, 36), (652, 806, 30, 36), (718, 840, 24, 28)]},
    {"x": 800, "w": 150, "wall_h": 74, "roof_h": 62, "ground": 898, "rim": True,
     "win": [(860, 842, 22, 26)]},
    {"x": 968, "w": 96, "wall_h": 48, "roof_h": 42, "ground": 885, "rim": False,
     "win": [(1002, 848, 18, 20)]},
]
# 远处山脚下的几座小屋剪影（只有轮廓，无窗光）
FAR_HOUSES = [(246, 74, 34, 26, 872), (452, 60, 28, 22, 866), (742, 86, 38, 30, 876)]


def _ridge(w: int, y0: float, waves: list[tuple[float, float, float]], n: int = 84):
    xs = np.linspace(-40.0, w + 40.0, n)
    ys = np.full_like(xs, float(y0))
    for amp, cycles, phase in waves:
        ys -= amp * np.sin(xs / float(w) * math.tau * cycles + phase)
    return list(zip(xs.tolist(), ys.tolist()))


def _draw_treeline(layer: Layer, w: int, y0: float, color, seed: int) -> None:
    """林线：山脊 + 沿线的小树尖。"""
    ridge = _ridge(w, y0, [(4.5, 3.1, 1.1), (2.6, 5.7, 2.6)], n=100)
    layer.polygon([(x, y) for x, y in ridge] + [(w + 40, 1600), (-40, 1600)], color)
    rng = np.random.default_rng(seed)
    step = 20
    for i in range(0, len(ridge) - 1):
        x, y = ridge[i]
        if x < -20 or x > w + 20:
            continue
        hgt = 8 + rng.random() * 15
        half = step * (0.45 + rng.random() * 0.5)
        layer.polygon([(x - half, y + 2), (x, y - hgt), (x + half, y + 2)], color)


def _draw_house(layer: Layer, spec: dict, pal: dict) -> None:
    x, w, ground = spec["x"], spec["w"], spec["ground"]
    wall_h, roof_h = spec["wall_h"], spec["roof_h"]
    top = ground - wall_h
    eave = w * 0.12
    layer.polygon([(x, top), (x + w, top), (x + w, ground), (x, ground)], pal["wall"])
    # 檐下阴影：让墙体不像一块平板玻璃
    layer.polygon([(x, top), (x + w, top), (x + w, top + wall_h * 0.13), (x, top + wall_h * 0.13)],
                  pal["eave"])
    layer.polygon([(x, ground - wall_h * 0.42), (x + w, ground - wall_h * 0.42),
                   (x + w, ground), (x, ground)], pal["wall_shadow"])
    layer.polygon([(x - eave, top + 2), (x + w / 2.0, top - roof_h), (x + w + eave, top + 2)],
                  pal["roof"])
    if spec.get("rim"):
        # 光来自左侧：只勾山墙左坡的受光边
        layer.line([(x + w / 2.0, top - roof_h + 1.5), (x - eave + 1, top + 1.5)], pal["rim"], width=2.4)
    if spec.get("door"):
        dw = w * 0.13
        layer.polygon([(x + w * 0.5 - dw, ground), (x + w * 0.5 - dw, ground - wall_h * 0.58),
                       (x + w * 0.5 + dw, ground - wall_h * 0.58), (x + w * 0.5 + dw, ground)],
                      pal["door"])
    if spec.get("chimney"):
        cx, cw = x + w * 0.64, w * 0.085
        layer.polygon([(cx, top - roof_h * 0.5), (cx + cw, top - roof_h * 0.5),
                       (cx + cw, top - roof_h * 1.02), (cx, top - roof_h * 1.02)], pal["chimney"])


def _draw_tree(layer: Layer, x: float, ground: float, size: float, color) -> None:
    layer.polygon([(x - size * 0.13, ground), (x + size * 0.13, ground),
                   (x + size * 0.08, ground - size * 1.5), (x - size * 0.08, ground - size * 1.5)],
                  color)
    layer.ellipse(x - size, ground - size * 2.6, x + size, ground - size * 0.9, color)


def _build_story(corrupt: bool) -> Image.Image:
    W, H = STORY_SIZE
    S = 2
    w, h = W * S, H * S
    t = 1.0 if corrupt else 0.0

    # ---- 天空：暗青绿渐变 + 低悬落日 + 冷青补光
    img = vertical_gradient(w, h, SKY_STOPS)
    sun_x, sun_y = W * SUN[0] * S, H * SUN[1] * S
    add_glow(img, sun_x, H * 0.446 * S, H * 0.30 * S, (255, 138, 66), 0.15 - 0.05 * t, aspect=3.6)
    add_glow(img, sun_x, sun_y, H * 0.34 * S, (255, 136, 62), 0.16 - 0.06 * t, aspect=2.7)
    add_glow(img, sun_x, sun_y, H * 0.22 * S, (255, 156, 80), 0.26 - 0.10 * t, aspect=1.7)
    add_glow(img, sun_x, sun_y, H * 0.16 * S, (255, 158, 82), 0.34 - 0.12 * t, aspect=1.5, power=2.0)
    add_glow(img, sun_x, sun_y, H * 0.052 * S, (255, 198, 128), 0.40 - 0.16 * t, aspect=1.1, power=1.9)
    add_glow(img, W * 0.18 * S, H * 0.18 * S, H * 0.44 * S, (24, 106, 120), 0.30, aspect=1.2)
    add_glow(img, W * 0.95 * S, H * 0.07 * S, H * 0.30 * S, (18, 74, 92), 0.20)

    # 日轮：柔边圆盘，压在山脊之上
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    d_ell = np.sqrt(((xx - sun_x) / 1.15) ** 2 + (yy - sun_y) ** 2)
    disc = 1.0 - smoothstep(H * 0.0105 * S, H * 0.0172 * S, d_ell)
    img += disc[..., None] * np.array([255, 206, 150], np.float32) * (0.26 - 0.12 * t)

    # 侵蚀版：天顶先压一层冷紫
    if corrupt:
        top_fade = 1.0 - smoothstep(0.0, 0.46, yy / h)
        img += (np.array([26, 14, 40], np.float32)[None, None, :] - img) * (top_fade * 0.34)[..., None]

    base = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB").convert("RGBA")

    # ---- 黄昏的云：横向拉长的柔光条，靠近落日的偏暖
    clouds = Layer(w, h, S)
    for cy_f, hw_f, th, alpha, cx_f, warm in (
        (0.250, 0.34, 10, 24, 0.24, 0), (0.300, 0.22, 7, 18, 0.60, 0),
        (0.352, 0.30, 9, 28, 0.40, 1), (0.396, 0.20, 6, 24, 0.50, 1),
        (0.330, 0.16, 5, 16, 0.72, 1), (0.268, 0.18, 6, 14, 0.86, 0),
    ):
        cy, cx = H * cy_f, W * cx_f
        col = (255, 198, 146, alpha) if warm else (152, 198, 192, alpha)
        clouds.ellipse(cx - W * hw_f, cy - th, cx + W * hw_f, cy + th, col)
    clouds.blur(16)
    base.alpha_composite(clouds.img)

    # ---- 远山 / 中景山 / 林线（越近越暗）
    far = Layer(w, h, S)
    ridge_far = _ridge(W, FAR_RIDGE_Y, [(13.0, 1.55, 0.45), (8.0, 2.75, 1.35), (4.0, 4.9, 2.15)])
    far.polygon(ridge_far + [(W + 40, H), (-40, H)],
                (17, 46, 50, 255) if not corrupt else (14, 33, 40, 255))
    far.line(ridge_far, (86, 132, 116, 110) if not corrupt else (52, 60, 86, 90), width=2.0)
    far.blur(0.9)
    base.alpha_composite(far.img)

    mid = Layer(w, h, S)
    ridge_mid = _ridge(W, MID_RIDGE_Y, [(10.0, 2.15, 2.0), (5.0, 3.6, 0.7)])
    mid.polygon(ridge_mid + [(W + 40, H), (-40, H)],
                (12, 33, 39, 255) if not corrupt else (10, 24, 32, 255))
    mid.line(ridge_mid, (60, 104, 96, 90), width=1.8)
    mid.blur(0.9)
    base.alpha_composite(mid.img)

    trees = Layer(w, h, S)
    _draw_treeline(trees, W, TREE_LINE_Y, (8, 22, 28, 255) if not corrupt else (6, 16, 22, 255), SEED + 11)
    trees.blur(0.8)
    base.alpha_composite(trees.img)

    # ---- 村舍背后的逆光带：把屋顶从深色天幕里"剪"出来
    back = Layer(w, h, S)
    for cy_f, half_f, th, alpha in ((0.462, 0.62, 46, 18), (0.492, 0.50, 30, 15), (0.520, 0.66, 54, 12)):
        back.ellipse(W * 0.5 - W * half_f, H * cy_f - th, W * 0.5 + W * half_f, H * cy_f + th,
                     (104, 158, 146, alpha) if not corrupt else (94, 110, 140, alpha))
    back.blur(26)
    base.alpha_composite(back.img)

    # ---- 村前地面（土黄绿调压暗，和田埂衔接）
    ground = Layer(w, h, S)
    edge = [(x, GROUND_LINE - 16 - 6 * math.sin(x / W * math.tau * 1.6 + 0.7))
            for x in np.linspace(-20, W + 20, 72)]
    ground.polygon(edge + [(W + 20, H), (-20, H)],
                   (12, 29, 31, 255) if not corrupt else (8, 19, 23, 255))
    ground.blur(1.4)
    base.alpha_composite(ground.img)

    # ---- 远景小屋
    far_houses = Layer(w, h, S)
    for hx, hw, wh, rh, hg in FAR_HOUSES:
        far_houses.polygon([(hx, hg - wh), (hx + hw, hg - wh), (hx + hw, hg), (hx, hg)],
                           (9, 25, 30, 240) if not corrupt else (7, 18, 23, 240))
        far_houses.polygon([(hx - 8, hg - wh + 2), (hx + hw / 2, hg - wh - rh), (hx + hw + 8, hg - wh + 2)],
                           (6, 18, 23, 240) if not corrupt else (5, 13, 18, 240))
    far_houses.blur(0.9)
    base.alpha_composite(far_houses.img)

    # ---- 村舍
    wall_mul, roof_mul = 1.0 - 0.40 * t, 1.0 - 0.44 * t
    pal = {
        "wall": (int(14 * wall_mul) + 4, int(35 * wall_mul) + 6, int(39 * wall_mul) + 7, 255),
        "wall_shadow": (int(7 * wall_mul) + 2, int(18 * wall_mul) + 3, int(21 * wall_mul) + 3, 205),
        "eave": (0, 0, 0, 78),
        "roof": (int(9 * roof_mul) + 2, int(25 * roof_mul) + 4, int(31 * roof_mul) + 4, 255),
        "rim": (255, 192, 140, 78) if not corrupt else (170, 134, 190, 66),
        "door": (int(7 * wall_mul) + 2, int(18 * wall_mul) + 2, int(21 * wall_mul) + 3, 255),
        "chimney": (int(11 * roof_mul) + 2, int(29 * roof_mul) + 4, int(35 * roof_mul) + 4, 255),
    }
    houses = Layer(w, h, S)
    for spec in HOUSES:
        _draw_house(houses, spec, pal)
    _draw_tree(houses, 34, 905, 30, (7, 20, 25, 255) if not corrupt else (5, 14, 19, 255))
    _draw_tree(houses, 1046, 898, 24, (7, 20, 25, 255) if not corrupt else (5, 14, 19, 255))
    houses.blur(0.6)
    base.alpha_composite(houses.img)

    # ---- 窗光：暖金核心 + 晕开的灯晕
    win_glow = Layer(w, h, S)
    win_core = Layer(w, h, S)
    for hi, spec in enumerate(HOUSES):
        for wi, (wx, wy, ww, wh) in enumerate(spec["win"]):
            cold = corrupt and (hi + wi) % 3 == 1
            lit = 0.72 if cold else 1.0
            if corrupt:
                lit *= 0.86 if (hi + wi) % 4 == 2 else 1.0
            halo = (168, 138, 240, int(44 * lit)) if cold else (255, 176, 104, int(52 * lit))
            core = (188, 166, 236, int(148 * lit)) if cold else (255, 206, 138, int(236 * lit))
            win_glow.ellipse(wx - 17, wy - 12, wx + ww + 17, wy + wh + 15, halo)
            win_core.rect(wx, wy, wx + ww, wy + wh, core)
    win_glow.blur(6.5)
    base.alpha_composite(win_glow.img)
    base.alpha_composite(win_core.img)

    # ---- 窗光洒到屋前地面 + 炊烟（让村子有生活气）
    spill = Layer(w, h, S)
    for hi, spec in enumerate(HOUSES):
        for wi, (wx, wy, ww, wh) in enumerate(spec["win"]):
            cold = corrupt and (hi + wi) % 3 == 1
            cx = wx + ww / 2.0
            sc = (170, 140, 240, 24) if cold else (255, 168, 96, 30)
            spill.ellipse(cx - 64, spec["ground"] - 10, cx + 64, spec["ground"] + 24, sc)
    spill.blur(11)
    base.alpha_composite(spill.img)

    smoke = Layer(w, h, S)
    for cx0, cy0 in ((217.0, 712.0), (680.0, 688.0)):
        for k in range(6):
            rr = 9 + k * 7
            smoke.ellipse(cx0 - rr + k * 5.5, cy0 - k * 26 - rr, cx0 + rr + k * 5.5, cy0 - k * 26 + rr,
                          (150, 186, 180, max(4, 20 - k * 3)))
    smoke.blur(12)
    base.alpha_composite(smoke.img)

    # ---- 田埂：横向弧形田坎（亮顶边 + 暗坎影）+ 水田反光
    fields = Layer(w, h, S)
    for yy0, amp in ((946, 9), (1020, 13), (1112, 17)):
        pts = [(x, yy0 - amp * math.sin((x / W) * math.pi)) for x in np.linspace(-30, W + 30, 44)]
        fields.polygon([(x, y + 9) for x, y in pts] + [(x, y - 26) for x, y in reversed(pts)],
                       (16, 38, 38, 90) if not corrupt else (22, 24, 44, 90))
        fields.line(pts, (44, 88, 78, 66) if not corrupt else (54, 50, 86, 60), width=4.0)
        fields.line([(x, y + 9) for x, y in pts], (0, 0, 0, 74), width=6.0)
    # 透视犁沟
    vp = (540.0, 922.0)
    for k in range(-8, 9):
        bx = 540 + k * 112
        fields.line([vp, (bx, H + 30)],
                    (36, 78, 72, 34) if not corrupt else (58, 48, 84, 28), width=2.6)
    # 水田上的横向微光
    for yy0 in (1002, 1078, 1168):
        for x0 in (60, 420, 800):
            fields.line([(x0, yy0), (x0 + 210, yy0 - 3)],
                        (58, 108, 96, 26) if not corrupt else (70, 62, 104, 22), width=3.0)
    rng_t = np.random.default_rng(SEED + 73)
    for yy0, amp in ((946, 9), (1020, 13), (1112, 17)):
        for x in np.linspace(20, W - 20, 15):
            x += rng_t.random() * 40 - 20
            gy = yy0 - amp * math.sin((x / W) * math.pi) + 1
            th = 4 + rng_t.random() * 6
            fields.line([(x, gy), (x + rng_t.random() * 5 - 2.5, gy - th)],
                        (14, 40, 38, 48) if not corrupt else (26, 26, 48, 42), width=2.0)
    fields.blur(1.8)
    base.alpha_composite(fields.img)

    # ---- 栅栏：远景一道 + 近景一道
    fence = Layer(w, h, S)
    fcol = (36, 76, 74, 130) if not corrupt else (52, 46, 80, 120)

    def fence_run(x0: float, y0: float, x1: float, width: float, alpha: int) -> None:
        posts = np.linspace(x0, x1, 6)
        col = fcol[:3] + (alpha,)
        for px in posts:
            fence.line([(px, y0), (px, y0 - 44)], col, width=width)
        for ry in (y0 - 33, y0 - 12):
            fence.line([(posts[0], ry), (posts[-1], ry - 4)], col, width=width * 0.8)

    fence_run(58, 980, 366, 3.8, 120)
    fence_run(690, 1002, 986, 3.8, 96)
    fence.blur(1.0)
    base.alpha_composite(fence.img)

    # ---- 前景草丛（只在画面两侧，中央留给对话框）
    grass = Layer(w, h, S)
    rng_g = np.random.default_rng(SEED + 61)
    for i in range(26):
        gx = 40 + rng_g.random() * 300 if i % 2 == 0 else 760 + rng_g.random() * 300
        gy = 1230 + rng_g.random() * 340
        gh = 18 + rng_g.random() * 26
        lean = rng_g.random() * 10 - 5
        grass.line([(gx, gy), (gx + lean, gy - gh)], (5, 14, 18, 190), width=2.6)
        grass.line([(gx + 8, gy), (gx + 8 - lean * 0.6, gy - gh * 0.7)], (5, 14, 18, 160), width=2.2)
    grass.blur(0.8)
    base.alpha_composite(grass.img)

    # ---- 降采样到输出尺寸，之后在 1x 上做雾 / 侵蚀 / 暗角（更快更柔）
    out = np.asarray(base.resize((W, H), Image.LANCZOS).convert("RGB"), dtype=np.float32).copy()
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    noise = fbm(H // 4, W // 4, octaves=5, seed=SEED + 31)
    noise = np.asarray(Image.fromarray((noise * 255).astype(np.uint8), "L")
                       .resize((W, H), Image.BICUBIC), np.float32) / 255.0

    # ---- 山脚空气透视 + 薄雾
    haze = np.zeros((H, W), dtype=np.float32)
    for cy, hh, amp in ((700, 46, 0.34), (896, 30, 0.70), (940, 52, 0.72), (1010, 66, 0.52), (1090, 78, 0.40)):
        haze += amp * np.exp(-((yy - cy) ** 2) / (2.0 * hh * hh))
    haze *= 0.5 + 0.8 * noise
    haze = np.clip(haze, 0.0, 1.0) * 0.13
    haze_col = np.array([140, 196, 190], np.float32) if not corrupt else np.array([132, 158, 178], np.float32)
    out += (haze_col[None, None, :] - out) * haze[..., None] * 0.85

    # ---- 侵蚀：紫黑雾团从边缘向村子蔓延
    def corruption(cx_frac: float, cy_frac: float, rad_frac: float, color: tuple,
                   strength: float, nseed: int, aspect: float = 1.0, thresh: float = 0.30,
                   rim: float = 0.0) -> None:
        cx, cy = W * cx_frac, H * cy_frac
        rad = H * rad_frac
        dist = np.sqrt(((xx - cx) / aspect) ** 2 + (yy - cy) ** 2) / rad
        fall = np.clip(1.0 - dist, 0.0, 1.0) ** 2.0
        n2 = fbm(H // 6, W // 6, octaves=4, seed=nseed, base=3)
        n2 = np.asarray(Image.fromarray((n2 * 255).astype(np.uint8), "L")
                        .resize((W, H), Image.BICUBIC), np.float32) / 255.0
        n2 = smoothstep(thresh, thresh + 0.32, n2)
        a = np.clip(fall * (0.30 + 1.05 * n2), 0.0, 1.0) * strength
        # 柔化包络，避免出现生硬的色块边界
        a = np.asarray(Image.fromarray((a * 255).astype(np.uint8), "L")
                       .filter(ImageFilter.GaussianBlur(6)), np.float32) / 255.0
        out[:] = out + (np.array(color, dtype=np.float32)[None, None, :] - out) * a[..., None]
        if rim > 0.0:
            # 雾团边缘的紫辉，让"雾"有体积感而不是一片色偏
            edge = 4.0 * a * (1.0 - a)
            out[:] += edge[..., None] * np.array([126, 96, 186], np.float32) * rim

    if not corrupt:
        corruption(1.03, 0.62, 0.32, (72, 54, 108), 0.34, SEED + 41, aspect=0.92, thresh=0.33)
        corruption(0.99, 0.94, 0.24, (44, 88, 76), 0.30, SEED + 43, aspect=1.1, thresh=0.36)
        corruption(0.02, 1.03, 0.22, (56, 72, 100), 0.24, SEED + 45, aspect=1.2, thresh=0.38)
    else:
        # 侵蚀版：先铺淡紫外晕，再从边缘压上近黑紫的实体雾团
        corruption(1.16, 0.56, 0.32, (104, 78, 158), 0.26, SEED + 61, aspect=0.80, thresh=0.36)
        corruption(0.46, 1.22, 0.34, (102, 78, 154), 0.26, SEED + 63, aspect=1.2, thresh=0.36)
        corruption(-0.10, 0.94, 0.26, (100, 82, 150), 0.22, SEED + 65, aspect=1.0, thresh=0.38)

        corruption(1.12, 0.58, 0.30, (42, 25, 64), 0.94, SEED + 41, aspect=0.80, thresh=0.22, rim=0.20)
        corruption(1.08, 0.08, 0.24, (38, 23, 58), 0.88, SEED + 42, aspect=1.10, thresh=0.24, rim=0.16)
        corruption(0.50, 1.22, 0.32, (40, 25, 60), 0.94, SEED + 43, aspect=1.2, thresh=0.21, rim=0.18)
        corruption(-0.08, 0.98, 0.24, (38, 30, 60), 0.86, SEED + 44, aspect=0.95, thresh=0.26, rim=0.14)
        corruption(0.14, -0.02, 0.20, (34, 22, 52), 0.70, SEED + 46, aspect=1.4, thresh=0.28, rim=0.10)
        # 伸向村子的雾须（横着爬过右侧屋舍与田埂）
        corruption(0.90, 0.47, 0.17, (56, 38, 86), 0.62, SEED + 47, aspect=1.7, thresh=0.24, rim=0.34)
        corruption(0.78, 0.60, 0.15, (52, 36, 82), 0.50, SEED + 49, aspect=1.9, thresh=0.28, rim=0.30)
        corruption(0.16, 0.70, 0.12, (50, 42, 82), 0.46, SEED + 48, aspect=2.0, thresh=0.32, rim=0.24)

        # 侵蚀触须：贴着雾团边缘的短须，只在边缘蜿蜒，不横穿画面
        veins = Layer(W, H, 1)
        rng_v = np.random.default_rng(SEED + 71)
        for i in range(9):
            sx = W * (0.90 + rng_v.random() * 0.14)
            sy = H * (0.16 + rng_v.random() * 0.66)
            ang = math.pi * (0.55 + rng_v.random() * 0.35)
            length = 120 + rng_v.random() * 170
            pts = []
            for k in range(16):
                u = k / 15.0
                px = sx - math.cos(ang) * length * u + math.sin(u * 5.0 + i) * 22 * u
                py = sy - math.sin(ang) * length * u + math.cos(u * 4.0 + i) * 16 * u
                pts.append((px, py))
            for wdt, alpha in ((6.0, 34), (2.2, 62)):
                veins.line(pts, (108, 76, 152, alpha), width=wdt)
        veins.blur(5.0)
        out_img = Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
        out_img.alpha_composite(veins.img)
        out = np.asarray(out_img.convert("RGB"), np.float32)

        # 村子压暗（剪影更暗，但保留轮廓）
        band = smoothstep(600.0, 700.0, yy) * (1.0 - smoothstep(930.0, 1010.0, yy))
        out *= (1.0 - 0.26 * band)[..., None]

        # 暗紫色光点（侵蚀孢子）：柔晕 + 亮点
        rng_p = np.random.default_rng(SEED + 51)
        for i in range(16):
            px = W * (0.03 + 0.94 * rng_p.random())
            py = H * (0.34 + 0.62 * rng_p.random())
            if 0.20 < px / W < 0.80 and 0.44 < py / H < 0.56:
                continue
            if math.hypot(px - W * SUN[0], py - H * SUN[1]) < H * 0.18:
                continue
            add_local_glow(out, px, py, 30.0 + rng_p.random() * 40.0, (146, 112, 214),
                           0.20 + rng_p.random() * 0.14, power=2.2)
            add_local_glow(out, px, py, 5.0 + rng_p.random() * 3.0, (198, 172, 246),
                           0.55 + rng_p.random() * 0.35, power=1.5)

    # ---- 底部压暗：给对话框留干净的可读区域
    dip = smoothstep(1060.0, 1600.0, yy) * (0.40 if corrupt else 0.52)
    dip_col = np.array([17, 13, 26], np.float32) if corrupt else np.array([9, 22, 28], np.float32)
    out = out * (1.0 - dip)[..., None] + dip_col[None, None, :] * dip[..., None]
    # 中间偏下的对话区再压一点对比
    calm = (1.0 - smoothstep(230.0, 480.0, np.abs(xx - W / 2.0))) * smoothstep(1000.0, 1170.0, yy)
    out = out * (1.0 - 0.09 * calm)[..., None]

    # ---- 暗角 + 颗粒 + 提亮下限（侵蚀版不许纯黑）
    add_vignette(out, 0.40, 2.0)
    add_grain(out, 1.8 if not corrupt else 2.0, seed=SEED + (0 if not corrupt else 1))
    floor = np.array([9, 8, 15], np.float32) if corrupt else np.array([7, 16, 20], np.float32)
    out = np.clip(out, floor[None, None, :], 255.0)
    return Image.fromarray(out.astype(np.uint8), "RGB")


# ================================================================ 三、预览拼图
PREVIEW_BG = (10, 22, 28)
PREVIEW_FG = (196, 226, 224)
PREVIEW_DIM = (108, 152, 152)


def _font(size: int) -> ImageFont.ImageFont:
    for name in ("msyhbd.ttc", "msyh.ttc", "segoeui.ttf"):
        try:
            return ImageFont.truetype(f"C:/Windows/Fonts/{name}", size)
        except OSError:
            continue
    return ImageFont.load_default()


def build_preview(bg_paths: list[Path], icon_paths: list[Path]) -> Image.Image:
    """两张剧情背景（缩略）+ 9 个图标（96px / 64px 两档）的核对图。"""
    PW = 1040
    pad = 40
    thumb_w, thumb_h = 432, 640
    gap = 32
    bg_y = 128
    icon_y = bg_y + thumb_h + 44
    big_tile, big_gap = 88, 12
    small_tile, small_gap = 64, 18
    row2_y = icon_y + big_tile + 34
    PH = row2_y + small_tile + 40

    canvas = Image.new("RGBA", (PW, PH), PREVIEW_BG + (255,))
    d = ImageDraw.Draw(canvas)
    f_title, f_sub, f_lbl, f_note = _font(28), _font(17), _font(14), _font(14)
    d.text((pad, 26), "《黑白棋 · 侵蚀》· 美术资源 v2", font=f_title, fill=PREVIEW_FG)
    d.text((pad, 66), "剧情背景 1080×1600（左：黄昏的村子 / 右：侵蚀蔓延）· 图标 64×64 线性描边，可用 modulate 染色",
           font=f_sub, fill=PREVIEW_DIM)

    x0 = (PW - (thumb_w * 2 + gap)) // 2
    for i, p in enumerate(bg_paths[:2]):
        im = Image.open(p).convert("RGB").resize((thumb_w, thumb_h), Image.LANCZOS)
        canvas.alpha_composite(im.convert("RGBA"), (x0 + i * (thumb_w + gap), bg_y))
        d.rectangle([x0 + i * (thumb_w + gap), bg_y, x0 + i * (thumb_w + gap) + thumb_w - 1,
                     bg_y + thumb_h - 1], outline=(40, 74, 80, 255), width=1)

    labels = ["villager", "frog", "dog", "fox", "wolf", "coin", "shop", "mushroom", "monster"]

    def tile(x: int, y: int, size: int, icon: Image.Image, label: str, font) -> None:
        d.rounded_rectangle([x, y, x + size, y + size], radius=14,
                            fill=(18, 40, 48, 255), outline=(38, 76, 82, 255), width=1)
        pad_in = max(4, int(size * 0.12))
        canvas.alpha_composite(icon, (x + pad_in, y + pad_in))
        if label:
            tw = d.textlength(label, font=font)
            d.text((x + (size - tw) / 2, y + size + 6), label, font=font, fill=PREVIEW_DIM)

    bx0 = (PW - (big_tile * 9 + big_gap * 8)) // 2
    for i, p in enumerate(icon_paths):
        svg = p.read_text(encoding="utf-8")
        inner = big_tile - 24
        tile(bx0 + i * (big_tile + big_gap), icon_y, big_tile,
             rasterize_icon(svg, inner), labels[i], f_lbl)

    sx0 = (PW - (small_tile * 9 + small_gap * 8)) // 2
    for i, p in enumerate(icon_paths):
        svg = p.read_text(encoding="utf-8")
        tile(sx0 + i * (small_tile + small_gap), row2_y, small_tile,
             rasterize_icon(svg, small_tile - 16), "", f_lbl)

    d.text((pad, PH - 30), "生成脚本：tools/gen_art_v2.py（Pillow，确定性可重复运行，不调用 Godot）",
           font=f_note, fill=(84, 122, 124))
    return canvas.convert("RGB")


# ================================================================ 四、自检
def check_svg(path: Path) -> tuple[bool, str]:
    text = path.read_text(encoding="utf-8")
    try:
        root = ET.fromstring(text)
    except ET.ParseError as exc:
        return False, f"XML 解析失败: {exc}"
    ns = "{http://www.w3.org/2000/svg}"
    if root.tag != f"{ns}svg":
        return False, f"根元素异常: {root.tag}"
    need = {"width": "64", "height": "64", "viewBox": "0 0 64 64", "stroke": "#FFFFFF",
            "stroke-width": "4", "stroke-linecap": "round", "stroke-linejoin": "round", "fill": "none"}
    for k, v in need.items():
        if root.get(k) != v:
            return False, f"属性 {k}={root.get(k)!r}，期望 {v!r}"
    if root.find(f".//{ns}text") is not None or "<text" in text:
        return False, "包含文字元素"
    body = text.split(">", 1)[1]
    if not body.strip():
        return False, "图形为空"
    return True, f"{len(text.encode('utf-8'))} B · 64×64 · XML OK"


def check_png(path: Path, size: tuple[int, int] | None = None) -> tuple[bool, str]:
    with Image.open(path) as im:
        im.load()
        got = im.size
        mode = im.mode
    if size is not None and got != size:
        return False, f"尺寸 {got}，期望 {size}"
    kb = path.stat().st_size / 1024.0
    return True, f"{got[0]}×{got[1]} · {mode} · {kb:,.0f} KB"


def report(paths: list[Path]) -> bool:
    ok = True
    print("\n[check] 文件校验")
    for p in paths:
        if not p.exists():
            print(f"  x {p.relative_to(ROOT).as_posix()}  不存在")
            ok = False
            continue
        if p.suffix == ".svg":
            good, msg = check_svg(p)
        elif p.name.startswith("bg_story"):
            good, msg = check_png(p, STORY_SIZE)
        else:
            good, msg = check_png(p)
        print(f"  {'v' if good else 'x'} {p.relative_to(ROOT).as_posix():<38} {msg}")
        ok = ok and good
    return ok


def list_files(paths: list[Path]) -> None:
    print("\n[list] 生成清单")
    total = 0
    for p in paths:
        size = p.stat().st_size
        total += size
        if p.suffix == ".png":
            with Image.open(p) as im:
                dims = f"{im.size[0]}x{im.size[1]}"
        else:
            dims = "64x64"
        print(f"  {p.relative_to(ROOT).as_posix():<38} {size:>8,} B  ({size / 1024:>6.1f} KB)  {dims}")
    print(f"  合计 {len(paths)} 个文件，{total / 1024:.1f} KB（{total / 1024 / 1024:.2f} MB）")


def main() -> None:
    try:
        sys.stdout.reconfigure(encoding="utf-8")
    except (AttributeError, OSError):
        pass

    ART.mkdir(parents=True, exist_ok=True)
    DOCS.mkdir(parents=True, exist_ok=True)

    print("[art v2] 生成 SVG 图标")
    icon_paths = write_icons()
    for p in icon_paths:
        print(f"  + {p.name}")

    print("[art v2] 生成剧情背景")
    bg_paths = []
    for corrupt, name in ((False, "bg_story.png"), (True, "bg_story_corrupt.png")):
        path = ART / name
        img = _build_story(corrupt)
        img.save(path, optimize=True)
        bg_paths.append(path)
        print(f"  + {name}  {img.size[0]}×{img.size[1]}  {path.stat().st_size / 1024 / 1024:.2f} MB")

    print("[art v2] 生成预览拼图")
    preview = DOCS / "art_v2_preview.png"
    build_preview(bg_paths, icon_paths).save(preview, optimize=True)

    paths = icon_paths + bg_paths + [preview]
    list_files(paths)
    if "--no-check" not in sys.argv:
        if not report(paths):
            raise SystemExit("[art v2] 校验失败")
        print("\n[art v2] 全部通过")


if __name__ == "__main__":
    main()
