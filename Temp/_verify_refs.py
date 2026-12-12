import json, os, re

root = 'Assets/Config/data'
npcs = json.load(open(os.path.join(root, 'npcs.json'), encoding='utf-8'))
rows = npcs if isinstance(npcs, list) else npcs.get('rows', [])
didir = os.path.join(root, 'dialogues')
files = {os.path.splitext(f)[0] for f in os.listdir(didir) if f.endswith('.json')}
bad = []
for r in rows:
    d = r.get('dialogue', '')
    if d and d not in files:
        bad.append((r.get('id'), d))
print('npcs dialogue -> file missing:', bad if bad else 'NONE')

tag_bad = []
for f in sorted(files):
    d = json.load(open(os.path.join(didir, f + '.json'), encoding='utf-8'))
    tag = d.get('Tag', '')
    if tag != f:
        tag_bad.append((f, tag))
print('dialogue Tag != filename:', tag_bad if tag_bad else 'NONE')

ids = {r.get('id') for r in rows}
world = json.load(open('Assets/Resources/MapData/world.json', encoding='utf-8'))
missing = []
def walk(o):
    if isinstance(o, dict):
        v = o.get('npc')
        if isinstance(v, str) and v and v not in ids:
            missing.append(v)
        for x in o.values():
            walk(x)
    elif isinstance(o, list):
        for x in o:
            walk(x)
walk(world)
print('world.json npc refs missing in npcs.json:', sorted(set(missing)) if missing else 'NONE')

groups = json.load(open('Assets/Resources/MapData/groups.json', encoding='utf-8'))
missing2 = []
def walk2(o):
    if isinstance(o, dict):
        v = o.get('npc')
        if isinstance(v, str) and v and v not in ids:
            missing2.append(v)
        for x in o.values():
            walk2(x)
    elif isinstance(o, list):
        for x in o:
            walk2(x)
walk2(groups)
print('groups.json npc refs missing:', sorted(set(missing2)) if missing2 else 'NONE')
