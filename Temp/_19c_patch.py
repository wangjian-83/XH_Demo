# -*- coding: utf-8 -*-
import io, os, re
ROOT = 'E:/GodotProject/WebGameGD/XunHuanGD/'
os.chdir(ROOT)
p = ROOT + 'Temp/_19c_rename.py'
s = io.open(p, encoding='utf-8').read()

# 1) 去掉 fix_key_case 后处理（会误伤 "Zzz" 这类展示值）
s = s.replace("    t2 = fix_key_case(t2)\n", "")
s = s.replace("    if t2 != t:\n", "    t2 = resolve_paths(t2)\n    if t2 != t:\n", 1)

# 2) 插入 res:// 路径解析器（存在候选才替换）
helper = '''
def resolve_paths(txt):
    def exact(rel):
        cur = '.'
        for part in rel.split('/'):
            try:
                e = os.listdir(cur)
            except OSError:
                return False
            if part not in e:
                return False
            cur = os.path.join(cur, part)
        return True
    def pascal_stem(b):
        return ''.join(pp[:1].upper() + pp[1:] for pp in b.split('_') if pp)
    def repl(m):
        full = m.group(1)
        rel = full[6:]
        if exact(rel):
            return m.group(0)
        parts = rel.split('/')
        stem = parts[-1]
        if '.' not in stem:
            return m.group(0)
        base, ext = stem.rsplit('.', 1)
        cand = '/'.join(parts[:-1] + [pascal_stem(base) + '.' + ext])
        if exact(cand):
            return '"res://' + cand + '"'
        return m.group(0)
    return re.sub(r'"(res://[^"]+)"', repl, txt)


'''
anchor = "def write(p, t):"
assert anchor in s
s = s.replace(anchor, helper + anchor)
io.open(p, 'w', encoding='utf-8').write(s)
print('patched C script')
