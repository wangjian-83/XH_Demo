# -*- coding: utf-8 -*-
# 18B 命名重置：tests/ 36 文件（声明 + 局部 + 参数 + 点号 + 字符串 + 文件/场景/uid 改名）
import io, re, os, sys, time, json, glob

ROOT = 'E:/GodotProject/WebGameGD/XunHuanGD/'
BS = chr(92)
FILES = ['Temp/_16k_orig/emotion_tuning_panel.gd', 'Temp/_16k_orig/path_preset_window.gd', 'Temp/_16l_orig/ai_graph_panel.gd', 'Temp/_adv2_orig/gather_node_store.gd', 'Temp/_adv2_orig/interact_shapes.gd', 'Temp/_adv2_orig/interaction_service.gd', 'Temp/_adv2_orig/interactions/callable_provider.gd', 'Temp/_adv2_orig/interactions/chest_provider.gd', 'Temp/_adv2_orig/interactions/dig_provider.gd', 'Temp/_adv2_orig/interactions/enter_provider.gd', 'Temp/_adv2_orig/interactions/forest_tree_provider.gd', 'Temp/_adv2_orig/interactions/gather_provider.gd', 'Temp/_adv2_orig/interactions/interaction_gateway.gd', 'Temp/_adv2_orig/interactions/interaction_provider.gd', 'Temp/_adv2_orig/interactions/npc_talk_provider.gd', 'Temp/_adv2_orig/monster_brain.gd', 'Temp/_adv2_orig/monster_scheduler.gd', 'Temp/_adv2_orig/monster_world.gd', 'Temp/_adv2_orig/npc_brain.gd', 'Temp/_adv2_orig/npc_dialogue_host.gd', 'Temp/_adv2_orig/npc_speech.gd', 'Temp/_adv2_orig/npc_world.gd', 'Temp/_adv2_orig/path_task.gd', 'Temp/_adv2_orig/world_enemy_growth.gd', 'Temp/_adv2_orig/world_hero_view.gd', 'Temp/_adv2_orig/world_markers.gd', 'Temp/_adv2_orig/world_monster_bridge.gd', 'Temp/_adv2_orig/world_monster_ledger.gd', 'Temp/_adv2_orig/world_npc_view.gd', 'Temp/_adv2_orig/world_object_store.gd', 'Temp/_adv2_orig/world_object_view.gd', 'Temp/_adv2_orig/world_spawner.gd', 'Temp/_adv2_orig/world_team_ledger.gd', 'Temp/_adv2_orig/world_team_view.gd', 'Temp/_adv3_orig/bird_brain.gd', 'Temp/_adv3_orig/bird_fly_fx.gd', 'Temp/_adv3_orig/bird_layer.gd', 'Temp/_adv3_orig/bird_path.gd', 'Temp/_adv3_orig/dig_glow_layer.gd', 'Temp/_adv3_orig/disaster_layer.gd', 'Temp/_adv3_orig/fish_jump_fx.gd', 'Temp/_adv3_orig/fish_layer.gd', 'Temp/_adv3_orig/fish_spot_marker.gd', 'Temp/_adv3_orig/fishing_rig.gd', 'Temp/_adv3_orig/fishing_rules.gd', 'Temp/_adv3_orig/music_region_layer.gd', 'Temp/_adv3_orig/object_stream_layer.gd', 'Temp/_adv3_orig/run_snapshot.gd', 'Temp/_adv3_orig/sim/world_sim.gd', 'Temp/_adv3_orig/sim/world_sim_codec.gd', 'Temp/_adv3_orig/sim/world_sim_model_define.gd', 'Temp/_adv3_orig/weather_layer.gd', 'Temp/_adv3_orig/world_battle_bridge.gd', 'Temp/_adv3_orig/world_dig_ledger.gd', 'Temp/_adv3_orig/world_dig_view.gd', 'Temp/_adv3_orig/world_env_bridge.gd', 'Temp/_adv3_orig/world_event_runtime.gd', 'Temp/_adv3_orig/world_hud_bridge.gd', 'Temp/_adv3_orig/world_snapshot.gd', 'Temp/_adv3_out/BirdBrain.gd', 'Temp/_adv3_out/BirdFlyFx.gd', 'Temp/_adv3_out/BirdLayer.gd', 'Temp/_adv3_out/BirdPath.gd', 'Temp/_adv3_out/DigGlowLayer.gd', 'Temp/_adv3_out/DisasterLayer.gd', 'Temp/_adv3_out/FishJumpFx.gd', 'Temp/_adv3_out/FishLayer.gd', 'Temp/_adv3_out/FishSpotMarker.gd', 'Temp/_adv3_out/FishingRig.gd', 'Temp/_adv3_out/FishingRules.gd', 'Temp/_adv3_out/MusicRegionLayer.gd', 'Temp/_adv3_out/ObjectStreamLayer.gd', 'Temp/_adv3_out/RunSnapshot.gd', 'Temp/_adv3_out/WeatherLayer.gd', 'Temp/_adv3_out/WorldBattleBridge.gd', 'Temp/_adv3_out/WorldDigLedger.gd', 'Temp/_adv3_out/WorldDigView.gd', 'Temp/_adv3_out/WorldEnvBridge.gd', 'Temp/_adv3_out/WorldEventRuntime.gd', 'Temp/_adv3_out/WorldHudBridge.gd', 'Temp/_adv3_out/WorldSim.gd', 'Temp/_adv3_out/WorldSimCodec.gd', 'Temp/_adv3_out/WorldSimModelDefine.gd', 'Temp/_adv3_out/WorldSnapshot.gd', 'Temp/_ai8_orig/ai_graph_panel.gd', 'Temp/_ai8_orig/ai_orig/AI/AILogic.gd', 'Temp/_ai8_orig/ai_orig/AI/AIMgr.gd', 'Temp/_ai8_orig/ai_orig/AI/AIModelDefine.gd', 'Temp/_ai8_orig/ai_orig/AI/AIService.gd', 'Temp/_ai8_orig/ai_orig/AI/EmotionModel.gd', 'Temp/_ai8_orig/ai_orig/AI/MemoryMgr.gd', 'Temp/_ai8_orig/ai_orig/AI/MemoryService.gd', 'Temp/_ai8_orig/ai_orig/AI/Module.gd', 'Temp/_ai8_orig/ai_orig/AI/NullAIService.gd', 'Temp/_ai8_orig/ai_orig/AI/NullMemoryService.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/AIConditionNode.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/LeftValue.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/NodeCatalog.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/business/ActorFar.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/business/ActorNear.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/business/Airborne.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/business/ChaseFar.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/business/DialogueActive.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/business/EnemyNear.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/business/EnemyTypeBoss.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/business/EnemyTypeHealer.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/business/EnemyTypeRanged.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/business/HomeNear.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/business/InRain.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/business/IsDay.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/business/IsNight.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/business/NpcAngryNear.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/business/NpcNear.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/business/PerchNear.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/business/Perched.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/business/PointNear.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/business/PropNear.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/business/RainFar.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/business/RandomChance.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/conditions/Always.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/conditions/AlwaysNot.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/conditions/Eq.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/conditions/Exists.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/conditions/Gt.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/conditions/Gte.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/conditions/Lt.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/conditions/Lte.gd', 'Temp/_ai8_orig/ai_orig/AI/nodes/conditions/Neq.gd', 'Temp/_battle10_orig/Battle/BattleBoardLogic.gd', 'Temp/_battle10_orig/Battle/BattleGridBoard.gd', 'Temp/_battle10_orig/Battle/BattleHeadlessRunner.gd', 'Temp/_battle10_orig/Battle/BattleInput.gd', 'Temp/_battle10_orig/Battle/BattleItemPanel.gd', 'Temp/_battle10_orig/Battle/BattleItemRules.gd', 'Temp/_battle10_orig/Battle/BattleMgr.gd', 'Temp/_battle10_orig/Battle/BattleModelDefine.gd', 'Temp/_battle10_orig/Battle/BattleOverlay.gd', 'Temp/_battle10_orig/Battle/BattleService.gd', 'Temp/_battle10_orig/Battle/BattleUnitToken.gd', 'Temp/_battle10_orig/Battle/BattleViewLogic.gd', 'Temp/_battle10_orig/Battle/FloatText.gd', 'Temp/_battle10_orig/Battle/Module.gd', 'Temp/_battle10_orig/Battle/NullBattleService.gd', 'Temp/_battle10_orig/Battle/SkillService.gd', 'Temp/_battle10_orig/Battle/TacticsView.gd', 'Temp/_battle10_orig/Battle/core/BattleFormula.gd', 'Temp/_battle10_orig/Battle/core/BattleStatusService.gd', 'Temp/_battle10_orig/Battle/core/GridBattle.gd', 'Temp/_clock6_orig/ClockLogic.gd', 'Temp/_clock6_orig/ClockMgr.gd', 'Temp/_clock6_orig/ClockModelDefine.gd', 'Temp/_clock6_orig/ClockService.gd', 'Temp/_clock6_orig/Module.gd', 'Temp/_clock6_orig/NullClockService.gd', 'Temp/_clock6_orig/WorldSim.gd', 'Temp/_clock6_orig/_netB_run_snapshot_probe.gd', 'Temp/_clock6_orig/_netE_world_fogclock_probe.gd', 'Temp/_cmt_dry/NpcBrain.gd', 'Temp/_craft3_orig/CharacterView.gd', 'Temp/_craft3_orig/CraftRules.gd', 'Temp/_craft3_orig/CraftService.gd', 'Temp/_craft3_orig/CraftView.gd', 'Temp/_craft3_orig/LandingBag.gd', 'Temp/_craft3_orig/LandingCapability.gd', 'Temp/_craft3_orig/LandingEnchant.gd', 'Temp/_craft3_orig/LandingMeta.gd', 'Temp/_craft3_orig/MetaService.gd', 'Temp/_craft3_orig/RecipeExecutor.gd', 'Temp/_craft3_orig/_craft_capability_probe.gd', 'Temp/_craft3_orig/_craft_components_editor_probe.gd', 'Temp/_craft3_orig/_craft_new_item_highlight_probe.gd', 'Temp/_craft3_orig/_craft_quality_affix_probe.gd', 'Temp/_craft3_orig/_enchant_probe.gd', 'Temp/_craft3_orig/_rune_cube_probe.gd', 'Temp/_craft3_orig/craft_components_editor.gd', 'Temp/_craft3_orig/data_schema.gd', 'Temp/_craft3_orig/data_validator.gd', 'Temp/_de_orig/craft_components_editor.gd', 'Temp/_de_orig/data_editor_page.gd', 'Temp/_de_orig/data_schema.gd', 'Temp/_de_orig/data_store.gd', 'Temp/_de_orig/data_validator.gd', 'Temp/_de_orig/field_type_store.gd', 'Temp/_de_orig/gather_outputs_editor.gd', 'Temp/_de_orig/interact_shape_canvas.gd', 'Temp/_de_orig/plugin.gd', 'Temp/_de_orig/quest_entries_editor.gd', 'Temp/_de_orig/quest_target_picker.gd', 'Temp/_de_orig/struct_editor.gd', 'Temp/_meta7_orig/BattleService.gd', 'Temp/_meta7_orig/CharacterView.gd', 'Temp/_meta7_orig/CraftView.gd', 'Temp/_meta7_orig/DataSchema.gd', 'Temp/_meta7_orig/DataValidator.gd', 'Temp/_meta7_orig/GridBattle.gd', 'Temp/_meta7_orig/MetaLogic.gd', 'Temp/_meta7_orig/MetaMgr.gd', 'Temp/_meta7_orig/MetaModelDefine.gd', 'Temp/_meta7_orig/MetaService.gd', 'Temp/_meta7_orig/Module.gd', 'Temp/_meta7_orig/NullMetaService.gd', 'Temp/_meta7_orig/QuestStore.gd', 'Temp/_meta7_orig/SkillService.gd', 'Temp/_meta7_orig/WorldBattleBridge.gd', 'Temp/_meta7_orig/WorldEnemyGrowth.gd', 'Temp/_meta7_orig/_rune_cube_probe.gd', 'Temp/_pool4_orig/DisasterLayer.gd', 'Temp/_pool4_orig/Module.gd', 'Temp/_pool4_orig/NodePoolService.gd', 'Temp/_pool4_orig/NullPoolService.gd', 'Temp/_pool4_orig/ObjectStreamLayer.gd', 'Temp/_pool4_orig/PoolMgr.gd', 'Temp/_pool4_orig/WorldMonsterBridge.gd', 'Temp/_pool4_orig/WorldObjectView.gd', 'Temp/_pool4_orig/_b11_building_pipeline_probe.gd', 'Temp/_pool4_orig/_b11_live_world_probe.gd', 'Temp/_pool4_orig/_b11_shot_probe.gd', 'Temp/_pool4_orig/_fog_fix_probe.gd', 'Temp/_pool4_orig/_fog_mountain_probe.gd', 'Temp/_pool4_orig/_occlude_alpha_probe.gd', 'Temp/_pool4_orig/_occlusion_probe.gd', 'Temp/_util5_orig/Module.gd', 'Temp/_util5_orig/NullUtilService.gd', 'Temp/_util5_orig/PerfWatch.gd', 'Temp/_util5_orig/UtilMgr.gd', 'Temp/_util5_orig/UtilService.gd', 'Temp/_util5_orig/_hitch_watch_probe.gd', 'Temp/adv_pre_camel/AdventureMgr.gd', 'Temp/adv_pre_camel/AdventureModelDefine.gd', 'Temp/adv_pre_camel/AdventureService.gd', 'Temp/adv_pre_camel/BigMapMarkers.gd', 'Temp/adv_pre_camel/BigMapPan.gd', 'Temp/adv_pre_camel/BirdBrain.gd', 'Temp/adv_pre_camel/BirdFlyFx.gd', 'Temp/adv_pre_camel/BirdLayer.gd', 'Temp/adv_pre_camel/BirdPath.gd', 'Temp/adv_pre_camel/DigGlowLayer.gd', 'Temp/adv_pre_camel/DisasterLayer.gd', 'Temp/adv_pre_camel/FishJumpFx.gd', 'Temp/adv_pre_camel/FishLayer.gd', 'Temp/adv_pre_camel/FishSpotMarker.gd', 'Temp/adv_pre_camel/FishingRig.gd', 'Temp/adv_pre_camel/FishingRules.gd', 'Temp/adv_pre_camel/FogMinimapLayer.gd', 'Temp/adv_pre_camel/GatherNodeStore.gd', 'Temp/adv_pre_camel/InteractShapes.gd', 'Temp/adv_pre_camel/InteractionService.gd', 'Temp/adv_pre_camel/MapDocument.gd', 'Temp/adv_pre_camel/MapGenJob.gd', 'Temp/adv_pre_camel/MapGenerator.gd', 'Temp/adv_pre_camel/MiniMapMarkers.gd', 'Temp/adv_pre_camel/Module.gd', 'Temp/adv_pre_camel/MonsterBrain.gd', 'Temp/adv_pre_camel/MonsterScheduler.gd', 'Temp/adv_pre_camel/MonsterWorld.gd', 'Temp/adv_pre_camel/MusicRegionLayer.gd', 'Temp/adv_pre_camel/NpcBrain.gd', 'Temp/adv_pre_camel/NpcDialogueHost.gd', 'Temp/adv_pre_camel/NpcSpeech.gd', 'Temp/adv_pre_camel/NpcWorld.gd', 'Temp/adv_pre_camel/NullAdventureService.gd', 'Temp/adv_pre_camel/ObjectStreamLayer.gd', 'Temp/adv_pre_camel/PathTask.gd', 'Temp/adv_pre_camel/RunSnapshot.gd', 'Temp/adv_pre_camel/WalkLogic.gd', 'Temp/adv_pre_camel/WeatherLayer.gd', 'Temp/adv_pre_camel/WorldBattleBridge.gd', 'Temp/adv_pre_camel/WorldDigLedger.gd', 'Temp/adv_pre_camel/WorldDigView.gd', 'Temp/adv_pre_camel/WorldEnemyGrowth.gd', 'Temp/adv_pre_camel/WorldEnvBridge.gd', 'Temp/adv_pre_camel/WorldEventRuntime.gd', 'Temp/adv_pre_camel/WorldHeroView.gd', 'Temp/adv_pre_camel/WorldHosts.gd', 'Temp/adv_pre_camel/WorldHudBridge.gd', 'Temp/adv_pre_camel/WorldInput.gd', 'Temp/adv_pre_camel/WorldInputView.gd', 'Temp/adv_pre_camel/WorldLoader.gd', 'Temp/adv_pre_camel/WorldLogic.gd', 'Temp/adv_pre_camel/WorldMarkers.gd', 'Temp/adv_pre_camel/WorldMonsterBridge.gd', 'Temp/adv_pre_camel/WorldMonsterLedger.gd', 'Temp/adv_pre_camel/WorldNpcView.gd', 'Temp/adv_pre_camel/WorldObjectStore.gd', 'Temp/adv_pre_camel/WorldObjectView.gd', 'Temp/adv_pre_camel/WorldSnapshot.gd', 'Temp/adv_pre_camel/WorldSpawner.gd', 'Temp/adv_pre_camel/WorldTeamLedger.gd', 'Temp/adv_pre_camel/WorldTeamView.gd', 'Temp/adv_pre_camel/WorldView.gd', 'Temp/adv_pre_camel/interactions/CallableProvider.gd', 'Temp/adv_pre_camel/interactions/ChestProvider.gd', 'Temp/adv_pre_camel/interactions/DigProvider.gd', 'Temp/adv_pre_camel/interactions/EnterProvider.gd', 'Temp/adv_pre_camel/interactions/ForestTreeProvider.gd', 'Temp/adv_pre_camel/interactions/GatherProvider.gd', 'Temp/adv_pre_camel/interactions/InteractionGateway.gd', 'Temp/adv_pre_camel/interactions/InteractionProvider.gd', 'Temp/adv_pre_camel/interactions/NpcTalkProvider.gd', 'Temp/adv_pre_camel/sim/WorldSim.gd', 'Temp/adv_pre_camel/sim/WorldSimCodec.gd', 'Temp/adv_pre_camel/sim/WorldSimModelDefine.gd']

