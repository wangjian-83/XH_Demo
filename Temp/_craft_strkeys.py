import re, glob, json, os

FILES = sorted(glob.glob('Assets/Scripts/Craft/*.gd'))
STR = re.compile(r'"((?:[^"\\]|\\.)*)"')
SNAKE = re.compile(r'^[a-z][A-Za-z0-9]*_[A-Za-z0-9_]+$')

allkeys = {}
for p in FILES:
    lines = open(p, encoding='utf-8').read().split('\n')
    for ln, raw in enumerate(lines, 1):
        code = raw.split('#', 1)[0] if not raw.strip().startswith('#') else ''
        for m in STR.finditer(raw):
            s = m.group(1)
            if SNAKE.match(s):
                allkeys.setdefault(s, []).append((p, ln))

print(json.dumps({k: v for k, v in allkeys.items()}, ensure_ascii=False, indent=1))
