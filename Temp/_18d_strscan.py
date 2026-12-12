# -*- coding: utf-8 -*-
import io, re
FILES='''_bag_all_categories_page_probe _bag_category_label_probe _bag_category_page_probe _bag_equipment_ux_probe
_bag_migration_probe _bag_panel_bounds_probe _craft_new_item_highlight_probe _data_authority_probe
_equipment_quality_factor_probe _equipment_slot_drag_probe _equipment_wear_probe _hud_bag_button_probe
_item_detail_format_probe _item_ui_probe _loot_bonus_probe _potion_daily_use_probe _task_loot_decorator_probe'''.split()
from collections import Counter
c = Counter(); loc = {}
for s in FILES:
    t = io.open('tests/%s.gd' % s, encoding='utf-8').read()
    for ln, line in enumerate(t.split('\n'), 1):
        for m in re.finditer(r'"([^"]*)"', line):
            v = m.group(1)
            if re.search(r'[a-z0-9]_[a-z]', v) and not v.startswith('res://') and not v.startswith('user://'):
                c[v] += 1; loc.setdefault(v, []).append('%s:%d' % (s, ln))
for k, v in c.most_common(40):
    print('%-40s %2d %s' % (k, v, ' '.join(loc[k][:3])))
