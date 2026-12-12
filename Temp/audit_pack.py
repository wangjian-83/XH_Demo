# -*- coding: utf-8 -*-
import os, re, collections

EXCL_DIRS = {'tests', 'docs', 'tools', 'Temp', '循环', '.workbuddy',
             'NVIDIA Corporation', 'ttsdk.editor', '.godot', '__pycache__'}

agg = collections.Counter()
tot = 0
nfiles = 0
seen_dest = set()

for base, dirs, files in os.walk('.'):
    dirs[:] = [d for d in dirs if d not in EXCL_DIRS and not d.startswith('.')]
    for fn in files:
        if fn.endswith(('.bak', '.md', '.log', '.import')) or '.bak_' in fn:
            continue
        p = os.path.join(base, fn)
        rel = os.path.relpath(p, '.').replace(os.sep, '/')
        if not rel.startswith('Assets/'):
            continue
        size = None
        imp = p + '.import'
        if os.path.exists(imp):
            t = open(imp, encoding='utf-8').read()
            m = re.search(r'dest_files=\[(.*?)\]', t, re.S)
            if m:
                size = 0
                for d in re.findall(r'"res://([^"]+)"', m.group(1)):
                    if d in seen_dest:
                        size = None
                        break
                    if os.path.exists(d):
                        seen_dest.add(d)
                        size += os.path.getsize(d)
        if size is None:
            size = os.path.getsize(p)
        parts = rel.split('/')
        key = '/'.join(parts[:3]) if len(parts) > 3 else '/'.join(parts[:-1])
        agg[key] += size
        tot += size
        nfiles += 1

print('=== 导出资源清单（不含引擎）===')
for k, v in agg.most_common(16):
    print('%7.2f MB  %s' % (v / 1048576, k))
print('\n资源合计 %.2f MB | 文件 %d' % (tot / 1048576, nfiles))
print('引擎: wasm 6.19 + js 0.27 + launcher 0.05 = 6.51 MB')
print('pck:  main.br 11.87 MB (解压后 14.36 MB)')
