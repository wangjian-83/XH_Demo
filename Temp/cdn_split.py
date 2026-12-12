# -*- coding: utf-8 -*-
"""测算把各类资源移出主包后，main.br 能实际减多少（brotli 逐文件估算）。"""
import os
import re
import brotli
import collections

CATS = [
    ('纹理 Texture', 'Assets/Resources/Texture'),
    ('音频 Audio', 'Assets/Resources/Audio'),
    ('地图 MapData', 'Assets/Resources/MapData'),
    ('脚本 Scripts', 'Assets/Scripts'),
    ('配置 Config', 'Assets/Config'),
    ('UI Resources', 'Assets/Resources/UI'),
    ('Shader', 'Assets/Resources/Shader'),
]

def imported_files(root):
    out = []
    for base, dirs, files in os.walk(root):
        for fn in files:
            if fn.endswith('.import'):
                p = os.path.join(base, fn)
                t = open(p, encoding='utf-8').read()
                m = re.search(r'dest_files=\[(.*?)\]', t, re.S)
                if m:
                    for d in re.findall(r'"res://([^"]+)"', m.group(1)):
                        if os.path.exists(d):
                            out.append(d)
    return out

print('%-16s %10s %10s' % ('类别', '原始MB', 'brotliMB'))
print('-' * 40)
tot_raw = tot_br = 0
details = {}
for name, root in CATS:
    if not os.path.isdir(root):
        continue
    files = imported_files(root)
    raw = br = 0
    for f in files:
        if f.endswith('.import'):
            continue
        d = open(f, 'rb').read()
        raw += len(d)
        br += len(brotli.compress(d, quality=11))
    # 无 .import 的裸文件
    for base, dirs, fs in os.walk(root):
        for fn in fs:
            if fn.endswith('.import'):
                continue
            p = os.path.join(base, fn)
            if os.path.exists(p + '.import'):
                continue
            if fn.endswith(('.bak', '.md', '.log')) or '.bak_' in fn:
                continue
            d = open(p, 'rb').read()
            raw += len(d)
            br += len(brotli.compress(d, quality=11))
    details[name] = (raw, br)
    tot_raw += raw
    tot_br += br
    print('%-16s %10.2f %10.2f' % (name, raw / 1048576, br / 1048576))
print('-' * 40)
print('%-16s %10.2f %10.2f' % ('合计', tot_raw / 1048576, tot_br / 1048576))

pack = 19272910
print('\n当前包 %.2f MB' % (pack / 1048576))
for name in ['纹理 Texture', '音频 Audio', '地图 MapData']:
    if name in details:
        br = details[name][1]
        print('  移出 %-14s -> 包体 %.2f MB' % (name.split()[0], (pack - br) / 1048576))
move_all = sum(details[n][1] for n in ['纹理 Texture', '音频 Audio', '地图 MapData'] if n in details)
print('  三者全移出            -> 包体 %.2f MB' % ((pack - move_all) / 1048576))
