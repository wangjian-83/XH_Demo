# -*- coding: utf-8 -*-
import io, re
src = io.open('Temp/_18i_rename.py', encoding='utf-8').read()
FILES = '''tests/_bird_boundary_probe.gd tests/_bird_button_probe.gd tests/_bird_cfg_probe.gd tests/_bird_click_probe.gd
tests/_bird_depth_probe.gd tests/_bird_flip_probe.gd tests/_bird_frame_probe.gd tests/_bird_night_probe.gd
tests/_bird_path_follow_probe.gd tests/_bird_path_probe.gd tests/_bird_release_probe.gd tests/_bird_speed_probe.gd
tests/_bird_visible_probe.gd tests/_fish_hold_probe.gd tests/_fish_invariant_probe.gd tests/_fish_pose_probe.gd
tests/_fish_reel_probe.gd tests/_tree_interact_probe.gd tests/_tree_tilt_probe.gd tests/_tree_vanish_probe.gd
tests/_tree_wind_probe.gd'''.split()
a = src.index('FILES = ')
b = src.index('SPECIAL = ')
src = src[:a] + 'FILES = %r\n\n' % FILES + src[b:]
src = re.sub(r"ART = \{[^}]*\}", "ART = {}", src, count=1)
io.open('Temp/_18j_rename.py', 'w', encoding='utf-8').write(src)
print('written')
