import re, sys, os, json
from collections import defaultdict

def strip_comments_str(text):
    out, i, n = [], 0, len(text)
    in_str = None
    while i < n:
        ch = text[i]
        if in_str:
            out.append(ch)
            if ch == '\\' and i + 1 < n:
                out.append(text[i+1]); i += 2; continue
            if ch == in_str:
                in_str = None
            i += 1
            continue
        if ch in '"\'':
            in_str = ch
            out.append(ch)
            i += 1
            continue
        if ch == '#':
            while i < n and text[i] != '\n':
                i += 1
            continue
        out.append(ch)
        i += 1
    return ''.join(out)

def analyze(path):
    with open(path, encoding='utf-8', errors='replace') as f:
        lines = f.readlines()
    members, locals_, params, forvars = set(), set(), set(), set()
    prop_members = []
    exported = []
    in_func = False
    func_indent = 0
    pending_sig = None
    i = 0
    n = len(lines)
    while i < n:
        raw = lines[i].rstrip('\n')
        code = strip_comments_str(raw)
        s = code.strip()
        lineno = i + 1
        i += 1
        if not s:
            continue
        indent = len(code) - len(code.lstrip(' \t'))
        m = re.match(r'^(static\s+)?func\s+\w+\s*\((.*)$', s)
        if m:
            sig = m.group(2)
            while sig.count('(') > sig.count(')') and i < n:
                sig += ' ' + strip_comments_str(lines[i].rstrip('\n')).strip()
                i += 1
            sig = sig.split('->')[0].split(')')[0]
            for p in sig.split(','):
                pn = p.split(':')[0].split('=')[0].strip()
                if re.match(r'^[A-Za-z_][A-Za-z0-9_]*$', pn):
                    params.add(pn)
            in_func = True
            func_indent = indent
            continue
        if in_func and indent <= func_indent:
            in_func = False
        mv = re.match(r'^((?:@\w+(?:\([^)]*\))?\s+)*)(static\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)\b(.*)$', s)
        if mv:
            ann, _, name, rest = mv.group(1), mv.group(2), mv.group(3), mv.group(4)
            is_member = not in_func
            if is_member:
                members.add(name)
                if rest.rstrip().endswith(':'):
                    prop_members.append((lineno, name))
                if '@export' in (ann or ''):
                    exported.append((lineno, name))
            else:
                locals_.add(name)
            continue
        mf = re.match(r'^for\s+(.+?)\s+in\s', s)
        if mf:
            for v in mf.group(1).split(','):
                vn = v.strip().split(':')[0].strip()
                if re.match(r'^[A-Za-z_][A-Za-z0-9_]*$', vn):
                    forvars.add(vn)
    return members, locals_, params, forvars, prop_members, exported

def main(root):
    files = []
    for dp, dirs, fns in os.walk(root):
        dirs[:] = [d for d in dirs if d not in ('.godot','__pycache__')]
        for fn in fns:
            if fn.endswith('.gd'):
                files.append(os.path.join(dp, fn))
    shadow_files = {}
    props = {}
    exports = {}
    for p in sorted(files):
        members, locals_, params, forvars, prop_members, exported = analyze(p)
        snake_members = {m for m in members if '_' in m.strip('_') or m.startswith('_')}
        shadow = snake_members & (locals_ | params | forvars)
        if shadow:
            shadow_files[p] = sorted(shadow)
        if prop_members:
            props[p] = prop_members
        if exported:
            exports[p] = exported
    print(json.dumps({'shadow_files': shadow_files, 'property_members': props, 'exported_members': exports}, ensure_ascii=False, indent=1))

main(sys.argv[1] if len(sys.argv) > 1 else 'Assets/Scripts/Adventure')
