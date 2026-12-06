"""生成 v2 的启动图标素材（自适应图标前景/背景/单色 + 兼容旧图标）。"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
ART = ROOT / "assets" / "art"

N = 432


def load_disc(name: str, size: int) -> Image.Image:
    img = Image.open(ART / name).convert("RGBA")
    return img.resize((size, size), Image.LANCZOS)


def make_foreground() -> None:
    canvas = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    # 安全区约 66%：有效内容控制在 285px 内
    s = 150
    white = load_disc("disc_white.png", s)
    black = load_disc("disc_black.png", s)
    # 阴影
    shadow = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.ellipse((N // 2 - 150, N // 2 - 100, N // 2 + 120, N // 2 + 160), fill=(0, 0, 0, 90))
    shadow = shadow.filter(ImageFilter.GaussianBlur(10))
    canvas.alpha_composite(shadow)
    canvas.alpha_composite(black, (N // 2 - 40, N // 2 - 30))
    canvas.alpha_composite(white, (N // 2 - 120, N // 2 - 70))
    canvas.save(ART / "icon_foreground.png")
    print("icon_foreground.png")


def make_background() -> None:
    img = Image.new("RGB", (N, N), (10, 34, 42))
    d = ImageDraw.Draw(img)
    # 顶部青绿光晕
    for i in range(90, 0, -1):
        a = int(26 * (i / 90.0) ** 2)
        d.ellipse((N // 2 - i * 2.2, -i * 1.6, N // 2 + i * 2.2, i * 1.6), fill=(12 + a // 3, 42 + a, 50 + a))
    d.rectangle((0, N // 2, N, N), fill=(8, 26, 33))
    img.save(ART / "icon_background.png")
    print("icon_background.png")


def make_monochrome() -> None:
    canvas = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(canvas)
    # 白色剪影：一大一小两枚棋子
    r1, r2 = 92, 74
    c1 = (N // 2 - 34, N // 2 - 22)
    c2 = (N // 2 + 34, N // 2 + 20)
    d.ellipse((c1[0] - r1, c1[1] - r1, c1[0] + r1, c1[1] + r1), fill=(255, 255, 255, 235))
    d.ellipse((c2[0] - r2, c2[1] - r2, c2[0] + r2, c2[1] + r2), fill=(255, 255, 255, 235))
    canvas.save(ART / "icon_monochrome.png")
    print("icon_monochrome.png")


if __name__ == "__main__":
    make_foreground()
    make_background()
    make_monochrome()
