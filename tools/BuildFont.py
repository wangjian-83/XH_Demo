# -*- coding: utf-8 -*-
"""重建 Assets/Fonts/ui.ttf：按项目实际用字裁剪，并补上 ZCOOL 缺的符号字形。

为什么需要这个脚本：
- 旧 ui.ttf 是从 MiniGameGD 直接拷来的 653KB 子集（1080 字形），只覆盖
  MiniGameGD 当时的文本；XunHuanGD 新增的“军/旗/民/云……”和“·”等符号
  不在里面。PC 上由 Godot 的系统字体回退掩盖，Web / 抖音小游戏没有系统
  字体可回退，缺字会显示成方框。
- 全量 ZCOOL 字体本身也没有 “· → ≤ ▸ ▾” 等符号，所以从 DejaVu Sans
  取这些符号的字形，缩放后合并进同一份字体。游戏里仍然只加载一个字体。

用法（项目根目录）：
    python tools/BuildFont.py

校验：
- 输出的 cmap 必须覆盖 Assets 下所有文本字符（缺一个就返回 1，不覆盖旧文件）。
- 旧字体的 cmap 也会并入，避免历史/热更文本回退。
- 全量源字体与 DejaVu 只放在 tools/fonts/，tools/ 已在导出排除列表里。
"""
import os
import sys

from fontTools import subset
from fontTools.merge import Merger
from fontTools.ttLib import TTFont
from fontTools.ttLib.scaleUpem import scale_upem

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCE = os.path.join(ROOT, "tools", "fonts", "ZcoolQingkeFull.ttf")
SYMBOL_SOURCE = os.path.join(ROOT, "tools", "fonts", "DejaVuSans.ttf")
OUTPUT = os.path.join(ROOT, "Assets", "Fonts", "ui.ttf")
BUILD_DIR = os.path.join(ROOT, "Temp", "font_build")
TEXT_ROOT = os.path.join(ROOT, "Assets")
TEXT_EXTS = {".gd", ".tscn", ".tres", ".json", ".cfg", ".txt"}

# ZCOOL 全量字体里没有、但项目 UI 里实际用到的符号。
SYMBOLS = "§²·Σκπ←↑→↓↔⇒∈√∪∫≈≠≤≥▸▾"

EXTRA = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
EXTRA += "，。、；：？！“”‘’（）【】《》〈〉「」『』—…～/+×-%"
EXTRA += "　"


def gb2312_chars() -> set:
    """GB2312 全部汉字（6763 个）：覆盖玩家可能输入的任意常用字（如实名姓名）。"""
    chars = set()
    for hi in range(0xB0, 0xF8):
        for lo in range(0xA1, 0xFF):
            try:
                chars.add(bytes([hi, lo]).decode("gb2312"))
            except UnicodeDecodeError:
                continue
    return chars


def collect_text() -> str:
    chars = set()
    for base, dirs, files in os.walk(TEXT_ROOT):
        dirs[:] = [d for d in dirs if d not in {".godot", "__pycache__"}]
        for name in files:
            ext = os.path.splitext(name)[1].lower()
            if ext not in TEXT_EXTS:
                continue
            try:
                with open(os.path.join(base, name), "r", encoding="utf-8") as handle:
                    chars.update(handle.read())
            except (UnicodeDecodeError, OSError):
                continue
    # 旧字体已经覆盖的字也保留：服务端/热更文本可能不在仓库里。
    if os.path.exists(OUTPUT):
        try:
            old = TTFont(OUTPUT)
            chars.update(chr(cp) for cp in (old.getBestCmap() or {}).keys())
        except Exception:
            pass
    chars.update(EXTRA)
    chars.update(gb2312_chars())
    return "".join(sorted(c for c in chars if ord(c) >= 32))


def write_zcool_subset(text: str, path: str) -> None:
    options = subset.Options()
    options.layout_features = ["*"]
    options.name_IDs = ["*"]
    options.name_legacy = True
    options.notdef_outline = True
    options.recommended_glyphs = True
    font = subset.load_font(SOURCE, options)
    subsetter = subset.Subsetter(options)
    subsetter.populate(text=text)
    subsetter.subset(font)
    font.save(path)


def write_symbol_subset(path: str) -> None:
    options = subset.Options()
    options.drop_tables += ["FFTM"]
    options.layout_features = []
    options.name_IDs = ["*"]
    options.name_legacy = True
    options.notdef_outline = True
    options.recommended_glyphs = True
    font = subset.load_font(SYMBOL_SOURCE, options)
    subsetter = subset.Subsetter(options)
    subsetter.populate(text=SYMBOLS + " ")
    subsetter.subset(font)
    if font["head"].unitsPerEm != 1000:
        scale_upem(font, 1000)
    font.save(path)


def main() -> int:
    for path in (SOURCE, SYMBOL_SOURCE):
        if not os.path.exists(path):
            print("missing source font:", path)
            return 1
    if not os.path.isdir(BUILD_DIR):
        os.makedirs(BUILD_DIR)

    text = collect_text()
    zcool_path = os.path.join(BUILD_DIR, "zcool_subset.ttf")
    symbol_path = os.path.join(BUILD_DIR, "symbols_subset.ttf")
    merged_path = os.path.join(BUILD_DIR, "ui_merged.ttf")

    write_zcool_subset(text, zcool_path)
    write_symbol_subset(symbol_path)

    merged = Merger().merge([zcool_path, symbol_path])
    merged.save(merged_path)

    # 先校验再覆盖，缺字时保留旧 ui.ttf。
    font = TTFont(merged_path)
    cmap = font.getBestCmap() or {}
    missing = [c for c in text + SYMBOLS if c not in "\r\n\t" and ord(c) not in cmap]
    if missing:
        print("missing glyphs:", len(missing), "".join(missing[:80]))
        return 1

    os.replace(merged_path, OUTPUT)
    print("text chars", len(text))
    print("symbols", len(SYMBOLS))
    print("glyphs", font["maxp"].numGlyphs)
    print("ui.ttf", os.path.getsize(OUTPUT), "bytes")
    return 0


if __name__ == "__main__":
    sys.exit(main())
