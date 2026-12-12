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

def check_var_name(name, is_member, lineno, stripped, out):
    if is_member:
        if name.startswith('_'):
            out.append((lineno, 'member_underscore', name, stripped[:110]))
        elif is_snake(name):
            out.append((lineno, 'member_snake', name, stripped[:110]))
    else:
        if name.startswith('_'):
            if is_snake(name):
                out.append((lineno, 'local_snake_underscored', name, stripped[:110]))
        elif is_snake(name):
            out.append((lineno, 'local_snake_noprefix', name, stripped[:110]))
        else:
            out.append((lineno, 'local_noprefix', name, stripped[:110]))

def check_for_var(name, lineno, stripped, out):
    if name.startswith('_'):
        if is_snake(name):
            out.append((lineno, 'for_snake_underscored', name, stripped[:110]))
    elif is_snake(name):
        out.append((lineno, 'for_snake_noprefix', name, stripped[:110]))
    else:
        out.append((lineno, 'for_noprefix', name, stripped[:110]))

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
    func_indent = None
    class_stack = []   # (indent, name) of inner class decls
    enum_stack = []    # indent of enum blocks
    while i < n:
        raw = lines[i].rstrip('\n')
        code = strip_strings(raw)
        stripped = code.strip()
        lineno = i + 1
        i += 1
        if not stripped or stripped.startswith('#'):
            continue
        indent = indent_of(code)

        while func_indent is not None and indent <= func_indent:
            func_indent = None
        while enum_stack and indent <= enum_stack[-1]:
            enum_stack.pop()
        while class_stack and indent <= class_stack[-1][0]:
            class_stack.pop()

        # enum members inside block enum
        if enum_stack:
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

        # inner class
        mic = re.match(r'^class\s+([A-Za-z_][A-Za-z0-9_]*)\b', stripped)
        if mic:
            iname = mic.group(1)
            if is_snake(iname) or iname[0].islower():
                issues.append((lineno, 'inner_class', iname, stripped[:110]))
            class_stack.append((indent, iname))
            continue

        # func decl
        m = re.match(r'^(static\s+)?func\s+([A-Za-z0-9_]+)\s*\((.*)$', stripped)
        if m:
            fname = m.group(2)
            params = m.group(3)
            while params.count('(') + 1 > params.count(')') and i < n:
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

        stripped_no_ann = strip_annotations(stripped)
        mv = re.match(r'^(static\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)\b', stripped_no_ann)
        if mv:
            vname = mv.group(2)
            is_member = func_indent is None and len(class_stack) == 0
            # inside inner class body but not in a func -> still a member
            if func_indent is None and class_stack:
                is_member = True
            check_var_name(vname, is_member, lineno, stripped, issues)
        else:
            mf = re.match(r'^for\s+(.+?)\s+in\s', stripped)
            if mf:
                for vname in split_params(mf.group(1)):
                    vname = vname.strip().split(':')[0].strip()
                    if re.match(r'^[A-Za-z_][A-Za-z0-9_]*$', vname):
                        check_for_var(vname, lineno, stripped, issues)
            mcx = re.match(r'^const\s+([A-Za-z_][A-Za-z0-9_]*)', stripped)
            if mcx:
                cname = mcx.group(1)
                if not re.match(r'^[A-Z][A-Z0-9_]*$', cname):
                    issues.append((lineno, 'const', cname, stripped[:110]))
                continue
            me = re.match(r'^enum\s*(?:([A-Za-z_][A-Za-z0-9_]*))?\s*(\{.*)?$', stripped)
            if me and stripped.startswith('enum'):
                ename = me.group(1)
                if ename and not (ename[0].isupper() and not is_snake(ename)):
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
                    enum_stack.append(indent)
                continue

        # lambda params
        for lm in re.finditer(r'\bfunc\s*\(([^)]*)\)', stripped):
            scan_params(lm.group(1), lineno, stripped, issues, kind_hint='lambda_param')

        # match bindings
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
