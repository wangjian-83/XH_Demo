import os, time, glob

def mv(a, b):
    if os.path.exists(a):
        os.rename(a, b)
        print('mv', a, '->', b)

def edit(p, subs):
    t = open(p, encoding='utf-8').read()
    for a, b in subs:
        if a not in t:
            print('MISS', p, repr(a))
            continue
        t = t.replace(a, b)
    for _ in range(6):
        try:
            open(p, 'w', encoding='utf-8', newline='').write(t)
            return
        except OSError:
            time.sleep(0.4)

# A. 场景改名
mv('Assets/Scene/Prototype/elevated_plateau_demo.tscn', 'Assets/Scene/Prototype/ElevatedPlateauDemo.tscn')
mv('Addons/RandomMapEditor/map_editor_panel.tscn', 'Addons/RandomMapEditor/MapEditorPanel.tscn')
edit('Assets/Scripts/Prototype/ElevatedPlateauDemo.gd', [
    ('res://Assets/Scene/Prototype/elevated_plateau_demo.tscn',
     'res://Assets/Scene/Prototype/ElevatedPlateauDemo.tscn'),
])
edit('Addons/RandomMapEditor/plugin.gd', [
    ('res://Addons/RandomMapEditor/map_editor_panel.tscn',
     'res://Addons/RandomMapEditor/MapEditorPanel.tscn'),
])
for p in glob.glob('tests/*.gd'):
    try:
        t = open(p, encoding='utf-8').read()
    except Exception:
        continue
    if 'map_editor_panel.tscn' in t:
        edit(p, [('res://Addons/RandomMapEditor/map_editor_panel.tscn',
                  'res://Addons/RandomMapEditor/MapEditorPanel.tscn')])

# B. 共用地形贴图改名
tex = [
    ('Assets/Resources/Texture/tiles/grass_plain.webp', 'grassPlain.webp'),
    ('Assets/Resources/Texture/tiles/grass_tufts.webp', 'grassTufts.webp'),
    ('Assets/Resources/Texture/tiles/grass_flowers.webp', 'grassFlowers.webp'),
    ('Assets/Resources/Texture/world/terrain/dirt_path.webp', 'dirtPath.webp'),
]
for src, newbase in tex:
    d, base = os.path.split(src)
    dst = os.path.join(d, newbase).replace(os.sep, '/')
    mv(src, os.path.join(d, newbase))
    mv(src + '.import', os.path.join(d, newbase + '.import'))
    edit(os.path.join(d, newbase + '.import'), [
        ('source_file="%s"' % src, 'source_file="%s"' % dst),
    ])

refs = [
    ('grass_plain.webp', 'grassPlain.webp'),
    ('grass_tufts.webp', 'grassTufts.webp'),
    ('grass_flowers.webp', 'grassFlowers.webp'),
    ('dirt_path.webp', 'dirtPath.webp'),
]
for p in ['Assets/Scene/World/WorldView.tscn', 'Addons/RandomMapEditor/MapEditorPanel.tscn',
          'Assets/Scripts/Prototype/ElevatedPlateauDemo.gd', 'Assets/PlateauLab/PlateauLab.gd']:
    t = open(p, encoding='utf-8').read()
    if any(a in t for a, _ in refs):
        edit(p, refs)
print('done')
