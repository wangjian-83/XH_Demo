import re, sys, os

ENGINE_CALLBACKS = {
    '_ready','_process','_physics_process','_input','_unhandled_input','_gui_input',
    '_notification','_init','_static_init','_enter_tree','_exit_tree','_draw',
    '_to_string','_get','_set','_get_property_list'
}

def to_camel(name):
    leading = ''
    body = name
    if body.startswith('_'):
        leading = '_'
        body = body[1:]
    parts = [p for p in body.split('_') if p]
    if not parts:
        return name
    first = parts[0]
    first = first.lower() if first.isupper() else first[0].lower() + first[1:]
    out = first
    for p in parts[1:]:
        out += p[0].upper() + p[1:].lower() if p.isupper() else p[0].upper() + p[1:]
    return leading + out

def split_params(s):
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

def mask_strings(text):
    """把字符串字面量内容替换为占位, 返回 (masked, spans)"""
    chars = list(text)
    spans = []
    i = 0
    n = len(text)
    while i < n:
        ch = text[i]
        if ch in '"\'':
            q = ch
            start = i
            i += 1
            while i < n:
                if text[i] == '\\' and i + 1 < n:
                    i += 2
                    continue
                if text[i] == q:
                    i += 1
                    break
                i += 1
            spans.append((start, i))
            for j in range(start, i):
                if chars[j] != '\n':
                    chars[j] = '\x00'
            continue
        # 注释
        if ch == '#':
            start = i
            while i < n and text[i] != '\n':
                i += 1
            spans.append((start, i))
            for j in range(start, i):
                chars[j] = '\x00'
            continue
        i += 1
    return ''.join(chars), spans

def collect_decls(path):
    """收集本文件需要改名的标识符: {old: new}"""
    with open(path, 'r', encoding='utf-8') as f:
        text = f.read()
    masked, _ = mask_strings(text)
    lines = masked.split('\n')
    mapping = {}
    for line in lines:
        stripped = line.strip()
        if not stripped:
            continue
        indent = len(line) - len(line.lstrip(' \t'))

        m = re.match(r'^(static\s+)?func\s+([A-Za-z0-9_]+)\s*\((.*)\)', stripped)
        if m:
            fname = m.group(2)
            if fname not in ENGINE_CALLBACKS and ('_' in fname.strip('_') or fname[0].islower() or fname.startswith('_')):
                if fname.startswith('_') and '_' not in fname[1:]:
                    pass  # 纯下划线前缀私有方法保持? 规则: 私有方法小驼峰, 不带下划线
                mapping[fname] = to_camel(fname)
            for p in split_params(m.group(3)):
                p = p.strip()
                if not p or p == 'self':
                    continue
                pname = p.split(':')[0].split('=')[0].strip()
                if not re.match(r'^[A-Za-z_][A-Za-z0-9_]*$', pname):
                    continue
                if pname in ('self',):
                    continue
                if '_' in pname.strip('_') or (pname.startswith('_') and '_' in pname[1:]):
                    mapping[pname] = to_camel(pname)
            continue

        mv = re.match(r'^(@export[^\s]*\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)\s*([:=].*)?$', stripped)
        if mv:
            vname = mv.group(2)
            if indent == 0:
                if vname.startswith('_') or '_' in vname:
                    mapping[vname] = to_camel(vname) if vname.startswith('_') else to_camel(vname)
            else:
                if vname.startswith('_') and '_' in vname[1:]:
                    mapping[vname] = to_camel(vname)
                elif not vname.startswith('_') and '_' in vname:
                    mapping[vname] = '_' + to_camel(vname)
            continue

        mf = re.match(r'^for\s+([A-Za-z_][A-Za-z0-9_]*)\s+in\s', stripped)
        if mf:
            vname = mf.group(1)
            if vname.startswith('_') and '_' in vname[1:]:
                mapping[vname] = to_camel(vname)
            elif not vname.startswith('_') and '_' in vname:
                mapping[vname] = '_' + to_camel(vname)
            continue
    return mapping

def apply_replacement(text, mapping):
    masked, spans = mask_strings(text)
    out = []
    i = 0
    n = len(masked)
    count = 0
    while i < n:
        # 跳过字符串/注释区
        span_end = None
        for (s, e) in spans:
            if s <= i < e:
                span_end = e
                break
        if span_end is not None:
            out.append(text[i:span_end])
            i = span_end
            continue
        ch = masked[i]
        if ch.isalpha() or ch == '_':
            j = i
            while j < n and (masked[j].isalnum() or masked[j] == '_'):
                j += 1
            word = text[i:j]
            # 不替换点号后的成员(跨类成员名保持, 由调用方另行处理)
            prev = ''
            k = i - 1
            while k >= 0 and masked[k] in ' \t':
                k -= 1
            if k >= 0:
                prev = masked[k]
            if word in mapping and prev != '.':
                out.append(mapping[word])
                count += 1
            else:
                out.append(word)
            i = j
            continue
        out.append(ch)
        i += 1
    return ''.join(out), count

def process(path, dry=False):
    mapping = collect_decls(path)
    if not mapping:
        return 0, {}
    with open(path, 'r', encoding='utf-8') as f:
        text = f.read()
    new_text, cnt = apply_replacement(text, mapping)
    if not dry and cnt:
        with open(path, 'w', encoding='utf-8') as f:
            f.write(new_text)
    return cnt, mapping

if __name__ == '__main__':
    dry = '--dry' in sys.argv
    paths = [a for a in sys.argv[1:] if not a.startswith('--')]
    total = 0
    for p in paths:
        cnt, mp = process(p, dry)
        if cnt or mp:
            print(f'{p}: {cnt} 替换, {len(mp)} 标识符')
            for k, v in sorted(mp.items()):
                print(f'    {k} -> {v}')
            total += cnt
    print(f'=== 合计 {total} 处替换 ===')