SPECIAL = set('''remove_at to_int to_float get_slice strip_edges begins_with ends_with is_valid_int is_valid_float
is_valid_hex_number is_valid_ip_address is_valid_html_color is_valid_filename is_valid_identifier
distance_to distance_squared_to direction_to angle_to angle_to_point to_byte_array to_ascii_buffer
to_utf8_buffer to_utf16_buffer to_utf32_buffer get_basename get_extension get_file trim_prefix trim_suffix
trim_left trim_right uri_decode uri_encode xml_escape xml_unescape c_escape c_unescape json_escape
json_unescape to_camel_case to_pascal_case to_snake_case pad_zeros pad_decimals sort_custom is_absolute_path
simplify_path is_instance_valid is_instance_of get_node get_tree get_parent get_children add_child
remove_child queue_free set_deferred call_deferred get_meta set_meta has_meta has_method has_signal
is_connected push_error push_warning get_viewport get_node_or_null create_tween create_timer
get_ticks_msec get_ticks_usec array_from_js dictionary_from_js create_fake_javascript_object
emit_signal_from_js_callback get_video_size godot2js_args invoke_js invoke_js_argv is_run_in_tt on_hide
on_close on_error on_load is_ended err_code err_msg login_async anonymous_code create_rewarded_ad
create_banner_ad shadowed_global_identifier integer_division shadowed_variable_base_class get__hero_cell set__hero_cell get_save put_save sway_phase sway_px sway_strength wind_dir wind_fast area_center area_on area_radius swordsmanMale get__fog_layer set__fog_layer base_map cloud_atlas explored_map fall_speed map_screen_origin origin_screen prop_mask rect_px tex_ruin wind_time world_center world_radius world_soft world_zoom'''.split())
SKIP = {'world_cache'}
ENGINE_CB = {'_ready','_process','_physics_process','_input','_unhandled_input','_gui_input',
    '_shortcut_input','_unhandled_key_input','_input_event','_notification','_init','_static_init',
    '_enter_tree','_exit_tree','_draw','_to_string','_get','_set','_get_property_list',
    '_validate_property','_get_configuration_warnings','_initialize','_finalize'}

