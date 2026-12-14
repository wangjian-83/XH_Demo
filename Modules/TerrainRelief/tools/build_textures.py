#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
TerrainRelief 崖壁贴图生成器 —— 参考图 2（ref/cliff_style_reference.png）的水墨崖壁风格。

用法（任意目录下执行均可，只依赖 Pillow / numpy）:
    python -I build_textures.py

输出:
    ../textures/cliff_wall.png   1024 x 512，1 纹素 = 1 世界像素（缩放 1.0 时）

贴图分区（纵向，自上而下）:
    [0,   64)   崖沿带：紧贴崖沿草皮下方略亮的受光带（草皮、波浪黑墨线由着色器画）
    [64, 448)   崖壁主体：横向、纵向（周期 384）都可平铺，供高崖重复使用
    [448, 512)  崖脚：碎岩块 + 接地暗影

参考图的画法（放大 ref/ 里的图可以看到）:
    · 崖壁是大块、边缘柔和的明暗切面（100~250px 宽），不是细碎斑点
    · 墨线极少、很长、略带弧度，大致竖向流下
    · 崖沿下方是一条略亮的受光带，黑墨线沿波浪形的边缘走
调色直接量自参考图:  主体 #3d3226，亮面约 #55452f，暗面约 #32291e，墨线 #1e160f。
"""
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

W, H = 1024, 512
TOP_H = 64
BASE_H = 64
BODY_Y0 = TOP_H
BODY_Y1 = H - BASE_H
BODY_H = BODY_Y1 - BODY_Y0          # 384：主体的纵向平铺周期

BASE = np.array([61, 50, 38], np.float32)       # 崖壁主体
LIGHT = np.array([85, 69, 47], np.float32)      # 亮面
DARK = np.array([50, 41, 30], np.float32)       # 暗面
INK = (27, 20, 14)                              # 墨线

SEED = 20261213


def periodic_noise(w, h, gw, gh, nrng):
    """可平铺的低频噪声：小网格铺 3x3 后放大，取中间一块，四边都连续。"""
    grid = (nrng.random((gh, gw)) * 255).astype(np.uint8)
    big = Image.fromarray(grid, "L").resize((w * 3, h * 3), Image.BICUBIC)
    return np.asarray(big.crop((w, h, w * 2, h * 2)), np.float32) / 255.0


def wrapped(draw_fn, cx, cy):
    """在 (cx, cy) 处以及它绕横/纵边界折回来的位置各画一次，保证四边无缝。"""
    for dx in (-W, 0, W):
        for dy in (-BODY_H, 0, BODY_H):
            draw_fn(cx + dx, cy + dy)


def body_tile(rng, nrng):
    """崖壁主体瓦片（W x 384，纵横都可平铺）。"""
    img = np.empty((BODY_H, W, 3), np.float32)
    img[:] = BASE
    n_big = periodic_noise(W, BODY_H, 3, 2, nrng)
    img *= (1.0 + (n_big - 0.5) * 0.10)[..., None]

    # 大块柔和的明暗切面：竖向拉长的多边形，亮面 / 暗面各几个
    light_mask = Image.new("L", (W, BODY_H), 0)
    dark_mask = Image.new("L", (W, BODY_H), 0)
    dl = ImageDraw.Draw(light_mask)
    dd = ImageDraw.Draw(dark_mask)

    def facet(draw, cx, cy, wid, hei, lean, v):
        pts = [
            (cx - wid * 0.5 + lean * 0.2, cy - hei * 0.5),
            (cx + wid * 0.5 + lean * 0.2, cy - hei * 0.55),
            (cx + wid * 0.45 - lean * 0.2, cy + hei * 0.55),
            (cx - wid * 0.55 - lean * 0.2, cy + hei * 0.5),
        ]
        draw.polygon(pts, fill=v)

    for _ in range(6):
        args = (rng.uniform(0, W), rng.uniform(0, BODY_H), rng.uniform(110, 250), rng.uniform(260, 420),
                rng.uniform(-50, 50), rng.randint(150, 235))
        wrapped(lambda x, y, a=args: facet(dl, x, y, a[2], a[3], a[4], a[5]), args[0], args[1])
    for _ in range(5):
        args = (rng.uniform(0, W), rng.uniform(0, BODY_H), rng.uniform(100, 230), rng.uniform(240, 400),
                rng.uniform(-50, 50), rng.randint(140, 220))
        wrapped(lambda x, y, a=args: facet(dd, x, y, a[2], a[3], a[4], a[5]), args[0], args[1])

    ml = np.asarray(light_mask.filter(ImageFilter.GaussianBlur(26)), np.float32) / 255.0
    md = np.asarray(dark_mask.filter(ImageFilter.GaussianBlur(26)), np.float32) / 255.0
    kl = (ml * 0.80)[..., None]
    kd = (md * 0.80)[..., None]
    img = img * (1.0 - kl) + LIGHT * kl
    img = img * (1.0 - kd) + DARK * kd

    # 很细的颗粒，免得大色块发闷
    grain = (nrng.random((BODY_H, W)).astype(np.float32) * 2.0 - 1.0) * 2.5
    img += grain[..., None]
    return img


def ink_layer(rng):
    """墨线：极少、很长、略带弧度的竖向长线，加几条短的分支。全部画在主体瓦片上。"""
    tile = Image.new("RGBA", (W, BODY_H), (0, 0, 0, 0))
    d = ImageDraw.Draw(tile)

    def stroke(x, y, length, lean, width, alpha):
        pts = [(x, y)]
        ang = math.pi * 0.5 + lean
        n = max(3, int(length / 34.0))
        for _i in range(n):
            ang += rng.gauss(0.0, 0.10)
            seg = length / n
            x += math.cos(ang) * seg
            y += math.sin(ang) * seg
            pts.append((x, y))
        wrapped(lambda cx, cy: d.line([(px + cx - 0, py + cy - 0) for px, py in pts], fill=INK + (alpha,),
                                       width=width, joint="curve"), 0.0, 0.0)

    for _ in range(7):
        stroke(rng.uniform(0, W), rng.uniform(0, BODY_H), rng.uniform(170, 340), rng.gauss(0.0, 0.20),
               rng.choice([1, 2, 2]), rng.randint(170, 225))
    for _ in range(9):
        stroke(rng.uniform(0, W), rng.uniform(0, BODY_H), rng.uniform(28, 80), rng.gauss(0.0, 0.45), 1,
               rng.randint(120, 180))
    return tile


def rubble_layer(rng):
    """崖脚碎岩：带墨线轮廓的小石块，压在最下面几十像素。"""
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for _ in range(24):
        cx = rng.uniform(0, W)
        cy = rng.uniform(H - 26, H + 8)
        w = rng.uniform(8, 22)
        h = w * rng.uniform(0.45, 0.70)
        n = rng.randint(5, 7)
        pts = []
        for i in range(n):
            a = 2.0 * math.pi * i / n + rng.uniform(-0.25, 0.25)
            r = rng.uniform(0.72, 1.0)
            pts.append((cx + math.cos(a) * w * r, cy + math.sin(a) * h * r))
        fill = BASE * 0.7 + LIGHT * 0.3 + rng.uniform(-6.0, 6.0)
        fill = tuple(int(max(0, min(255, v))) for v in fill)
        for dx in (-W, 0, W):
            shifted = [(x + dx, y) for x, y in pts]
            d.polygon(shifted, fill=fill + (255,))
            d.line(shifted + [shifted[0]], fill=INK + (190,), width=2)
    return layer


def build():
    rng = random.Random(SEED)
    nrng = np.random.default_rng(SEED)

    # 主体瓦片上下拼两份，再错开 TOP_H 行取 512 行：中段 [64,448) 正好是一个完整周期，
    # 上下两条带与中段天然连续，没有接缝。
    tile = np.clip(body_tile(rng, nrng), 0, 255).astype(np.uint8)
    rgba_tile = Image.fromarray(tile, "RGB").convert("RGBA")
    rgba_tile = Image.alpha_composite(rgba_tile, ink_layer(rng))
    stacked = Image.new("RGBA", (W, BODY_H * 3), (0, 0, 0, 0))
    for _i in range(3):
        stacked.paste(rgba_tile, (0, BODY_H * _i))
    full = stacked.crop((0, BODY_H - TOP_H, W, BODY_H - TOP_H + H))

    full = Image.alpha_composite(full, rubble_layer(rng))
    img = np.asarray(full.convert("RGB"), np.float32)

    # 崖沿带：紧贴崖沿略亮（受光），向下回落到主体色
    t_top = np.linspace(0.0, 1.0, TOP_H, dtype=np.float32)[:, None, None]
    img[:TOP_H] *= 1.0 + 0.16 * (1.0 - t_top) ** 1.4
    # 崖脚：接地暗影
    t_base = np.linspace(0.0, 1.0, BASE_H, dtype=np.float32)[:, None, None]
    img[BODY_Y1:] *= 1.0 - 0.30 * t_base ** 1.3

    out_dir = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "textures"))
    os.makedirs(out_dir, exist_ok=True)
    out_path = os.path.join(out_dir, "cliff_wall.png")
    Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB").save(out_path, optimize=True)
    print("written", out_path, W, "x", H)


if __name__ == "__main__":
    build()
