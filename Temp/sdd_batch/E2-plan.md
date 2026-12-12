# E2 方案：世界逻辑抽离（WorldSim）

> 只做研究与方案，不改产品代码。行号基准：`Assets/Scripts/Adventure/world_view.gd` 共 5717 行（2026-11-18 读取）。B4 合并后行号会漂移，**函数名不变，施工以函数名为锚，开工前重新对表**。
>
> 前置事实：E1 的 `Assets/Scripts/Core/authority/` 目录当前尚未落盘（读时不存在），本方案按 `E1-brief.md` 的协议形状编写；E1 实物落地后以其常量名为准，WorldSim 侧用一层常量别名对齐，不在 world_view 散落字符串。B4 正在改 world_view/fog/clock，本方案任何 section 都不与 B4 并行改 world_view。

---

## 0. 总策略（先定调，避免抽成第二套世界）

1. **所有权迁移，不复制实现**。WorldSim 接管现有 `WorldStore / WorldSpawner / MonsterLedger / AStarGrid2D / Fog 探索表 / Clock 状态 / WorldEventRuntime 排班 / Disaster 状态`，world_view 里对应代码删掉或改成命令转发；不允许"sim 一份、view 再算一份"长期并存。
2. **WorldSim 照 `GridBattle` 的形状做**。`GridBattle` 已经是 scene-free 内核：`setup / start / move_current / use_skill / end_turn / get_state / changed(events)`，没有 Node、没有 UI。`BattleService` 是"数据 + UI + EventBus"的胶水，不搬。WorldSim 相当于"世界版 GridBattle"，world_view 逐步退化成"世界版 BattleService + 渲染器"。
3. **先影子、后夺权、再远程**。每一节先让 sim 只读镜像 + 探针比对，确认零差异后才切单一写入口；切完保留旧路径一个 section 周期做回退。
4. **单一写入口**。过渡期内 `_hero_cell / _object_store / _explored / _disasters` 这些字段只能有一个写者。视图侧同名字段降级为"sim 事件驱动的缓存"，绝不允许 view 再写。
5. **每小节独立可停**。每节有独立探针 + 实机验收 + B4 快照探针回归，红了就停在上一节，不往下推。
6. **战斗域不并入 WorldSim**。`GridBattle` 继续独立（E1 的 `battle_authority` 是另一个开关）；世界只发 `battle_request` 事件、收 `battle_finished` 命令结算世界怪死亡。

---

## 1. 边界清单：world_view.gd 里的模拟 / 渲染

判定口径按任务书：**模拟 = 改物件、改格子、移动、触发、时钟、伤害/定身、随机与排班**；**渲染 = 节点、贴图、镜头、动画、输入手势、UI 提示**。同一函数里两半都有的进「混合」表。

### 1.1 模拟（可整体搬或抽成 sim 模块）

| 组 | 函数（起始行） | 说明 |
|---|---|---|
| 配置/种子 | `_map_options` 919–965；`_apply_tuning` 1179–1193 | 地图 JSON、seed、tuning、遭遇回合上限。OS 参数/文件读取留在边界，规则值进 sim config |
| 行走网格 | `_blocks_cell` 2207–2221；`_has_manual_shape` 2224–2229；`_manual_blocked` 2231–2237；`_is_road_cell` 3413–3415 | 封格规则；`InteractShapes` 数据只读 |
| 网格构建 | `_build_grid_staged` 3467–3614；`_release_interact_passages` 3620–3675 | 深水分块、footprint 封格、路面放行、门缝放行、`_gate_pairs` |
| 寻路查询 | `_find_path` 3681–3685；`_find_path_budgeted` 3687–3690；`_nearest_open_cell` 4963–4975；`_compute_move_range` 4550–4551 | 全是 `WorldLogic` 纯函数包装 |
| 刷/拆物件 | `spawn_object` 3419–3426；`_blocks_kind` 3429–3434；`_cell_in_interact_area` 3439–3460；`despawn_object` 3463–3464 | 写入 `WorldSpawner → WorldStore`，已有纯数据件 |
| 仓库信号（sim 半） | `_on_store_object_added` 3342–3354（封怪格/交互刷新/鸟威胁）；`_on_store_object_moved` 3355–3364；`_on_store_object_removed` 3366–3387（收执行器/解封/取消寻路）；`_on_store_footprint_changed` 3389–3411（回填封格/放行/取消寻路） | 视图半：流式件挂摘、鸟威胁表、交互覆盖表刷新 |
| 怪物 AI | `_setup_monster_ai` 2982–3048；`_tick_monster_ai` 3052–3075；`_sync_monster_brains` 3080–3113；`_drop_monster_brain` 3117–3121；`_monster_cell_free` 3125–3134；`_move_monster` 3152–3164 | 活跃窗、调度器、格落账、网格封格随动 |
| 怪物触发战斗 | `_monster_at` 3988–3992；`_try_bump_monster` 3996–4016；`_request_monster_battle` 4024–4049 | 请求形状进 `BATTLE_REQUESTED`；seed 用了 wall-clock，需改 sim RNG |
| 死亡/补刷 | `_on_monster_died` 5694–5696；`_on_clock_day_changed` 5684–5689 的 `respawn_due` 半 | 账本记死 + 日切补刷 |
| NPC AI | `_setup_npc_brain` 2341–2489（门面注入）；`_tick_npc_perception` 2322–2326；`_npc_witness_battle` 2331–2338；`_tick_npc_units` 2704–2763 的格推进/计时/暂停；`_on_dialogue_started` 3171–3193；`_on_dialogue_ended` 3195–3201；`_on_emotion_event` 3206–3228；`_world_day` 3232–3235；`_reunion_days` 3239–3242；薄转发 2803–2975 | `npc_brain.gd` 决策逻辑；token/遮挡/生活字/气泡不在此列 |
| AI 数据快照 | `_build_item_counts` 2846–2861；`_build_quest_states` 2865–2875；`_load_quest_ids` 2887–2900；`_ai_settings` 2248–2298 | 只读 DataMgr/QuestMgr/文件；二期改 sim port，一期由本地适配器提供 |
| 主角/队伍逻辑格 | `_assign_member_cells` 1654–1686；`_switch_control_to` 1690–1711 的格与操作权；`_on_hero_step` 3970–3982；`_on_hero_move_finished` 4366–4405；`_teleport_hero` 4409–4440；`_sync_hero_cell_to_pixels` 4336–4344；`_settle_hero_on_cell` 4348–4362；`_on_member_ai_changed` 1512–1535 的模式半 | `_hero_cell/_member_cells/_member_ai/_controlled_id` 是权威状态 |
| 主角寻路任务 | `move_hero_to` 4071–4109；`_monster_cell_approach` 4115–4131；`_request_hero_move` 4135–4179；`_tick_path_job` 4183–4194；`_finish_path_job` 4197–4217；`_cancel_path_job` 4219–4223；`_start_hero_path` 4245–4267 | 窗口 A* 是优化；`_path_window` 4228–4241 依赖镜头，见 1.3 |
| 定身/雷击 | `_apply_lightning_stun` 5477–5496；`_is_in_stun_box` 5499–5501；`_start_hero_stun` 5505–5527；`_on_clock_minute_changed` 5531–5541；`_end_hero_stun` 5544–5550；`is_world_unit_stunned` 5554–5557 | 分钟制定身；视图只负责压暗/暂停控制器 |
| 时钟/世界事件 | `_setup_world_events` 5323–5339；`_tick_world_events` 5381–5387；`pick_disaster_cell` 5392–5418；`_area_has_liftable` 5421–5436；`_trigger_disaster_at` 5450–5458；`_game_hours` 5464–5467；`_clock_game_minute` 5471–5472 | 排班主体已在 `world_event_runtime.gd` |
| 天灾 | `_expire_disasters` 5583–5585；`_is_wind_liftable` 5596–5597；`disaster_layer.trigger_disaster_at` 241–259、`_disaster_blob` 264–285、`_disaster_thunder` 305–319、`_disaster_scar` 325–358、`_quake_lane` 362–370、`_clear_lane` 374–391、`_darken_objects` 395–403、`_disaster_typhoon` 410–498、`expire_disasters` 570–581、`_end_typhoon` 746–803 | 换地表/封格/焦土/台风卷物与落地；`grid_rev` 是 sim 修订号 |
| 雾/探索 | `fog_minimap_layer._explored` 85；`reveal_with_radius` 225–237 的状态半；`reveal_buildings` 172–188；`is_explored` 148；`world_view._reveal_buildings` 4979–4980、`_reveal_around` 4984–4985 | 探索集合是权威；纹理/小地图是渲染 |
| 交互结算 | `interaction_service.interact` 191–204、`interact_ground` 207–221、`_resolve_request` 225–263、`handle_cell_click` 290–318、`update_hero_cell` 340–369、`refresh` 373–376、`move_object` 381–405、`try_interact_key` 882–904、`_handle_*` 1021–1102；各 provider 的 effect 半 | 范围判定、触发方式、删物件、发奖、采集计时、对话/进门请求 |
| 状态存档 | B4 的 `_capture_snapshot` / `_load_world` 快照分支 | 一期是本地持久化边界；二期 sim 状态就是存档主体 |

