"""把自定义 Android 模板中的默认应用名（ExportTest）替换为《黑白棋》。

资源表里的 godot_project_name_string 在全局字符串池中以 UTF-16LE 存储，
同一个字符串可能被多个本地化配置共用；这里把所有完全等于 old_name 的字符串
原地改写为新名字（新名字更短，剩余字节保留但不被引用）。

用法：python tools/patch_template_label.py [模板apk路径] [新名字]
"""
from __future__ import annotations

import os
import shutil
import struct
import sys
import zipfile
from pathlib import Path


def find_pool(data: bytes) -> tuple[int, int, int, int, bool]:
    """返回 (pool_chunk_offset, header_size, string_count, strings_start, utf8)。"""
    ctype, header_size, _size = struct.unpack_from("<HHI", data, 0)
    assert ctype == 0x0002, "不是 resources.arsc"
    off = header_size
    ctype, hsize, csize, scount, stcount, flags, sstart, ststart = struct.unpack_from("<HHIIIIII", data, off)
    assert ctype == 0x0001, "找不到全局字符串池"
    return off, hsize, scount, sstart, bool(flags & 0x100)


def patch_strings(data: bytearray, old: str, new: str) -> int:
    off, hsize, scount, sstart, utf8 = find_pool(bytes(data))
    base = off
    data_start = base + sstart
    changed = 0
    for i in range(scount):
        o = struct.unpack_from("<I", data, base + hsize + i * 4)[0]
        p = data_start + o
        if utf8:
            u16len = data[p]
            p += 1
            if u16len & 0x80:
                u16len = ((u16len & 0x7F) << 8) | data[p]
                p += 1
            u8len = data[p]
            p += 1
            if u8len & 0x80:
                u8len = ((u8len & 0x7F) << 8) | data[p]
                p += 1
            raw = bytes(data[p:p + u8len])
            try:
                s = raw.decode("utf-8")
            except UnicodeDecodeError:
                continue
            if s != old:
                continue
            nb = new.encode("utf-8")
            nu16 = len(new)
            # 写回新的长度前缀（短的字符串长度前缀仍是 1 字节即可）
            data[p - 2 - (1 if u16len >= 0x80 else 0) + 0] = 0  # 占位，下面重写
            q = data_start + o
            # 重新计算前缀位置
            q2 = q
            u16_was_2 = (data[q] & 0x80) != 0
            u16_prefix = 2 if u16_was_2 else 1
            u8_prefix_byte = data[q + u16_prefix]
            u8_was_2 = (u8_prefix_byte & 0x80) != 0
            u8_prefix = 2 if u8_was_2 else 1
            if nu16 >= 0x80 or len(nb) >= 0x80:
                continue  # 名字很短，不会发生
            # 保持前缀长度不变，只改内容
            q3 = q
            if u16_was_2:
                data[q3] = 0x80 | (nu16 >> 8)
                data[q3 + 1] = nu16 & 0xFF
                q3 += 2
            else:
                data[q3] = nu16
                q3 += 1
            if u8_was_2:
                data[q3] = 0x80 | (len(nb) >> 8)
                data[q3 + 1] = len(nb) & 0xFF
                q3 += 2
            else:
                data[q3] = len(nb)
                q3 += 1
            if len(nb) > (u8len if not u8_was_2 else u8len):
                continue
            data[q3:q3 + len(nb)] = nb
            # UTF-16 的结束符（原槽位末尾的 0 保留）
            if not utf8:
                pass
            changed += 1
        else:
            ln = struct.unpack_from("<H", data, p)[0]
            p += 2
            if ln & 0x8000:
                ln = ((ln & 0x7FFF) << 16) | struct.unpack_from("<H", data, p)[0]
                p += 2
            raw = bytes(data[p:p + ln * 2])
            try:
                s = raw.decode("utf-16le")
            except UnicodeDecodeError:
                continue
            if s != old:
                continue
            nb = new.encode("utf-16le")
            nlen = len(new)
            if nlen > ln:
                continue
            q = data_start + o
            struct.pack_into("<H", data, q, nlen)
            data[q + 2:q + 2 + len(nb)] = nb
            struct.pack_into("<H", data, q + 2 + len(nb), 0)
            changed += 1
    return changed


def rebuild_apk(apk: Path, out: Path, arsc: bytes) -> None:
    with zipfile.ZipFile(apk) as zin, zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as zout:
        for item in zin.infolist():
            data = zin.read(item.filename)
            if item.filename == "resources.arsc":
                data = arsc
            zout.writestr(item, data)


def main() -> None:
    default = os.path.join(os.environ["APPDATA"], "Godot", "export_templates", "4.6.3.stable", "android_debug.apk")
    apk = Path(sys.argv[1] if len(sys.argv) > 1 else default)
    new_name = sys.argv[2] if len(sys.argv) > 2 else "黑白棋"
    old_name = sys.argv[3] if len(sys.argv) > 3 else "ExportTest"
    backup = apk.with_suffix(".apk.bak")
    if not backup.exists():
        shutil.copyfile(apk, backup)
    with zipfile.ZipFile(apk) as z:
        data = bytearray(z.read("resources.arsc"))
    changed = patch_strings(data, old_name, new_name)
    print(f"patched {changed} strings")
    if changed == 0:
        raise SystemExit("没有找到目标字符串")
    tmp = apk.with_suffix(".apk.tmp")
    rebuild_apk(apk, tmp, bytes(data))
    tmp.replace(apk)
    # 绝不把打过补丁的 debug 模板整体复制成 release 模板：
    # 两者签名与构建配置不同，覆盖后发布包会出问题。
    # 确实要同时改 release 时，用 --write-release 显式确认，并先备份。
    if "--write-release" in sys.argv:
        release = apk.with_name("android_release.apk")
        if release.exists():
            rel_backup = release.with_suffix(".apk.bak")
            if not rel_backup.exists():
                shutil.copyfile(release, rel_backup)
            with zipfile.ZipFile(release) as z:
                rel_data = bytearray(z.read("resources.arsc"))
            rel_changed = patch_strings(rel_data, old_name, new_name)
            rel_tmp = release.with_suffix(".apk.tmp")
            rebuild_apk(release, rel_tmp, bytes(rel_data))
            rel_tmp.replace(release)
            print(f"release template patched {rel_changed} strings (backup: {rel_backup})")
    print("template updated:", apk)


if __name__ == "__main__":
    main()
