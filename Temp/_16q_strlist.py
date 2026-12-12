import re

f = 'Assets/PlateauLab/PlateauLab.gd'
lines = open(f, encoding='utf-8').read().split('\n')
STR = re.compile(r'"(?:[^"\\]|\\.)*"')
seen = set()
for line in lines:
    for m in STR.finditer(line):
        s = m.group(0)
        if '_' in s:
            seen.add(s)
for s in sorted(seen):
    print(s)
print('count', len(seen))