MAPS = json.load(io.open(ROOT + 'Temp/_18a_maps.json', encoding='utf-8'))
LIVE = MAPS['live']
EDOT = set(MAPS['engineDot'])
ENG = set(x.strip() for x in io.open(ROOT+'Temp/EngineNames.txt',encoding='utf-8') if x.strip())

def snake_of(n): return re.sub(r'([a-z0-9])([A-Z])', r'\1_\2', n).lower()
live_func=set(); live_sig=set()
for root in ('Assets','Addons'):
    for p in glob.glob(ROOT+root+'/**/*.gd', recursive=True):
        if '.bak' in p: continue
        try: t=io.open(p,encoding='utf-8',errors='ignore').read()
        except OSError: continue
        for m in re.finditer(r'^\s*(?:static\s+)?func\s+([A-Za-z_]\w*)',t,re.M): live_func.add(m.group(1))
        for m in re.finditer(r'\bsignal\s+([A-Za-z_]\w*)',t,re.M): live_sig.add(m.group(1))
func_by_snake={snake_of(n):n for n in live_func}
sig_by_snake={snake_of(n):n for n in live_sig}

def camel(n):
    p=[s for s in n.split('_') if s]
    if not p: return n
    out=p[0]
    for s in p[1:]:
        out += (s[:1].upper()+s[1:]) if s[:1].isalpha() else s
    return out

