import re, os

def strip(text):
    out = list(text)
    i, n = 0, len(text)
    ins = None
    BS = chr(92)
    NL = chr(10)
    while i < n:
        ch = text[i]
        if ins:
            if ch == BS and i + 1 < n:
                out[i] = ' '; out[i+1] = ' '
                i += 2; continue
            if ch == ins:
                ins = None; i += 1; continue
            if ch != NL:
                out[i] = ' '
            i += 1; continue
        if ch in ('"', "'"):
            ins = ch; i += 1; continue
        if ch == '#':
            while i < n and text[i] != NL:
                out[i] = ' '; i += 1
            continue
        i += 1
    return ''.join(out)

def func_ranges(lines):
    r = []; cur = None
    for idx, line in enumerate(lines):
        s = line.strip()
        if not s: continue
        ind = len(line) - len(line.lstrip(' \t'))
        if cur is not None and ind <= cur[2]:
            cur[1] = idx - 1; r.append(tuple(cur)); cur = None
        if re.match(r'^(static\s+)?func\s+\w+', s):
            cur = [idx, len(lines) - 1, ind]
    if cur: r.append(tuple(cur))
    return r

issues = 0
for dp, dirs, fns in os.walk('Assets/Scripts/Adventure'):
    dirs[:] = [d for d in dirs if d not in ('.godot', '__pycache__')]
    for fn in sorted(fns):
        if not fn.endswith('.gd'): continue
        p = os.path.join(dp, fn)
        mask = strip(open(p, encoding='utf-8', errors='replace').read())
        ml = mask.split(chr(10))
        members = set()
        for line in ml:
            m = re.match(r'^(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?var\s+([A-Za-z][A-Za-z0-9_]*)\s*[:=]', line)
            if m and '_' not in m.group(1):
                members.add(m.group(1))
        for (fs, fe, fi) in func_ranges(ml):
            for li in range(fs, fe + 1):
                m = re.match(r'^\s+(?:static\s+)?var\s+_([A-Za-z][A-Za-z0-9_]*)\b', ml[li])
                if not m: continue
                base = m.group(1)
                if base not in members: continue
                for lj in range(fs, li):
                    if re.search(r'\b_' + re.escape(base) + r'\b', ml[lj]):
                        print(f'{p}:{lj+1} uses _{base} before decl at {li+1} (member {base})')
                        issues += 1
print('total issues:', issues)
