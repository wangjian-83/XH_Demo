import re, os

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

def check_names(pname):
    if not re.match(r'^[A-Za-z_][A-Za-z0-9_]*$', pname):
        return None
    if pname.startswith('_'):
        # 未使用参数应 _camel；若 _snake 或 _Pascal 报
        if '_' in pname.strip('_'):
            return '_snake'
        if len(pname) > 1 and pname[1].isupper():
            return '_Pascal'
        return None
    if '_' in pname:
        return 'snake'
    if pname[0].isupper():
        return 'Pascal'
    return None

roots = ['Assets/Scripts/Adventure']
total = 0
for root in roots:
    for dp, dirs, fns in os.walk(root):
        dirs[:] = [d for d in dirs if d not in ('.godot', '__pycache__')]
        for fn in sorted(fns):
            if not fn.endswith('.gd'):
                continue
            p = os.path.join(dp, fn)
            lines = open(p, encoding='utf-8', errors='replace').read().split(chr(10))
            i, n = 0, len(lines)
            while i < n:
                s = lines[i]
                if re.match(r'^\s*(static\s+)?func\s+\w+\s*\(', s):
                    # gather signature across lines
                    sig = s.strip()
                    start = i
                    j = i
                    while sig.count('(') + 1 > sig.count(')') and j + 1 < n:
                        j += 1
                        sig += ' ' + lines[j].strip()
                    # extract param text
                    m = re.search(r'\((.*)', sig)
                    ptxt = m.group(1)
                    ptxt = ptxt.split('->')[0]
                    # balance: take until matching )
                    depth = 1
                    buf = []
                    for ch in ptxt:
                        if ch == '(':
                            depth += 1
                        elif ch == ')':
                            depth -= 1
                            if depth == 0:
                                break
                        buf.append(ch)
                    params = split_params(''.join(buf))
                    for pp in params:
                        pn = pp.strip().split(':')[0].split('=')[0].strip()
                        kind = check_names(pn)
                        if kind:
                            print(f'{p}:{start+1} param {pn} [{kind}] in {" ".join(sig.split())[:90]}')
                            total += 1
                    i = j + 1
                    continue
                i += 1
print('total bad params:', total)
