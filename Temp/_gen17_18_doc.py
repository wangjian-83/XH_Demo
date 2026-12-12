import collections, glob, os

# ---------- 17 tools ----------
tools = sorted(glob.glob('tools/**/*.gd', recursive=True))
backups = [p for p in tools if '/backup_' in p.replace('\\', '/')]
live = [p for p in tools if p not in backups]
b10 = [p for p in backups if '/backup_2026-11-10' in p.replace('\\', '/')]
b11 = [p for p in backups if '/backup_2026-11-11' in p.replace('\\', '/')]
b12 = [p for p in backups if '/backup_2026-11-12' in p.replace('\\', '/')]
assert len(b10) + len(b11) + len(b12) == len(backups), (len(b10), len(b11), len(b12), len(backups))

def list_files(paths):
    return '、'.join('`%s`' % p.replace('\\', '/') for p in paths)

sec17 = []
sec17.append('## 五、块 17 tools · 施工拆分\n')
sec17.append('> 块 17 按 17A→17D 顺序执行。17A–17C 为历史备份快照，按约束“历史快照只读”默认不改名；'
             '如要统一命名，需单独点名解冻。17D 为两个现役开发工具脚本。\n')
sec17.append('- **17A 2026-11-10 历史快照（%d）**：%s。状态：**冻结（历史快照，默认不改）**。'
             % (len(b10), list_files(b10)))
sec17.append('- **17B 2026-11-11 历史快照（%d）**：%s。状态：**冻结（历史快照，默认不改）**。'
             % (len(b11), list_files(b11)))
sec17.append('- **17C 2026-11-12 历史快照（%d）**：%s。状态：**冻结（历史快照，默认不改）**。'
             % (len(b12), list_files(b12)))
sec17.append('- **17D 现役工具脚本（%d）**：%s。状态：**待施工**（解冻后做：文件名/标识符/字符串含命令行参数与 CSV 表头，按块序逐文件验）。'
             % (len(live), list_files(live)))
sec17.append('')

# ---------- 18 tests ----------
files = [l.strip() for l in open('Temp/_tests_list.txt', encoding='utf-8') if l.strip()]
files.sort()

