import re, sys, os, json
from collections import Counter

ENGINE_CALLBACKS = {
    '_ready','_process','_physics_process','_input','_unhandled_input','_gui_input',
    '_notification','_init','_static_init','_enter_tree','_exit_tree','_draw',
    '_to_string','_get','_set','_get_property_list','_shortcut_input','_unhandled_key_input',
}

def strip_strings(line):
    out, i, n = [], 0, len(line)
    while i < n:
        ch = line[i]
        if ch in '"\'':
            q = ch
            out.append(q)
            i += 1
            while i < n:
                if line[i] == '\\' and i + 1 < n:
                    i += 2
                    continue
                if line[i] == q:
                    out.append(q)
                    i += 1
                    break
                i += 1
            continue
        out.append(ch)
        i += 1
    return ''.join(out)

def is_snake(name):
    return '_' in name.strip('_')

def split_params(s):
    parts, depth, cur, q = [], 0, '', None
    for ch in s:
        if q:
            cur += ch
            if ch == q:
                q = None
            continue
        if ch in '"\'':
            q = ch
            cur += ch
            continue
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

def scan_params(param_str, lineno, stripped, out):
    for p in split_params(param_str):
        p = p.strip()
        if not p or p in ('self', 'super'):
            continue
        pname = p.split(':')[0].split('=')[0].strip()
        if not re.match(r'^[A-Za-z_][A-Za-z0-9_]*$', pname):
            continue
        if pname.startswith('_'):
            if is_snake(pname):
                out.append((lineno, 'param_unused_snake', pname, stripped[:110]))
            continue
        if is_snake(pname):
            out.append((lineno, 'param_snake', pname, stripped[:110]))

def scan_file(path):
    with open(path, 'r', encoding='utf-8', errors='replace') as f:
        lines = f.readlines()
    issues = []
    i = 0
    n = len(lines)
    while i < n:
        raw = lines[i].rstrip('\n')
        code = strip_strings(raw)
        stripped = code.strip()
        lineno = i + 1
        i += 1
        if not stripped or stripped.startswith('#'):
            continue
        indent = len(code) - len(code.lstrip(' \t'))

        # func (support multi-line signature)
        m = re.match(r'^(static\s+)?func\s+([A-Za-z0-9_]+)\s*\((.*)$', stripped)
        if m:
            fname = m.group(2)
            params = m.group(3)
            # collect until balanced
            while params.count('(') > params.count(')') and i < n:
                params += ' ' + strip_strings(lines[i].rstrip('\n')).strip()
                i += 1
            params = params.split(')->')[0].split(')')[0]
            if fname not in ENGINE_CALLBACKS:
                if fname.startswith('_') or is_snake(fname) or fname[0].islower():
                    issues.append((lineno, 'method', fname, stripped[:110]))
            scan_params(params, lineno, stripped, issues)
            continue

        # signal
        ms = re.match(r'^signal\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?:\((.*)\))?', stripped)
        if ms:
            sname = ms.group(1)
            if sname.startswith('_') or is_snake(sname) or sname[0].islower():
                issues.append((lineno, 'signal_name', sname, stripped[:110]))
            if ms.group(2):
                scan_params(ms.group(2), lineno, stripped, issues)
            continue

        # var declaration (member / local / onready)
        mv = re.match(r'^(@export[^\s]*\s+)?(@onready\s+)?(static\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)\s*([:=].*)?$', stripped)
        if mv:
            vname = mv.group(4)
            is_member = indent == 0
            if is_member:
                if vname.startswith('_'):
                    issues.append((lineno, 'member_underscore', vname, stripped[:110]))
                elif is_snake(vname):
                    issues.append((lineno, 'member_snake', vname, stripped[:110]))
                # 小写驼峰私有字段本身合规, 不计违规
            else:
                if vname.startswith('_'):
                    if is_snake(vname):
                        issues.append((lineno, 'local_snake_underscored', vname, stripped[:110]))
                elif is_snake(vname):
                    issues.append((lineno, 'local_snake_noprefix', vname, stripped[:110]))
                else:
                    issues.append((lineno, 'local_noprefix', vname, stripped[:110]))
            continue

        # for loop
        mf = re.match(r'^for\s+([A-Za-z_][A-Za-z0-9_]*)\s+in\s', stripped)
        if mf:
            vname = mf.group(1)
            if vname.startswith('_'):
                if is_snake(vname):
                    issues.append((lineno, 'for_snake_underscored', vname, stripped[:110]))
            elif is_snake(vname):
                issues.append((lineno, 'for_snake_noprefix', vname, stripped[:110]))
            else:
                issues.append((lineno, 'for_noprefix', vname, stripped[:110]))
            continue

        # const
        mc = re.match(r'^const\s+([A-Za-z_][A-Za-z0-9_]*)', stripped)
        if mc:
            cname = mc.group(1)
            if not re.match(r'^[A-Z][A-Z0-9_]*$', cname):
                issues.append((lineno, 'const', cname, stripped[:110]))
            continue

        # enum
        me = re.match(r'^enum\s+([A-Za-z_][A-Za-z0-9_]*)', stripped)
        if me:
            ename = me.group(1)
            if not (ename[0].isupper() and not is_snake(ename)):
                issues.append((lineno, 'enum_name', ename, stripped[:110]))
            continue
    return issues

def main():
    roots = sys.argv[1:]
    verbose = os.environ.get('V') == '1'
    total, kinds, grand = {}, Counter(), 0
    for root in roots:
        if not os.path.exists(root):
            continue
        for dirpath, dirs, files in os.walk(root):
            dirs[:] = [d for d in dirs if d not in ('__pycache__', '.godot')]
            for fn in sorted(files):
                if not fn.endswith('.gd'):
                    continue
                p = os.path.join(dirpath, fn)
                iss = scan_file(p)
                if iss:
                    total[p] = iss
                    grand += len(iss)
                    for it in iss:
                        kinds[it[1]] += 1
    if verbose:
        for p, iss in sorted(total.items()):
            print(f'\n### {p}  ({len(iss)})')
            for ln, k, name, code in iss:
                print(f'  {ln:5d} [{k:24s}] {name:28s} | {code}')
    print(json.dumps({'total': grand, 'files': len(total), 'kinds': dict(kinds)}, ensure_ascii=False))

main()
