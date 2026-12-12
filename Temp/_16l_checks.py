import re, sys

F = 'Addons/AiGraph/AiGraphPanel.gd'
ENGINE = {'_ready', '_process', '_physics_process', '_input', '_unhandled_input', '_gui_input',
          '_shortcut_input', '_notification', '_init', '_static_init', '_enter_tree', '_exit_tree',
          '_draw', '_to_string'}
FUNC_RE = re.compile(r'^(\s*)(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(')

def states_of(lines):
    st, out, inq = None, [], None
    for line in lines:
        out.append(inq)
        i = 0
        while i < len(line):
            ch = line[i]
            if inq:
                if ch == '\\':
                    i += 2; continue
                if ch == inq:
                    inq = None
            else:
                if ch == '#':
                    break
                if ch in '"\'':
                    inq = ch
            i += 1
    return out

def indent_len(s):
    return len(s) - len(s.lstrip('\t '))

lines = open(F, encoding='utf-8').read().split('\n')
st = states_of(lines)
bad = []
funcs = {}
i = 0
while i < len(lines):
    if st[i] is not None:
        i += 1; continue
    m = FUNC_RE.match(lines[i])
    if not m:
        s = lines[i].strip()
        cm = re.match(r'(var|const|signal|class)\s+([A-Za-z_]\w*)', s)
        if cm and indent_len(lines[i]) <= 1:
            kind, name = cm.group(1), cm.group(2)
            if kind == 'var' and not re.fullmatch(r'[a-z][A-Za-z0-9]*', name):
                bad.append((i+1, 'member', name))
            if kind == 'const' and not re.fullmatch(r'[A-Z][A-Z0-9_]*', name):
                bad.append((i+1, 'const', name))
            if kind == 'signal' and not re.fullmatch(r'[A-Z][A-Za-z0-9]*', name):
                bad.append((i+1, 'signal', name))
        i += 1; continue
    ind = indent_len(lines[i]); name = m.group(2)
    if name not in ENGINE and not re.fullmatch(r'[A-Z][A-Za-z0-9]*', name):
        bad.append((i+1, 'func', name))
    # 参数（单行签名即可覆盖；多行签名单独累积）
    sig = lines[i]; k = i
    depth = sig.count('(') - sig.count(')')
    while depth > 0 and k + 1 < len(lines):
        k += 1; sig += ' ' + lines[k]
        depth += lines[k].count('(') - lines[k].count(')')
    pstart, pend = sig.find('('), sig.rfind(')')
    if pstart >= 0 and pend > pstart:
        for part in re.split(r',(?![^()\[\]]*[)\]}])', sig[pstart+1:pend]):
            pm = re.match(r'\s*([A-Za-z_]\w*)', part)
            if not pm:
                continue
            pn = pm.group(1)
            if '_' in pn and not pn.startswith('_'):
                bad.append((i+1, 'param', pn))
    j = k + 1
    locals_map = {}
    while j < len(lines):
        if lines[j].strip() == '':
            j += 1; continue
        if st[j] is None and indent_len(lines[j]) <= ind:
            break
        if st[j] is None:
            vm = re.match(r'^\s*var\s+([A-Za-z_]\w*)', lines[j])
            fm = re.match(r'^\s*for\s+([A-Za-z_]\w*)\s+in\b', lines[j])
            for mm, kind in ((vm, 'local'), (fm, 'for')):
                if mm:
                    n = mm.group(1)
                    if not re.fullmatch(r'_[a-z][A-Za-z0-9]*', n):
                        bad.append((j+1, kind, n))
        j += 1
    i = j

for b in bad:
    print(b)
print('decl violations:', len(bad))

# 字符串层
STR = re.compile(r'"([^"\\]|\\.)*"')
hits = []
for ln, line in enumerate(lines, 1):
    code = line.split('#')[0]
    for m in STR.finditer(code):
        inner = m.group(0)[1:-1]
        if re.search(r'[a-z][A-Za-z0-9]*_[A-Za-z0-9_]', inner):
            hits.append((ln, m.group(0)))
for h in hits:
    print('STR', h)
print('string hits:', len(hits))
