import re

files = ['tools/Backup20261110/WorldView.gd', 'tools/Backup20261110/WorldTeamProbe.gd']
IDENT = re.compile(r'(?<![A-Za-z0-9_.])[A-Za-z_][A-Za-z0-9_]*')
STR = re.compile(r'"(?:[^"\\]|\\.)*"')
ENGINE_CB = {'_ready', '_process', '_physics_process', '_input', '_unhandled_input', '_gui_input',
             '_notification', '_init', '_enter_tree', '_exit_tree', '_draw'}
found = {}
strs = {}
for f in files:
    text = open(f, encoding='utf-8').read()
    for m in STR.finditer(text):
        s = m.group(0)[1:-1]
        if '_' in s and not s.startswith('res://') and not s.startswith('user://') and '/' not in s:
            strs[s] = strs.get(s, 0) + 1
    code_lines = []
    for line in text.split('\n'):
        code_lines.append(line.split('#')[0])
    code = '\n'.join(code_lines)
    for m in IDENT.finditer(code):
        n = m.group(0)
        if '_' not in n or n in ENGINE_CB:
            continue
        if re.fullmatch(r'[A-Z][A-Z0-9_]*', n):
            continue
        if re.fullmatch(r'_[a-z][A-Za-z0-9]*', n):
            continue
        found.setdefault(n, []).append(f.split('/')[-1])
for k, v in sorted(found.items()):
    print('ID', k, set(v))
print('--- 字符串（去字符串前先粗筛，含引擎串）:')
for s, c in sorted(strs.items()):
    print('STR', repr(s), c)
