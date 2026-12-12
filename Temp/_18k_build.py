# -*- coding: utf-8 -*-
import io, re
src = io.open('Temp/_18j_rename.py', encoding='utf-8').read()
FILES = '''tests/_aftermath_probe.gd tests/_ai_world_window_probe.gd tests/_audio_rain_probe.gd tests/_block_window_stream_probe.gd
tests/_click_window_path_probe.gd tests/_cloud_atlas_probe.gd tests/_cloud_ingame_probe.gd tests/_disaster_probe.gd
tests/_fog_click_repro_probe.gd tests/_fog_density_probe.gd tests/_fog_fix_probe.gd tests/_fog_life_probe.gd
tests/_fog_mountain_probe.gd tests/_fog_move_path_probe.gd tests/_fog_wind_probe.gd tests/_hover_fog_probe.gd
tests/_monster_block_window_probe.gd tests/_music_region_probe.gd tests/_quake_bisect_probe.gd tests/_quake_cost_probe.gd
tests/_quake_frame_probe.gd tests/_rain_wind_probe.gd tests/_rainmask_probe.gd tests/_snow_ingame_probe.gd
tests/_snow_wind_probe.gd tests/_snow_wind_ramp_probe.gd tests/_thunder_probe.gd tests/_thunder_stun_probe.gd
tests/_track_window_probe.gd tests/_window_search_probe.gd tests/wind_fog_probe.gd tests/wind_probe.gd'''.split()
a = src.index('FILES = ')
b = src.index('SPECIAL = ')
src = src[:a] + 'FILES = %r\n\n' % FILES + src[b:]
src = re.sub(r"ART = \{[^}]*\}", "ART = {}", src, count=1)
io.open('Temp/_18k_rename.py', 'w', encoding='utf-8').write(src)
print('written')
