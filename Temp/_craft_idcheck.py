import re, glob

FILES = sorted(glob.glob('Assets/Scripts/Craft/*.gd'))
ENGINE = {'_process', '_ready', '_init', '_physics_process', '_input', '_draw',
          '_enter_tree', '_exit_tree', '_gui_input', '_unhandled_input'}


def strip_code(line):
    out = []
    i = 0
    n = len(line)
    q = None
    while i < n:
        ch = line[i]
        if q:
            if ch == chr(92) and i + 1 < n:
                i += 2
                continue
            if ch == q:
                q = None
            i += 1
            continue
        if ch in '"\'':
            q = ch
            i += 1
            continue
        if ch == '#':
            break
        out.append(ch)
        i += 1
    return ''.join(out)


for p in FILES:
    lines = open(p, encoding='utf-8').read().split('\n')
    problems = []
    for ln, raw in enumerate(lines, 1):
        code = strip_code(raw)
        for m in re.finditer(r'\b[A-Za-z_][A-Za-z0-9_]*\b', code):
            t = m.group(0)
            if '_' not in t:
                continue
            if t in ENGINE:
                continue
            if re.fullmatch(r'[A-Z][A-Z0-9_]*', t):
                continue
            if t.startswith('_') and '_' not in t[1:]:
                continue
            problems.append((ln, t, raw.strip()[:100]))
    print('==', p, '->', len(problems))
    for pr in problems:
        print('   ', pr)
