import sys, io
sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8', errors='replace')
from PIL import Image, ImageOps, ImageFilter

SRC = r"C:\Users\Admin\.qoder-cn\tmp\E--GodotProject-WebGameGD-XunHuanGD\images\0f332026-4de7-4743-a878-e53148d21d14\3cd47a38-39f0-4b04-919f-83e50781e857.png"
OUT = r"E:\GodotProject\WebGameGD\XunHuanGD\Temp\ocr_pre.png"

img = Image.open(SRC).convert('L')
inv = ImageOps.invert(img)
big = inv.resize((inv.width * 2, inv.height * 2), Image.LANCZOS)
big = big.filter(ImageFilter.SHARPEN)
big.save(OUT)
print("pre ok", big.size)
