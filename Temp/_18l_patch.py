# -*- coding: utf-8 -*-
import io, re
p = 'Temp/_18l_rename.py'
s = io.open(p, encoding='utf-8').read()

anchor = "set__hero_cell sway_phase sway_px sway_strength wind_dir wind_fast area_center area_on area_radius "
assert anchor in s, 'anchor missing'
s = s.replace(anchor, anchor + "swordsmanMale get__fog_layer set__fog_layer ")

# get__/set__ 前缀一律保留
old = "def transform_string(content, funcs, members, consts):\n"
assert old in s, 'transform anchor missing'
s = s.replace(old, old + "    if content.startswith('get__') or content.startswith('set__'):\n        return content\n")

pairs = [
 ('prop:manor_probe', 'prop:manorProbe'),
 ('prop:tree_probe', 'prop:treeProbe'),
 ('user://team_world_shot.png', 'user://teamWorldShot.png'),
 ('user://saves/_team_rebuild_probe_slot.json', 'user://saves/teamRebuildProbeSlot.json'),
 ('._object_footprint', '.ObjectFootprint'),
]
art = "ART = {\n" + "".join(" %r: %r,\n" % ('"' + a + '"', '"' + b + '"') for a, b in pairs) + "}\n"
s = re.sub(r"ART = \{[^}]*\}", art, s, count=1)
io.open(p, 'w', encoding='utf-8').write(s)
print('patched')
