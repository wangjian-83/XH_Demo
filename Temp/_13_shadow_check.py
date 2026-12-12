import io, re, glob

# 检测：函数体内声明了 var _x，但同函数体里还有裸 x 引用（x 不是参数/成员/其他声明）
for p in glob.glob('Assets/Scripts/Audio/*.gd'):
    lines = io.open(p, encoding='utf-8').read().split('\n')
    # 按 func 切块
    starts = [i for i, l in enumerate(lines) if re.match(r'^\s*(static\s+)?func\s+', l)]
    starts.append(len(lines))
    issues = []
    for si in range(len(starts) - 1):
        block = lines[starts[si]:starts[si+1]]
        func_line = block[0]
        params = set(re.findall(r'\b([a-z_][A-Za-z0-9_]*)\s*:', func_line))
        declared = set(re.findall(r'\bvar\s+_([a-z][A-Za-z0-9]*)\b', '\n'.join(block)))
        for name in declared:
            if name in params:
                continue
            # 裸 name 引用（前面不是 _ 或 . 或字母数字）
            for li, l in enumerate(block):
                for m in re.finditer(r'(?<![\w._])' + re.escape(name) + r'\b', l):
                    issues.append((starts[si] + li + 1, name, l.strip()[:80]))
    if issues:
        print("===", p)
        for ln, name, src in issues[:40]:
            print("  %4d  %-16s | %s" % (ln, name, src))
