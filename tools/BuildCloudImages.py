#!/usr/bin/env python3
"""Build the 12 cloud-shadow textures as individual 64x32 WebP files.

Usage:
    python tools/BuildCloudImages.py <cloud1.png> <cloud2.png> ...

Each source cut-out is cropped to its alpha bounds, scaled to fit the middle
60% of a 64x32 canvas (90% of that box, so the slow morph never pushes the
sample against the texture border), softened a little, and saved as a
single-channel (luminance) WebP. The shader samples .r.

Output: Assets/Resources/Texture/weather/clouds/cloud_0.webp ... cloud_11.webp
"""

import sys
from pathlib import Path

from PIL import Image, ImageFilter

W, H = 64, 32
CONTENT = 0.60   # cloud box inside the 64x32 canvas
INNER = 0.90     # ...and 90% of that box (extra morph margin)
BLUR = 0.5


def main() -> None:
    if len(sys.argv) < 2:
        raise SystemExit("usage: BuildCloudImages.py <cloud.png> ...")
    files = [Path(p) for p in sys.argv[1:]]
    root = Path(__file__).resolve().parent.parent
    out_dir = root / "Assets/Resources/Texture/weather/clouds"
    out_dir.mkdir(parents=True, exist_ok=True)

    max_w = W * CONTENT * INNER
    max_h = H * CONTENT * INNER
    for i, path in enumerate(files):
        im = Image.open(path).convert("RGBA")
        alpha = im.getchannel("A")
        bbox = alpha.getbbox()
        if bbox is None:
            raise SystemExit(f"empty alpha: {path}")
        alpha = alpha.crop(bbox)
        scale = min(max_w / alpha.width, max_h / alpha.height)
        size = (max(1, round(alpha.width * scale)), max(1, round(alpha.height * scale)))
        alpha = alpha.resize(size, Image.LANCZOS)
        alpha = alpha.filter(ImageFilter.GaussianBlur(BLUR))
        canvas = Image.new("L", (W, H), 0)
        canvas.paste(alpha, ((W - size[0]) // 2, (H - size[1]) // 2))
        out = out_dir / f"cloud_{i}.webp"
        canvas.save(out, "WEBP", lossless=True, quality=100, method=6)
        print(out.name, size, out.stat().st_size, "bytes")


if __name__ == "__main__":
    main()
