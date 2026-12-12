import io, re, glob

# 正确做法：逐函数把局部变量（var 声明，排除参数/成员）与同函数体所有裸引用统一加 _ 前缀
for p in glob.glob('Assets/Scripts/Audio/*.gd'):
    lines = io.open(p, encoding='utf-8').read().split('\n')
    starts = [i for i, l in enumerate(lines) if re.match(r'^\s*(static\s+)?func\s+', l)]
    starts.append(len(lines))
    changed = False
    for si in range(len(starts) - 1):
        a, b = starts[si], starts[si+1]
        block = lines[a:b]
        func_line = block[0]
        params = set(re.findall(r'\b([a-z_][A-Za-z0-9_]*)\s*:', func_line))
        # 本函数的局部声明（var name，name 不以 _ 开头且不是参数）
        locals_ = set()
        for l in block:
            m = re.search(r'\bvar\s+([a-z][A-Za-z0-9]*)\b', l)
            if m and m.group(1) not in params:
                locals_.add(m.group(1))
        if not locals_:
            continue
        # 统一替换：声明与函数体内裸引用都加 _
        for name in locals_:
            pat = re.compile(r'(?<![\w.])' + re.escape(name) + r'\b')
            for li in range(len(block)):
                nb = pat.sub('_' + name, block[li])
                if nb != block[li]:
                    block[li] = nb
                    changed = True
        lines[a:b] = block
    if changed:
        io.open(p, 'w', encoding='utf-8').write('\n'.join(lines))
        print('fixed', p)
