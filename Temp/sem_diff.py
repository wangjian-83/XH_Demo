import re, subprocess, sys

def norm(text):
    out = []
    for line in text.splitlines():
        s = line.strip()
        if not s:
            continue
        if s.startswith('#'):
            continue
        out.append(s)
    return out

def old_file(path):
    return subprocess.run(['git', 'show', 'HEAD:' + path], capture_output=True, text=True).stdout

def funcs(lines):
    d = {}
    order = []
    cur = None
    for s in lines:
        m = re.match(r'(static\s+)?func\s+(\w+)', s)
        if m:
            cur = m.group(2)
            d.setdefault(cur, [])
            order.append(cur)
        elif cur is not None:
            d[cur].append(s)
    return d, order

pairs = [
    ('Assets/Scripts/Adventure/map_generator.gd', 'Assets/Scripts/Adventure/MapGenerator.gd'),
    ('Assets/Scripts/Adventure/sim/world_sim.gd', 'Assets/Scripts/Adventure/sim/world_sim.gd'),
]

for oldp, newp in pairs:
    old = old_file(oldp)
    if not old:
        print('MISSING OLD', oldp)
        continue
    new = open(newp, encoding='utf-8').read()
    a = norm(old)
    b = norm(new)
    fa, oa = funcs(a)
    fb, ob = funcs(b)
    only_old = [f for f in oa if f not in fb]
    only_new = [f for f in ob if f not in fa]
    print('==', newp)
    print(' funcs only old:', only_old[:50])
    print(' funcs only new:', only_new[:50])
    print(' counts:', len(fa), len(fb))
    # per common func compare line counts with TokenCase-insensitive normalization
    def camel(s):
        # normalize identifier casing: split on underscores, lowercase everything without underscores
        return re.sub(r'[A-Za-z_][A-Za-z0-9_]*', lambda m: m.group(0).replace('_', '').lower(), s)
    changed = []
    for f in oa:
        if f in fb:
            la = [camel(x) for x in fa[f]]
            lb = [camel(x) for x in fb[f]]
            if la != lb:
                # find first difference
                import difflib
                diff = list(difflib.unified_diff(la, lb, n=0))
                changed.append((f, len(la), len(lb), diff[:12]))
    print(' changed funcs:', len(changed))
    for f, la, lb, diff in changed[:40]:
        print('  --', f, la, '->', lb)
        for dl in diff[:12]:
            print('     ', dl)
