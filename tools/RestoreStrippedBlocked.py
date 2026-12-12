# -*- coding: utf-8 -*-
"""恢复被 normalize_shape 旧规则剔除的红格（障碍）。

旧规则：保存时把交互点/点击点/门格从 blocked 里剔掉。交互点黄点画在建筑立绘
中间时，屋内被凿出可走的洞（用户 11-14 复报：从建筑后面直接走进屋内）。
新规则只剔通道格。本脚本按"落在 blocked 包围盒内、不在通道里"把点格与门格补回
blocked——只补被旧规则剔掉的，不动用户没画过的格。
门格不补：门格是寻路落点、可以站，站上门格就触发交互（用户 11-14 定案）。
"""
import json
import math
import os

BASE = r"E:\GodotProject\WebGameGD\XunHuanGD\Assets\Config\data"


def gd_roundi(v):
    """GDScript roundi：半数远离零。"""
    return math.floor(v + 0.5) if v >= 0 else math.ceil(v - 0.5)


def point_cell(raw):
    if isinstance(raw, list) and len(raw) >= 2:
        return (gd_roundi(float(raw[0])), gd_roundi(float(raw[1])))
    return None


def restore(path):
    with open(path, encoding="utf-8") as f:
        rows = json.load(f)
    changed = []
    for row in rows:
        inter = row.get("interact")
        if not isinstance(inter, dict):
            continue
        blocked = inter.get("blocked")
        if not isinstance(blocked, list) or not blocked:
            continue
        cells = {(int(c[0]), int(c[1])) for c in blocked}
        xs = [c[0] for c in cells]
        ys = [c[1] for c in cells]
        x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
        passage = {(int(c[0]), int(c[1])) for c in inter.get("passage") or []}
        added = []
        for key in ("point", "click_point"):
            cell = point_cell(inter.get(key))
            if cell is None:
                continue
            cx, cy = cell
            if not (x0 <= cx <= x1 and y0 <= cy <= y1):
                continue
            if cell in cells or cell in passage:
                continue
            cells.add(cell)
            blocked.append([cx, cy])
            added.append((key, cell))
        if added:
            changed.append((row.get("name"), row.get("variant") or row.get("kind"), added))
    if changed:
        with open(path, "w", encoding="utf-8") as f:
            json.dump(rows, f, ensure_ascii=False, indent=2)
            f.write("\n")
    for name, variant, added in changed:
        print(f"  {path.split(chr(92))[-1]}: {name}({variant}) 补回 {added}")
    return len(changed)


n1 = restore(os.path.join(BASE, "buildings.json"))
n2 = restore(os.path.join(BASE, "resources.json"))
print(f"done: buildings {n1} rows, resources {n2} rows")
