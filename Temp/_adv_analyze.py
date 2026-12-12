"""Adventure 块命名重置器（成员 + 参数 + 局部/循环变量）。
策略:
 1. 先收集本块所有成员名(按文件)、参数/局部/循环变量声明(按函数体)。
 2. 生成三类映射:
    - member: snake/underscore -> 私有小驼峰 (无 _ 前缀成员) / 去 _ 小驼峰 (有 _ 前缀)
    - param/local/for: snake 或大写开头 -> _ + 小驼峰
 3. 替换时:
    - 成员: 裸词 + 点号后(仅当点号前接收者为本块已知对象链或本文件 self 语义), 采用白名单集合: 本块全部成员名。
    - 参数/局部: 仅函数体内裸词(跳过点号后), 且不在字符串/注释内。
 4. 遮蔽处理: 若某函数的参数名与成员同名, 参数改 x 后 body 里裸词属于参数; 本工具按"参数优先"处理, 成员则用 self.x 形式(本工程已有 self. 惯例)。为安全, 遇到遮蔽就报出人工确认。
"""
import re, sys, os, json
from collections import defaultdict

ENGINE_KEEP = {
    'is_empty','is_valid','strip_edges','set_shader_parameter','randi_range','add_child',
    'has_method','get_ticks_usec','randf_range','distance_to','mouse_filter','begins_with',
    'get_height','set_point_solid','z_index','pivot_offset','is_connected','set_instance_shader_parameter',
    'has_point','flip_h','get_width','file_exists','queue_free','is_point_solid','position','size',
    'visible','modulate','self_modulate','texture','name','owner','scale','rotation','text',
    'value','pressed','disabled','visible_ratio','global_position','call','bind','connect',
}

def strip_comments_str_keep_pos(text):
    """把注释与字符串内容替换为空格(保留引号与长度), 返回等长文本与是否在字符串的掩码."""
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

def to_camel(name):
    leading = '_' if name.startswith('_') else ''
    body = name[1:] if name.startswith('_') else name
    parts = [p for p in body.split('_') if p]
    if not parts:
        return name
    first = parts[0]
    first = first.lower() if first.isupper() else first[0].lower() + first[1:]
    out = first
    for p in parts[1:]:
        out += p[0].upper() + p[1:].lower() if p.isupper() else p[0].upper() + p[1:]
    return leading + out

def to_private_member(name):
    """成员: 去 _ 前缀 -> 小驼峰; 保留无前缀的小驼峰."""
    body = name[1:] if name.startswith('_') else name
    c = to_camel(body)
    return c

def to_local(name):
    """局部/参数: _ + 小驼峰."""
    body = name[1:] if name.startswith('_') else name
    c = to_camel(body)
    if c.startswith('_'):
        return c
    return '_' + c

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

def collect(path):
    """返回 (members:set, funcs:[{params:set, locals:set, forvars:set, start,end}], shadow:list)"""
    with open(path, encoding='utf-8', errors='replace') as f:
        raw = f.read()
    masked = strip_comments_str_keep_pos(raw)
    lines = masked.split('\n')
    rawlines = raw.split('\n')
    members = set()
    funcs = []
    in_func = None
    enum_depth = None
    i = 0
    n = len(lines)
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
        if enum_depth is not None and indent <= enum_depth:
            enum_depth = None
        m = re.match(r'^(static\s+)?func\s+(\w+)\s*\((.*)$', s)
        if m:
            sig = m.group(3)
            # 多行签名
            j = i - 1
            while sig.count('(') > sig.count(')') and j + 1 < n:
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
        # 顶层: 成员
        mv = re.match(r'^(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)\b', s)
        if mv and rawlines[lineno][:1] not in (' ', '\t'):
            members.add(mv.group(1))
            continue
    if in_func is not None:
        in_func['end'] = n
        funcs.append(in_func)
    return members, funcs

def analyze_file(path):
    members, funcs = collect(path)
    mapping_member = {}
    mapping_local = {}
    shadow = []
    for f in funcs:
        scope_vars = f['params'] | f['locals'] | f['forvars']
        for v in scope_vars:
            if '_' in v.strip('_') or (v[0].isupper() and not v.startswith('_')):
                mapping_local[v] = to_local(v)
        for v in scope_vars:
            if v in members:
                shadow.append({'func_start': f['start'], 'name': v})
    for mname in members:
        if '_' in mname.strip('_'):
            mapping_member[mname] = to_private_member(mname)
        elif mname.startswith('_'):
            mapping_member[mname] = to_private_member(mname)
    return {
        'members': sorted(members),
        'funcs': [{'start': f['start'], 'end': f['end'],
                   'params': sorted(f['params']), 'locals': sorted(f['locals']),
                   'forvars': sorted(f['forvars'])} for f in funcs],
        'mapping_member': mapping_member,
        'mapping_local': mapping_local,
        'shadow': shadow,
    }

if __name__ == '__main__':
    root = sys.argv[1]
    out = {}
    for dp, dirs, fns in os.walk(root):
        dirs[:] = [d for d in dirs if d not in ('.godot','__pycache__')]
        for fn in sorted(fns):
            if not fn.endswith('.gd'):
                continue
            p = os.path.join(dp, fn).replace('\\','/')
            out[p] = analyze_file(p)
    print(json.dumps(out, ensure_ascii=False, indent=1))