def pascal(n):
    return ''.join(s[:1].upper()+s[1:] for s in n.split('_') if s)

def upper(n): return re.sub(r'([a-z0-9])([A-Z])', r'\1_\2', n).upper()
def local_name(n):
    c=camel(n)
    return c if c.startswith('_') else '_'+c

def dot_map(name, nxt):
    if name in SKIP: return name
    if name in SPECIAL: return name
    low=name.lower()
    if nxt!='(' and (name in ENG or low in ENG): return low if low in ENG else name
    if name in LIVE: return LIVE[name]
    if name in ENG or low in ENG or name in EDOT or low in EDOT: return name
    return pascal(name) if nxt=='(' else camel(name)

def split_line(line):
    segs=[]; i=0; n=len(line); cur=''
    while i<n:
        c=line[i]
        if c=='#':
            if cur: segs.append(('code',cur)); cur=''
            segs.append(('comment',line[i:])); return segs
        if c=='"' or c=="'":
            if cur: segs.append(('code',cur)); cur=''
            j=i+1; s=c
            while j<n:
                if line[j]==BS and j+1<n:
                    s+=line[j:j+2]; j+=2; continue
                s+=line[j]
                if line[j]==c:
                    j+=1; break
                j+=1
            segs.append(('string',s)); i=j; continue
        cur+=c; i+=1
    if cur: segs.append(('code',cur))
    return segs

