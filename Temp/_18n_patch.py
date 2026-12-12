# -*- coding: utf-8 -*-
import io, re
p = 'Temp/_18n_rename.py'
s = io.open(p, encoding='utf-8').read()

# grp_ 前缀动态容器名保留
old = "    if content.startswith('get__') or content.startswith('set__'):\n        return content\n"
assert old in s, 'prefix anchor missing'
s = s.replace(old, old + "    if content.startswith('grp_'):\n        return content\n")

pairs = [
 ('"interact.ground_dug"', '"interact.groundDug"'),
 ('"dig_levels.json"', '"digLevels.json"'),
 ('"prop:tree_pine"', '"prop:treePine"'),
 ('"props/tree_pine.webp"', '"props/treePine.webp"'),
 ('"art/world/props/inn_custom.webp"', '"art/world/props/innCustom.webp"'),
 ('"user://dig_editor_test"', '"user://digEditorTest"'),
 ('"res://tests/_teleport_shot.png"', '"res://tests/teleportShot.png"'),
 ('"user://glow_probe.png"', '"user://glowProbe.png"'),
]
art = "ART = {\n" + "".join(" %r: %r,\n" % (a, b) for a, b in pairs) + "}\n"
s = re.sub(r"ART = \{[^}]*\}", art, s, count=1)
io.open(p, 'w', encoding='utf-8').write(s)
print('patched')
