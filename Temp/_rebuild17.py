import glob, os, time

doc_path = 'C:/Users/Admin/Desktop/项目模块拆分_2026-12-04.md'
t = open(doc_path, encoding='utf-8').read()

# 统计
paths = sorted(glob.glob('tools/**/*.gd', recursive=True))
lines = {p.replace(os.sep, '/'): sum(1 for _ in open(p, encoding='utf-8', errors='ignore')) for p in paths}
dirs = {}
for p, n in lines.items():
    d = os.path.dirname(p)
    dirs.setdefault(d, []).append((p, n))
live = dirs.pop('tools', [])
order_dirs = sorted(dirs)

blocks = []
letters = 'ABCDEFGHIJ'
i = 0
for d in order_dirs:
    fs = sorted(dirs[d])
    name = d.split('/')[-1].replace('backup_', '')
    blocks.append(('17' + letters[i], '快照 %s' % name, fs))
    i += 1
blocks.append(('17' + letters[i], '现役工具脚本', sorted(live)))

sec17 = []
sec17.append('## 五、块 17 tools · 施工拆分\n')
sec17.append('> 块 17 按 17A→17J 顺序执行：每个历史快照目录一块（登记当时的真实脚本，同样按命名口径处理，'
             '不再保留“冻结”例外），最后一块是现役工具。共 %d 个 `.gd`、%d 行。\n'
             % (len(paths), sum(lines.values())))
for tag, name, fs in blocks:
    ln = sum(n for _, n in fs)
    fl = '、'.join('`%s`' % p for p, _ in fs)
    sec17.append('- **%s %s（%d 文件 / %d 行）**：%s。状态：**待施工**。' % (tag, name, len(fs), ln, fl))
sec17.append('')

new17 = '\n'.join(sec17)

start = t.index('## 五、块 17 tools · 施工拆分')
end = t.index('## 六、块 18 tests · 施工拆分')
t = t[:start] + new17 + t[end:]

# 18 前言去冻结
t = t.replace('tests 当前按约束冻结，本拆分是解冻后的施工顺序；解冻前任何探针/测试不改。',
              '收口阶段已解冻：探针/测试本身也按本块顺序做命名重置（不再只做被迫同步）。')

for _ in range(6):
    try:
        open(doc_path, 'w', encoding='utf-8', newline='').write(t)
        break
    except OSError:
        time.sleep(0.4)
print('17 rebuilt:', [(b[0], len(b[2]), sum(n for _, n in b[2])) for b in blocks])
