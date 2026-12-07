"""把验收截图拼成一张联系表（contact sheet），方便快速浏览。"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
SHOTS = ROOT / "docs" / "screenshots"
FONT = ROOT / "assets" / "fonts" / "NotoSansSC-Bold.ttf"

LABELS = {
    "01_menu": "主菜单（列棋）",
    "02_story_act1": "第一幕剧情",
    "03_story_act2": "第二幕剧情",
    "04_story_act3": "蘑菇大王（P2 像素立绘）",
    "05_story_epilogue": "尾声对话",
    "06_difficulty": "难度选择",
    "07_game_8": "对局 · 8×8",
    "07b_longpress": "长按查看效果",
    "07c_coin_fly": "金币飞向货币槽",
    "08_shop": "商店",
    "08b_purchase": "一次购买多个",
    "09_failure": "失败窗口",
    "09b_restart": "重新开始（切换难度/×）",
    "10_game_10": "对局 · 10×10",
    "11_boss_mushroom": "蘑菇大王机制",
    "12_tutorial": "新手教程",
    "13_ending": "旅途已经结束",
    "14_rules": "规则",
    "15_settings": "设置",
    "16_about": "关于",
}

COLS = 4
THUMB_W = 320
PAD = 14
LABEL_H = 34
BG = (10, 20, 28)
TEXT = (232, 240, 244)


def main() -> None:
    files = sorted(SHOTS.glob("*.png"))
    files = [f for f in files if not f.name.startswith("00_") and not f.name.startswith("layout_")]
    if not files:
        raise SystemExit("没有截图")
    font = ImageFont.truetype(str(FONT), 20)
    sample = Image.open(files[0])
    thumb_h = int(THUMB_W * sample.height / sample.width)
    rows = (len(files) + COLS - 1) // COLS
    width = COLS * THUMB_W + (COLS + 1) * PAD
    height = rows * (thumb_h + LABEL_H) + (rows + 1) * PAD + 40
    sheet = Image.new("RGB", (width, height), BG)
    draw = ImageDraw.Draw(sheet)
    draw.text((PAD, 8), "列棋 v4（像素棋子 / CSV 对话 / 蘑菇大王）界面验收", font=font, fill=(244, 201, 93))
    for idx, path in enumerate(files):
        col = idx % COLS
        row = idx // COLS
        x = PAD + col * (THUMB_W + PAD)
        y = 40 + PAD + row * (thumb_h + LABEL_H + PAD)
        img = Image.open(path).convert("RGB")
        img = img.resize((THUMB_W, thumb_h), Image.LANCZOS)
        sheet.paste(img, (x, y))
        label = LABELS.get(path.stem, path.stem)
        draw.text((x + 4, y + thumb_h + 6), label, font=font, fill=TEXT)
    out = SHOTS / "00_contact_sheet.png"
    sheet.save(out, optimize=True)
    print(f"contact sheet: {out} {sheet.width}x{sheet.height} {out.stat().st_size/1024:.0f} KB")


if __name__ == "__main__":
    main()
