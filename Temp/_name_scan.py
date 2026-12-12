import re, sys, os, json

ENGINE_CALLBACKS = {
    '_ready','_process','_physics_process','_input','_unhandled_input','_gui_input',
    '_notification','_init','_static_init','_enter_tree','_exit_tree','_draw',
    '_to_string','_get','_set','_get_property_list','_notification'
}

def to_camel(name):
    """去掉内部下划线, 首字母小写驼峰. _foo_bar -> _fooBar"""
    leading = ''
    body = name
    if body.startswith('_'):
        leading = '_'
        body = body[1:]
    parts = [p for p in body.split('_') if p]
    if not parts:
        return name
    out = parts[0][0].lower() + parts[0][1:]
    for p in parts[1:]:
        out += p[0].upper() + p[1:]
    return leading + out

def split_params(s):
    """按顶层逗号切参数"""
    parts, depth, cur = [], 0, ''
    for ch in s:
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

def strip_strings(line):
    """把字符串字面量内容替换成空, 保留引号结构"""
    out = []
    i = 0
    n = len(line)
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

def scan_file(path):
    with open(path, 'r', encoding='utf-8', errors='replace') as f:
        lines = f.readlines()
    issues = []
    in_func = False
    func_indent = 0
    for idx, raw in enumerate(lines, 1):
        line = raw.rstrip('\n')
        code = strip_strings(line)
        stripped = code.strip()
        if not stripped:
            continue
        indent = len(code) - len(code.lstrip(' \t'))

        # 方法名
        m = re.match(r'^(static\s+)?func\s+([A-Za-z0-9_]+)\s*\((.*)\)', stripped)
        if m:
            fname = m.group(2)
            in_func = True
            func_indent = indent
            if fname not in ENGINE_CALLBACKS:
                if fname.startswith('_') or '_' in fname.strip('_') or (fname and fname[0].islower()):
                    issues.append({'line': idx, 'kind': 'method', 'name': fname, 'code': stripped[:100]})
            # 参数
            inner = m.group(3)
            for p in split_params(inner):
                p = p.strip()
                if not p or p == 'self':
                    continue
                pname = p.split(':')[0].split('=')[0].strip()
                if not re.match(r'^[A-Za-z_][A-Za-z0-9_]*$', pname):
                    continue
                if pname.startswith('_'):
                    body = pname[1:]
                    if '_' in body:  # 未使用参数但内部还有下划线 -> 仍是违规
                        issues.append({'line': idx, 'kind': 'param_unused_snake', 'name': pname, 'code': stripped[:100]})
                    continue
                if '_' in pname:
                    issues.append({'line': idx, 'kind': 'param', 'name': pname, 'code': stripped[:100]})
            continue

        # 成员字段 vs 局部变量
        mv = re.match(r'^(@export[^\s]*\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)\s*([:=].*)?$', stripped)
        if mv:
            vname = mv.group(2)
            if indent == 0:
                # 成员字段
                if vname.startswith('_'):
                    issues.append({'line': idx, 'kind': 'member_underscore', 'name': vname, 'code': stripped[:100]})
                elif '_' in vname:
                    issues.append({'line': idx, 'kind': 'member_snake', 'name': vname, 'code': stripped[:100]})
                elif vname[0].isupper():
                    pass
            else:
                # 局部变量
                if vname.startswith('_'):
                    body = vname[1:]
                    if '_' in body:
                        issues.append({'line': idx, 'kind': 'local', 'name': vname, 'code': stripped[:100]})
                elif '_' in vname:
                    issues.append({'line': idx, 'kind': 'local_noprefix_snake', 'name': vname, 'code': stripped[:100]})
            continue

        # for 循环变量
        mf = re.match(r'^for\s+([A-Za-z_][A-Za-z0-9_]*)\s+in\s', stripped)
        if mf:
            vname = mf.group(1)
            if vname.startswith('_') and '_' in vname[1:]:
                issues.append({'line': idx, 'kind': 'for_loop', 'name': vname, 'code': stripped[:100]})
            elif not vname.startswith('_') and '_' in vname:
                issues.append({'line': idx, 'kind': 'for_loop_noprefix', 'name': vname, 'code': stripped[:100]})
            continue

        # 常量
        mc = re.match(r'^const\s+([A-Za-z_][A-Za-z0-9_]*)', stripped)
        if mc:
            cname = mc.group(1)
            if not re.match(r'^[A-Z][A-Z0-9_]*$', cname):
                issues.append({'line': idx, 'kind': 'const', 'name': cname, 'code': stripped[:100]})
    return issues

def main():
    roots = sys.argv[1:]
    total = {}
    for root in roots:
        for dirpath, _, files in os.walk(root):
            for fn in sorted(files):
                if not fn.endswith('.gd'):
                    continue
                p = os.path.join(dirpath, fn)
                iss = scan_file(p)
                if iss:
                    total[p] = iss
    grand = 0
    for p, iss in sorted(total.items()):
        print(f'\n### {p}  ({len(iss)})')
        for i in iss:
            print(f"  {i['line']:5d} [{i['kind']:22s}] {i['name']:28s} | {i['code']}")
        grand += len(iss)
    print(f'\n=== 合计 {grand} 处, {len(total)} 文件 ===')

main()