FUNC_RE=re.compile(r'^(\s*)(?:static\s+)?func\s+([A-Za-z_]\w*)')
VAR_RE =re.compile(r'^(\s*)(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?var\s+([A-Za-z_]\w*)')
CONST_RE=re.compile(r'^(\s*)const\s+([A-Za-z_]\w*)')
SIG_RE =re.compile(r'^(\s*)signal\s+([A-Za-z_]\w*)')
ENUM_RE=re.compile(r'^(\s*)enum\s+([A-Za-z_]\w*)')
def ind(s): return len(s)-len(s.lstrip(' \t'))

def build_maps(text):
    funcs={}; members={}; consts={}; signals={}; enums={}
    for line in text.split('\n'):
        m=FUNC_RE.match(line)
        if m:
            n=m.group(2)
            if n in ENGINE_CB: continue
            if '_' in n or not re.fullmatch(r'[A-Z][A-Za-z0-9]*',n):
                funcs[n]=pascal(n)
            continue
        m=CONST_RE.match(line)
        if m and ind(line)==0:
            n=m.group(2)
            if not re.fullmatch(r'[A-Z][A-Z0-9_]*$',n): consts[n]=upper(n)
            continue
        m=VAR_RE.match(line)
        if m and ind(line)==0:
            n=m.group(2)
            if n=='_pass': members[n]='passCount'
            elif n=='_fail': members[n]='fail'
            elif '_' in n or not re.fullmatch(r'[a-z][A-Za-z0-9]*',n): members[n]=camel(n.lstrip('_'))
            continue
        m=SIG_RE.match(line)
        if m:
            n=m.group(2)
            if '_' in n: signals[n]=camel(n)
            continue
        m=ENUM_RE.match(line)
        if m:
            n=m.group(2)
            if '_' in n: enums[n]=camel(n)
    return funcs,members,consts,signals,enums

