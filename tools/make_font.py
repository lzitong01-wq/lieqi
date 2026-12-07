"""从系统 Noto Sans SC 可变字体生成项目中使用的字体子集（OFL 开源授权）。

- 用 fontTools 实例化 wght=400（Regular）与 wght=700（Bold）两个静态字重；
- 只保留项目源码/文档中实际出现的字符 + ASCII + 常用中文标点，显著缩小 APK 体积；
- 输出 assets/fonts/NotoSansSC-Regular.ttf / NotoSansSC-Bold.ttf。

用法：python tools/make_font.py
"""
from __future__ import annotations

import io
import os
import sys
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "assets" / "fonts"


def _find_source_font() -> Path:
    """按 环境变量 → 常见系统路径 的顺序找 Noto Sans SC 可变字体。"""
    candidates = []
    env = os.environ.get("NOTO_SANS_SC_VF")
    if env:
        candidates.append(Path(env))
    if sys.platform == "win32":
        windir = os.environ.get("WINDIR", r"C:\Windows")
        candidates.append(Path(windir) / "Fonts" / "NotoSansSC-VF.ttf")
    else:
        candidates += [
            Path("/usr/share/fonts/opentype/noto/NotoSansCJK-VF.otf"),
            Path("/usr/share/fonts/truetype/noto/NotoSansCJK-VF.ttf"),
            Path("/Library/Fonts/NotoSansSC-VF.ttf"),
        ]
    for p in candidates:
        if p.is_file():
            return p
    raise SystemExit(
        "找不到 Noto Sans SC 可变字体。请设置环境变量 NOTO_SANS_SC_VF=<字体文件路径>。"
    )


SRC = _find_source_font()

EXTRA_CHARS = (
    "".join(chr(c) for c in range(32, 127))
    + "，。！？：；、（）《》“”‘’…—～·【】「」『』〈〉"
    + "×÷°±←→↑↓●○◎★☆◆◇▲▼■□✓✕"
    + "0123456789"
    + "零一二三四五六七八九十百千万亿"
    + "黑白棋开始设置关于简单普通困难提示投降道具棋盘胜利失败特殊棋子固定格乱流格锤子墙头草圣盾磐石炸弹时间剩余回合玩家电脑思考中取消确定返回游戏规则音效音乐震动重来一局你执先行后手"
)

SCAN_SUFFIXES = {".gd", ".tscn", ".tres", ".godot", ".md", ".cfg", ".json", ".txt", ".csv"}


def collect_chars() -> str:
    chars: set[str] = set(EXTRA_CHARS)
    roots = [ROOT / "scripts", ROOT / "scenes", ROOT / "docs", ROOT / "assets" / "ui", ROOT / "assets" / "dialogues", ROOT / "tools"]
    files: list[Path] = []
    for base in roots:
        if not base.exists():
            continue
        for p in base.rglob("*"):
            if p.is_file() and p.suffix in SCAN_SUFFIXES:
                files.append(p)
    files.append(ROOT / "project.godot")
    files.append(ROOT / "export_presets.cfg")
    for p in files:
        try:
            text = p.read_text(encoding="utf-8", errors="ignore")
        except Exception:
            continue
        for ch in text:
            o = ord(ch)
            if o >= 0x20 and o != 0x7F:
                chars.add(ch)
    # 去掉控制字符，保证排序稳定
    return "".join(sorted(chars))


def make_weight(weight: int, out_name: str, text: str) -> None:
    print(f"[font] 实例化 wght={weight}")
    font = TTFont(SRC)
    instance = instantiateVariableFont(font, {"wght": weight}, inplace=True)
    tmp = OUT_DIR / f"_tmp_{weight}.ttf"
    instance.save(tmp)

    opts = subset.Options()
    opts.name_IDs = ["*"]
    opts.name_languages = ["*"]
    opts.layout_features = ["*"]
    opts.notdef_outline = True
    opts.recommended_glyphs = True
    opts.drop_tables += ["DSIG"]

    font2 = TTFont(tmp)
    subsetter = subset.Subsetter(options=opts)
    subsetter.populate(text=text)
    subsetter.subset(font2)
    out = OUT_DIR / out_name
    font2.save(out)
    tmp.unlink()
    print(f"  {out.name}: {out.stat().st_size / 1024:.0f} KB")


def main() -> None:
    if not SRC.exists():
        print(f"找不到源字体: {SRC}", file=sys.stderr)
        sys.exit(1)
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    text = collect_chars()
    print(f"[font] 字符集大小: {len(text)}")
    make_weight(400, "NotoSansSC-Regular.ttf", text)
    make_weight(700, "NotoSansSC-Bold.ttf", text)


if __name__ == "__main__":
    main()
