import re, glob

files = ['Addons/AiGraph/PathPresetWindow.gd', 'Addons/AiGraph/EmotionTuningPanel.gd']
STR = re.compile(r'"([^"\\]|\\.)*"')
hits = []
for f in files:
    for ln, line in enumerate(open(f, encoding='utf-8'), 1):
        code = line.split('#')[0]
        for m in STR.finditer(code):
            inner = m.group(0)[1:-1]
            if re.search(r'[a-z]_[a-z0-9_]', inner):
                hits.append((f, ln, m.group(0)))
for h in hits:
    print(h)
print('string hits:', len(hits))
