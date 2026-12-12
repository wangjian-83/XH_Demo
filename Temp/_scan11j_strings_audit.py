import io, re
from collections import defaultdict

files = [
 "Assets/Scripts/Adventure/sim/WorldSim.gd",
 "Assets/Scripts/Adventure/sim/WorldSimModelDefine.gd",
]
hits = defaultdict(list)
for f in files:
    raw = io.open(f, encoding="utf-8").read().split("\n")
    for ln, line in enumerate(raw, 1):
        # 提取所有双引号字符串字面量
        for m in re.finditer(r'"([^"\\]*(?:\\.[^"\\]*)*)"', line):
            s = m.group(1)
            if re.search(r'[A-Za-z0-9]_[A-Za-z0-9]', s):
                hits[s].append((f.split('/')[-1], ln, line.strip()[:100]))

print("=== string literals containing underscore:", len(hits), "===")
for s, occ in sorted(hits.items()):
    print("### %r (%d)" % (s, len(occ)))
    for b, l, src in occ[:3]:
        print("    %s:%d %s" % (b, l, src))
