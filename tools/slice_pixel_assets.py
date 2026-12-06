"""按给定坐标切割像素素材（棋盘.png / 道具.png），生成独立透明 PNG 与预览图。

源文件保存在 assets/art/source/ 下，原文件不覆盖。
输出目录：
  assets/art/pixel/pieces/piece_01..10.png  14×14
  assets/art/pixel/tiles/tile_01..02.png    16×16
  assets/art/pixel/boards/board_8.png       138×138
  assets/art/pixel/boards/board_10.png      170×170
  assets/art/pixel/items/item_01..05.png    按原区域尺寸
  assets/art/pixel/items/item_base.png      118×6
  docs/pixel_preview_*.png                  放大预览
"""
from __future__ import annotations

import os
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "assets" / "art" / "source"
OUT = ROOT / "assets" / "art" / "pixel"
BOARD_SHEET = SRC / "棋盘 - 副本.png"
ITEM_SHEET = SRC / "道具 - 副本.png"

PIECES = [
    ("piece_01", 1, 17, 14, 14),
    ("piece_02", 17, 17, 14, 14),
    ("piece_03", 33, 17, 14, 14),
    ("piece_04", 49, 17, 14, 14),
    ("piece_05", 65, 17, 14, 14),
    ("piece_06", 1, 33, 14, 14),
    ("piece_07", 17, 33, 14, 14),
    ("piece_08", 33, 33, 14, 14),
    ("piece_09", 49, 33, 14, 14),
    ("piece_10", 65, 33, 14, 14),
]
TILES = [
    ("tile_01", 0, 48, 16, 16),
    ("tile_02", 16, 48, 16, 16),
]
BOARDS = [
    ("board_10", 91, 11, 170, 170),
    ("board_8", 267, 11, 138, 138),
]
ITEMS = [
    ("item_01", 17, 17, 14, 14),
    ("item_02", 34, 18, 12, 13),
    ("item_03", 49, 17, 13, 14),
    ("item_04", 65, 17, 14, 14),
    ("item_05", 82, 18, 11, 13),
]
ITEM_BASE = ("item_base", 13, 32, 118, 6)


def export(sheet: Image.Image, spec: tuple, folder: Path) -> tuple:
    name, x, y, w, h = spec
    crop = sheet.crop((x, y, x + w, y + h))
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / f"{name}.png"
    crop.save(path, optimize=False)
    alpha = crop.getchannel("A")
    bbox = alpha.getbbox()
    nonzero = sum(1 for a in alpha.getdata() if a > 0)
    print(f"  {path.name}: {crop.size} alpha_bbox={bbox} opaque={nonzero}")
    return (name, crop)


def preview(items: list, out_path: Path, scale: int, cols: int, title: str) -> None:
    font = ImageFont.load_default()
    cell_w = max(im.width for _, im in items) * scale
    cell_h = max(im.height for _, im in items) * scale
    pad = 12
    rows = (len(items) + cols - 1) // cols
    width = cols * (cell_w + pad) + pad
    height = rows * (cell_h + pad + 16) + pad + 24
    sheet = Image.new("RGB", (width, height), (22, 34, 40))
    draw = ImageDraw.Draw(sheet)
    draw.text((pad, 6), title, font=font, fill=(244, 201, 93))
    for i, (name, im) in enumerate(items):
        col = i % cols
        row = i // cols
        x = pad + col * (cell_w + pad)
        y = 24 + pad // 2 + row * (cell_h + pad + 16)
        scaled = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
        # 透明背景用格子纹衬底
        for yy in range(0, scaled.height, 8):
            for xx in range(0, scaled.width, 8):
                color = (40, 58, 64) if ((xx // 8 + yy // 8) % 2 == 0) else (52, 74, 82)
                draw.rectangle((x + xx, y + yy, x + xx + 7, y + yy + 7), fill=color)
        sheet.paste(scaled, (x, y), scaled)
        draw.text((x, y + scaled.height + 2), f"{i + 1:02d} {name}", font=font, fill=(220, 232, 238))
    sheet.save(out_path)
    print(f"preview: {out_path} {sheet.width}x{sheet.height}")


def main() -> None:
    board_sheet = Image.open(BOARD_SHEET).convert("RGBA")
    item_sheet = Image.open(ITEM_SHEET).convert("RGBA")
    print("[pieces]")
    pieces = [export(board_sheet, s, OUT / "pieces") for s in PIECES]
    print("[tiles]")
    tiles = [export(board_sheet, s, OUT / "tiles") for s in TILES]
    print("[boards]")
    boards = [export(board_sheet, s, OUT / "boards") for s in BOARDS]
    print("[items]")
    items = [export(item_sheet, s, OUT / "items") for s in ITEMS]
    base = export(item_sheet, ITEM_BASE, OUT / "items")
    docs = ROOT / "docs"
    docs.mkdir(exist_ok=True)
    preview(pieces, docs / "pixel_preview_pieces.png", 8, 5, "pieces 1-5 = row1, 6-10 = row2")
    preview(tiles + boards, docs / "pixel_preview_tiles_boards.png", 4, 4, "tiles 1-2 + boards 10x10 / 8x8")
    preview(items, docs / "pixel_preview_items.png", 8, 3, "items 1-5 (hammer / shield / bomb / holy light / windmill)")
    preview([base], docs / "pixel_preview_base.png", 4, 1, "item_base")


if __name__ == "__main__":
    main()
