import os, re, json

KEYS = json.load(open('Temp/_craft_strkeys.json', encoding='utf-8')).keys()
ROOTS = ['Assets', 'Addons', 'tests', 'tools', 'docs']
EXT = {'.gd', '.tscn', '.tres', '.json', '.md', '.cfg', '.godot', '.txt', '.shader', '.gdshader'}
SKIP_DIRS = {'.godot', '.import', '__pycache__', 'Temp'}

hits = {k: [] for k in KEYS}
for root in ROOTS:
    for dirpath, dirs, fnames in os.walk(root):
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
        for fn in fnames:
            ext = os.path.splitext(fn)[1].lower()
            if ext not in EXT:
                continue
            p = os.path.join(dirpath, fn)
            try:
                text = open(p, encoding='utf-8', errors='replace').read()
            except Exception:
                continue
            for k in KEYS:
                # word-ish boundary: key chars are [A-Za-z0-9_]
                for m in re.finditer(re.escape(k), text):
                    s, e = m.start(), m.end()
                    before = text[s-1] if s > 0 else ''
                    after = text[e] if e < len(text) else ''
                    if re.match(r'[A-Za-z0-9_]', before) or re.match(r'[A-Za-z0-9_]', after):
                        continue
                    line = text.count('\n', 0, s) + 1
                    hits[k].append((p, line))

in_craft = set(f'Assets/Scripts/Craft/{n}' for n in os.listdir('Assets/Scripts/Craft') if n.endswith('.gd'))
report = {}
for k, lst in sorted(hits.items()):
    ext_files = sorted(set(p for p, _ in lst if p.replace(os.sep, '/') not in {x.replace(os.sep,'/') for x in in_craft}))
    report[k] = {
        'craft_hits': sum(1 for p, _ in lst if p.replace(os.sep,'/').startswith('Assets/Scripts/Craft/')),
        'external': sorted(set(ext_files)),
    }
print(json.dumps(report, ensure_ascii=False, indent=1))
