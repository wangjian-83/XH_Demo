import re, sys, os, json
from collections import Counter

ENGINE_CALLBACKS = {
    '_ready','_process','_physics_process','_input','_unhandled_input','_gui_input',
    '_notification','_init','_static_init','_enter_tree','_exit_tree','_draw',
    '_to_string','_get','_set','_get_property_list','_shortcut_input','_unhandled_key_input',
    '_get_configuration_warnings','_validate_property','_property_can_revert','_property_get_revert',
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

def strip_annotations(s):
    while True:
        m = re.match(r'^@\w+(\([^)]*\))?\s*', s)
        if not m:
            return s
        s = s[m.end():]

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

def scan_params(param_str, lineno, stripped, out, kind_hint='param'):
    for p in split_params(param_str):
        p = p.strip()
        if not p or p in ('self', 'super'):
            continue
        pname = p.split(':')[0].split('=')[0].strip()
        if not re.match(r'^[A-Za-z_][A-Za-z0-9_]*$', pname):
            continue
        if pname.startswith('_'):
            if is_snake(pname):
                out.append((lineno, kind_hint + '_unused_snake', pname, stripped[:110]))
            continue
        if is_snake(pname):
            out.append((lineno, kind_hint + '_snake', pname, stripped[:110]))

def indent_of(code):
    return len(code) - len(code.lstrip(' \t'))

def scan_file(path):
    with open(path, 'r', encoding='utf-8', errors='replace') as f:
        lines = f.readlines()
    issues = []
    i = 0
    n = len(lines)
    func_indent = None  # indent of current func decl; body lines have greater indent
    in_enum_indent = None  # indent of enum decl (block form)
    while i < n:
        raw = lines[i].rstrip('\n')
        code = strip_strings(raw)
        stripped = code.strip()
        lineno = i + 1
        i += 1
        if not stripped or stripped.startswith('#'):
            continue
        indent = indent_of(code)

        # leave func scope
        if func_indent is not None and indent <= func_indent:
            func_indent = None
        # leave enum block
        if in_enum_indent is not None and indent <= in_enum_indent:
            in_enum_indent = None

        # enum members (block form)
        if in_enum_indent is not None:
            m = re.match(r'^([A-Za-z_][A-Za-z0-9_]*)\s*(=.*)?,?$', stripped)
            if m:
                mname = m.group(1)
                if not re.match(r'^[A-Z][A-Z0-9_]*$', mname):
                    issues.append((lineno, 'enum_member', mname, stripped[:110]))
                continue

        # class_name
        mc = re.match(r'^class_name\s+([A-Za-z_][A-Za-z0-9_]*)', stripped)
        if mc:
            cname = mc.group(1)
            if is_snake(cname) or cname[0].islower():
                issues.append((lineno, 'class_name', cname, stripped[:110]))
            continue

        # func decl at line start (multi-line signature)
        m = re.match(r'^(static\s+)?func\s+([A-Za-z0-9_]+)\s*\((.*)$', stripped)
        if m:
            fname = m.group(2)
            params = m.group(3)
            while params.count('(') > params.count(')') and i < n:
                params += ' ' + strip_strings(lines[i].rstrip('\n')).strip()
                i += 1
            params = params.split('->')[0].split(')')[0]
            if fname not in ENGINE_CALLBACKS:
                if fname.startswith('_') or is_snake(fname) or fname[0].islower():
                    issues.append((lineno, 'method', fname, stripped[:110]))
            scan_params(params, lineno, stripped, issues)
            func_indent = indent
            continue

        # signal
        ms = re.match(r'^signal\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?:\((.*))?$', stripped)
        if ms:
            sname = ms.group(1)
            if sname.startswith('_') or is_snake(sname) or sname[0].islower():
                issues.append((lineno, 'signal_name', sname, stripped[:110]))
            params = ms.group(2) or ''
            while params and params.count('(') > params.count(')') and i < n:
                params += ' ' + strip_strings(lines[i].rstrip('\n')).strip()
                i += 1
            if params:
                params = params.split(')')[0]
                scan_params(params, lineno, stripped, issues)
            continue

        # var declaration
        stripped_no_ann = strip_annotations(stripped)
        mv = re.match(r'^(static\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)\b', stripped_no_ann)
        if mv:
            vname = mv.group(2)
            is_member = func_indent is None
            if is_member:
                if vname.startswith('_'):
                    issues.append((lineno, 'member_underscore', vname, stripped[:110]))
                elif is_snake(vname):
                    issues.append((lineno, 'member_snake', vname, stripped[:110]))
            else:
                if vname.startswith('_'):
                    if is_snake(vname):
                        issues.append((lineno, 'local_snake_underscored', vname, stripped[:110]))
                elif is_snake(vname):
                    issues.append((lineno, 'local_snake_noprefix', vname, stripped[:110]))
                else:
                    issues.append((lineno, 'local_noprefix', vname, stripped[:110]))
            # fall through to lambda / match binding scan on same line
        else:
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
            # const
            mcx = re.match(r'^const\s+([A-Za-z_][A-Za-z0-9_]*)', stripped)
            if mcx:
                cname = mcx.group(1)
                if not re.match(r'^[A-Z][A-Z0-9_]*$', cname):
                    issues.append((lineno, 'const', cname, stripped[:110]))
                continue
            # enum decl
            me = re.match(r'^enum\s+([A-Za-z_][A-Za-z0-9_]*)\s*(\{.*)?$', stripped)
            if me:
                ename = me.group(1)
                if not (ename[0].isupper() and not is_snake(ename)):
                    issues.append((lineno, 'enum_name', ename, stripped[:110]))
                if me.group(2):
                    body = me.group(2)
                    body = body.split('{', 1)[1].rsplit('}', 1)[0]
                    for item in body.split(','):
                        item = item.strip()
                        if not item:
                            continue
                        iname = item.split('=')[0].strip()
                        if re.match(r'^[A-Za-z_][A-Za-z0-9_]*$', iname) and not re.match(r'^[A-Z][A-Z0-9_]*$', iname):
                            issues.append((lineno, 'enum_member', iname, stripped[:110]))
                else:
                    in_enum_indent = indent
                continue

        # lambda params anywhere on the line
        for lm in re.finditer(r'\bfunc\s*\(([^)]*)\)', stripped):
            scan_params(lm.group(1), lineno, stripped, issues, kind_hint='lambda_param')

        # match pattern bindings: var NAME inside pattern (skip whole-line var declarations)
        if not re.match(r'^(static\s+)?var\s', stripped_no_ann):
            for bm in re.finditer(r'\bvar\s+([A-Za-z_][A-Za-z0-9_]*)', stripped):
                bname = bm.group(1)
                if bname.startswith('_'):
                    if is_snake(bname):
                        issues.append((lineno, 'match_bind_snake', bname, stripped[:110]))
                elif is_snake(bname):
                    issues.append((lineno, 'match_bind_snake', bname, stripped[:110]))
                elif bname[0].isupper():
                    issues.append((lineno, 'match_bind_upper', bname, stripped[:110]))
    return issues

def main():
    roots = sys.argv[1:]
    verbose = os.environ.get('V') == '1'
    total, kinds, grand = {}, Counter(), 0
    for root in roots:
        if not os.path.exists(root):
            continue
        if os.path.isfile(root):
            files = [root]
        else:
            files = []
            for dirpath, dirs, fnames in os.walk(root):
                dirs[:] = [d for d in dirs if d not in ('__pycache__', '.godot')]
                for fn in sorted(fnames):
                    if fn.endswith('.gd'):
                        files.append(os.path.join(dirpath, fn))
        for p in files:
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
                print(f'  {ln:5d} [{k:26s}] {name:28s} | {code}')
    print(json.dumps({'total': grand, 'files': len(total), 'kinds': dict(kinds)}, ensure_ascii=False))

main()
