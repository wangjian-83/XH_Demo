# -*- coding: utf-8 -*-
import io, os
BS = chr(92)
all_gd = []
for root, dirs, fs in os.walk('Temp'):
    for f in fs:
        if f.endswith('.gd'):
            all_gd.append(os.path.join(root, f).replace(BS, '/'))
def stats(files):
    n = 0; lines = 0
    for f in files:
        n += 1
        try:
            lines += sum(1 for _ in io.open(f, encoding='utf-8', errors='ignore'))
        except OSError:
            pass
    return n, lines
def group(pred):
    return stats([f for f in all_gd if pred(f)])
groups = {
 '顶层 Temp/*.gd': lambda f: f.count('/') == 1,
 '_orig 基线': lambda f: '_orig/' in f,
 'adv_pre_camel': lambda f: '/adv_pre_camel/' in f,
 'tt_probe ttsdk': lambda f: '/tt_probe/' in f,
 'pkg 发布包': lambda f: '/pkg/' in f,
 '其它': lambda f: not (f.count('/') == 1 or '_orig/' in f or '/adv_pre_camel/' in f or '/tt_probe/' in f or '/pkg/' in f),
}
for k, p in groups.items():
    n, l = group(p)
    print('%-16s %3d 文件 %6d 行' % (k, n, l))
print('TOTAL', len(all_gd))
others = [f for f in all_gd if not (f.count('/') == 1 or '_orig/' in f or '/adv_pre_camel/' in f or '/tt_probe/' in f or '/pkg/' in f)]
for f in others[:40]:
    print('OTHER', f)