### 1.2 渲染 / 视图（留在 world_view 或各渲染件）

| 组 | 函数（起始行） | 说明 |
|---|---|---|
| UI 装配 | `_ready` 441–514；`_install_ui_scenes` 541–576；`_make_hud_click_through` 673–691；队伍 HUD 696–727；读条 968–989、579–633；战斗宿主 647–671；`_apply_room_mode` 5707–5717 | 节点加载、控件句柄、显隐 |
| 主角立绘 | `_soft_shadow_texture` 1385–1398；`_build_hero` 1405–1449；`_rebuild_hero` 1897–1914；`_dispose_hero_art` 1916–1945；`_free_hero_node` 1948–1954；三层 rig 1958–2122；`_build_hero_points` 2148–2165；`_refresh_hero_points` 2192–2202 | 全是节点/贴图/采样点 |
| 队伍立绘 | `_on_profile_changed` 1455–1464；`_refresh_followers` 1715–1748；`_build_follower_token` 1773–1812；`_build_follower_rig` 1816–1834；`_refresh_team_slot_bar` 1838–1879；`_bind_team_slots` 1881–1893 | 视图重建；格状态来自 sim |
| NPC 立绘/黄环 | `_build_npc_token` 2674–2699；`_build_npc_xray` 2552–2584；`_build_npc_points` 2589–2605；`_sync_npc_xray` 2609–2622；`_update_npc_occlusion` 2626–2627；`_set_npc_glow` 2650–2671；`_sort_npc_z` 2768–2799 | 遮挡/描边/局部层序 |
| 英雄描边/遮挡 | `_build_hero_glow` 2017–2027；`_build_hero_xray` 2054–2073；`_build_hero_pose` 2079–2122；`_sync_hero_xray` 2125–2144；`_update_occlusion` 3742–3781；`_art_below_feet` 3786–3797；`_token_covers_hero` 3800–3807；`_token_occlude_alpha` 3814–3821；`_set_token_occluded` 3824–3827；`_apply_token_alpha` 3830–3831；`_set_token_fade` 3834–3836；`_set_hero_glow` 3839–3851；`_set_hero_xray` 3855–3870；`_alpha_image` 3880–3892；`_alpha_at` 3895–3906 | 纯渲染判定，sim 不关心 |
| 动作表现 | `_advance_walk_phase` 1091–1109；`_update_hero_walk` 1113–1133；`_tick_hero_locomotion` 4272–4308；`_setup_hero_locomotion` 4312–4332；`_update_follower_walk` 1618–1649；`_set_follower_facing` 1601–1614；`_set_hero_facing` 2168–2174；`_apply_hero_flip` 2178–2188；`_set_npc_facing` 3270–3277 | 插值/翻面/摆腿/镜头跟随；格提交由 sim 事件驱动 |
| 层序/流式 | `_object_children_flat` 3703–3706；`_resort_sprites` 3709–3735；`_update_streaming` 1312–1317；`_acquire_cell` 1320–1321；`_build_objects_staged` 1265–1283；`_collect_map_object` 1288–1289 | 视图对象池/流式窗口/整层重排 |
| 地面/图层 | `_setup_ground` 1136–1173；`_setup_layers` 1197–1249；`_apply_layer_geometry` 1252–1262；`_sync_range_scale` 5044–5051 | shader/ImageTexture/ColorRect |
| 揭雾表现 | `_on_fog_cells_revealed` 4990–4999；`_reveal_tokens` 5005–5029；`_fade_token_in` 5033–5041 | 揭立绘/淡入；探索集合来自 sim |
| 镜头/坐标 | `_camera_pos_for_hero` 4712–4716；`_center_on` 5054–5059；`_zoom_camera` 5063–5079；`_apply_camera_zoom_to_layers` 5082–5092；`_camera_pos_for` 5097–5099；`_clamped_camera_pos` 5103–5115；`_clamp_camera` 5118–5119；`_cell_at` 5122–5123 | 纯视图 |
| 悬停/提示 | `_update_hover_highlight` 5127–5137；`_clear_hover_highlight` 5140–5143；`_set_object_tint` 5148–5160；`_tint_token` 5163–5169；`_show_cell_info` 5196–5206；`_on_interaction_result` 5210–5214；`_update_hero_label` 5248–5252；`_set_hint/_append_hint/_set_cell_info/_set_hero_label` 5256–5273 | HUD/聊天/提亮 |
| 输入/手势 | `_on_map_input` 3909–3964；`input_*` 4449–4523；`_toggle_move_range` 4526–4545；`_paint_range` 4555–4568；`_close_move_range` 4571–4578；`_try_player_move` 4581–4608；`_tick_direct_control` 4614–4639；`_direct_input_allowed` 4648–4660；`_poll_direct_vector` 4664–4669；`_keyboard_screen_vector` 4673–4678；`_on_stick_direction` 4682–4686；`_stop_direct_walk` 4689–4697；`_on_hero_blocked` 4701–4709；浮动摇杆 4722–4861；`_read_move_mode` 4875–4881；`_on_move_mode_changed` 4914–4942；`_apply_move_mode` 4945–4953；`_apply_test_teleport` 519–535；`/m` 5362–5377 | 键鼠/触摸/摇杆/命令解析 |
| 小地图/大地图 | `_setup_minimap` 5279–5282；`_update_minimap` 5286–5287；`_update_minimap_live` 5291–5294；`_toggle_big_map` 5297–5301；`_open_big_map` 5304–5311；`_close_big_map` 5314–5315 | 渲染件转发 |
| 天气/灾画面 | `_set_weather` 5601–5602；`_toggle_cloud_shadow` 5605–5606；`_toggle_wind` 5611–5612；`_on_debug_weather` 5619–5636；`_debug_strike_now` 5639–5651；`_debug_trigger_typhoon` 5655–5658；`_on_debug_bird` 5662–5666；`_update_disasters` 5577–5579；`_update_typhoon_visual` 5590–5592；`_cell_in_rain` 5178–5185 | 画面/强度/风柱/云影 |
| 交互几何 | `_interact_art_rect` 5226–5232；`_interact_cell_center` 5236–5240；`_interact_cell_at` 5244–5245；`_interaction_cell_walkable` 5218–5221（改问 sim） | 立绘矩形/坐标换算，作为数据喂给 sim |
| 气泡/对白 | `_setup_world_markers` 3282–3294；`_tick_world_markers` 3297–3300；`_setup_npc_speech` 3305–3327 | 头顶气泡/聊天显示 |
| 战斗视图 | `_on_battle_started` 654–659 的视图半；`_set_battle_mode` 666–669 | 世界让位 |

