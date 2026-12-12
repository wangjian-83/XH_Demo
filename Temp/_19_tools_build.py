# -*- coding: utf-8 -*-
# 块 19A+B：Temp 自有工具探针命名重置（C/D 组不施工）
import io, re, os, sys, time, json, glob

ROOT = 'E:/GodotProject/WebGameGD/XunHuanGD/'
src = io.open(ROOT + 'Temp/_18t_rename.py', encoding='utf-8').read()

FILES = '''Temp/_11g_runtime_probe.gd Temp/_11h_runtime_probe.gd Temp/_11i_runtime_probe.gd Temp/_11j_runtime_probe.gd
Temp/_13_runtime_probe.gd Temp/_b11_crashshot_probe.gd Temp/_b11_restore_probe.gd Temp/_dump_map.gd
Temp/_engine_names.gd Temp/_mapgen_diag.gd Temp/_mapgen_doc_diag.gd Temp/_mapgen_multi_seed.gd
Temp/_mapgen_user_seed.gd Temp/_shape_bbox.gd Temp/_shapes_diag.gd Temp/_town_diag.gd
Temp/add_enchant_learn_via_editor.gd Temp/add_enchant_user_flow_via_editor.gd
Temp/add_npc_alchemy_entry_via_event_editor.gd Temp/add_npc_test_events_via_event_editor.gd
Temp/craft_runtime_probe.gd Temp/craft_schema_probe.gd Temp/craft_seed_probe.gd Temp/craft_ui_probe.gd
Temp/event_panel_probe.gd Temp/feature_probe.gd Temp/fill_battle_items_via_editor.gd
Temp/fill_battle_runes_via_editor.gd Temp/fill_equipment_quality_via_editor.gd Temp/fill_gather_nodes_via_editor.gd
Temp/fill_hero_strength_via_editor.gd Temp/fill_monster_party_range_via_editor.gd
Temp/fill_quest_loot_multiplier_via_editor.gd Temp/fill_side_professions_via_editor.gd
Temp/fill_wood_variants_via_editor.gd Temp/inspect_run_snapshot.gd Temp/migrate_enchant_slots_via_editor.gd
Temp/npc_data_probe.gd Temp/npc_events_probe.gd Temp/npc_flow_probe.gd Temp/npc_host_compile_probe.gd
Temp/probe_1024_fixed_group.gd Temp/probe_1024_generation.gd Temp/probe_font_headless.gd
Temp/probe_npc_artface_facing.gd Temp/probe_npc_artface_save.gd Temp/probe_npc_dialogue_pause.gd
Temp/probe_npc_redcells_seeds.gd Temp/probe_scene_entry_groups.gd Temp/probe_world_scene_entry.gd
Temp/side_profession_data_probe.gd Temp/split_enchants_via_editor.gd Temp/validate_all_via_editor.gd
Temp/village_monster_probe.gd Temp/font_woff2_probe/probe_fallbacks.gd Temp/font_woff2_probe/probe_noto.gd
Temp/font_woff2_probe/probe_runtime_font.gd Temp/font_woff2_probe/probe_wide.gd Temp/pckdump/dump.gd'''.split()

a = src.index('FILES = ')
b = src.index('SPECIAL = ')
s = src[:a] + 'FILES = %r\n\n' % FILES + src[b:]

# 自定义命名：数字开头 stem（11g/13 runtime probe）补 RuntimeProbe 前缀
old_fn = '''def new_stem(old_stem):
    return ''.join(p[:1].upper()+p[1:] for p in old_stem.split('_') if p)'''
new_fn = '''def new_stem(old_stem):
    s2 = old_stem.lstrip('_')
    parts = [p for p in s2.split('_') if p]
    if parts and parts[0][:1].isdigit():
        rest = [p for p in parts if p not in ('runtime', 'probe')]
        return 'RuntimeProbe' + ''.join(p[:1].upper() + p[1:] for p in rest)
    return ''.join(p[:1].upper() + p[1:] for p in parts)'''
assert old_fn in s, 'new_stem anchor missing'
s = s.replace(old_fn, new_fn)

# ART/STRINGS 不复用 18T 的截图路径（这些文件不含）；清空
s = re.sub(r"ART = \{[^}]*\}", "ART = {}", s, count=1)
io.open(ROOT + 'Temp/_19_tools_rename.py', 'w', encoding='utf-8').write(s)
print('built, files', len(FILES))
