import re

f = 'Addons/AiGraph/AiGraphPanel.gd'
lines = open(f, encoding='utf-8').read().split('\n')
STR = re.compile(r'"(?:[^"\\]|\\.)*"')
seen = {}
for ln, line in enumerate(lines, 1):
    for m in STR.finditer(line):
        s = m.group(0)
        if '_' in s:
            seen.setdefault(s, []).append(ln)
for s, v in sorted(seen.items()):
    print(v[:5], s)
print('total distinct:', len(seen))
