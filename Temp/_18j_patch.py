# -*- coding: utf-8 -*-
import io
p = 'Temp/_18j_rename.py'
s = io.open(p, encoding='utf-8').read()
anchor = "glow_color gui_input'''"
assert anchor in s, 'anchor missing'
s = s.replace(anchor, "glow_color gui_input sway_phase sway_px sway_strength wind_dir wind_fast area_center area_on area_radius'''")
io.open(p, 'w', encoding='utf-8').write(s)
print('SPECIAL patched')
