# -*- coding: utf-8 -*-
import io, re
p = 'Temp/_18t_rename.py'
s = io.open(p, encoding='utf-8').read()
pairs = [
 ('res://Temp/_b11_shot.png', 'res://Temp/b11Shot.png'),
 ('user://bag_tools_preview.png', 'user://bagToolsPreview.png'),
 ('user://bag_tools_held.png', 'user://bagToolsHeld.png'),
 ('user://bag_tools_placed.png', 'user://bagToolsPlaced.png'),
 ('user://bag_tools_swap.png', 'user://bagToolsSwap.png'),
 ('user://bag_tools_sorted.png', 'user://bagToolsSorted.png'),
 ('user://saves/_bag_tools_shot.json', 'user://saves/bagToolsShot.json'),
 ('user://battle_items_visual_probe.png', 'user://battleItemsVisualProbe.png'),
 ('user://battle_items_visual_probe_battle_tab.png', 'user://battleItemsVisualProbeBattleTab.png'),
 ('user://battle_token_preview.png', 'user://battleTokenPreview.png'),
 ('user://saves/world_slot.json', 'user://saves/worldSlot.json'),
 ('res://tests/bigMapShotStart.png', 'res://tests/bigMapShotStart.png'),
 ('res://tests/bigMapShotMinimapExplored.png', 'res://tests/bigMapShotMinimapExplored.png'),
 ('res://tests/bigMapShotMinimap.png', 'res://tests/bigMapShotMinimap.png'),
 ('res://tests/bigMapShotExplored.png', 'res://tests/bigMapShotExplored.png'),
 ('res://tests/bigMapShotFull.png', 'res://tests/bigMapShotFull.png'),
 ('res://tests/_bird_shot_%d.png', 'res://tests/birdShot_%d.png'),
 ('res://tests/innDoorStand.png', 'res://tests/innDoorStand.png'),
 ('user://item_split_dialog.png', 'user://itemSplitDialog.png'),
 ('res://tests/settingsShot.png', 'res://tests/settingsShot.png'),
 ('res://tests/keybindShot.png', 'res://tests/keybindShot.png'),
 ('res://tests/pathWindowShot2.png', 'res://tests/pathWindowShot2.png'),
 ('res://tests/pathWindowShot.png', 'res://tests/pathWindowShot.png'),
 ('res://tests/teamBarBefore.png', 'res://tests/teamBarBefore.png'),
 ('res://tests/teamWeather.png', 'res://tests/teamWeather.png'),
 ('res://tests/teamEditOpen.png', 'res://tests/teamEditOpen.png'),
 ('res://tests/teamBarAfter.png', 'res://tests/teamBarAfter.png'),
 ('res://tests/typhoonAir2.png', 'res://tests/typhoonAir2.png'),
 ('res://tests/typhoonAir.png', 'res://tests/typhoonAir.png'),
 ('res://tests/typhoonDebris.png', 'res://tests/typhoonDebris.png'),
 ('user://saves/hero_glow_slot.json', 'user://saves/heroGlowSlot.json'),
 ('res://tests/_hero_glow.png', 'res://tests/heroGlow.png'),
 ('user://saves/hero_walk_slot.json', 'user://saves/heroWalkSlot.json'),
 ('res://tests/_hero_walk_%02d.png', 'res://tests/heroWalk_%02d.png'),
 ('res://tests/_npc_size_compare.png', 'res://tests/npcSizeCompare.png'),
 ('res://tests/_status_battle.png', 'res://tests/statusBattle.png'),
 ('res://tests/_status_visual.png', 'res://tests/statusVisual.png'),
 ('res://tests/_stone_blend.png', 'res://tests/stoneBlend.png'),
 ('user://saves/stone_region_slot.json', 'user://saves/stoneRegionSlot.json'),
 ('res://tests/_stone_seed_a.png', 'res://tests/stoneSeedA.png'),
 ('res://tests/_stone_seed_b.png', 'res://tests/stoneSeedB.png'),
]
art = "ART = {\n" + "".join(" %r: %r,\n" % ('"' + a + '"', '"' + b + '"') for a, b in pairs) + "}\n"
s = re.sub(r"ART = \{[^}]*\}", art, s, count=1)
io.open(p, 'w', encoding='utf-8').write(s)
print('ART set', len(pairs))
