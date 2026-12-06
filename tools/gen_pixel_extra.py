"""生成像素风补充素材：玩家立绘、蘑菇大王立绘、棋盘蘑菇。

棋子立绘直接使用切割出的 14×14 像素棋子（放大 10 倍），这里只补玩家与 Boss，
以及第三关的蘑菇标记。所有图形用整数像素坐标绘制，放大时使用最近邻。
"""
from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "art" / "pixel"
PORTRAITS = OUT / "portraits"
PORTRAITS.mkdir(parents=True, exist_ok=True)

SKIN = (242, 205, 170, 255)
SKIN_DARK = (214, 168, 130, 255)
HAIR = (92, 60, 40, 255)
HAIR_LIGHT = (128, 86, 58, 255)
SCARF = (86, 168, 206, 255)
SCARF_DARK = (54, 120, 156, 255)
COAT = (58, 92, 112, 255)
OUTLINE = (32, 26, 28, 255)
WHITE = (248, 244, 236, 255)
CAP = (146, 92, 170, 255)
CAP_DARK = (104, 60, 128, 255)
CAP_LIGHT = (186, 136, 206, 255)
SPOT = (244, 226, 186, 255)
STEM = (232, 216, 186, 255)
STEM_DARK = (190, 168, 136, 255)
RED = (198, 78, 86, 255)
RED_DARK = (150, 52, 62, 255)


def save(img: Image.Image, name: str, scale: int = 1) -> None:
    if scale > 1:
        img = img.resize((img.width * scale, img.height * scale), Image.NEAREST)
    path = PORTRAITS / name if name.startswith("portrait") else OUT / name
    img.save(path)
    print(path, img.size)


def make_player() -> None:
    img = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # 头发与脸
    d.rectangle((3, 3, 12, 4), fill=HAIR)
    d.rectangle((2, 4, 2, 9), fill=HAIR)
    d.rectangle((13, 4, 13, 9), fill=HAIR)
    d.rectangle((4, 4, 11, 10), fill=SKIN)
    d.rectangle((4, 3, 11, 3), fill=HAIR_LIGHT)
    d.rectangle((3, 5, 3, 8), fill=HAIR_LIGHT)
    # 眼睛
    d.rectangle((5, 6, 5, 7), fill=OUTLINE)
    d.rectangle((10, 6, 10, 7), fill=OUTLINE)
    # 嘴
    d.rectangle((7, 9, 8, 9), fill=SKIN_DARK)
    # 围巾与身体
    d.rectangle((3, 11, 12, 12), fill=SCARF)
    d.rectangle((3, 12, 12, 12), fill=SCARF_DARK)
    d.rectangle((4, 13, 11, 15), fill=COAT)
    d.rectangle((6, 13, 9, 13), fill=SCARF)
    save(img, "portrait_player.png", 10)


def make_boss() -> None:
    img = Image.new("RGBA", (24, 24), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # 菌盖
    d.ellipse((2, 1, 21, 12), fill=CAP_DARK)
    d.ellipse((3, 2, 20, 11), fill=CAP)
    d.ellipse((5, 3, 11, 7), fill=CAP_LIGHT)
    # 菌盖斑点
    for x, y in [(6, 4), (13, 3), (16, 7), (9, 8), (12, 9)]:
        d.rectangle((x, y, x + 1, y + 1), fill=SPOT)
    # 菌柄
    d.rectangle((9, 12, 14, 21), fill=STEM_DARK)
    d.rectangle((10, 12, 13, 21), fill=STEM)
    # 眼睛与嘴
    d.rectangle((9, 14, 9, 15), fill=OUTLINE)
    d.rectangle((14, 14, 14, 15), fill=OUTLINE)
    d.rectangle((11, 17, 12, 17), fill=OUTLINE)
    d.rectangle((8, 19, 15, 19), fill=STEM_DARK)
    save(img, "portrait_boss.png", 6)


def make_mushroom() -> None:
    img = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # 菌柄
    d.rectangle((6, 8, 9, 14), fill=STEM_DARK)
    d.rectangle((7, 8, 8, 14), fill=STEM)
    # 菌盖
    d.ellipse((1, 1, 14, 10), fill=RED_DARK)
    d.ellipse((2, 2, 13, 9), fill=RED)
    d.ellipse((4, 3, 8, 6), fill=(226, 120, 118, 255))
    for x, y in [(4, 4), (9, 3), (11, 6), (7, 7)]:
        d.rectangle((x, y, x, y), fill=WHITE)
    # 底部阴影
    d.rectangle((5, 15, 10, 15), fill=(60, 48, 44, 90))
    save(img, "mushroom.png", 1)




def make_villager() -> None:
    img = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle((2, 2, 13, 3), fill=(206, 174, 112, 255))
    d.rectangle((3, 1, 12, 2), fill=(226, 196, 132, 255))
    d.rectangle((1, 3, 14, 4), fill=(178, 146, 92, 255))
    d.rectangle((3, 5, 12, 6), fill=HAIR)
    d.rectangle((3, 6, 12, 11), fill=SKIN)
    d.rectangle((2, 6, 2, 9), fill=HAIR)
    d.rectangle((13, 6, 13, 9), fill=HAIR)
    d.rectangle((5, 7, 5, 8), fill=OUTLINE)
    d.rectangle((10, 7, 10, 8), fill=OUTLINE)
    d.rectangle((7, 10, 8, 10), fill=SKIN_DARK)
    d.rectangle((3, 12, 12, 15), fill=(112, 132, 96, 255))
    d.rectangle((6, 12, 9, 13), fill=(150, 168, 124, 255))
    save(img, "portrait_villager.png", 10)


if __name__ == "__main__":
    make_player()
    make_villager()
    make_boss()
    make_mushroom()