### 1.3 混合函数（同一函数必须切两半）

| 函数 | 行号 | 模拟半 | 渲染半 | 切法 |
|---|---|---|---|---|
| `_load_world` | 730–917 | 758–874：建仓库/网格/账本/交互/AI/世界事件；875–884：出生格 | 807–845：地面/图层/小地图；885–916：揭雾/重排/镜头/HUD | 拆成 `_sim_boot(map, options)` 与 `_bind_world_view()`；快照分支留给 B4 |
| `_process` | 996–1077 | 1005–1028：1Hz 世界逻辑拍（排班/情绪/数据快照/感知/灾到期/天气 runtime）；1031–1045：寻路/走路/AI/交互轮询 | 997–1004：天气渲染闸；1033–1035：云；1047–1077：标记/描边/鱼/鸟/流式/镜头/台风画面 | sim 先 `tick(dt)` 出事件，view 再消费事件做表现；顺序固定 |
| `_exit_tree` | 1328–1379 | AI/账本/时钟/控制器的 sim 退出 | UI 宿主注销、各渲染件 teardown | sim teardown 前置，视图 teardown 保持 |
| `_on_battle_started` / `_on_battle_finished` | 654–664 | `_battle_active` 标志、`_npc_witness_battle` | 三中心显隐 | 标志与目睹事件进 sim；显隐留视图 |
| `_dig_ground` | 1493–1509 | 面前格判定、`interact_ground` | 提示 | 改成发 `cmd_dig` |
| `_on_member_ai_changed` | 1512–1535 | `_member_ai[id]`、驻守格 | 控制器 abort/收心/重排 | 模式进 sim，位移表现留 view |
| `_on_team_slot_pressed` / `_switch_control_to` | 1472–1477 / 1690–1711 | 控制权、成员格 | 重建立绘/镜头/槽位 | 切人先 sim 改状态，再 view 重建 |
| `_on_hero_step` | 3970–3982 | `_hero_cell`、交互格、揭雾判定 | 朝向、层序、小地图 | sim 收 `hero_step`，事件回 view |
| `_on_hero_move_finished` | 4366–4405 | 终点格、待交战结算 | 提示/小地图/交互名 | 同上 |
| `_teleport_hero` | 4409–4440 | 目标格、取消寻路/意图 | token/镜头/提示 | 先 sim 传送，后 view 落位 |
| `_on_store_*` | 3342–3411 | 网格封/解、取消寻路、交互表刷新 | 流式件挂摘、鸟威胁表、立绘层序 | sim 发事件，view 订阅 |
| `_tick_npc_units` | 2704–2763 | 控制器 tick 的格判/落账、AI 计时、对话暂停 | token 位置、黄环同步、遮挡、层序 | sim 管格与状态；view 管 token |
| `_trigger_disaster_at` | 5450–5458 | 灾种/落点/封格/定身 | 灾件视觉、提示、画面 | sim 决策，view 表现 |
| `_apply_lightning_stun` / `_start_hero_stun` / `_end_hero_stun` | 5477–5550 | 定身结束分钟、暂停控制器 | 压暗/恢复颜色、提示 | sim 记 `stun_until`，view 做 tint |
| `_on_clock_day_changed` | 5684–5689 | `respawn_due` | 标题日期 | 补刷进 sim，标题留 view |
| `_setup_world_events` | 5323–5339 | 排班配置/实例 | Node 挂载、文本信号 | sim 用 RefCounted，view 只订阅事件 |
| `_path_window` | 4228–4241 | 窗口边界本身是 sim 输入 | 由镜头矩形算出 | 本地模式作为命令参数；远程模式 sim 用固定窗口/AOI |

### 1.4 关键状态成员归属

| 归属 | 成员（行号） |
|---|---|
| 应归 sim（权威） | `map/_map_w/_map_h` 214–217；`_hero_cell` 227；`_grid` 267；`_objects_by_cell` 268；`_object_store` 286；`_monster_ledger` 289；`_monster_brains` 318；`_monster_scheduler` 320；`_monster_stun_until` 244；`_hero_stun_until_minute` 240；`_pending_encounter_id` 303；`_battle_active` 301；`_member_cells` 258；`_member_ai` 260；`_controlled_id` 249；`_npc_units` 307 的逻辑半；`_world_events` 273 的排班；`_clock` 426 的时间状态；`_debris` 272；`_fog_layer._explored`；`_disaster_layer._scorched/_disasters/grid_rev`；`_logic_timer` 275；`_world_logic_elapsed` 277；`_path_state/_path_pending/_path_turn_move/_path_grid_rev` 220–222、279；`_ai_items_cache/_ai_quests_cache/_quest_ids_cache` 331–333；`_map_interactables` 342；`_monster_battle_rounds` 305；`_reveal_every` 414 |
| 留在视图（表现/句柄） | `_moving` 218；`_hero_controller` 224；`_camera_seg_start` 226；`_camera_zoom` 266；`_hero_token/_hero_sprite/...` 385–410；`_follower_tokens/_follower_units` 251–254；`_walk_phase/_walk_amount/_walk_last_pos` 405–408；`_hover_*` 228–233；`_alpha_images/_occluders` 418–419；`_glow_*/_xray_*/_pose_*` 392–404、420–422；`_range_image/_range_texture/_range_active/_range_cells` 357–360；`_npc_occlusion_timer` 316；`_stick_*` 365–384；`_last_touch_msec` 384；`_gather_*` 430–432；各层句柄 281–356 |
| 过渡期注意 | `_hero_cell` 被视图大量读取。切到 sim 后它是 **sim 事件驱动的缓存**，view 不再直接赋值；所有写点必须逐一删掉（`_on_hero_step/_on_hero_move_finished/_teleport_hero/_switch_control_to/_load_world` 出生格/B4 恢复格）。 |

---

## 2. 已在独立层的模拟：收编判断

