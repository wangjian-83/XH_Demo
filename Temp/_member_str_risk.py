import re, sys, os, json
from collections import defaultdict

# 收集成员字段名 (indent 0 或 class 内), 以及所有字符串字面量中的键
def strip_comments(text):
    out, i, n = [], 0, len(text)
    in_str = None
    while i < n:
        ch = text[i]
        if in_str:
            out.append(ch)
            if ch == '\\' and i+1 < n:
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
    for idx, raw in enumerate(lines):
        code = strip_comments(raw).strip()
        if not code:
            continue
        m = re.match(r'^(?:static\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)\b', re.sub(r'^(@\w+(\([^)]*\))?\s*)+', '', code))
        if not m:
            continue
        # 成员 = 该行在文件顶层缩进(0)或紧跟在 class 声明后; 简单判定: 原始行不以 tab/空格开头
        if raw[:1] not in (' ', '\t'):
            members.append((idx+1, m.group(1)))
    return members

def collect_string_keys(path):
    keys = set()
    with open(path, encoding='utf-8', errors='replace') as f:
        text = f.read()
    for sm in re.finditer(r'"([^"\n]*)"|\'([^\'\n]*)\'', text):
        val = sm.group(1) if sm.group(1) is not None else sm.group(2)
        keys.add(val)
    return keys

def main(root):
    gd_files = []
    for dp, dirs, fns in os.walk(root):
        dirs[:] = [d for d in dirs if d not in ('.godot','__pycache__')]
        for fn in fns:
            if fn.endswith('.gd'):
                gd_files.append(os.path.join(dp, fn))
    # 全库字符串集合 (排除自身文件以判外部反射)
    str_by_file = {p: collect_string_keys(p) for p in gd_files}
    # 所有字符串的并集
    all_strings = set()
    for s in str_by_file.values():
        all_strings |= s
    report = []
    for p in gd_files:
        mem = collect_members(p)
        for lineno, name in mem:
            if '_' not in name.strip('_'):
                continue  # 只关心 snake 成员
            # 该成员名是否被任何文件(含自身)作为字符串键使用
            ref_self = name in str_by_file[p]
            ref_other = any(name in s for q, s in str_by_file.items() if q != p)
            if ref_self or ref_other:
                report.append({'file': p, 'line': lineno, 'name': name,
                               'self_str': ref_self, 'other_str': ref_other})
    print(json.dumps({'total': len(report), 'items': report}, ensure_ascii=False, indent=1))

main(sys.argv[1] if len(sys.argv) > 1 else 'Assets/Scripts')
