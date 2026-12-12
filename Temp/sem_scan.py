import subprocess, re, os, sys, difflib

ROOT = r'E:\GodotProject\WebGameGD\XunHuanGD'

def head_files():
    out = subprocess.run(['git', 'ls-tree', '-r', '--name-only', 'HEAD'], cwd=ROOT,
                         capture_output=True, text=True).stdout.splitlines()
    return out

def old_content(path):
    return subprocess.run(['git', 'show', 'HEAD:' + path], cwd=ROOT,
                          capture_output=True, text=True).stdout

def strip_comment(s):
    # quote-aware strip of trailing comment
    in_str = None
    i = 0
    while i < len(s):
        c = s[i]
        if in_str:
            if c == '\\':
                i += 2
                continue
            if c == in_str:
                in_str = None
        else:
            if c in ('"', "'"):
                in_str = c
            elif c == '#':
                return s[:i].rstrip()
        i += 1
    return s.rstrip()

def norm(text):
    out = []
    for line in text.splitlines():
        s = strip_comment(line.strip())
        if not s:
            continue
        out.append(s)
    return out

def camel(s):
    return re.sub(r'[A-Za-z_][A-Za-z0-9_]*', lambda m: m.group(0).replace('_', '').lower(), s)

def funcs(lines):
    d = {}
    order = []
    cur = '__top__'
    d[cur] = []
    order.append(cur)
    for s in lines:
        m = re.match(r'(static\s+)?func\s+(\w+)', s)
        if m:
            cur = m.group(2)
            d.setdefault(cur, [])
            order.append(cur)
        else:
            d[cur].append(s)
    return d, order

heads = set(head_files())
head_by_lower = {}
for h in heads:
    head_by_lower[h.lower()] = h

results = []
for dirpath, dirnames, filenames in os.walk(os.path.join(ROOT, 'Assets', 'Scripts')):
    for fn in filenames:
        if not fn.endswith('.gd'):
            continue
        full = os.path.join(dirpath, fn)
        rel = os.path.relpath(full, ROOT).replace('\\', '/')
        oldp = head_by_lower.get(rel.lower())
        if not oldp:
            results.append((rel, 'NEW-FILE', []))
            continue
        old = old_content(oldp)
        new = open(full, encoding='utf-8', errors='replace').read()
        a = norm(old)
        b = norm(new)
        fa, oa = funcs(a)
        fb, ob = funcs(b)
        only_old = [f for f in oa if f not in fb and f != '__top__']
        only_new = [f for f in ob if f not in fa and f != '__top__']
        changed = []
        for f in oa:
            if f in fb and f != '__top__':
                la = [camel(x) for x in fa[f]]
                lb = [camel(x) for x in fb[f]]
                if la != lb:
                    diff = list(difflib.unified_diff(la, lb, n=0, lineterm=''))
                    changed.append((f, len(la), len(lb), diff[:20]))
        top_a = [camel(x) for x in fa.get('__top__', [])]
        top_b = [camel(x) for x in fb.get('__top__', [])]
        top_changed = top_a != top_b
        if only_old or only_new or changed or top_changed or oldp != rel:
            kind = []
            if oldp != rel:
                kind.append('RENAMED')
            if only_old or only_new or changed or top_changed:
                kind.append('LOGIC')
            results.append((rel, '+'.join(kind), (only_old, only_new, changed, top_changed,
                                                  list(difflib.unified_diff(top_a, top_b, n=0, lineterm=''))[:14])))

logic = [r for r in results if 'LOGIC' in r[1]]
print('TOTAL gd scanned; files with LOGIC changes:', len(logic))
for rel, kind, detail in sorted(logic):
    only_old, only_new, changed, top_changed, top_diff = detail
    print('==', rel, kind)
    if only_old:
        print('   removed funcs:', only_old[:20])
    if only_new:
        print('   added funcs:', only_new[:20])
    for f, la, lb, diff in changed[:12]:
        print('   *', f, la, '->', lb, 'diff:', diff[:8])
    if top_changed:
        print('   top-level diff:', top_diff[:8])
