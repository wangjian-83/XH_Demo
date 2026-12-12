# E2-S2 报告：物件/刷怪/账本/行走网格所有权夺权

状态：DONE（代码已改；探针已写，未运行 —— 按任务书由主会话统一跑）

## 一、改动文件

### 1. `Assets/Scripts/Adventure/sim/world_sim_model_define.gd`
- 新增 `WEVT_OBJECT_ADDED / WEVT_OBJECT_REMOVED`（与 E1 同值别名，视图不用再引 E1 文件）。
- 新增网格分帧阶段常量 `WGRID_STAGE_IDLE / WATER / TERRAIN / OBJECTS / ROADS / DONE`。
- 其余不动。

### 2. `Assets/Scripts/Adventure/sim/world_sim.gd`
新增 S2 所有权块（全部 scene-free，禁词零命中）：
- **持有**：`_world_map`（与视图 `map` 同一引用）、`_store`、`_spawner`、`_ledger`、`_grid`
  （AStarGrid2D）、`_gate_pairs`、`_grid_footprints`（= store.footprints() 同一字典）、
  `_interact_shapes`（视图灌入）。
- **装配 API**：`attach_world(map,w,h)`（仓库按 `map.objects` 同一数组 `load_from`，
  同步 `state.map` / `state.objects`）、`bind_object_events()`、`setup_ledger()`、
  `set_interact_shapes()`；访问器 `world_map/store/spawner/ledger/grid/gate_pairs`；
  `teardown()`（断仓库信号、清账本、抛引用）。
- **物件 API**：`spawn_object / despawn_object / move_object(seal, keep_old_check) / open_cell`。
  - `spawn_object` 复刻旧视图口径：英雄格不刷（`hero_cell` 端口）、`_blocks_kind` +
    `_cell_in_interact_area` 红蓝格分档、越界/占用由刷怪入口拒。
  - `move_object`：仓库落账 + 网格随动一次完成；`keep_old_check` 是 Callable，
    **在仓库落账之后才求值**（旧格是否被别的占地压着由视图判，求值时刻与旧实现一致）。
- **网格建图**：`grid_build_begin(map,w,h,shallow_max)` + `grid_build_step(budget_usec)`，
  分帧状态机逐段复刻旧 `_build_grid_staged`：深水扫描 → 林地权重 → 物件封格/footprint →
  路格放行 → 结构回封（塔基/矿洞/房子/手画占地）→ 通道放行 → 门缝放行 → 门缝边表。
  `grid_build_begin` 收当前地图（换图探针也走这条）。
- **仓库信号 → 网格 + 事件**：`_on_store_object_added`（怪格封死）、
  `_on_store_object_removed`（按空/非空 footprint 解封）、`_on_store_object_moved`（只外发）、
  `_on_store_footprint_changed`（封格 + 通道放行；非封格物早退且不外发，与旧视图一致）。
  外发格式：`events_out.emit([{"kind": "object_added|object_removed|object_moved|footprint_changed", ...}])`。
- **账本端口**：`clock_day`（缺省退回 state.clock.days）、拆件走 `despawn_object`、
  补刷走 `spawn_object` 且先判森林树哈希（与旧闭包逐字同口径）。
- **命令通道**：`apply_command` 接 `WCMD_SPAWN`（payload `object_kind/cell/data`，返回 `id`）
  与 `WCMD_DESPAWN`（空格 → `no_target`），内部复用上面的同一入口。
- 规则函数从视图原样搬入：`_blocks_cell / _has_manual_shape / _manual_blocked / _is_road_cell /
  _blocks_kind / _cell_in_interact_area / _release_interact_passages`。
- `_normalized_map` 改为按引用收 `tiles/starts/objects/solid`（objects 必须与仓库同数组）。

### 3. `Assets/Scripts/Adventure/world_view.gd`（只动 S2 范围）
- 预载换成 `WorldSimScript + SimModel`；删 `WorldStore / WorldSpawner / WorldMonsterLedger`。
- `_load_world`：仓库/刷怪入口改 `_sim_boot()` 内建，`_object_store = _sim.store()`
  （**同一引用**，B4 零改动）；`_objects_by_cell/_grid_footprints/_spawner` 改同一引用别名；
  账本改 `_sim.setup_ledger()`；快照顶部块、`_capture_snapshot`、快照 Timer、`_on_back` 均未动。
- `_connect_object_store`：改 `_sim.bind_object_events()` + 订阅 `events_out` → `_on_sim_events`；
  视图半保留（存盘脏标记、交互覆盖表、流式件挂摘、鸟威胁表），封格/解封/通道放行已从视图删。
