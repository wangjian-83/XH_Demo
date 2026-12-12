# -*- coding: utf-8 -*-
# 块 19C：Temp 对照基线目录（_*_orig / adv_pre_camel / _adv3_out / _cmt_dry）
import io, os, re, sys, time, json, glob

ROOT = 'E:/GodotProject/WebGameGD/XunHuanGD/'
os.chdir(ROOT)
src = io.open(ROOT + 'Temp/_19_tools_rename.py', encoding='utf-8').read()

roots = ['Temp/_adv2_orig', 'Temp/_adv3_orig', 'Temp/_adv3_out', 'Temp/_ai8_orig',
         'Temp/_battle10_orig', 'Temp/_clock6_orig', 'Temp/_cmt_dry', 'Temp/_craft3_orig',
         'Temp/_de_orig', 'Temp/_meta7_orig', 'Temp/_pool4_orig', 'Temp/_util5_orig',
         'Temp/_16k_orig', 'Temp/_16l_orig', 'Temp/adv_pre_camel']
files = []
for r in roots:
    for dp, dirs, fs in os.walk(r):
        for f in fs:
            if f.endswith('.gd'):
                files.append(os.path.join(dp, f).replace(chr(92), '/'))
files.sort()

a = src.index('FILES = ')
b = src.index('SPECIAL = ')
src = src[:a] + 'FILES = %r\n\n' % files + src[b:]

# 适配：apply 段改为同目录就地改名（不写 tests/），同步 .uid 与同名 .tscn
old_apply = src[src.index('apply = \'--apply\' in sys.argv'):]
new_apply = '''apply = '--apply' in sys.argv
for f in FILES:
    p = ROOT + f
    d = os.path.dirname(p)
    old_stem = os.path.basename(f)[:-3]
    new = new_stem(old_stem)
    t = read(p)
    t2 = process(t)
    for _a, _b in ART.items():
        t2 = t2.replace(_a, _b)
    t2 = fix_key_case(t2)
    print('%-48s -> %-32s %s' % (f, new, 'changed' if (t2 != t or new != old_stem) else 'UNCHANGED'))
    if apply:
        write(p, t2)
        if new != old_stem:
            os.replace(p, os.path.join(d, new + '.gd'))
            if os.path.exists(p + '.uid'):
                os.replace(p + '.uid', os.path.join(d, new + '.gd.uid'))
            scen = p[:-3] + '.tscn'
            if os.path.exists(scen):
                st = read(scen).replace(old_stem + '.gd', new + '.gd')
                write(scen, st)
                os.replace(scen, os.path.join(d, new + '.tscn'))
print('applied' if apply else 'dry-run')
'''
src = src.replace(old_apply, new_apply)
io.open(ROOT + 'Temp/_19c_rename.py', 'w', encoding='utf-8').write(src)
print('built C files', len(files))
