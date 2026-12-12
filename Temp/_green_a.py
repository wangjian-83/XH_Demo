# -*- coding: utf-8 -*-
# 全绿清理 A+B：引擎成员死行 + 同名桩函数（按所在类区分）
import io, os, re, sys
ROOT = 'E:/GodotProject/WebGameGD/XunHuanGD/'
APPLY = len(sys.argv) > 1 and sys.argv[1] == 'apply'
MEMBER = [
    (re.compile(r'\._x(?![A-Za-z0-9_])'), '.x'),
    (re.compile(r'\._y(?![A-Za-z0-9_])'), '.y'),
    (re.compile(r'\._z(?![A-Za-z0-9_])'), '.z'),
    (re.compile(r'\._size(?![A-Za-z0-9_])'), '.size'),
    (re.compile(r'\._keys(?![A-Za-z0-9_])'), '.keys'),
    (re.compile(r'\._angle(?![A-Za-z0-9_])'), '.angle'),
    (re.compile(r'\._b(?![A-Za-z0-9_])'), '.b'),
    (re.compile(r'\._a(?![A-Za-z0-9_])'), '.a'),
]

def fix_members_line(line):
    out = []; total = 0; i = 0; n = len(line); plain = []
    def flush():
        nonlocal total
        seg = ''.join(plain); plain.clear()
        for rx, rep in MEMBER:
            seg, k = rx.subn(rep, seg); total += k
        out.append(seg)
    while i < n:
        c = line[i]
        if c in ('"', "'"):
            flush(); q = c; j = i + 1
            while j < n:
                if line[j] == chr(92):
                    j += 2; continue
                if line[j] == q:
                    j += 1; break
                j += 1
            out.append(line[i:j]); i = j; continue
        if c == '#':
            flush(); out.append(line[i:]); i = n; break
        plain.append(c); i += 1
    flush()
    return ''.join(out), total

files = []
for base in ['tests/', 'Assets/', 'Addons/']:
    for dp, _, fs in os.walk(ROOT + base):
        p0 = os.path.relpath(dp, ROOT).replace(chr(92), '/')
        if 'ttsdk' in p0: continue
        for f in fs:
            if f.endswith('.gd'):
                p = os.path.join(dp, f)
                files.append((p, os.path.relpath(p, ROOT).replace(chr(92), '/')))

achanged = {}
for p, rel in files:
    lines = io.open(p, encoding='utf-8').read().split('\n'); total = 0
    new = []
    for line in lines:
        nl, c = fix_members_line(line); total += c; new.append(nl)
    if total:
        achanged[rel] = total
        if APPLY: io.open(p, 'w', encoding='utf-8', newline='').write('\n'.join(new))
print(('APPLY' if APPLY else 'DRY'), 'A files:', len(achanged), 'edits:', sum(achanged.values()))

def class_of(lines, idx, ind):
    best = None
    for k in range(idx - 1, -1, -1):
        m = re.match(r'^(\t*)class\s+([A-Za-z_]\w*)', lines[k])
        if m and len(m.group(1)) < ind:
            best = k; break
    return best

def find_funcs(lines):
    out = []
    for i, l in enumerate(lines):
        m = re.match(r'^(\t*)(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(', l)
        if m:
            ind = len(m.group(1)); name = m.group(2)
            j = i + 1
            while j < len(lines):
                s = lines[j]
                if not s.strip(): j += 1; continue
                cur = len(s) - len(s.lstrip('\t'))
                if cur <= ind: break
                j += 1
            out.append((ind, i, j, name, lines[i+1:j], class_of(lines, i, ind)))
    return out

def removals(lines):
    drop = set(); seen = {}
    for ind, st, en, name, body, cls in find_funcs(lines):
        key = (cls, ind, name)
        b = [x.strip() for x in body if x.strip()]
        if key in seen:
            pind, pst, pen, pname, pbody, pcls = seen[key]
            pb = [x.strip() for x in pbody if x.strip()]
            stub = (not pb) or (len(pb) == 1 and (
                pb[0] == 'return %s()' % name or pb[0].startswith('return %s(' % name)
                or pb[0] == name + '()' or pb[0].startswith(name + '(')))
            if stub: drop.update(range(pst, pen))
        else:
            seen[key] = (ind, st, en, name, body, cls)
    return drop

bchanged = {}
for p, rel in files:
    lines = io.open(p, encoding='utf-8').read().split('\n')
    drop = removals(lines)
    if drop:
        bchanged[rel] = len(drop)
        if APPLY:
            out = [l for i, l in enumerate(lines) if i not in drop]
            io.open(p, 'w', encoding='utf-8', newline='').write('\n'.join(out))
print(('APPLY' if APPLY else 'DRY'), 'B files:', len(bchanged), 'lines:', sum(bchanged.values()))
for k, v in sorted(bchanged.items()): print('  ', k, v)
