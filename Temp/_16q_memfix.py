import time

p = 'C:/Users/Admin/.qoder/projects/E--GodotProject-WebGameGD-XunHuanGD/memory/project-naming-reset-campaign.md'
t = open(p, encoding='utf-8').read()

marker = '**（export_config→ExportConfig、'
idx = t.find(marker)
assert idx != -1, 'orphan marker missing'
end_marker = '下一步 16N（ttsdk 运行时核心 15 文件）。'
end = t.find(end_marker, idx)
assert end != -1, 'end marker missing'
tail = t[idx:end + len(end_marker)]
# 去掉孤儿段（连同前面的空格）
t = t[:idx] + t[idx + len(tail):]
tail_clean = tail[len('**（'):]
tail_clean = tail_clean.replace('下一步 16N（ttsdk 运行时核心 15 文件）。', '')
tail_clean = tail_clean.rstrip()
# tail_clean 形如 "export_config→...）。声明级..." 去掉最外层 "）" 前缀的收尾
if tail_clean.endswith('）'):
    tail_clean = tail_clean[:-1]

bullet = ('- **2026-12-10 16M 抖音导出编辑器完成并验收**（ttsdk.editor 9 文件 1142 行全部改 Pascal 文件名 + .uid，'
          + tail_clean + '\n')
anchor = '- **2026-12-10 16M 复检 + 16N–16P 豁免 + 收尾「未归类」完成**：'
assert anchor in t
t = t.replace(anchor, bullet + anchor, 1)
for _ in range(6):
    try:
        open(p, 'w', encoding='utf-8', newline='').write(t)
        break
    except OSError:
        time.sleep(0.4)
print('repaired')