| 文件（行数） | 现状 | 结论 | 收编要改什么 |
|---|---|---|---|
| `world_object_store.gd`（153） | RefCounted、纯数据 + 4 条信号、无 Node | **可直接收** | sim 持有唯一实例；视图保持订阅；B4 的 `snapshot_objects` 接口保留 |
| `world_spawner.gd`（53） | RefCounted、只写 store | **可直接收** | 由 sim 持有；视图不再创建 |
| `world_monster_ledger.gd`（292） | RefCounted、store 信号 + 3 个 Callable | **可直接收** | `day_of` 接 sim 时钟；`despawn/spawn` 接 sim spawner；死亡/补刷由 sim 事件驱动 |
| `map_generator.gd`（2906）/ `map_gen_job.gd`（3594）/ `map_document.gd`（234） | 全 static、种子确定；job 是 RefCounted | **可直接收** | 服务器可用同一 seed 生成；文件读取/地图选择留在边界 |
| `world_logic.gd`（824） | 全 static 纯函数 | **可直接收** | 其中 `camera_pos/cell_at/visible_cell_rect/fit_texture/walk_pose` 是视图几何/表现，标记为 view-only，sim 不调用 |
| `walk_logic.gd`（46） | 全 static 纯函数 | **可直接收** | 无改动 |
| `monster_scheduler.gd`（83） | RefCounted，按 wall-clock 预算轮转 | **需小改后收** | 预算只许影响"这一帧推哪几只"，不许影响决策结果；sim 模式改固定顺序 + 确定性切片 |
| `monster_world.gd`（44）/ `npc_world.gd`（80） | 门面，全是 Callable | **可直接收** | 去掉 `token_at/alpha_at/object_children/draws_in_front` 等视图端口；这些改由 view 侧适配器提供或删除 |
| `monster_brain.gd`（995） | 决策/计时/寻路都是逻辑；但 `_advance_step` 直接写 token、`_token/_pos/_face_token` 直连视图 | **需切** | sim 持有 `_cell/_path/_step_t/_state` 与落账；view 拿 `monster_step` 事件做像素插值/翻面 |
| `npc_brain.gd`（1227） | 决策/生活动作/对话暂停；但走 `ClickControl`、生活字 Label、遮挡/黄环、气泡 | **需切** | sim 持有格与 AI 状态；view 保留 token/遮挡/生活字/气泡；`set_facing` 改为事件 |
| `interaction_gateway.gd`（73） | 纯请求/响应、`request_id`、local/queued | **可直接收** | 已经是命令协议的雏形；sim 直接复用 |
| `interaction_service.gd`（1377） | 范围/触发/待办/覆盖表/读条/发奖混合 | **需切** | 网关、范围、待办、结算、计时进 sim；`rebuild_cover/_art_of/_point_info/art_rect` 作为 view 几何输入 |
| `interactions/*_provider.gd` | chest/gather/dig/enter/forest/npc_talk | **需切** | effect 半（删物件/发奖/请求）进 sim；notify/读条/面板留 view |
| `world_event_runtime.gd`（522） | Node，排班纯逻辑 + `Kernel.jobs/perf` | **需切** | 改 RefCounted；预算注入；`pick_weather/pick_disaster/trigger_disaster` 改 sim 端口；天气排班保留 |
| `fog_minimap_layer.gd`（588） | 探索表 + 迷雾纹理 + 小地图 | **需切** | `_explored/揭示规则` 进 sim；纹理/小地图/大图留视图；B4 的 export/import 改为读写 sim 状态 |
| `disaster_layer.gd`（915） | 地形/封格/焦土/台风生命期 + token/风柱画面 | **需切** | 地表/封格/scorched/台风物品生命期进 sim；token/风柱/闪电画面留视图 |
| `clock_service.gd`（150） | Node，时间状态 + 显示 | **需切/收** | sim 持有时间状态；ClockMgr 退为显示壳。B4 的 export/import 保留并转接 sim |
| `object_stream_layer.gd`（1991） | 渲染/池/流式；同时持有树删除/残骸/scorched 的派生状态 | **留视图** | 树/残骸/scorched 数据必须进 sim `resources`；object_stream 只读 sim 数据建 token |
| `bird_layer/bird_brain/bird_path/bird_fly_fx` | 装饰性鸟群 | **留视图** | 非权威；不影响世界状态；二期可改为 sim 发 `bird_spawn` 事件（可选） |
| `fish_layer/fish_jump_fx` | 装饰 | **留视图** | 同上 |
| `weather_layer.gd`（1493） | 天气画面/强度/雷击画面；雷击落点影响 sim（定身） | **留视图 + 一处转 sim** | 闪电的"摇中/落点"必须由 sim 决定；view 只播闪电 |
| `world_markers/npc_speech/big_map_pan/big_map_markers/mini_map_markers` | 纯 UI/气泡/小地图 | **留视图** | 无 |
| `grid_battle.gd`（1916） | scene-free 战斗内核，`changed(events)+get_state` | **对照件，不并入** | WorldSim 照它的形状；战斗域单独走 `battle_authority` |
| `battle_service.gd`（279） | 数据/UI/EventBus 胶水 | **对照件，不搬** | 世界侧只发 `battle_request`、收 `battle_finished/monster_died` |

---

## 3. WorldSim 内核接口建议（与 E1 authority 对齐）

### 3.1 形状（照 GridBattle / E1 基类）

```gdscript
# Assets/Scripts/Adventure/sim/world_sim.gd
extends "res://Assets/Scripts/Core/authority/world_authority.gd"
# extends RefCounted（E1 基类就是 RefCounted；若 E1 实物不同，以实物为准）

signal events_out(events: Array)          # 继承自 E1
signal state_changed(state: Dictionary)   # 继承自 E1；只发结构变化，不逐帧发

func setup(config: Dictionary, ports: Dictionary) -> void
func load_checkpoint(state: Dictionary) -> bool      # B4 快照恢复 / 远程进房
func apply_command(cmd: Dictionary) -> Dictionary    # {ok, error, code, data, rev}
func tick(dt: float) -> Array                        # 返回本拍事件；同时 events_out 一次
func get_state() -> Dictionary                       # 完整可序列化权威状态（按需/存档）
func get_frame() -> Dictionary                       # 轻量逐帧视图数据（不改状态）
func authority_mode() -> String                      # AuthorityModel.AUTH_LOCAL / AUTH_REMOTE
func snapshot() -> Dictionary                        # B4 用；= get_state 的持久化子集
```

- 本地执行块 `local_world_authority` 只做委托，不复制逻辑：
  `apply_command/get_state/tick` 三句转给 WorldSim；`tick` 返回的事件同时 `events_out.emit`。
- 远程块 `remote_world_authority` 同形，`apply_command` 走 A2 `net.request`，事件走 A3 `WsTransport` 推送；本地视图不感知。
- **WorldSim 不继承 Node、不 add_child、不碰 Kernel/DataMgr/QuestMgr/AIMgr/UIMgr/PoolMgr/ClockMgr**。E1 的 `world_authority.gd` 本身就是 RefCounted，正好。

### 3.2 状态文档（get_state / checkpoint）

```gdscript
{
  "v": 1,
  "run": {"id": "run_2026...", "seed": 123456, "authority": "local"},
  "config": {                      # 决定模拟结果的规则值，必须随档
    "hero_speed_px": 300.0, "reveal_every": 3,
    "npc_walk_scale": 0.35, "monster_battle_rounds": 0,
    "tuning": {}, "ai_settings": {}, "day_minutes": 0, "night_minutes": 0
  },
  "map": {"w": 512, "h": 512, "tiles": "...", "starts": [], "objects": []},  # 大图只随档一次
  "clock": {"seconds": 0.0, "days": 0, "day_minutes": 0, "night_minutes": 0,
            "running": true, "battle_paused": false},
  "hero": {"id": "1", "cell": [x, y], "facing": -1, "stun_until_minute": 0,
           "path": [[x, y], ...], "path_i": 0, "step_t": 0.0},
  "party": {"controlled_id": "1", "members": {"2": {"cell": [x, y], "ai": "follow", "facing": -1}}},
  "objects": [ {"id": "...", "type": "...", "x": 0, "y": 0, "...": "..."} ],  # 与 map.objects 同 schema
  "npcs": {"npc_1": {"cell": [x, y], "facing": -1, "ai": "...", "state": "...",
                     "paused": false, "last_talk_day": -1, "timers": {}}},
  "monsters": {"m_1": {"alive": true, "cell": [x, y], "home": [x, y], "ai": "...",
                       "state": "...", "step": {...}, "cooldowns": {}}},
  "fog": {"w": 512, "h": 512, "bits": "<base64 位图>"},   # 复用 B4 RunSnapshot.pack_fog
  "resources": {"trees_removed": [[x, y]], "debris": [{"cell": [x, y], "variant": "..."}],
                "scorched": [[x, y]]},
  "weather": {"entries": [{"kind": "heavy_rain", "cell": [x, y], "radius": 60, "until_hour": 0.0}]},
  "disasters": [{"kind": "typhoon", "center": [x, y], "radius": 3, "until_hour": 0.0,
                 "items": [{"id": "...", "from": [x, y], "to": [x, y], "t": 0.0}]}],
  "world_events": {"now_hour": 0.0, "timeline_index": 0, "cycle_base": 0,
                   "periods": [], "weather_periods": [], "weather_sets": []},
  "encounter": {"pending_monster_id": ""},
  "flags": {"battle_active": false, "grid_rev": 0},
  "rng": {"map": 0, "ai": 0, "events": 0, "disaster": 0}   # RandomNumberGenerator.state
}
```

