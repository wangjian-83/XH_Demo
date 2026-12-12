"""检测并修复: Adventure 块里被误加 `_` 前缀的"被使用参数"。
口径: 参数(含 lambda 参数/signal 参数) 不带 `_`; 只有"方法体内声明的临时变量"和"未使用参数"用 `_`.
判定: 参数 _x 在函数体内出现 -> 被使用 -> 改回 x (去掉 `_`).
      参数 _x 未出现 -> 未使用 -> 保留 _x.
修复时需处理:
 1. 新名 x 与同函数其它参数/局部变量冲突 -> 跳过并报告.
 2. 新名 x 与文件成员同名 -> 函数体内原本的裸 x(成员引用)会被参数遮蔽, 需改成 self.x.
"""
import re, os, sys, json

def strip_comments_str_keep_pos(text):
    out = list(text)
    i, n = 0, len(text)
    in_str = None
    BS = chr(92)
    NL = chr(10)
    while i < n:
        ch = text[i]
        if in_str:
            if ch == BS and i + 1 < n:
                out[i] = ' '; out[i+1] = ' '
                i += 2; continue
            if ch == in_str:
                in_str = None; i += 1; continue
            if ch != NL:
                out[i] = ' '
            i += 1; continue
        if ch in ('"', "'"):
            in_str = ch; i += 1; continue
        if ch == '#':
            while i < n and text[i] != NL:
                out[i] = ' '; i += 1
            continue
        i += 1
    return ''.join(out)

def split_params(s):
    parts, depth, cur, q = [], 0, '', None
    for ch in s:
        if q:
            cur += ch
            if ch == q:
                q = None
            continue
        if ch in ('"', "'"):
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

def to_camel_strip(name):
    body = name[1:] if name.startswith('_') else name
    if not body:
        return name
    return body[0].lower() + body[1:]

def analyze_file(path):
    raw = open(path, encoding='utf-8', errors='replace').read()
    mask = strip_comments_str_keep_pos(raw)
    mlines = mask.split(chr(10))
    rlines = raw.split(chr(10))
    n = len(mlines)
    # members
    members = set()
    for line in mlines:
        m = re.match(r'^(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?var\s+([A-Za-z][A-Za-z0-9_]*)\s*[:=]', line)
        if m:
            members.add(m.group(1))
    # funcs with ranges and params (sig may be multiline)
    funcs = []
    i = 0
    in_func = None
    while i < n:
        line = mlines[i]
        s = line.strip()
        if not s:
            i += 1; continue
        ind = len(line) - len(line.lstrip(' \t'))
        if in_func is not None and ind <= in_func['indent']:
            in_func['end'] = i - 1
            funcs.append(in_func)
            in_func = None
        m = re.match(r'^(static\s+)?func\s+(\w+)\s*\((.*)$', s)
        if m:
            sig = m.group(3)
            j = i
            while sig.count('(') + 1 > sig.count(')') and j + 1 < n:
                j += 1
                sig += ' ' + mlines[j].strip()
            sig = sig.split('->')[0].split(')')[0]
            params = []
            for p in split_params(sig):
                pn = p.strip().split(':')[0].split('=')[0].strip()
                if re.match(r'^[A-Za-z_][A-Za-z0-9_]*$', pn):
                    params.append(pn)
            in_func = {'indent': ind, 'params': params, 'start': i, 'end': n - 1,
                       'sig_end': j, 'name': m.group(2)}
            i = j + 1
            continue
        i += 1
    if in_func is not None:
        in_func['end'] = n - 1
        funcs.append(in_func)
    return raw, mask, mlines, rlines, members, funcs

def plan_file(path):
    raw, mask, mlines, rlines, members, funcs = analyze_file(path)
    edits = []  # (kind, data)
    for f in funcs:
        params = f['params']
        body_start = f['sig_end'] + 1
        body = mlines[body_start:f['end']+1]
        body_text = chr(10).join(body)
        used = set()
        for p in params:
            if re.search(r'(?<![A-Za-z0-9_])' + re.escape(p) + r'(?![A-Za-z0-9_])', body_text):
                used.add(p)
        # locals/forvars in body
        scope_others = set()
        for bl in body:
            mm = re.match(r'^\s+(?:static\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)', bl)
            if mm:
                scope_others.add(mm.group(1))
            mf = re.match(r'^\s*for\s+(.+?)\s+in\s', bl)
            if mf:
                for v in split_params(mf.group(1)):
                    vn = v.strip().split(':')[0].strip()
                    if re.match(r'^[A-Za-z_][A-Za-z0-9_]*$', vn):
                        scope_others.add(vn)
        for p in params:
            if not p.startswith('_') or p == '_':
                continue
            body_name = p[1:]
            if not body_name:
                continue
            if p not in used:
                continue  # 未使用 -> 保留 _
            new = to_camel_strip(p)
            if new in scope_others or new in (set(params) - {p}) or (new in params and new != p):
                edits.append(('collision', {'file': path, 'func': f['name'], 'line': f['start']+1,
                                            'param': p, 'new': new}))
                continue
            shadowMember = new in members
            edits.append(('rename_param', {'file': path, 'func': f['name'], 'line': f['start']+1,
                                           'sig_end': f['sig_end'], 'body_start': body_start,
                                           'body_end': f['end'], 'param': p, 'new': new,
                                           'shadowMember': shadowMember}))
    return raw, mask, mlines, rlines, members, funcs, edits

def main(dry=True):
    report = {'rename': 0, 'collision': 0, 'shadowMember': 0, 'details': []}
    for dp, dirs, fns in os.walk('Assets/Scripts/Adventure'):
        dirs[:] = [d for d in dirs if d not in ('.godot', '__pycache__')]
        for fn in sorted(fns):
            if not fn.endswith('.gd'):
                continue
            path = os.path.join(dp, fn)
            raw, mask, mlines, rlines, members, funcs, edits = plan_file(path)
            if not edits:
                continue
            # apply per-file: we operate on raw lines using token-level replacement
            new_raw_lines = list(rlines)
            for kind, d in edits:
                if kind == 'collision':
                    report['collision'] += 1
                    report['details'].append(d)
                    continue
                p, new = d['param'], d['new']
                report['rename'] += 1
                if d['shadowMember']:
                    report['shadowMember'] += 1
                # 1) signature + body: replace _p -> new
                for li in range(d['line']-1, d['body_end']+1):
                    line = new_raw_lines[li]
                    if re.search(r'(?<![A-Za-z0-9_])' + re.escape(p) + r'(?![A-Za-z0-9_])', line):
                        new_raw_lines[li] = re.sub(
                            r'(?<![A-Za-z0-9_])' + re.escape(p) + r'(?![A-Za-z0-9_])', new, line)
                # 2) shadow member: body 里原本裸 new(成员引用) 改为 self.new
                if d['shadowMember']:
                    for li in range(d['body_start'], d['body_end']+1):
                        line = new_raw_lines[li]
                        # 只改"裸 new 且前面不是点号/self."的引用
                        def repl(mo):
                            pre = line[:mo.start()]
                            if re.search(r'\.\s*$', pre):
                                return mo.group(0)
                            return 'self.' + new
                        new_line = re.sub(r'(?<![A-Za-z0-9_.])' + re.escape(new) + r'(?![A-Za-z0-9_])', repl, line)
                        new_raw_lines[li] = new_line
            if not dry:
                open(path, 'w', encoding='utf-8').write(chr(10).join(new_raw_lines))
    print(json.dumps(report, ensure_ascii=False, indent=1)[:4000])
    print('dry=', dry)

if __name__ == '__main__':
    main(dry=('--dry' in sys.argv))