def transform_string(content, funcs, members, consts):
    if content.startswith('get__') or content.startswith('set__'):
        return content
    if content.startswith('grp_'):
        return content
    if content in funcs: return funcs[content]
    if content in members: return members[content]
    if content in consts: return consts[content]
    if re.fullmatch(r'_?[a-z][a-z0-9]*(?:_[a-z0-9]+)+', content) or re.fullmatch(r'_[a-z][a-z0-9]*', content):
        if content in ENG or content in SPECIAL: return content
        if content in LIVE: return camel(LIVE[content]) if not LIVE[content].startswith('_') else LIVE[content]
        if content in EDOT: return content
        return content[1:] if re.fullmatch(r'_[a-z][a-z0-9]*', content) else camel(content)
    return content

def process(text):
    funcs,members,consts,signals,enums = build_maps(text)
    gmap={}
    gmap.update(funcs); gmap.update(members); gmap.update(consts); gmap.update(signals); gmap.update(enums)
    lines=text.split('\n'); n=len(lines); out=[]; i=0
    while i<n:
        m=FUNC_RE.match(lines[i])
        if not m:
            out.append(render(lines[i], lambda x: gmap.get(x,x), funcs, members, consts)); i+=1; continue
        f_ind=ind(lines[i]); sig=lines[i]; k=i
        while sig.count('(')-sig.count(')')>0 and k+1<n:
            k+=1; sig+=lines[k]
        ps,pe=sig.find('('),sig.rfind(')')
        params=[]
        if ps>=0 and pe>ps:
            for pp in sig[ps+1:pe].split(','):
                pm=re.match(r'\s*([A-Za-z_]\w*)',pp)
                if pm: params.append(pm.group(1))
        j=k+1
        while j<n:
            if lines[j].strip()=='': j+=1; continue
            if ind(lines[j])<=f_ind: break
            j+=1
        body='\n'.join(lines[k+1:j])
        lmap={}
        for pp in params:
            if pp in ENGINE_CB: continue
            used=re.search(r'\b'+re.escape(pp)+r'\b',body) is not None
            if '_' in pp:
                lmap[pp]=camel(pp) if used else local_name(pp)
        for off in range(k-i+1, j-i):
            mm=re.match(r'^\s*(?:var|for)\s+([A-Za-z_]\w*)',lines[i+off])
            if mm and mm.group(1) not in lmap:
                lmap[mm.group(1)]=local_name(mm.group(1))
        def look(x, lm=lmap):
            if x in lm: return lm[x]
            return gmap.get(x,x)
        for off in range(j-i):
            out.append(render(lines[i+off], look, funcs, members, consts))
        i=j
    return '\n'.join(out)

