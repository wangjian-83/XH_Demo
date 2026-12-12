import os, io
from collections import Counter

keys = [l.strip() for l in io.open('Temp/_11j_keys.txt', encoding='utf-8') if l.strip()]
roots = ['Assets/Scripts', 'Assets/Config', 'Assets/Resources', 'Addons', 'tests']
lit = {k: {} for k in keys}
for root in roots:
    for dp, dn, fn in os.walk(root):
        dn[:] = [d for d in dn if d not in ('.godot', 'import', '__pycache__')]
        for f in fn:
            if not f.endswith(('.gd', '.json', '.tscn', '.tres', '.cfg')):
                continue
            p = os.path.join(dp, f).replace(chr(92), '/')
            if '_backup' in p or 'pre_apply' in p or '.bak' in p:
                continue
            try:
                txt = io.open(p, encoding='utf-8', errors='ignore').read()
            except OSError:
                continue
            for k in keys:
                litc = txt.count('"' + k + '"') + txt.count("'" + k + "'")
                if litc:
                    lit[k][p] = litc

def block(p):
    if p.startswith('tests/'): return 'tests'
    if p.startswith('Addons/'): return 'Addons'
    if p.startswith('Assets/Scripts/Adventure/sim/'): return '11J'
    if p.startswith('Assets/Scripts/Adventure/'): return '11xAdv'
    if p.startswith('Assets/Scripts/Core/'): return 'Core'
    if p.startswith('Assets/Scripts/Audio/'): return 'Audio'
    if p.startswith('Assets/Scripts/Battle/'): return 'Battle'
    if p.startswith('Assets/Scripts/UI/'): return 'UI'
    if p.startswith('Assets/Scripts/Data/'): return 'Data'
    if p.startswith('Assets/Scripts/Net/'): return 'Net'
    if p.startswith('Assets/Config') or p.startswith('Assets/Resources'): return 'data'
    return 'other:' + p.split('/')[0]

for k in keys:
    blocks = Counter(block(p) for p in lit[k])
    detail = ', '.join('%s:%d' % (b, n) for b, n in sorted(blocks.items()))
    print('%-28s %s' % (k, detail))
    for p, c in sorted(lit[k].items()):
        print('      %3d %s' % (c, p))
