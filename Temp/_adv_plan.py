"""Adventure 块: 生成按可见性分级的成员映射。
判定:
  - 某成员名(跨全块)若在任意文件的代码里被点号访问(非本文件声明), 或存在同名多声明, 统一视为公共 -> Pascal
  - 否则私有 -> 小驼峰
输出:
  - member_map_by_file: {file: {old: new}}  (该文件成员, 按全局判定)
  - member_map_global: {old: new}  (用于点号后替换; 公共Pascal, 私有小驼峰—同名统一)
  - local_map_by_file: {file: {old: new}}  (参数/局部/循环, 仅本函数体)
"""
import re, sys, os, json
from collections import defaultdict

def strip_comments_str_keep_pos(text):
    out = list(text)
    i, n = 0, len(text)
    in_str = None
    while i < n:
        ch = text[i]
        if in_str:
            if ch == '\\' and i + 1 < n:
                out[i] = ' '; out[i+1] = ' '
                i += 2; continue
            if ch == in_str:
                in_str = None
                i += 1; continue
            if ch != '\n':
                out[i] = ' '
            i += 1
            continue
        if ch in '"\'':
            in_str = ch
            i += 1; continue
        if ch == '#':
            while i < n and text[i] != '\n':
                out[i] = ' '
                i += 1
            continue
        i += 1
    return ''.join(out)

def to_pascal(name):
    body = name[1:] if name.startswith('_') else name
    parts = [p for p in body.split('_') if p]
    if not parts:
        return name
    out = ''
    for p in parts:
        out += p[0].upper() + p[1:].lower() if p.isupper() else p[0].upper() + p[1:]
    return out

def to_camel(name):
    body = name[1:] if name.startswith('_') else name
    parts = [p for p in body.split('_') if p]
    if not parts:
        return name
    first = parts[0]
    first = first.lower() if first.isupper() else first[0].lower() + first[1:]
    out = first
    for p in parts[1:]:
        out += p[0].upper() + p[1:].lower() if p.isupper() else p[0].upper() + p[1:]
    return out

def to_local(name):
    body = name[1:] if name.startswith('_') else name
    c = to_camel(body)
    return c if c.startswith('_') else '_' + c

def split_params(s):
    parts, depth, cur, q = [], 0, '', None
    for ch in s:
        if q:
            cur += ch
            if ch == q:
                q = None
            continue
        if ch in '"\'':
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

def indent_of(line):
    return len(line) - len(line.lstrip(' \t'))

def analyze(path):
    with open(path, encoding='utf-8', errors='replace') as f:
        raw = f.read()
    masked = strip_comments_str_keep_pos(raw)
    lines = masked.split('\n')
    rawlines = raw.split('\n')
    members = []
    funcs = []
    in_func = None
    i, n = 0, len(lines)
    while i < n:
        code = lines[i]
        s = code.strip()
        lineno = i
        i += 1
        if not s:
            continue
        indent = indent_of(code)
        if in_func is not None and indent <= in_func['indent']:
            in_func['end'] = lineno
            funcs.append(in_func)
            in_func = None
        m = re.match(r'^(static\s+)?func\s+(\w+)\s*\((.*)$', s)
        if m:
            sig = m.group(3)
            j = i - 1
            while sig.count('(') + 1 > sig.count(')') and j + 1 < n:
                j += 1
                sig += ' ' + lines[j].strip()
            i = j + 1
            sig = sig.split('->')[0].split(')')[0]
            params = set()
            for p in split_params(sig):
                pn = p.strip().split(':')[0].split('=')[0].strip()
                if re.match(r'^[A-Za-z_][A-Za-z0-9_]*$', pn):
                    params.add(pn)
            in_func = {'indent': indent, 'params': params, 'locals': set(),
                       'forvars': set(), 'start': lineno, 'end': n}
            continue
        if in_func is not None:
            mv = re.match(r'^(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)\b', s)
            if mv:
                in_func['locals'].add(mv.group(1))
                continue
            mf = re.match(r'^for\s+(.+?)\s+in\s', s)
            if mf:
                for v in split_params(mf.group(1)):
                    vn = v.strip().split(':')[0].strip()
                    if re.match(r'^[A-Za-z_][A-Za-z0-9_]*$', vn):
                        in_func['forvars'].add(vn)
                continue
            continue
        mv = re.match(r'^(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)\b', s)
        if mv and rawlines[lineno][:1] not in (' ', '\t'):
            members.append(mv.group(1))
            continue
    if in_func is not None:
        in_func['end'] = n
        funcs.append(in_func)
    return members, funcs, masked

def main():
    # 协议字段: 被字符串反射读取(world.get("view_tier")), 改名会静默断链, 保留原名
    RESERVED = {'view_tier'}
    root = 'Assets/Scripts/Adventure'
    files = []
    for dp, dirs, fns in os.walk(root):
        dirs[:] = [d for d in dirs if d not in ('.godot','__pycache__')]
        for fn in sorted(fns):
            if fn.endswith('.gd'):
                files.append(os.path.join(dp, fn).replace('\\','/'))

    data = {}
    decl_by_name = defaultdict(set)   # name -> files
    for p in files:
        members, funcs, masked = analyze(p)
        data[p] = {'members': members, 'funcs': funcs, 'masked': masked}
        for m in members:
            if '_' in m.strip('_'):
                decl_by_name[m].add(p)

    # 判定公共: 该名字在"非声明文件"的代码里出现点号访问
    public = set()
    for name, decls in decl_by_name.items():
        dot = re.compile(r'\.' + re.escape(name) + r'\b')
        hit = False
        for p in files:
            if p in decls:
                continue
            if dot.search(data[p]['masked']):
                hit = True
                break
        if hit:
            public.add(name)

    global_map = {}
    for name in decl_by_name:
        if name in RESERVED:
            continue
        if name in public:
            global_map[name] = to_pascal(name)
        else:
            global_map[name] = to_camel(name)

    # 检查: 同名多声明且映射冲突(不会, 因为按名字统一)
    member_by_file = {}
    local_by_file = {}
    collisions = {}
    for p in files:
        mb = {}
        for m in data[p]['members']:
            if m in global_map:
                mb[m] = global_map[m]
        member_by_file[p] = mb
        lb = {}
        for f in data[p]['funcs']:
            scope = f['params'] | f['locals'] | f['forvars']
            for v in scope:
                # 局部/参数/循环: 必须 _ + 小驼峰. 无前缀小驼峰也算违规.
                if v.startswith('_') and '_' not in v.strip('_'):
                    continue  # 已是 _camel, 合规
                if v.startswith('_'):
                    new = to_local(v)
                elif '_' in v:
                    new = to_local(v)
                elif v[0].isupper():
                    new = to_local(v)
                else:
                    new = '_' + v  # 无前缀小驼峰 -> 加 _
                if new in scope and new != v:
                    collisions.setdefault(p, []).append(
                        {'func': f['start'], 'old': v, 'new': new})
                    continue
                lb[v] = new
        local_by_file[p] = lb

    out = {
        'collisions': collisions,
        'public_names': sorted(public),
        'global_member_map': global_map,
        'member_by_file': member_by_file,
        'local_by_file': local_by_file,
        'funcs_by_file': {p: [{'start': f['start'], 'end': f['end'],
                               'params': sorted(f['params']), 'locals': sorted(f['locals']),
                               'forvars': sorted(f['forvars'])} for f in data[p]['funcs']] for p in files},
    }
    print(json.dumps(out, ensure_ascii=False, indent=1))

if __name__ == '__main__':
    main()