- `spawn_object / despawn_object` 转发 sim；`_sim_boot()` 注入 `hero_cell / clock_day` 端口。
- `_build_grid_staged`：改为驱动 `grid_build_begin/step`、读条比例/文案保持旧口径
  （水面 95%、建网/标障碍 95%+3%、放行道路 98%），末尾 `_gate_pairs = sim.gate_pairs()` +
  灾件 `bind_walkability` + 取消寻路。
- `_move_monster`：改 `_sim.move_object(..., true, covered_check)`，占地判据以 Callable
  在落账后求值；NPC 散步改 `_sim.move_object(..., false)`。
- `_teleport_hero` 的单格放行改 `_sim.open_cell(cell)`。
- `_exit_tree`：在 B4 写盘分支与账本清理之后加 `_sim.teardown()`（旁加调用，B4 块未改）。
- 删除视图里的 `_release_interact_passages / _blocks_cell / _has_manual_shape /
  _manual_blocked / _is_road_cell / _blocks_kind / _cell_in_interact_area`（已迁 sim）。

### 4. 新增探针
- `tests/sim/_netE_world_ownership_probe.gd` + `.tscn`（根 Node，deferred 运行）。

## 二、影子比对与事件顺序（探针内做的闸门）

同一张 64×64、同 seed（`20261119`）真实生成图 + 同一份确定性 footprint 表：
- **旧算法影子**：探针内按 S2 前 `world_view._build_grid_staged` 逐段复刻一份 oracle
  （深水批量 BFS / 林地权重 / 物件 footprint / 路格放行 / 结构回封 / 通道 / 门缝 / 边表）。
- **断言**：sim 分帧建图与 oracle 的 **solid 集合哈希相等**、**林地权重哈希相等**、
  **门缝边表相等**；同 seed 两个 sim 两次建图哈希也相等。
- **事件顺序**：spawn / footprint(空) / footprint(多格) / despawn / move 的
  `object_added → footprint_changed → object_removed → object_moved` 序列逐项比对；
  被拒的刷怪不发事件。
- **语义**：怪格封死（与 `_monster_world_probe` 现行口径一致）、空 footprint 回填封锚点、
  拆件解封、seal=false 不封格、seal=true 封新解旧、keep_old_check=true 保旧格、open_cell。
- **账本**：登记/出生格/频率、死亡记天走 `clock_day` 端口、死亡拆件幂等、未到期不补、
  到期补回同 id、出生格被占 → 最近空格补回。
- **装配同引用**：仓库 `all()` 增删即 `map.objects` 增删；`world_map` 与视图 map 同引用；
  `state.objects` 与仓库一致；英雄格拒刷。
- **静态守卫**：sim 三源码 14 个禁词零命中；WorldSim 有全部 S2 API。
- **夺权守卫**：读 `world_view.gd` 源码断言 `.set_point_solid(`、`.set_point_weight_scale(`、
  `_object_store.add/remove_at/move_npc/load_from/set_footprint(` 全部不出现；
  `_sim.spawn_object/despawn_object/move_object/open_cell/bind_object_events/events_out.connect/
  grid_build_begin/setup_ledger` 全部出现。

## 三、探针清单（主会话执行）

```
Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/sim/_netE_world_ownership_probe.tscn
```

- 结尾 `[NETE_WORLD_OWNERSHIP] RESULT pass=%d fail=%d`，失败退出码非 0。
- 回归（主会话）：`tests/world.tscn` 应仍 53/2；`_netB_run_snapshot_probe` 52/52；
  建议补跑 `_spawn_probe`、`_mine_grid_probe`、`_road_probe`、`_monster_world_probe`
  （换图/换网格探针依赖 `_build_grid_staged`，本次已保留其入口与"开头换格、末尾绑灾件"时序）。

## 四、实机走查清单

1. 进图（读条文字/进度无跳变）→ 走一圈（寻路/门缝/矿洞/瞭望塔）→ 小地图与大图层序正常。
2. 采一棵树、开一个宝箱：物件消失、交互覆盖表刷新、立绘/层序不闪。
3. 打一只怪：死亡后尸体格恢复可走；日切补刷回出生格（或被占时最近空格），同 id。
4. 观察巡逻怪移动：旧格放开、新格封死，地图上不留"看不见的墙"。
5. NPC 散步：不封格、不取消玩家寻路。
6. `/m x,y` 传送：落点不卡格（open_cell）。
7. B4：同局下线再进 → 物件/网格/怪物状态一致；回营地后再进是新局。
8. 战斗进出、天气/天灾测试按钮照旧（本条只验 S2 未碰坏相邻链）。

## 五、已知差异 / 边界

