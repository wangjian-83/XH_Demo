# -*- coding: utf-8 -*-
import io, re
p = 'Temp/_18k_rename.py'
s = io.open(p, encoding='utf-8').read()
anchor = "set__hero_cell sway_phase sway_px sway_strength wind_dir wind_fast area_center area_on area_radius'''"
assert anchor in s, 'anchor missing'
s = s.replace(anchor, "set__hero_cell sway_phase sway_px sway_strength wind_dir wind_fast area_center area_on area_radius "
                      "base_map cloud_atlas explored_map fall_speed map_screen_origin origin_screen prop_mask rect_px "
                      "tex_ruin wind_time world_center world_radius world_soft world_zoom'''")
pairs = [
 ('user://saves/world_slot.json', 'user://saves/worldSlot.json'),
 ('user://cloud_atlas_probe.png', 'user://cloudAtlasProbe.png'),
 ('user://cloud_atlas_probe_2.png', 'user://cloudAtlasProbe2.png'),
 ('user://saves/cloud_ingame_slot.json', 'user://saves/cloudIngameSlot.json'),
 ('user://cloud_ingame.png', 'user://cloudIngame.png'),
 ('user://cloud_ingame_2.png', 'user://cloudIngame2.png'),
 ('res://tests/_typhoon_aftermath.png', 'res://tests/typhoonAftermath.png'),
]
art = "ART = {\n" + "".join(" %r: %r,\n" % ('"' + a + '"', '"' + b + '"') for a, b in pairs) + "}\n"
s = re.sub(r"ART = \{[^}]*\}", art, s, count=1)
io.open(p, 'w', encoding='utf-8').write(s)
print('patched')
