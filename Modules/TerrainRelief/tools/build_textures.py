#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
TerrainRelief 崖壁贴图生成器 —— 将手绘阶梯岩石立面素材（ref/cliff_rock_source.jpg，风格与项目 rocksA.webp 一致）
通过动态规划最小误差接缝裁剪（Minimum-Error Boundary Cut）拼成横向、纵向均完全无缝的 1024x512 岩石立面贴图。

用法（任意目录下执行均可，只依赖 Pillow / numpy）:
    python -I build_textures.py

输出:
    ../textures/cliff_wall.png   1024 x 512，手绘凿石岩块 + 深墨岩缝 + 缝隙青苔
"""
import os
import numpy as np
from PIL import Image, ImageEnhance, ImageFilter

W, H = 1024, 512


def dp_vertical_seam(a: np.ndarray, b: np.ndarray) -> np.ndarray:
    """在重叠条带 (h, ov, 3) 中寻找竖向最小色差接缝，返回每行的切分列下标 (h,)。"""
    h, ov, _ = a.shape
    diff = np.sum((a - b) ** 2, axis=2)
    # 轻微鼓励接缝走在暗色岩缝里，让手绘石块保持完整不被腰斩
    luma = 0.5 * (np.mean(a, axis=2) + np.mean(b, axis=2))
    cost = diff + 0.12 * (luma ** 2)

    dp = np.empty((h, ov), dtype=np.float64)
    back = np.zeros((h, ov), dtype=np.int32)
    dp[0] = cost[0]
    for y in range(1, h):
        prev = dp[y - 1]
        for x in range(ov):
            x0 = max(0, x - 1)
            x1 = min(ov - 1, x + 1)
            best_i = x0 + int(np.argmin(prev[x0:x1 + 1]))
            dp[y, x] = cost[y, x] + prev[best_i]
            back[y, x] = best_i

    seam = np.empty(h, dtype=np.int32)
    seam[h - 1] = int(np.argmin(dp[h - 1]))
    for y in range(h - 2, -1, -1):
        seam[y] = back[y + 1, seam[y + 1]]
    return seam


def blend_horizontal_quilted(left: np.ndarray, right: np.ndarray, ov: int) -> np.ndarray:
    """沿最小误差竖向接缝将 left 与 right 横向拼合（重叠加权仅 3px 羽化，保持手绘墨线锐利）。"""
    h = left.shape[0]
    a = left[:, -ov:, :].astype(np.float32)
    b = right[:, :ov, :].astype(np.float32)
    seam = dp_vertical_seam(a, b)

    xs = np.arange(ov, dtype=np.float32)[None, :]
    s = seam[:, None].astype(np.float32)
    alpha = np.clip((xs - s + 1.5) / 3.0, 0.0, 1.0)[..., None]
    mid = a * (1.0 - alpha) + b * alpha
    return np.concatenate([left[:, :-ov, :], mid, right[:, ov:, :]], axis=1)


def make_horizontal_seamless(strip: np.ndarray, target_w: int, ov: int = 84) -> np.ndarray:
    """把一条比 target_w 宽 ov 像素的横带首尾用最小误差接缝闭合成完全无缝循环带。"""
    h, w, _ = strip.shape
    assert w >= target_w + ov
    # 左边 [0..ov) 与右边 [target_w..target_w+ov) 重叠拼合
    a = strip[:, target_w:target_w + ov, :].astype(np.float32)
    b = strip[:, :ov, :].astype(np.float32)
    seam = dp_vertical_seam(a, b)
    xs = np.arange(ov, dtype=np.float32)[None, :]
    s = seam[:, None].astype(np.float32)
    alpha = np.clip((xs - s + 1.5) / 3.0, 0.0, 1.0)[..., None]
    out = strip[:, :target_w, :].astype(np.float32).copy()
    out[:, :ov, :] = a * (1.0 - alpha) + b * alpha
    return out


def make_vertical_seamless(tile: np.ndarray, target_h: int, ov: int = 68) -> np.ndarray:
    """通过转置复用竖向最小误差接缝，将高为 target_h + ov 的块闭合成纵向无缝瓦片。"""
    t = np.transpose(tile, (1, 0, 2))
    out_t = make_horizontal_seamless(t, target_h, ov)
    return np.transpose(out_t, (1, 0, 2))


def crop_patch(src: Image.Image, box, out_h: int) -> np.ndarray:
    """裁出岩石立面块并按比例缩放到指定高度，保持岩石横纵比例自然不压扁。"""
    p = src.crop(box)
    pw, ph = p.size
    out_w = max(16, int(round(pw * (out_h / float(ph)))))
    p = p.resize((out_w, out_h), Image.Resampling.LANCZOS)
    return np.asarray(p, dtype=np.float32)


def build_rock_band(src: Image.Image, band_h: int, flip_order: bool = False) -> np.ndarray:
    """从原画中抽取 4 段纯手绘立面岩壁（含阶梯石块、深墨裂纹、青苔岩缝）拼成宽 W+84 的连续岩带。"""
    sw, sh = src.size
    # 四段全部避开平地与孤石，只取立体层次最丰富的凿石岩壁立面：
    # p1: 右上大幅阶梯岩柱 + 青苔瀑布缝
    p1 = crop_patch(src, (int(sw * 0.48), int(sh * 0.05), int(sw * 0.85), int(sh * 0.42)), band_h)
    # p2: 右侧深切岩墩 + 浓密青苔裂隙
    p2 = crop_patch(src, (int(sw * 0.72), int(sh * 0.14), int(sw * 0.995), int(sh * 0.56)), band_h)
    # p3: 左侧垂直刀削岩石立面
    p3 = crop_patch(src, (int(sw * 0.00), int(sh * 0.25), int(sw * 0.19), int(sh * 0.62)), band_h)
    # p4: 右下角阶梯状错落石台立面
    p4 = crop_patch(src, (int(sw * 0.44), int(sh * 0.72), int(sw * 0.98), int(sh * 0.995)), band_h)

    patches = [p1, p2, p3, p4] if not flip_order else [p4, p2[:, ::-1, :], p1, p3[:, ::-1, :]]
    ov = 52
    row = patches[0]
    for nxt in patches[1:]:
        row = blend_horizontal_quilted(row, nxt, min(ov, nxt.shape[1] // 3))
    # 确保宽度足够 W + 84 供无缝闭合
    while row.shape[1] < W + 96:
        row = blend_horizontal_quilted(row, patches[0], 52)
    # 缩放到精确的 W + 84 宽
    img_row = Image.fromarray(np.clip(row, 0, 255).astype(np.uint8), "RGB")
    img_row = img_row.resize((W + 84, band_h), Image.Resampling.LANCZOS)
    return make_horizontal_seamless(np.asarray(img_row, dtype=np.float32), W, 84)


def build():
    base_dir = os.path.dirname(os.path.abspath(__file__))
    src_path = os.path.normpath(os.path.join(base_dir, "..", "ref", "cliff_rock_source.jpg"))
    out_dir = os.path.normpath(os.path.join(base_dir, "..", "textures"))
    os.makedirs(out_dir, exist_ok=True)
    out_path = os.path.join(out_dir, "cliff_wall.png")

    src = Image.open(src_path).convert("RGB")
    # 两层不同岩石组合纵向错位拼接（高 320 + 320 -> 重叠 64 -> 576 -> 闭合到 512），
    # 这样单层 102px 崖壁看到饱满的阶梯凿石与青苔，多层高崖纵向循环也完全无接缝、无重复条纹。
    band_a = build_rock_band(src, 320, flip_order=False)
    band_b = build_rock_band(src, 320, flip_order=True)
    band_b = np.roll(band_b, W // 2, axis=1)

    stacked_t = blend_horizontal_quilted(
        np.transpose(band_a, (1, 0, 2)),
        np.transpose(band_b, (1, 0, 2)),
        64,
    )
    stacked = np.transpose(stacked_t, (1, 0, 2))  # (576, 1024, 3)
    seamless = make_vertical_seamless(stacked, H, 64)

    # 微调对比与色彩，让岩石立面与场景草地、rocksA 保持和谐统一（保留手绘墨线与青苔饱和度）
    pil_out = Image.fromarray(np.clip(seamless, 0, 255).astype(np.uint8), "RGB")
    pil_out = ImageEnhance.Contrast(pil_out).enhance(1.06)
    pil_out = ImageEnhance.Sharpness(pil_out).enhance(1.12)
    pil_out.save(out_path, optimize=True)
    print("written", out_path, pil_out.size)


if __name__ == "__main__":
    build()
