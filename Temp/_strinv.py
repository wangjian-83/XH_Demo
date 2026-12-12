import re, collections, sys

D = sys.argv[1] if len(sys.argv) > 1 else 'tools/Backup20261110Hotkey/'
names = sys.argv[2:] or ['WorldView.gd', 'WorldTeamProbe.gd', 'InputBase.gd', 'InputModelDefine.gd', 'WorldInput.gd']
files = [D + f for f in names]
STR = re.compile(r'"(?:[^"\\]|\\.)*"')
c = collections.Counter()
paths = set()
for f in files:
    for m in STR.finditer(open(f, encoding='utf-8').read()):
        s = m.group(0)[1:-1]
        if '_' not in s:
            continue
        if '/' in s or s.startswith('res:') or s.startswith('user:'):
            paths.add(s)
            continue
        if re.search(r'[a-z][A-Za-z0-9]*_[A-Za-z0-9_]', s):
            c[s] += 1
print('paths', len(paths))
for p in sorted(paths):
    print('P', p)
print('keys', len(c))
for s, n in sorted(c.items()):
    print('S', repr(s), n)
