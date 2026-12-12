# -*- coding: utf-8 -*-
import io, re
src = io.open('Temp/_18k_rename.py', encoding='utf-8').read()
FILES = '''tests/_b11_building_pipeline_probe.gd tests/_b11_live_world_probe.gd tests/_b11_reveal_probe.gd
tests/_b11_snapshot_probe.gd tests/_dig_world_probe.gd tests/_monster_world_probe.gd tests/_team_world_probe.gd
tests/_team_world_rebuild_probe.gd tests/_world_dig_module_probe.gd tests/_world_env_module_probe.gd
tests/_world_interaction_probe.gd tests/_world_loader_module_probe.gd tests/_world_monster_module_probe.gd
tests/_world_object_module_probe.gd tests/_world_snapshot_module_probe.gd tests/_world_team_module_probe.gd
tests/_world_team_probe.gd tests/_worldbuild_equiv_probe.gd tests/adventure_map.gd tests/world.gd'''.split()
a = src.index('FILES = ')
b = src.index('SPECIAL = ')
src = src[:a] + 'FILES = %r\n\n' % FILES + src[b:]
src = re.sub(r"ART = \{[^}]*\}", "ART = {}".split('\n')[0] if False else "ART = {}", src, count=1)
io.open('Temp/_18l_rename.py', 'w', encoding='utf-8').write(src)
print('written')
