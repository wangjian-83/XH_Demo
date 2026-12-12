# -*- coding: utf-8 -*-
import os, re, collections

dirs_of_interest = ['Texture/world', 'Texture/units', 'Texture/tiles',
                    'Texture/bg', 'Texture/icons', 'Texture/ui', 'Texture/weather']
agg = collections.Counter()

for base, dirs, files in os.walk('Assets/Resources/Texture'):
    for fn in files:
        if fn.endswith('.import'):
            p = os.path.join(base, fn)
            t = open(p, encoding='utf-8').read()
            m = re.search(r'dest_files=\[(.*?)\]', t, re.S)
            if not m:
                continue
            size = 0
            for d in re.findall(r'"res://([^"]+)"', m.group(1)):
                if os.path.exists(d):
                    size += os.path.getsize(d)
            key = os.path.relpath(base, 'Assets/Resources').replace(os.sep, '/')
            agg[key] += size

print('=== 纹理：导入压缩后的实际进包体积 ===')
tot = 0
for k, v in agg.most_common():
    print('%7.2f MB  %s' % (v / 1048576, k))
    tot += v
print('%7.2f MB  合计' % (tot / 1048576))