- **单一真源**：`objects` 就是 `WorldStore._objects` 的同一份数据，不再另抄一份。
- **静态/动态分离**：`map` 是静态内容，只在 checkpoint/换图时传；逐帧只传 `get_frame()` 和事件。
- **线格式**：`Vector2i` 一律编码成 `[x, y]`；以格为键的字典编码成 `"x,y"` 或数组。`world_sim_codec.gd` 负责 `to_wire/from_wire`，本地可走原生类型。
- **版本**：`v` 与 B4 `RunSnapshot` 的 `"v":1` 对齐；二期加 RNG/配置时升 v2，由 B4 所有者改 `run_snapshot.gd`，E2 不碰该文件。
- **体积**：B4 的 `world_cache` 有 4MB 文件 / 16MB 原始上限。512² 的 `tiles` 不要每 10 秒重写；checkpoint 存静态地图 + 动态状态，定时写只写动态子集（与 B4 协调，必要时拆两个 key）。

### 3.3 命令 kinds（视图 → 权威）

E1 已有的基础常量直接复用（`AuthorityModel.CMD_MOVE` 等），世界专属常量放 `world_sim_model_define.gd`，命名加 `WCMD_` 前缀避免和 E1 抢名。

| kind | payload | 返回 data | 说明 |
|---|---|---|---|
| `move`（E1 `CMD_MOVE`） | `cell:[x,y]` | `{path:[[x,y]...], target:[x,y]}` | 主角点地/点怪接近；sim 算路并校验 |
| `hero_step` | `cell:[x,y]` | `{}` | 本地模式：视图控制器每踏一格上报，sim 落账；远程模式忽略 |
| `hero_settle` | `cell:[x,y]` | `{}` | 半格收心 |
| `hero_teleport` | `cell:[x,y]` | `{}` | `/m`、测试、房间传送 |
| `control_switch` | `hero_id` | `{cell:[x,y]}` | 切队；sim 换控制权与成员格 |
| `member_ai` | `hero_id, mode` | `{}` | hold/follow |
| `interact`（E1 `CMD_INTERACT`） | `target_id` 或 `target_cell`, `source` | `{text, ok}` + 事件 | 宝箱/采集/矿洞/门/NPC 对话 |
| `dig` | `cell:[x,y]` | `{ok}` | 挖掘按钮 |
| `gather_cancel` | - | `{}` | 移动打断采集 |
| `dialogue` | `npc_id, open:bool` | `{}` | 开/关对话；sim 暂停/恢复 NPC AI |
| `emotion` | `target_npc_id, event, source_id, focus_seconds` | `{}` | 情绪事件 |
| `spawn` | `kind, cell, data` | `{id}` | 测试/补刷；正常补刷走 sim 内部 |
| `despawn` | `cell:[x,y]` | `{ok}` | 测试/死亡 |
| `trigger_disaster` | `kind, center, radius, duration_hours` | `{ok}` | 调试面板/世界事件 |
| `set_weather` | `kind, center, radius` | `{ok}` | 调试/天气排班 |
| `battle_finished` | `outcome, world_monster_id` | `{}` | 战斗结算回写世界（胜=怪死） |
| `query_move_range` | `start:[x,y]` | `{cells, edges}` | A 范围；view 缓存绘制 |
| `query_path` | `from,to,window?` | `{path}` | 预览/调试 |
| `snapshot` | - | `state` | B4 定时写盘 |
| `load_checkpoint` | `state` | `{ok}` | B4 恢复/远程进房 |

错误码固定：`bad_command / not_loaded / out_of_range / blocked / no_path / no_target / busy / battle_busy / stale_rev / not_owner`。所有命令带可选 `base_rev`，sim 用 `flags.grid_rev` 拒绝过期格子命令（远程防乱序）。

### 3.4 事件 kinds（权威 → 视图）

| kind | payload | 现有消费方映射 |
|---|---|---|
| `state_changed`（E1） | 变化键/轻量 diff | 视图刷新 HUD/小地图 |
| `object_added` / `object_removed` / `object_moved` / `footprint_changed`（E1 基础） | obj/cell/footprint | 流式件挂摘、交互覆盖表、鸟威胁表、B4 dirty |
| `hero_moved` | `cell, facing` | 主角落位/揭雾/小地图/交互格 |
| `hero_path_started` / `hero_path_finished` / `hero_blocked` | path/cell | 控制器起步/收步/提示 |
| `hero_stun_start` / `hero_stun_end` | `until_minute` | 压暗/暂停/恢复控制器 |
| `unit_stunned` | `cells` | 怪定身状态（视图可显示） |
| `monster_step` | `id, from, to, t, dur` | 怪物 token 插值/翻面 |
| `npc_step` / `npc_facing` | `id, from, to, facing` | NPC token 插值/翻面 |
| `fog_revealed` | `cells` | 迷雾纹理 + 立绘揭出 |
| `interaction_result` | `text, ok, target_id` | HUD 聊天/提示 |
| `interaction_timed_begin/end` | `duration,title,ok,text` | 读条控件（原 `_start_gather_loading`） |
| `battle_request` | request dict | `Topics.BATTLE_REQUESTED` |
| `monster_died` | `id` | `Topics.MONSTER_DIED` |
| `npc_talk` | payload | `Topics.NPC_TALK_REQUESTED` |
| `emotion` | payload | `Topics.EMOTION_EVENT` |
| `resource_gathered` | payload | `Topics.RESOURCE_GATHERED` |
| `world_event_text` | `text` | HUD 事件框（原 `world_event` 信号） |
| `clock_day_changed` / `clock_minute_changed` | `day/hours` | 标题/定身恢复/补刷已由 sim 处理 |
| `weather_changed` | `kind,cell,radius` | 天气件表现 |
| `disaster_started` / `disaster_ended` | kind/center/until_hour/items | 灾件表现 |
| `respawned` | `id, cell` | 立绘重新挂出（走 object_added 亦可） |
| `notice` | `text, kind` | HUD 提示/错误 |

映射原则：**sim 只发自己的事件，不直接 `Kernel.events.dispatch`**。本地适配器（在 world_view 或独立的 `world_authority_local_adapter.gd`，归主会话接线）把上表转成现有 Topics，保证当前订阅者一个字不改。这样远程模式同一条事件流可直接走网络。

### 3.5 端口（scene-free 的边界）

WorldSim 的 `setup(config, ports)` 注入，不直连客户端服务：

```gdscript
ports = {
  "content": {"npcs": Callable, "enemies": Callable, "items": Callable, "quest_ids": Callable},
  "inventory": {"stacks": Callable, "count": Callable, "add": Callable,
                "take": Callable, "gold": Callable, "grant_loot": Callable},
  "quests": {"state": Callable, "available": Callable, "complete": Callable},
  "ai": Callable,              # choose_intent(actor, ctx) -> {state, action}；可空，空则用 sim 内置行为
  "rng_seeds": {"ai": 0, "events": 0, "disaster": 0},
  "perf": Callable,            # 可选；只做耗时打点，不得影响决策
}
```

一期本地适配器把 `inventory/quests/ai` 转到 DataMgr/QuestMgr/AIMgr；二期服务器换成服务器数据。sim 源码里出现 `Kernel. / DataMgr. / QuestMgr. / AIMgr. / ClockMgr. / UIMgr. / Input. / OS. / get_tree()` 一律视为违规，探针做静态 grep 守卫。

### 3.6 确定性要求（不做这些，搬服务器必翻车）

