import re, os

def strip(text):
    out = list(text)
    i, n = 0, len(text)
    ins = None
    while i < n:
        ch = text[i]
        if ins:
            if ch == chr(92) and i + 1 < n:
                out[i] = ' '; out[i+1] = ' '
                i += 2; continue
            if ch == ins:
                ins = None; i += 1; continue
            if ch != chr(10):
                out[i] = ' '
            i += 1; continue
        if ch in ('"', "'"):
            ins = ch; i += 1; continue
        if ch == '#':
            while i < n and text[i] != chr(10):
                out[i] = ' '; i += 1
            continue
        i += 1
    return ''.join(out)

for dp, dirs, fns in os.walk('Assets/Scripts/Adventure'):
    dirs[:] = [d for d in dirs if d not in ('.godot', '__pycache__')]
    for fn in fns:
        if not fn.endswith('.gd'):
            continue
        p = os.path.join(dp, fn)
        raw = open(p, encoding='utf-8', errors='replace').read()
        mask = strip(raw)
        members = set()
        for line in mask.split(chr(10)):
            m = re.match(r'^(?:static\s+)?var\s+([a-z][A-Za-z0-9_]*)', line)
            if m and '_' not in m.group(1):
                members.add(m.group(1))
        for m in re.finditer(r'var\s+_([a-z][A-Za-z0-9_]*)\b', mask):
            base = m.group(1)
            if base in members:
                if re.search(r'\b_' + re.escape(base) + r'\.(call|is_valid|has)\b', mask):
                    ln = mask[:m.start()].count(chr(10)) + 1
                    print(f'{p}:{ln} local _{base} shadows member {base} and uses .call')