1. **事件通道**：物件增删挪改为 sim `events_out` 单事件数组；tick 的时钟事件后续小节
   会共用同一通道，视图 `_on_sim_events` 目前忽略非物件 kind。
2. **建图驱动**：规则与游标在 sim，视图只按 `grid_build_step(LOAD_SLICE_US)` 分帧并配读条；
   逐帧写入的先后顺序与旧实现一致（预算耗尽才 await）。
3. **换图探针兼容**：`grid_build_begin(map,w,h,shallow)` 每次收视图当前地图；
   `_mine_grid_probe/_road_probe` 换 `view.map` 后重调 `_build_grid_staged` 仍按新图建。
4. **store 仍是 footprint 回填目标**：`object_stream` 直接 `store.set_footprint`（渲染件才有贴图），
   这是原设计；封格规则已移至 sim 的信号处理。
5. **两道既有直写仍在（归后续小节）**：`disaster_layer` 直接 `store.remove_at` + 写 grid（S7）；
   `interaction_service`/providers 直接 `store.remove_at`（S6）。它们不在 S2 可碰清单里；
   这些删除仍经仓库信号被 sim 接手（封格/解封/事件/账本），行为与旧一致。
   S2 的"单一写入口"目前只约束 world_view。
6. **`get_state/load_checkpoint` 仍是 S1 语义**：运行中 `load_checkpoint` 不会重建仓库
   （S8 处理）；S2 视图不调用它。`get_state` 会深拷贝共享地图数组，S8 拆静态/动态。
7. `_spawn_probe` 的断言"怪不封格"与现行产品口径（怪格封死，`_monster_world_probe` 已锁）
   相反，属既有探针陈旧，本 S2 未改它；新探针按现行口径断言封死。

## 六、硬约束自检

- 未用 git；开工前已留 `world_view.gd.bak_s2`、`world_sim.gd.bak_s2`、
  `world_sim_model_define.gd.bak_s2`。
- 未跑 Godot / headless / 编辑器；未派子 agent。
- 只改独占文件 + 新探针；未碰 fog/clock/E1/kernel/topics/boot/save_store/net/social/battle/
  interaction/monster_brain/npc_brain/disaster；`run_snapshot.gd` 零改动。
- B4 保护区：`_load_world` 顶部快照块、`_capture_snapshot`、快照 Timer、`_exit_tree` 写盘分支、
  `_on_back` 清快照全部原样；只在 `_exit_tree` 账本清理后旁加 `_sim.teardown()`。
- 全文件 Tab 缩进（脚本核对：无行首空格）；括号配平核对通过。
- sim 禁词 shell + 探针双重核对零命中。

## 七、疑虑

1. **探针未运行**：本批禁跑引擎，语法/行为以静态核对 + 影子 oracle 自证为主；
   首次跑若红，最可能在 `AStarGrid2D.get_point_weight_scale`（探针取权重）与
   `events_out` 嵌套 emit 的视图重入顺序两处，报告里已给定位线索。
2. **`load_checkpoint` 双源**：attach 之后调用 checkpoint 恢复会出现"state 新、仓库旧"，
   S2 运行时不用；S8 必须同时切 store 重建。
3. **`get_state` 地图深拷贝成本**：512² 时不可逐帧调用；S8 拆静态/动态后再允许定时快照。
4. **怪物封格口径**：我按 `_monster_world_probe`（怪脚下封死）实现；若产品意图其实是
   `_spawn_probe` 的"怪不封格"，请主会话定调，改动点只在 sim `_on_store_object_added` 一行。
5. **`.gd.uid`**：新增探针尚无 uid 文件（禁跑引擎，Godot 首次导入自行生成，与 S1 同状况）。
## 八、返工 round 1（the vendor 接手）

状态：DONE（结论=B：固有测试偶发，不改产品逻辑；新探针已写，未运行）

### 1. 结论

tests/world.tscn 的 `不限格数走到 far`（world.gd:395）与 `英雄到达目标`（world.gd:410）
两条断言失败**不是 S2 引入的时序差**，而是测试自身对"随机图 + 运行中怪物 AI"的固有假设：

- **A 类证据（S2 无关）**：`world_view.gd` vs `.bak_s2` 的完整 diff 只落在物件仓库/刷怪/
  账本/网格建图/事件转发；`move_hero_to`(:4062)、`_request_hero_move`(:4126)、`_find_path`(:3671)、
  `_start_hero_path`、`_on_hero_move_finished`、`_request_monster_battle`(:4015) 与
  `Locomotion/*`（HeroController/ClickControl/MediumGround/locomotion_mover）
  **逐字未改**。行走链路与 S2 之前共用同一份代码。