RULES = [
 ('18A', 'sim 核心', ['sim/']),
 ('18T', '预览/截图/播种/清理', ['_shot', '_preview', '_visual', 'size_preview', 'status_visual',
                                  'stone_blend_probe', 'stone_region', '_seed_', '_cleanup_',
                                  '_grant_runes', '_world_tex_list', '_webp_all_probe']),
 ('18Q', 'Net 网络', ['_net', 'socket_probe', '_login_probe', '_login_timing', '_wechat_probe',
                      '_android_backend_probe', '_revive_ad_stub', '_we_probe']),
 ('18R', 'Addon ai_graph/事件编辑器', ['test_ai_editor', 'test_ai_settings_panel', '_ai_vocab_probe',
                                       '_ai_param_probe', '_ai_graphs_probe', '_path_editor_probe',
                                       'test_emotion_panel', '_emotion_probe', '_emotion_event_probe',
                                       '_bt_layout_probe', '_bt_wiring_probe',
                                       '_event_panel_roundtrip_probe', '_event_skill_reward_probe',
                                       'test_event_editor', 'test_event_branch5']),
 ('18S', 'Addon 数据编辑/随机地图编辑器', ['_data_editor_', '_data_validator_probe', '_quest_entries_editor',
                                           '_gather_editor_schema', '_craft_schema_probe',
                                           '_craft_components_editor', '_shape_panel_probe', 'shape_panel_probe',
                                           '_color_field_probe', '_int_range_probe', '_enum_display_probe',
                                           '_point_chain_probe', '_editor_panel_probe', '_editor_thunder_probe',
                                           '_bird_panel_probe', '_bird_track_probe', '_map_bird_track_probe',
                                           '_monster_party_editor', '_npc_group_panel_probe',
                                           '_tmp_items_validate', 'test_data_editor']),
 ('18G', '战斗核心/结算/战棋道具', ['_battle', '_headless_', 'grid', 'battle_locomotion_unit',
                                    '_enemy_equip_probe', '_elite_drop_probe', '_defeat_ui_lock_probe',
                                    '_status_battle', '_pending_defeat_reload_probe', '_enemy_loot_probe']),
 ('18D', '背包/物品/装备/数据', ['_bag_', '_data_authority_probe', '_item_', '_equipment_',
                                  '_potion_daily', '_task_loot_decorator', '_loot_bonus_probe']),
 ('18E', '副业/采集/矿石/附魔/符文', ['_craft_', '_gather_', '_herb_', '_mine_', '_rune_cube_probe',
                                        '_enchant_', '_talisman_']),
 ('18F', '养成/英雄/情绪/增益', ['_hero_', '_enemy_growth', '_equipment_quality_factor',
                                  '_equipment_wear', '_mood_bt_probe', '_buff_', '_split_pool_probe',
                                  '_random_team_gen_probe']),
 ('18I', 'NPC/对话/任务', ['_npc_', '_quest_', '_dialogue_', '_speech', 'test_quest_panel',
                            'dialogue_event_probe']),
 ('18J', '动物/钓鱼/树木', ['_bird_', '_fish_', '_tree_']),
 ('18K', '天气/天灾/雾风/音乐', ['_fog_', '_cloud_', '_rain', '_snow_', '_wind', 'wind_fog',
                                  '_typhoon_', '_thunder_', '_quake_', '_aftermath_', '_disaster_probe',
                                  '_music_region_probe', 'wind_probe']),
 ('18P', 'UI/商店/聊天/设置', ['_ui_', 'ui_', 'test_interaction_ui', '_character_probe', '_chat_',
                                '_shop_', '_settings_scene', '_hud_', '_tuning_probe', '_item_ui_probe']),
 ('18C', '输入/点击/移动', ['_click_', '_hover_fog', '_window_search', '_track_window',
                              '_move_interrupt_camera', '_facing_turn', '_walk_', 'input_',
                              '_input_', '_hero_move_probe', 'locomotion_unit']),
 ('18H', 'AI 行为树运行时', ['_ai_', '_bt_', '_monster_ai_probe', '_monster_brain_probe',
                              '_monster_mode_probe', '_monster_scheduler_probe']),
 ('18L', 'Adventure 世界运行时/模块', ['_world_', 'world', '_b11_', 'adventure_map']),
 ('18M', 'Adventure 地图生成/建筑/山脊/道路/美术核对', ['_gen_', 'map_gen', 'passage_', '_ridge_',
                                                        '_road', '_lake_', '_spawn_', '_building_',
                                                        '_scene_object', '_repro_town_loss',
                                                        '_fresh_buildings', '_rule_multiseed',
                                                        'worldbuild_equiv', '_fast_equiv',
                                                        '_map_options_probe', '_art_rect', '_art_size']),
 ('18N', 'Adventure 交互/挖掘/寻路/客栈/传送', ['_dig_', 'test_dig', '_interact', 'interact_', '_interaction_',
                                                 '_path_task', '_shrine_', '_inn_', '_teleport',
                                                 '_chest_wiring', '_mountain_', '_liftables_probe',
                                                 'glow_probe']),
 ('18O', 'Adventure 怪物/队伍/小地图/相机', ['_monster_', '_team_', '_group_', '_minimap', '_big_map',
                                             '_camera', '_block_window', '_stream_order', '_occlusion',
                                             '_occlude', '_empty_enemy_pool', '_random_team',
                                             '_elite_respawn_probe']),
 ('18B', '内核/模块/时钟/性能/音频/冒烟', ['smoke', 'probe_variety', 'probe_readonly', 'module_shutdown',
                                           'clock_', '_clock_probe', '_hitch_watch', '_frame_jobs',
                                           '_job_step_budget', '_timeproc_', 'runtime_bench', '_memory_probe',
                                           '_map_mem', '_realtime_probe', '_warmup_probe', '_hotupdate_probe',
                                           '_visible_probe', '_restore_visibility', '_stop_settle',
                                           '_schedule_probe', '_tmp_', '_trace_w', 'null_block_probe',
                                           'node_detach_probe', '_eventlog_probe', 'test_perf_watch_owner',
                                           'frame_pace_probe', '_audio_', '_null_services_compile']),
]

def bucket(name):
    for tag, _, pats in RULES:
        for p in pats:
            if p in name:
                return tag
    return '18U'

groups = collections.OrderedDict((t, []) for t, _, _ in RULES)
groups['18U'] = []
for f in files:
    groups[bucket(f)].append(f)

assert not groups['18U'], groups['18U']

order = ['18A', '18B', '18C', '18D', '18E', '18F', '18G', '18H', '18I', '18J',
         '18K', '18L', '18M', '18N', '18O', '18P', '18Q', '18R', '18S', '18T']
titles = {t: name for t, name, _ in RULES}

sec18 = []
sec18.append('## 六、块 18 tests · 施工拆分\n')
sec18.append('> 块 18 按 18A→18T 顺序执行；按“被测领域”分组，一个文件恰好归一块，共 %d 个 `.gd`。'
             'tests 当前按约束冻结，本拆分是解冻后的施工顺序；解冻前任何探针/测试不改。同名 `_probe` 与 `test_*` '
             '按领域合并，不按前缀机械切。\n' % len(files))
total = 0
for i, tag in enumerate(order):
    items = groups[tag]
    total += len(items)
    paths = []
    for it in items:
        base = it
        if base.startswith('sim/'):
            paths.append('tests/%s.gd' % base)
        else:
            paths.append('tests/%s.gd' % base)
    sec18.append('- **%s %s（%d）**：%s。状态：**待施工**。'
                 % (tag, titles[tag], len(items), list_files(paths)))
assert total == len(files), (total, len(files))
sec18.append('')

out = '\n'.join(sec17) + '\n' + '\n'.join(sec18)
open('Temp/_split_sections.md', 'w', encoding='utf-8').write(out)
print('sections written;', len(files), 'tests;', len(tools), 'tools')
print('17 counts:', len(b10), len(b11), len(b12), len(live))