| 问题 | 位置 | 处理 |
|---|---|---|
| 全局 `randi()` 造灾 | `disaster_layer.gd:265`、`:364`、`:419`（`rng.seed = randi()`） | 改用 sim 的 `disaster_rng`（seed 随 run） |
| 怪物 RNG 未播种 | `monster_brain.gd:154 _rng.randomize()` | 按 `(run_seed, uid)` 派生种子 |
| NPC RNG 未播种 | `world_view.gd:2494 _npc_rng.randomize()` | 按 run seed 派生 |
| 地图 seed 用系统时钟 | `world_view.gd:962–963` | run seed 由 sim/服务器定；客户端只显示 |
| 战斗 seed 用 wall-clock | `world_view.gd:4040 Time.get_ticks_usec()` | 改用 `battle_rng` |
| 调度器按 CPU 预算决定谁思考 | `monster_scheduler.gd:71–83` | sim 模式固定顺序 + 固定只数/固定时间片；CPU 预算只用于降载打点 |
| uid 用实例 id | `world_view.gd:2460/2488/2996` | 改 `run_id`；AIMgr 行为树进度要能随 checkpoint 持久化 |
| 天气闪电随机 | `weather_layer.gd:866 randf() < _thunder_chance()` | 落雷判定移到 sim（或 sim 发 `lightning_at` 事件），view 只播 |
| 对话 TTL/情绪衰减 | `AIMgr.tick_emotions/expire_events` 挂在 1Hz 拍 | 二期进 sim 或服务器 AI 服务；一期作为 port |

### 3.7 可单测（不跑世界场景）

- `_netE_world_sim_probe`：32×32 假地图 + 假 ports + 固定 seed；断言 `get_state()` 结构、命令错误码、`tick` 事件形状、同 seed 同命令日志两次运行状态哈希相同。
- `_netE_world_codec_probe`：`to_wire/from_wire` 往返（含 Vector2i、fog 位图、RNG state）。
- `_netE_world_rules_probe`：网格/寻路/封格/门缝/深水/路面放行，与 `WorldLogic` 旧结果逐项相等。
- `_netE_world_shadow_probe`：真实世界场景跑 10 分钟，sim 与 view 的 hero cell/物件数/怪物格/雾格/时钟逐帧比对，差异为 0。
- 静态守卫：sim 目录源码 grep 禁止词；探针启动时读文件断言。
- 这些探针不需要 `Kernel.boot()`、不需要 DataMgr；`--script`/空场景即可跑。

---

## 4. 施工小节（风险从低到高，每节独立可停）

总表：

| 节 | 内容 | 风险 | 主要文件 | 与 B4/E1 冲突 |
|---|---|---|---|---|
| S0 | 基线与冻结 | 无 | 无产品文件 | 等 B4 审阅通过；E1 已落盘 |
| S1 | WorldSim 骨架/状态文档/codec | 低 | 新 sim 文件 + 探针 | 无（纯新增，可与 B4 并行） |
| S2 | 物件/刷怪/账本/寻路网格所有权 | 低 | world_view 758、3331–3411、3467–3675；复用 store/spawner/ledger | 不碰 B4 钩子；`_object_store` 保持同一引用 |
| S3 | 雾状态/时钟/世界事件排班所有权 | 低-中 | world_view 1005–1028、4979–4985、5323–5387；fog layer；world_event_runtime | B4 的 fog/clock 导出导入转接 sim，API 不变 |
| S4 | 主角格/队伍格/寻路命令 | 中 | world_view 1654–1711、3970–3982、4054–4440、4550 | B4 的英雄恢复点改成先恢复 sim |
| S5 | NPC/怪物 AI 格级权威 | 中-高 | world_view 2982–3164、2704–2763；monster_brain/npc_brain | store 状态不变，B4 快照仍可读 |
| S6 | 交互结算权威 | 中-高 | interaction_service/providers；world_view 592–644、1493–1509、4486–4495、5210–5214 | 物件增删仍触发 B4 dirty |
| S7 | 天灾权威 | 高 | disaster_layer；world_view 5392–5597 | trees/debris/scorched 字段与 B4 对齐 |
| S8 | 切权威/本地远程收口 | 中 | E1 local/remote 接线（主会话）；world_view 胶水 | `_capture_snapshot` 改读 sim；快照 v2 |

### 与 B4 的不冲突规则（所有节适用）

1. **B4 先合并、先审阅通过**，E2 才动 world_view；S1 是唯一可以在 B4 未完成时并行做的（纯新增文件）。
2. **B4 的保护区**：`run_snapshot.gd` 整个文件；`_load_world` 顶部的快照读取块；`_capture_snapshot`；快照 Timer；`_exit_tree` 尾部的写盘分支；`_on_back` 的 `RunSnapshot.clear()`。E2 不删、不改写这些块，只在旁边加一行调用新的 sim 辅助函数。
3. **函数级归属**：同一函数内，E2 的新代码放在 B4 块之外，用空行隔开，不改 B4 的缩进/变量；避免整函数重排。
4. **单一数据源**：B4 的 `WorldStore.snapshot_objects()`、fog `export/import`、clock `export/import` 在对应节里改为读写 sim 状态（S2/S3），同一节内同时切读和写，不出现"B4 读 A、sim 写 B"的双源。
5. **每节必须跑** `_netB_run_snapshot_probe` + 实机"同局下线再进"；红就停在上一节。
6. **快照格式**：S1–S7 不改 B4 的 v1 格式；S8 若加 RNG/config 升 v2，由 B4 所有者改 `run_snapshot.gd`，E2 只提供 `sim.snapshot()` 子集。

### S0 — 基线与冻结（无产品代码）

- 目标：拿到 B4/E1 的最终实物；重新生成 world_view 函数行号表；跑一遍现有探针（world/battle/snapshot/AI）存基线日志。
- 动作：只写 `Temp/sdd_batch/` 下的记录/探针清单；确认 E1 的基类方法名、命令/事件常量、`feature_flags.json` 键。
- 退出：基线全绿；B4 的 `_netB_run_snapshot_probe` 可跑；确认 world_view 的 B4 块位置。
- 风险：无。

### S1 — WorldSim 骨架（纯新增）

- 新增：
  - `Assets/Scripts/Adventure/sim/world_sim.gd`
  - `Assets/Scripts/Adventure/sim/world_sim_model_define.gd`
  - `Assets/Scripts/Adventure/sim/world_sim_codec.gd`
  - `tests/sim/_netE_world_sim_probe.gd/.tscn`、`_netE_world_codec_probe.gd/.tscn`
- 内容：继承 E1 基类；状态文档骨架；`setup/apply_command/tick/get_state/get_frame` 空实现 + 时钟/主角格两个最小状态；RNG 流；codec。
- 不动 world_view。B4 无关，可并行。
- 探针：结构、错误码、往返、同 seed 确定性、静态禁词。
- 实机：无（不接线）。
- 退出：探针全绿；`world_sim.gd` 无 Node/Kernel 引用。

### S2 — 物件/刷怪/账本/网格所有权（低风险）

- 目标：把 `WorldStore / WorldSpawner / WorldMonsterLedger / AStarGrid2D / map` 的唯一所有权交给 sim。
- 动文件：
  - world_view：`_load_world` 758（`_object_store = WorldStore.new()` → `_object_store = _sim.store()`，保持同引用）；789–790（spawner 改 sim 内建）；850–862（ledger 改 sim 内建）；3331–3411（仓库信号：sim 半删除/移走，视图只留流式/鸟/交互覆盖）；3467–3675（网格构建改调 sim）；`_spawn_object/despawn_object` 3419–3464 转发；`_connect_object_store` 改为订阅 sim 事件。
  - 新 sim 模块：`sim_grid.gd`（可放同一文件，按项目习惯不强拆）。
