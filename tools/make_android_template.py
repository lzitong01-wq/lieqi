"""生成《列棋》专用的 Android 导出模板（可选步骤）。

为什么需要它：
  Godot 官方 Android 模板（android_debug.apk / android_release.apk，各 100 MB 以上）
  体积超过 GitHub 单文件 100 MB 上限，不能放进仓库。因此 `export_presets.cfg` 里
  `custom_template/debug|release` 默认为空 —— 走官方模板，任何装了 4.6.3 导出模板的
  机器都能直接导出 APK。

  只有在需要「模板级」定制（例如把 resources.arsc 里的默认应用名从 ExportTest
  改成「列棋」）时，才运行本脚本生成本地模板。

用法：
  python tools/make_android_template.py              # 生成到 tools/android_template/
  python tools/make_android_template.py --set-preset # 生成后把 res:// 相对路径写回 export_presets.cfg
  python tools/make_android_template.py --version 4.6.3.stable
"""
from __future__ import annotations

import argparse
import os
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "tools" / "android_template"
PRESET = ROOT / "export_presets.cfg"

DEBUG_NAME = "lieqi_template.apk"
RELEASE_NAME = "lieqi_template_release.apk"

# 官方模板里的默认应用名
OLD_NAMES = ("ExportTest", "黑白棋")
NEW_NAME = "列棋"


def template_dir(version: str) -> Path:
    return Path(os.environ.get("APPDATA", "")) / "Godot" / "export_templates" / version


def patch_arsc(apk: Path, old_names, new_name: str) -> int:
    """原地改写 resources.arsc 中的 UTF-16 字符串。返回改写条数。"""
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from patch_template_label import patch_strings, rebuild_apk  # type: ignore
    import zipfile

    with zipfile.ZipFile(apk) as z:
        data = bytearray(z.read("resources.arsc"))
    changed = 0
    for old in old_names:
        changed += patch_strings(data, old, new_name)
    if changed:
        tmp = apk.with_suffix(".apk.tmp")
        rebuild_apk(apk, tmp, bytes(data))
        tmp.replace(apk)
    return changed


def write_preset_paths(debug: str, release: str) -> None:
    text = PRESET.read_text(encoding="utf-8")
    lines = text.splitlines()
    for i, line in enumerate(lines):
        if line.startswith("custom_template/debug="):
            lines[i] = 'custom_template/debug="%s"' % debug
        elif line.startswith("custom_template/release="):
            lines[i] = 'custom_template/release="%s"' % release
    PRESET.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--version", default="4.6.3.stable", help="导出模板版本目录名")
    ap.add_argument("--set-preset", action="store_true", help="把 res:// 相对路径写回 export_presets.cfg")
    args = ap.parse_args()

    src_dir = template_dir(args.version)
    src_debug = src_dir / "android_debug.apk"
    src_release = src_dir / "android_release.apk"
    for p in (src_debug, src_release):
        if not p.exists():
            raise SystemExit(
                "找不到官方导出模板：%s\n"
                "请先在 Godot 里安装 %s 的导出模板（编辑器 → 管理导出模板）。" % (p, args.version)
            )

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    pairs = [(src_debug, OUT_DIR / DEBUG_NAME), (src_release, OUT_DIR / RELEASE_NAME)]
    for src, dst in pairs:
        print("[copy] %s -> %s (%.0f MB)" % (src.name, dst.name, src.stat().st_size / 1048576))
        shutil.copyfile(src, dst)
        n = patch_arsc(dst, OLD_NAMES, NEW_NAME)
        print("       应用名补丁：改写 %d 处" % n)

    print("\n生成完成：%s" % OUT_DIR)
    print("  这两个 APK 已被 .gitignore 排除，不会进仓库。")

    if args.set_preset:
        write_preset_paths(
            "res://tools/android_template/" + DEBUG_NAME,
            "res://tools/android_template/" + RELEASE_NAME,
        )
        print("  已把 res:// 相对路径写回 export_presets.cfg")
    else:
        print("  如需让 Godot 使用它，加 --set-preset，或手动在导出预设里选择这两个文件。")


if __name__ == "__main__":
    main()
