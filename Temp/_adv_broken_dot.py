"""检测: Adventure 块内, 成员声明已是新名, 但外部文件仍用旧名点号访问 (或反之)。
思路:
 - 收集每文件当前成员声明 (旧名集合 = 来自 adv 改名前的名字; 用备份副本对比)
 - 实际做法: 对比 Temp/adv_pre_camel 备份与当前文件, 找出每个文件成员名的新旧对应
 - 然后扫当前全库代码, 找出"点号后旧名"的残留
"""
import re, os, sys, json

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

def main():
    pre_root = 'Temp/adv_pre_camel'
    cur_root = 'Assets/Scripts/Adventure'
    # 建立 旧名->新名 映射 (按文件成员集差异配对, 用命名相似度)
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
            # 找消失的旧名与新增的新名
            gone = sorted(old - new)
            added = sorted(new - old)
            # 按命名规则推: snake -> camel/pascal 匹配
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
    # 扫描全库 (正式脚本), 找点号后旧名
    print(f'old->new mapped: {len(old_new)}')
    hits = []
    for dp, dirs, fns in os.walk('Assets/Scripts'):
        dirs[:] = [d for d in dirs if d not in ('.godot','__pycache__')]
        for fn in fns:
            if not fn.endswith('.gd'):
                continue
            p = os.path.join(dp, fn)
            raw = open(p, encoding='utf-8', errors='replace').read()
            masked = strip_comments_str_keep_pos(raw)
            for old, new in old_new.items():
                for m in re.finditer(r'\.' + re.escape(old) + r'\b', masked):
                    hits.append((p, old, new))
    print(f'dotted leftover hits: {len(hits)}')
    from collections import Counter
    c = Counter((h[1], h[2]) for h in hits)
    for (o, n), cnt in c.most_common(50):
        print(f'  .{o} -> should be .{n} : {cnt}')
    files = Counter(h[0] for h in hits)
    print('\nfiles:')
    for f, cnt in files.most_common(30):
        print(f'  {f}: {cnt}')

main()