- 不碰：B4 的 `snapshot_objects`（保持在 store 上，因 `_object_store` 是同一引用，B4 代码零改动）。
- 探针：同 seed 网格 solid 集合哈希相等；spawn/despawn/move 语义；ledger 记死/日切补刷；物件事件顺序。
- 实机：进图→采集一棵树→开一个宝箱→看小地图/层序；B4 快照恢复后物件状态一致；`_netB_run_snapshot_probe` 绿。
- 退出：world_view 不再直接 `_grid.set_point_solid`（除过渡期无）；物件增删只经 sim。

### S3 — 雾/时钟/世界事件排班（低-中）

- 目标：`fog._explored`、clock 时间状态、world_event_runtime 排班归 sim。
- 动文件：
  - world_view：`_setup_layers` 1201（fog configure 仍留）；`_process` 1005–1028（1Hz 逻辑拍改 `_sim.tick`）；`_setup_world_events` 5323–5339（sim 建排班，view 只订阅事件）；`_tick_world_events` 5381–5387 删除/转发；`pick_disaster_cell` 5392–5418 移 sim；`_reveal_*` 转发 sim 命令；`_on_clock_day_changed` 5684–5689 补刷半移 sim。
  - `fog_minimap_layer.gd`：`_explored` 改为 sim 状态的只读副本；新增 `apply_explored(cells)`（或从事件增量应用）；`export/import` 转 sim（B4 文件已审阅后再改）。
  - `world_event_runtime.gd`：去 Node/`Kernel.jobs/perf`，改 RefCounted；`pick_weather/pick_disaster/trigger_disaster` 端口化。
  - `clock_service.gd`：sim 拥有 `clock` 状态；ClockMgr 只显示（B4 的 export/import 转 sim）。
- B4：保持 v1 快照字段；fog/clock 的 export/import 在 sim 状态上实现，探针不变。
- 探针：同 seed 跑 100 游戏小时排班序列相等；雾揭示集合逐格相等；时钟暂停/战斗暂停语义；B4 雾/时间往返。
- 实机：走图揭雾、小地图/大地图、世界事件文本、日切补刷；同局下线再进雾/时间原样。
- 退出：view 不再写 `_explored`/clock 状态。

### S4 — 主角/队伍逻辑格与寻路命令（中）

- 目标：`hero.cell / party.members / pending_encounter / move_range` 归 sim；视图控制器只做表现。
- 动文件：
  - world_view：`move_hero_to` 4071–4109、`_monster_cell_approach` 4115–4131、`_try_bump_monster` 3996–4016、`_request_hero_move` 4135–4179、`_tick_path_job` 4183–4194、`_finish_path_job` 4197–4217、`_cancel_path_job` 4219–4223、`_on_hero_step` 3970–3982、`_on_hero_move_finished` 4366–4405、`_teleport_hero` 4409–4440、`_switch_control_to` 1690–1711、`_assign_member_cells` 1654–1686、`_compute_move_range` 4550、`_on_member_ai_changed` 1512–1535。
  - `_path_window` 保留为本地提示参数；远程模式 sim 用固定窗口/服务器 AOI。
- 兼容：视图 `ClickControl/HeroController` 继续跑动画；每踏一格发 `hero_step`（本地模式），sim 回 `hero_moved`；点怪意图由 sim 保存并在 `hero_path_finished` 结算。
- B4：恢复时先 `sim.apply_command(load_checkpoint)` 设 hero，再让 view `_hero_cell` 从 sim 读；B4 块本身不改。
- 探针：200 组随机起终点路径相等；点怪接近格/顶怪判定；A 范围 cells/edges；重复 `hero_step` 幂等。
- 实机：点地走、走半格改道、点怪开战、直走顶怪、A 范围、切队、`/m`、B4 恢复英雄格。
- 退出：view 不再直接改 `_hero_cell`（只读缓存）。

### S5 — NPC/怪物 AI 格级权威（中-高）

- 目标：sim 跑 `monster_scheduler / monster_brain / npc_brain` 的格决策与落账；view 用 `monster_step/npc_step` 插值和翻面。
- 动文件：
  - world_view：`_setup_monster_ai` 2982–3048、`_tick_monster_ai` 3052–3075、`_sync_monster_brains` 3080–3113、`_move_monster` 3152–3164、`_monster_cell_free` 3125–3134、`_monster_token_at` 3138–3147（留 view）、`_setup_npc_units` 2492–2546（逻辑字段移 sim）、`_tick_npc_units` 2704–2763、`_on_dialogue_*` 3171–3201、`_on_emotion_event` 3206–3228。
  - `monster_brain.gd`：删除 `_token/_pos/_face_token` 依赖；`_advance_step` 拆成"到点提交格子 + 发 step 事件"；view 侧新增插值器。
  - `npc_brain.gd`：同样拆；`set_facing` 改事件。
  - `monster_world.gd/npc_world.gd`：删除视图端口（token/alpha/object_children）。保留 `view_tier` 吗？sim 模式用固定决策间隔；本地过渡可保留。
- 兼容：活跃窗（`active_window_ids`）继续是"只跑英雄身边"的 AOI；sim 只有窗内怪思考，窗外状态冻结（与现状一致）；服务器 AOI 用同一口径。
- B4：怪物 alive/cell 在 store 里，快照不变；恢复后 sim 需重建 brain（B4 当前不存 AI 计时/RNG，S8 升 v2 补）。
- 探针：同 seed 10 分钟怪物格轨迹哈希；NPC 日常轨迹；对话暂停/恢复；调度顺序；路径节点预算不影响结果。
- 实机：巡逻/追击/顶怪、NPC 散步/生活动作、模态暂停、对话暂停、日切补刷、B4 恢复后怪不瞬移。
- 退出：view 不再推进 AI 格（只推进 token）。

### S6 — 交互结算权威（中-高）

- 目标：交互网关/范围/待办/结算/计时归 sim；view 只发命令、放读条、显示结果。
- 动文件：
  - `interaction_service.gd`：`_gateway/_resolve_request/范围/待办/refresh/move_object` 进 sim；`rebuild_cover/_art_of/_point_info` 留 view 作为几何输入；`begin_timed` 改 sim 计时 + `interaction_timed_*` 事件；`notify` 改事件。
  - providers：chest/gather/dig/enter/forest_tree/npc_talk 的 effect 进 sim；读条/面板/发声留 view。
  - world_view：`_start_gather_loading` 592–633 改由事件驱动；`_cancel_gather_on_move` 638 发改 `gather_cancel`；`_dig_ground` 1493–1509、`input_interact` 4486–4495、点击路径 3909–3964 发改命令。
- 数据：发奖走 `ports.inventory`；一期本地适配器转 DataMgr。sim 不直接扣背包。
- B4：删物件仍经 store 信号触发视图 dirty；快照不变。
- 探针：宝箱/采集/挖矿/开门的奖励与删件结果；范围边界（白圈/黄圈/门格）；计时完成/取消；NPC 对话请求。
- 实机：采树/矿/石、开箱、进门、NPC 对话、挖掘、移动打断采集；B4 恢复后已开箱/已采状态。
- 退出：view 不再直接 `remove_object/grant_rewards`。

### S7 — 天灾权威（高风险）

- 目标：灾种决策、地表变化、封格、焦土、台风卷物/落地、雷击定身归 sim；view 播画面。
- 动文件：
  - `disaster_layer.gd`：`trigger_disaster_at/_disaster_blob/_disaster_thunder/_disaster_scar/_quake_lane/_clear_lane/_darken_objects/_disaster_typhoon/expire_disasters/_end_typhoon` 的状态半移 sim；`update_disasters/update_typhoon_visual` 只留 token 运动表现（由 sim 的 `items` 状态驱动）。
  - world_view：`_trigger_disaster_at` 5450–5458、`_apply_lightning_stun` 5477–5496、`_start_hero_stun/_end_hero_stun`、`_expire_disasters` 5583–5585、`_on_weather_lightning_strike` 5670–5671。
  - 天气：落雷判定移 sim（见 3.6）。
