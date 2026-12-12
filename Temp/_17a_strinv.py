import re, glob

files = ['tools/Backup20261110/world_view.gd', 'tools/Backup20261110/_world_team_probe.gd']
STR = re.compile(r'"(?:[^"\\]|\\.)*"')
cand = {}
paths = set()
for f in files:
    text = open(f, encoding='utf-8').read()
    for m in STR.finditer(text):
        s = m.group(0)[1:-1]
        if '_' not in s:
            continue
        if '/' in s or s.startswith('res:'):
            paths.add(s)
            continue
        if re.search(r'[a-z][A-Za-z0-9]*_[A-Za-z0-9_]', s):
            cand[s] = cand.get(s, 0) + 1

print('paths:', len(paths))
for p in sorted(paths):
    print('  P', p)
print('non-path snake strings:', len(cand))
for s, c in sorted(cand.items()):
    print('  S', repr(s), c)

uni = set()
for sh in glob.glob('**/*.gdshader', recursive=True):
    for line in open(sh, encoding='utf-8', errors='ignore'):
        mm = re.match(r'\s*uniform\s+\w+\s+(\w+)', line)
        if mm:
            uni.add(mm.group(1))
print('shader uniforms:', len(uni))
print(sorted(uni))