def render(line, lookup, funcs, members, consts):
    res=[]
    for kind, seg in split_line(line):
        if kind=='code':
            def _d(mm,_s=seg):
                return dot_map(mm.group(1), _s[mm.end():mm.end()+1])
            seg=re.sub(r'(?<=\.)([a-z][a-z0-9]*(?:_[a-z0-9]+)+)\b', _d, seg)
            res.append(re.sub(r'[A-Za-z_]\w*', lambda m: lookup(m.group(0)), seg))
        elif kind=='string':
            q=seg[0]
            closed=len(seg)>=2 and seg[-1]==q
            inner=seg[1:-1] if closed else seg[1:]
            res.append(q+transform_string(inner, funcs, members, consts)+(q if closed else ''))
        else:
            res.append(seg)
    out=''.join(res)
    out=re.sub(r'has_signal\("([^"]*)"\)',
        lambda m:'has_signal("%s")'%sig_by_snake.get(snake_of(m.group(1)),m.group(1)), out)
    out=re.sub(r'has_method\("([^"]*)"\)',
        lambda m:'has_method("%s")'%func_by_snake.get(snake_of(m.group(1)),m.group(1)), out)
    return out

def new_stem(old_stem):
    s2 = old_stem.lstrip('_')
    parts = [p for p in s2.split('_') if p]
    if parts and parts[0][:1].isdigit():
        rest = [p for p in parts if p not in ('runtime', 'probe')]
        return 'RuntimeProbe' + ''.join(p[:1].upper() + p[1:] for p in rest)
    return ''.join(p[:1].upper() + p[1:] for p in parts)