- B4：`trees/debris/scorched` 改由 sim `resources` 提供；B4 的 `_capture_snapshot` 字段名不变，值来源换 sim（S8 或本节内与 B4 对齐）。
- 探针：同 seed 的灾格集合/通道/封格/台风卷物集合与落点相等；定身结束分钟；`grid_rev` 递增使寻路作废。
- 实机：调试面板雷击/地震/火山/台风；定身倒计时；小地图/迷雾；B4 恢复焦土/残骸/树。
- 退出：view 不再直接 `set_point_solid`/改 tiles/删树。

### S8 — 切权威与本地/远程收口（中风险）

- 目标：`feature_flags.world_authority` 切 `local`（WorldSim）/`remote`（RemoteAuthority）；删影子比对；world_view 只发命令、收事件。
- 动文件：
  - E1 的 `local_world_authority.gd/remote_world_authority.gd` 接线由主会话做（E1 文件归 E1/主会话，E2 agent 不改）。
  - world_view：`_capture_snapshot` 改 `sim.snapshot()` + 视图专属字段；`_load_world` 恢复改 `sim.load_checkpoint`；删掉过渡期的双路径/影子开关。
  - 静态守卫：grep `world_view` 里对 sim 状态的直接写；grep sim 里的 `Kernel/DataMgr`。
- B4：快照 v2（加 `rng/config`）由 B4 所有者改 `run_snapshot.gd`；E2 提供子集。旧 v1 仍可读（缺 RNG 时用默认种子，已知差异写入报告）。
- 探针：假远程传输（内存队列）回放同一命令日志，local/remote 状态哈希一致；断线重连不重复执行；`stale_rev` 拒绝乱序。
- 实机：完整跑一局（走图/采集/战斗/天灾）→ 回营地 → 新局 → 同局下线再进；local/remote 各一次。
- 退出：world_view 对世界状态零直接写；远程块可用。

---

## 5. 风险与不可抽部分

### 5.1 明确不可抽（必须留在视图）

- **输入/手势**：`InputEvent`、`_on_map_input`、浮动摇杆、触摸鼠标去重、键盘向量、模态/聊天让位、`input_*`。服务器只收语义命令，不收原始输入。
- **Tween/动画**：走腿摆动、镜头跟随、token 淡入/半隐/描边 tween、台风风柱、云影、鸟/鱼。sim 只给格/时段/目标，动画由 view 插值。
- **节点创建/贴图/Shader**：所有 `Control/TextureRect/SubViewport/ImageTexture/ShaderMaterial`、对象池、流式窗口、小地图/大地图、HUD、读条。
- **遮挡/层序算法**：`_alpha_at/_fit_texture/_update_occlusion/_resort_sprites/_sort_npc_z`，依赖屏幕像素与贴图 alpha，服务器没有贴图。
- **镜头相关判定**：`_path_window`（视野窗口）、`_ai_view_tier`（视口矩形 LOD）、`_reveal_following_hero`（像素反推格）。这些是客户端优化，服务器要用 AOI/固定窗口替代，不能原样搬。
- **本地持久化**：B4 的 `run_snapshot.gd` + `world_cache` 是客户端离线恢复；服务器权威后只作为本地镜像/断线兜底。
- **调试/测试入口**：`--tp/--seed/--talk`、`/m`、天气测试按钮、`_apply_test_teleport`、房间迷你世界模式。
- **战斗 UI**：`BattleService` 的 UI/奖励结算；世界只收结算事件。

### 5.2 语义风险与对策

| 风险 | 说明 | 对策 |
|---|---|---|
| 双写者 | 过渡期 view 和 sim 都改 `_hero_cell/_grid/_explored` | 每节先切读再切写；静态 grep 守卫；shadow 比对差异即失败 |
| 视图反推格 | `_sync_hero_cell_to_pixels` 用像素算格，sim 没有像素 | sim 用格/路径进度；view 只做表现；删除反向写 |
| AI 行为漂移 | `monster_brain` 的随机/CPU 预算/`AIMgr` 行为树进度 | 播种、固定决策节拍、行为树进度随 checkpoint；golden trace 比对 |
| 雷击/天气 | 天气是画面，但落雷会定身 | 落雷判定进 sim；view 只播闪电；天气强度可保留本地表现 |
| 数据服务耦合 | 交互发奖、AI 金币/背包/任务、战斗奖励走 DataMgr | `ports.inventory/quests/content`；一期适配器转 DataMgr，二期服务器数据 |
| 快照不完整 | B4 v1 不存 RNG/AI 计时/配置 | S8 升 v2；在此之前恢复后 AI 节拍有偏差，写入已知差异 |
| 性能 | sim 每帧 + 视图每帧；2000+ 怪 | 沿用活跃窗/AOI；sim 只跑窗内 AI；分帧调度保持确定性上限 |
| 消息风暴 | 每步都发事件 | 事件按拍批量发；`state_changed` 只发结构变化；移动用 `step` 事件而非全量状态 |
| 线程 | 服务器可能多线程 tick | 一期主线程；sim 不发 Node 信号，不碰场景树；二期由服务器适配器负责线程边界 |
| 无 git | 回退靠文件副本 | 每节开工前留 `.bak`，退出条件不满足即还原；不跨节叠加 |

### 5.3 与 B4 / E1 的具体冲突点

- **B4 world_view 钩子**：`_load_world` 顶部快照读取、`_capture_snapshot`、10 秒 Timer、`_exit_tree` 写盘、`_on_back` 清快照。E2 S2/S3/S4/S8 都会碰到相邻逻辑；规则是 B4 块不动、E2 只加辅助函数调用，且 B4 合并后再开工。
- **B4 fog/clock 文件**：`fog_minimap_layer.gd`、`clock_service.gd` 的 export/import 在 S3 转接 sim；在 B4 审阅前不碰。
- **E1 authority 文件/feature_flags**：E2 只读、只继承；`local_world_authority/remote_world_authority` 的接线由主会话做，E2 不越界。
- **行号漂移**：B4 在 `_load_world` 顶部加代码会让本文所有行号后移；施工前用函数名重新定位，禁止按旧行号盲改。
- **快照体积**：B4 `world_cache` 4MB 上限；sim 全量 state 含 512² tiles 可能超。checkpoint 与定时快照分开（静态地图只写一次），由 B4 所有者决定 key 结构。

### 5.4 验收口径（每节都按这个判）

1. 单元探针全绿（sim 无场景、无 Kernel/DataMgr）。
2. 现有回归探针不红：world/battle/AI/snapshot 至少跑 `_netB_run_snapshot_probe` 与 world 相关探针。
3. 实机走查：该节涉及的操作全部手动过一遍；视觉无回归（层序/遮挡/雾/小地图）。
4. 同局下线再进：该节接管的状原样恢复；未接管项按 B4 已知差异记录。
5. 差异比对：shadow 模式下 sim/view 状态哈希一致；不一致必须定位到具体字段才允许切权威。
6. 性能：1Hz 逻辑拍与 AI 活跃窗的帧耗时不低于现状基线（`Kernel.perf` 分段对比）。

---

## 6. 一句话结论

WorldSim 按 GridBattle 的 scene-free 形状收编 store/grid/clock/fog/AI/interaction/disaster 七块模拟，world_view 退化为"命令发送 + 事件渲染"；按 S0–S8 从数据层到天灾逐节夺权，每节以探针 + 实机 + B4 快照回归为闸门，B4 合并前只做 S1。
