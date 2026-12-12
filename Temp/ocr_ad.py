import sys, io, os
sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8', errors='replace')
sys.stderr = io.TextIOWrapper(sys.stderr.buffer, encoding='utf-8', errors='replace')

import pytesseract
from PIL import Image, ImageOps, ImageFilter

P = r"C:\Users\Admin\.qoder-cn\tmp\E--GodotProject-WebGameGD-XunHuanGD\images\0f332026-4de7-4743-a878-e53148d21d14\3cd47a38-39f0-4b04-919f-83e50781e857.png"

try:
    avail = set(pytesseract.get_languages(config=''))
except Exception as e:
    avail = set()
    print("LANG_CHECK_ERR", e)

img = Image.open(P)
print("size=", img.size)

gray = ImageOps.grayscale(img)
v1 = ImageOps.autocontrast(ImageOps.invert(gray))
big = v1.resize((v1.width * 2, v1.height * 2), Image.LANCZOS)
v2 = big.filter(ImageFilter.SHARPEN)

lang_candidates = []
if "chi_sim" in avail:
    lang_candidates.append("chi_sim+eng")
lang_candidates.append("eng")
print("langs=", lang_candidates, "avail_has_chi_sim=", "chi_sim" in avail)

results = []
for lang in lang_candidates:
    for name, variant in [("v1", v1), ("v2x2", v2)]:
        for psm in [6, 11, 4]:
            try:
                t = pytesseract.image_to_string(variant, lang=lang, config=f"--psm {psm}")
                t = t.strip()
            except Exception as e:
                print(f"PASS_ERR lang={lang} {name} psm={psm}: {e}")
                continue
            if t:
                results.append((lang, name, psm, t))

print("passes_with_text=", len(results))
best = ""
for lang, name, psm, t in results:
    if len(t) > len(best):
        best = t
print("===BEST_BEGIN===")
print(best)
print("===BEST_END===")
print("===ALL_PASSES===")
for i, (lang, name, psm, t) in enumerate(results):
    print(f"--- pass{i} lang={lang} {name} psm={psm} len={len(t)}")
    print(t[:1200])