def read(p):
    for _ in range(4):
        try: return io.open(p,encoding='utf-8').read()
        except OSError: time.sleep(0.3)
    raise OSError(p)


def snake_of2(n): return re.sub(r'([a-z0-9])([A-Z])', r'\1_\2', n).lower()

def fix_key_case(txt):
    def repl(m):
        q, name = m.group(1), m.group(2)
        if not re.fullmatch(r'[A-Z][A-Za-z0-9]+', name):
            return m.group(0)
        c = name[0].lower() + name[1:]
        return q + c + q
    txt = re.sub(r'(["\'])([A-Z][A-Za-z0-9]+)\1', repl, txt)
    def gate(m):
        fn, q, name = m.group(1), m.group(2), m.group(3)
        key = snake_of2(name)
        if fn == 'has_method' and key in func_by_snake:
            return fn + '(' + q + func_by_snake[key] + q
        if fn in ('emit_signal',) and key in sig_by_snake:
            return fn + '(' + q + sig_by_snake[key] + q
        if fn == 'callable' and key in func_by_snake:
            return m.group(0).replace(q + name + q, q + func_by_snake[key] + q)
        return m.group(0)
    txt = re.sub(r'(has_method|emit_signal)\(([\'"])([A-Za-z_][A-Za-z0-9_]*)\2', lambda m: gate(m), txt)
    return txt


def resolve_paths(txt):
    def exact(rel):
        cur = '.'
        for part in rel.split('/'):
            try:
                e = os.listdir(cur)
            except OSError:
                return False
            if part not in e:
                return False
            cur = os.path.join(cur, part)
        return True
    def pascal_stem(b):
        return ''.join(pp[:1].upper() + pp[1:] for pp in b.split('_') if pp)
    def repl(m):
        full = m.group(1)
        rel = full[6:]
        if exact(rel):
            return m.group(0)
        parts = rel.split('/')
        stem = parts[-1]
        if '.' not in stem:
            return m.group(0)
        base, ext = stem.rsplit('.', 1)
        cand = '/'.join(parts[:-1] + [pascal_stem(base) + '.' + ext])
        if exact(cand):
            return '"res://' + cand + '"'
        return m.group(0)
    return re.sub(r'"(res://[^"]+)"', repl, txt)


def write(p, t):
    for _ in range(6):
        try:
            io.open(p,'w',encoding='utf-8',newline='').write(t); return
        except OSError: time.sleep(0.4)
    raise OSError(p)


STEMS = {}
for f in FILES:
    on=os.path.basename(f)[:-3]
    STEMS[on]=new_stem(on)
ART = {
 '"res://Addons/data_editor/data_schema.gd"': '"res://Addons/DataEditor/DataSchema.gd"',
 '"res://Addons/data_editor/data_store.gd"': '"res://Addons/DataEditor/DataStore.gd"',
 '"res://Addons/data_editor/data_validator.gd"': '"res://Addons/DataEditor/DataValidator.gd"',
 '"res://Addons/data_editor/data_editor_page.gd"': '"res://Addons/DataEditor/DataEditorPage.gd"',
 '"res://Addons/EventEditor/event_graph_store.gd"': '"res://Addons/EventEditor/EventGraphStore.gd"',
}















apply = '--apply' in sys.argv
for f in FILES:
    p = ROOT + f
    d = os.path.dirname(p)
    old_stem = os.path.basename(f)[:-3]
    new = new_stem(old_stem)
    t = read(p)
    t2 = process(t)
    for _a, _b in ART.items():
        t2 = t2.replace(_a, _b)
    print('%-48s -> %-32s %s' % (f, new, 'changed' if (t2 != t or new != old_stem) else 'UNCHANGED'))
    if apply:
        write(p, t2)
        if new != old_stem:
            os.replace(p, os.path.join(d, new + '.gd'))
            if os.path.exists(p + '.uid'):
                os.replace(p + '.uid', os.path.join(d, new + '.gd.uid'))
            scen = p[:-3] + '.tscn'
            if os.path.exists(scen):
                st = read(scen).replace(old_stem + '.gd', new + '.gd')
                write(scen, st)
                os.replace(scen, os.path.join(d, new + '.tscn'))
print('applied' if apply else 'dry-run')
