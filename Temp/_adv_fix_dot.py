"""修复 Adventure 跨文件点号断链: 把 .旧名 换成 .新名。
基于 _adv_broken_dot.py 的映射逻辑, 只替换点号后的成员名。
排除保留字段(view_tier)。
"""
import re, os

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

def members_of(path):
    with open(path, encoding='utf-8', errors='replace') as f:
        raw = f.read()
    masked = strip_comments_str_keep_pos(raw)
    names = set()
    for line, mline in zip(raw.split('\n'), masked.split('\n')):
        if line[:1] in (' ', '\t'):
            continue
        m = re.match(r'^(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?var\s+([A-Za-z_][A-Za-z0-9_]*)', mline.strip())
        if m:
            names.add(m.group(1))
    return names

RESERVED = {'view_tier'}

def build_map():
    pre_root = 'Temp/adv_pre_camel'
    cur_root = 'Assets/Scripts/Adventure'
    old_new = {}
    for dp, dirs, fns in os.walk(cur_root):
        dirs[:] = [d for d in dirs if d not in ('.godot','__pycache__')]
        for fn in fns:
            if not fn.endswith('.gd'):
                continue
            cur = os.path.join(dp, fn)
            rel = os.path.relpath(cur, cur_root)
            pre = os.path.join(pre_root, rel)
            if not os.path.exists(pre):
                continue
            old = members_of(pre)
            new = members_of(cur)
            gone = sorted(old - new)
            added = sorted(new - old)
            def norm(n):
                return n.replace('_', '').lower()
            used = set()
            for g in gone:
                gn = norm(g)
                for a in added:
                    if a in used:
                        continue
                    if norm(a) == gn:
                        old_new[g] = a
                        used.add(a)
                        break
    for r in RESERVED:
        old_new.pop(r, None)
    return old_new

def main(dry=False):
    old_new = build_map()
    print(f'mapped {len(old_new)} old->new')
    total = 0
    changed_files = []
    for dp, dirs, fns in os.walk('Assets/Scripts'):
        dirs[:] = [d for d in dirs if d not in ('.godot','__pycache__')]
        for fn in fns:
            if not fn.endswith('.gd'):
                continue
            p = os.path.join(dp, fn)
            with open(p, encoding='utf-8', errors='replace') as f:
                raw = f.read()
            masked = strip_comments_str_keep_pos(raw)
            n = len(raw)
            out = []
            pos = 0
            i = 0
            cnt = 0
            while i < n:
                ch = masked[i]
                if ch.isalpha() or ch == '_':
                    j = i
                    while j < n and (masked[j].isalnum() or masked[j] == '_'):
                        j += 1
                    word = masked[i:j]
                    # 前一个非空字符是否为点号
                    k = i - 1
                    while k >= 0 and masked[k] in ' \t':
                        k -= 1
                    after_dot = k >= 0 and masked[k] == '.'
                    if after_dot and word in old_new:
                        out.append(raw[pos:i])
                        out.append(old_new[word])
                        pos = j
                        cnt += 1
                    i = j
                    continue
                i += 1
            if cnt:
                out.append(raw[pos:])
                new_text = ''.join(out)
                if not dry:
                    with open(p, 'w', encoding='utf-8') as f:
                        f.write(new_text)
                changed_files.append((p, cnt))
                total += cnt
    for p, c in changed_files:
        print(f'{p}: {c}')
    print(f'=== total {total} dotted replacements, dry={dry} ===')

if __name__ == '__main__':
    main(dry=('--dry' in __import__('sys').argv))