- **主线对照（主会话已跑，progress.md:95）**：临时换回 `.bak_s2` 跑 PRE-S2=53/2，
  还原 S2 现状=53/2 ⇒ 走路失败不可复现为 S2 确定回归。
- **线索①（成立，但属固有）**：默认行为树 `Assets/Config/ai/monster_guard_bt.json`
  「主角进 6 格 → 追踪；贴到 2 格 → engage」，`monster_brain.gd:405 _tick_engage` 贴身时调
  `_world.battle` → `world_view.gd:3224` → `_request_monster_battle`，
  其 :4021-4024 在 `_moving` 时 `_hero_controller.abort(); _moving=false`。
  `.bak_s2` 同一段（bak:4257）逐字相同 ⇒ 怪在行军途中贴上来会**静默中止走路**，
  英雄停在中途格，`_on_hero_move_finished` 不会触发 ⇒ 测试的等待循环退出而 `_hero_cell≠target`。
  world.tscn 每局随机图/随机怪位，故偶发（run1 命中 far 那条、run2 命中 target 那条）。
- **线索②（成立，但属产品规则）**：`_request_hero_move` 走窗口 A*，
  `world_logic.gd:432 _window_finish_fallback` 在"窗口内到不了点击格"时把目标改成
  "已弹出可达格里屏幕距离最近的一格"。64² 图上 0.5 倍视野约 15×15 格，点击 11 格外
  一旦路绕出窗，far 点不可达 → 回退到半路的格 ⇒ `不限格数走到 far` 必然停在 end≠far。
  这是 `_request_hero_move` 的既定行为，S2 前后同一份 `world_logic.gd`，与本回归无关。
- **线索排除**：怪"中途封格"不会让英雄停步——`click_control.gd:19 request_move` 只在
  起步时对整条路做一次 `can_enter_cell` 校验，行走中不重查、不重算 ⇒ 封格不是停走原因。

故按任务书 B 执行：**未改任何产品逻辑**，只新增固定 seed 探针把上述机理钉死。

### 2. 新增文件

- `tests/sim/_netE_walk_determinism_probe.gd` + `.tscn`（固定 seed=20261119，64×64，
  不 boot Kernel、不跑世界场景、不派子 agent）。
- 覆盖 5 组用例：
  1. 全图 A*：路首=英雄格、路尾=目标、同查询两次逐格一致（`move_hero_to` 入口）。
  2. 窗口 A*：复刻 `_path_window`（含相机钳制），按窗口自身结果分档断言
     "直达=点击格" / "回退=最近可达格且≠点击格"（对应线索②）。
  3. 真实 `HeroController + ClickControl` 逐帧走完整条路，断言终格=目标、未卡死
     （对应两条失败断言的等待循环，但无怪干扰）。
  4. 怪挪进路径中格并 `sim.move_object(..., seal=true)` 封格 → 断言英雄照样走完全程、
     终格仍=目标 ⇒ **封格不是停走原因**（唯一会改网格的运行期物件）。
  5. 怪贴身开战的"先停步"段（与 `_request_monster_battle` :4021-4024 逐字同形）→
     断言行走被中止、停在中途格 ≠ 目标 ⇒ **这才是 end≠target 的真实来源**。
- 同时用同 seed 的 `monster_density=0` 图做纯路径口径，并断言两张图地形逐格一致、
  实况图的怪格全部被建图封死（口径与 `_on_store_object_added` 一致）。

### 3. 未改动的文件

`world_view.gd`、`sim/world_sim.gd`、`sim/world_sim_model_define.gd` 零改动；
`tests/world.gd`/`tests/world.tscn` 零改动；B4 保护区、fog/clock/E1/kernel/topics/boot/
save_store/net/social/battle/interaction/monster_brain/npc_brain/disaster 均未触碰。

### 4. 建议（交主会话）

- tests/world.gd 的两条走路由断言，建议在测试里固定地图 seed（沿用 `--seed=` 通路或
  在测试内自造 map 选项），并把 `_find_far_walkable` 的候选点改为"**窗口 A* 直达**"判定
  （`world_logic.window_search_stats().fallback == false`），即可消除随机图的偶发。
- 若希望测试也覆盖"怪会停在半路"的真实行为，应在等待循环前后显式记录
  `_battle_active` / 怪贴身的触发，而不是直接断言 `_hero_cell == target`。

### 5. 探针运行（主会话执行）

```
Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/sim/_netE_walk_determinism_probe.tscn
```
结尾 `[NETE_WALK_DETERMINISM] RESULT pass=%d fail=%d seed=20261119`，失败退出码非 0。
