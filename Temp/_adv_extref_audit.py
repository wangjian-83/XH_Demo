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

def collect_members(path):
    members = []
    with open(path, encoding='utf-8', errors='replace') as f:
        lines = f.readlines()
    in_func = False
    func_indent = 0
    i, n = 0, len(lines)
    while i < n:
        raw = lines[i].rstrip('\n')
        code = strip_comments_str(raw)
        s = code.strip()
        lineno = i + 1
        i += 1
        if not s:
            continue
        indent = len(code) - len(code.lstrip(' \t'))
        if re.match(r'^(static\s+)?func\s', s):
            in_func = True
            func_indent = indent
            continue
        if in_func and indent <= func_indent:
            in_func = False
        if in_func:
            continue
        m = re.match(r'^((?:@\w+(?:\([^)]*\))?\s+)*)(static\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)\b', s)
        if m and raw[:1] not in (' ', '\t'):
            members.append((lineno, m.group(3)))
    return members

def main(root, ref_root):
    root = root.replace('\\', '/')
    # 1) 收集所有文件的成员声明 (全库, 用于判重名)
    all_files = []
    for dp, dirs, fns in os.walk(ref_root):
        dirs[:] = [d for d in dirs if d not in ('.godot','__pycache__','tests','tools','Addons','Temp')]
        for fn in fns:
            if fn.endswith('.gd'):
                all_files.append(os.path.join(dp, fn).replace('\\', '/'))
    decl_by_name = defaultdict(list)  # name -> [(file,line)]
    for p in all_files:
        for ln, name in collect_members(p):
            decl_by_name[name].append((p, ln))

    # 2) 统计每个 snake 成员名的外部点号引用
    target_members = {}
    for p in all_files:
        if not p.startswith(root):
            continue
        for ln, name in collect_members(p):
            if '_' in name.strip('_') or name.startswith('_'):
                target_members.setdefault(name, set()).add(p)

    # 预编译全部代码(掩字符串)便于 grep
    code_by_file = {}
    for p in all_files:
        with open(p, encoding='utf-8', errors='replace') as f:
            code_by_file[p] = strip_comments_str(f.read())

    out = {}
    for name, decl_files in sorted(target_members.items()):
        dot = re.compile(r'\.' + re.escape(name) + r'\b')
        ext = defaultdict(int)
        for p, code in code_by_file.items():
            if p in decl_files:
                continue
            c = len(dot.findall(code))
            if c:
                ext[p] = c
        out[name] = {
            'decl_files': sorted(os.path.relpath(f, root) for f in decl_files),
            'decl_count': len(decl_by_name.get(name, [])),
            'ext_refs': dict(sorted(ext.items(), key=lambda kv: -kv[1])),
            'ext_total': sum(ext.values()),
        }
    # 汇总
    summary = {
        'members': len(out),
        'with_ext_refs': sum(1 for v in out.values() if v['ext_total'] > 0),
        'multi_decl_names': {k: v['decl_count'] for k, v in out.items() if v['decl_count'] > 1},
    }
    print(json.dumps({'summary': summary, 'detail': out}, ensure_ascii=False, indent=1))

main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else 'Assets/Scripts')
