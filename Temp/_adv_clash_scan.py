"""全库检测: 函数参数名与类成员名同名(遮蔽隐患), 列出以便人工核对 body 引用是否被改坏.
只报告, 不改.
"""
import re, os, sys

def strip_comments_str_keep_pos(text):
    out = list(text)
    i, n = 0, len(text)
    in_str = None
    BS = chr(92)
    NL = chr(10)
    while i < n:
        ch = text[i]
        if in_str:
            if ch == BS and i + 1 < n:
                out[i] = ' '; out[i+1] = ' '
                i += 2; continue
            if ch == in_str:
                in_str = None; i += 1; continue
            if ch != NL:
                out[i] = ' '
            i += 1; continue
        if ch in ('"', "'"):
            in_str = ch; i += 1; continue
        if ch == '#':
            while i < n and text[i] != NL:
                out[i] = ' '; i += 1
            continue
        i += 1
    return ''.join(out)

def split_params(s):
    parts, depth, cur, q = [], 0, '', None
    for ch in s:
        if q:
            cur += ch
            if ch == q:
                q = None
            continue
        if ch in ('"', "'"):
            q = ch; cur += ch; continue
        if ch in '([{':
            depth += 1
        elif ch in ')]}':
            depth -= 1
        if ch == ',' and depth == 0:
            parts.append(cur); cur = ''
        else:
            cur += ch
    if cur.strip():
        parts.append(cur)
    return parts

def main(root):
    hits = []
    for dp, dirs, fns in os.walk(root):
        dirs[:] = [d for d in dirs if d not in ('.godot', '__pycache__')]
        for fn in sorted(fns):
            if not fn.endswith('.gd'):
                continue
            p = os.path.join(dp, fn)
            raw = open(p, encoding='utf-8', errors='replace').read()
            mask = strip_comments_str_keep_pos(raw)
            lines = mask.split(chr(10))
            members = set()
            for line in lines:
                m = re.match(r'^(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?var\s+([A-Za-z][A-Za-z0-9_]*)\s*[:=]', line)
                if m:
                    members.add(m.group(1))
            i, n = 0, len(lines)
            while i < n:
                s = lines[i].strip()
                m = re.match(r'^(static\s+)?func\s+(\w+)\s*\((.*)$', s)
                if m:
                    sig = m.group(3)
                    j = i
                    while sig.count('(') + 1 > sig.count(')') and j + 1 < n:
                        j += 1
                        sig += ' ' + lines[j].strip()
                    sig = sig.split('->')[0].split(')')[0]
                    params = []
                    for pp in split_params(sig):
                        pn = pp.strip().split(':')[0].split('=')[0].strip()
                        if re.match(r'^[A-Za-z_][A-Za-z0-9_]*$', pn):
                            params.append(pn)
                    clash = [x for x in params if x in members]
                    if clash:
                        hits.append((p, i + 1, m.group(2), clash))
                    i = j + 1
                    continue
                i += 1
    for p, ln, fn, clash in hits:
        print(f'{p}:{ln} {fn}() params clash members: {clash}')
    print('total funcs with clash:', len(hits))

main(sys.argv[1] if len(sys.argv) > 1 else 'Assets/Scripts/Adventure')
