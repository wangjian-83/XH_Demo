# E2-S4 报告：主角/队伍逻辑格 + 寻路命令 所有权夺权

状态：**代码完成，未运行任何引擎**（按硬约束不跑 Godot/headless/编辑器；探针写好待主会话执行）。
回退副本：开工前磁盘为 S3 完成态（无 S4 改动痕迹），已据此留 `*.bak_s4`：`world_sim.gd.bak_s4`、`world_sim_model_define.gd.bak_s4`、`world_view.gd.bak_s4`。

---

## 1. 谁改了什么

| 文件 | 性质 | 变更摘要 |
|---|---|---|
| `Assets/Scripts/Adventure/sim/world_sim.gd` | 扩展 | 接管英雄格/队伍格/交战意图/寻路任务：`move` 真寻路（walk 全图 A*、click 窗口 A* 分帧）、`hero_step/hero_settle/hero_teleport/control_switch/member_ai/member_step/query_move_range/query_path` 命令；发 `hero_moved/hero_path_started/hero_path_finished/hero_blocked/member_moved` 事件；新增只读口 `hero_cell_value/controlled_id_value/member_cells_map/member_ai_map/pending_encounter/path_pending/path_rev` 与 `monster_approach_cell/bump_monster/assign_member_cells/nearest_open_cell/set_hero_cell` |
| `Assets/Scripts/Adventure/sim/world_sim_model_define.gd` | 扩展 | 新命令 `WCMD_MEMBER_STEP`；新事件 `WEVT_MEMBER_MOVED`；`WCMD_HERO_SETTLE/CONTROL_SWITCH/MEMBER_AI/QUERY_MOVE_RANGE/QUERY_PATH` 正式可用 |
| `Assets/Scripts/Adventure/world_view.gd` | 改 | 全部寻路/落格改委托 sim；删 `_path_state/_path_pending/_path_turn_move/_path_grid_rev` 与视图自跑的窗口 A*；`_hero_cell` 降为事件驱动只读缓存（唯一写入口 `_apply_hero_cell`）；`_member_cells/_member_ai/_pending_encounter_id` 降为 sim 镜像 |
| `tests/sim/_netE_world_hero_probe.gd` + `.tscn` | 新增 | S4 探针（10 组用例） |

B4 保护区**未删未改**（已用 diff 核对 `_take_run_snapshot`–`_snapshot_cell` 段与 `_exit_tree` 段与 `.bak_s4` 逐字节相同）；fog/clock 的 export/import 未触碰；本会话只改了上述 5 个文件。

---

## 2. 关键实现点

1. **单一写入口**：英雄格权威 = `state.hero.cell`；队伍格权威 = `state.party.members[*].cell`；交战意图 = `state.encounter.pending_monster_id`。视图 `_hero_cell` 只在 `_apply_hero_cell`（缓存入口）与装载段写，`_member_cells` 只在事件缓存与上报回填处写。
2. **每踏一格上报**：`ClickControl/JoystickControl` 的 `step_reached` → `_on_hero_step` → `_report_hero_cell` → sim `hero_step` → `hero_moved` 事件 → `_apply_hero_cell` 做朝向/交互格/揭雾/层序/小地图。重复上报同格 sim 直接返回 ok 且不发事件（幂等）。
3. **点地/点怪**：`move_hero_to`（按 A/探针）走 `move(mode=walk)`→全图 A*；`_request_hero_move`（普通点击）走 `move(mode=click)`→窗口 A*（点击同步 4ms，超预算转分帧）。点怪格在 sim 内改走正交 4 邻最近可走格并记意图，落地由 `hero_settle` 结算；站在怪旁边点它 → sim 原地 settle 并回 encounter。
4. **分帧任务**：`_path_job` 在 sim；视图 `_tick_path_job` 每帧推一片（3.5ms），天灾 `grid_rev` 变化时 `cancel_path_job`。算完 sim 发 `hero_path_started`（视图据此把路径交给控制器起步）或 `hero_blocked`（视图提示"走不过去"）。
5. **切队**：`control_switch` 在 sim 内完成名单清洗、旧主控留格、新主控取自己格，发 `hero_moved`；视图重建英雄立绘/镜头/跟随件。
6. **队员**：`assign_member_cells` 规则（保留旧格、首次挑邻格、不占英雄格/别人格、格子被占另挑）原样搬进 sim；跟随件行走仍由视图 ClickControl 推进，每格 `member_step` 上报。
7. **B4 兼容**：`_load_world` 算出出生格/B4 恢复格后 `_sim.set_hero_cell(...)`，再从 sim 读回视图缓存；B4 块本身一行未改。
8. **不复制实现**：A*、范围 BFS、门缝、最近可走格全部复用 `WorldLogic` 原有纯函数；sim 只持有规则入口与状态。

---

## 3. 探针（`tests/sim/_netE_world_hero_probe.tscn`）

运行（主会话）：

```
Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/sim/_netE_world_hero_probe.tscn
```

| # | 用例 | 断言 |
|---|---|---|
| 1 | 静态守卫 | sim 三件无禁词（Kernel/DataMgr/OS/randi 等） |
| 2 | 视图夺权守卫 | 视图已无 `_path_state/_path_pending/_path_turn_move/_path_grid_rev` 与 `_monster_cell_approach`、无 `WorldLogic.window_search_begin/step`；有 12 个 sim 委托点；`_hero_cell` 直写 ≤5（装载 4 + 缓存入口 1）；`_member_cells` 直写 ≤3（上报回填 2 + 事件缓存 1） |
| 3 | 路径相等 | 200 组随机起终点，sim `query_path` 与旧 `WorldLogic.find_path` 逐项（`var_to_str`）相等；多数有路 |
| 4 | 点怪/顶怪 | 非怪格原样返回；怪格给正交 4 邻中离英雄最近的可走格；四邻全封 → (-1,-1)；`bump_monster` 朝怪方向命中、背对不命中 |
| 5 | A 范围 | 6 个起点，`cells` 与 `edges` 分别与旧 `compute_move_range/blocked_edge_cells` 逐格相等；命令通道形状；越界 → out_of_range |
| 6 | hero_step 幂等 | 落格、发 `hero_moved`、重复上报 rev 不变且无事件；settle 发 `hero_path_finished`；teleport 落格并清意图 |
| 7 | 队伍 | 三人各一格且不占英雄格、均可走；`member_ai` follow/hold 落账；`member_step` 落格+事件+越界拒绝；`control_switch` 换人、旧主控留格、新主控格=英雄格；名单外 id 不生效 |
| 8 | 分帧窗口 A* | `sync_budget_us=1` → pending；逐帧推完发 `hero_path_started`；路径首格=英雄格、末格=点击格、与旧窗口 A* 逐项相等；取消后不再挂起 |
| 9 | 传送/收心 | 点怪 → 意图入 sim、路径终点是接近格不是怪格；settle 结算出同一意图并清空；传送清意图 |
| 10 | B4 恢复 | `load_checkpoint` 后英雄格/控制权/队伍格原样、路径清空；缺 hero 键被拒 |

---

## 4. 回归口径（主会话跑）

- `tests/world.tscn` 期望：53/2（S2 报告已记既有两条旧断言偶发）。
  - 探针直调的 `_find_path` / `_compute_move_range` / `move_hero_to` / `_teleport_hero` / `_try_player_move` / `_on_hero_step` 全部保留原名并转 sim。
- `tests/_netB_run_snapshot_probe.tscn` 期望：52/52（`_capture_snapshot` 未动，`hero` 字段仍写 `_hero_cell`，装载段仍先算后灌 sim）。
- `tests/sim/_netE_world_ownership_probe.tscn` 期望：120/120（S2 接口未改名）。
- `tests/sim/_netE_world_fogclock_probe.tscn` 期望：79/79。
- `tests/sim/_netE_world_sim_probe.tscn`：**期望不变**，但需注意 `move` 在无网格时仍走 `_legacy_move`（直线占位）；错误码顺序调整为"先判界内 → 再判封格（`_is_solid`）→ 再算路"，与 S1 断言（越界 out_of_range / 封格 blocked / 路径 9 步）一致。
- `tests/sim/_netE_walk_determinism_probe.tscn`：只依赖 `WorldLogic` 与 `sim.grid()`，未受影响。

---

## 5. 实机走查清单（待人工）

1. 点地走：远点（窗口外/窗口内）、连续改道、半格改道不弹回。
2. 按 A：范围显示、绿格可走、红边不可走、范围外点击不动、走一次收手。
3. 点怪开战：点怪格 → 走到贴身格 → 落地开战；站在怪旁边直接点它 → 原地开战。
4. 直走顶怪：摇杆/WASD 朝怪顶 → 开战；贴着怪走不触发。
5. `/m x,y` 传送：落格、揭雾、镜头、交互格；传送后不自动开战。
6. 切队：左侧编号槽换人 → 立绘/镜头/跟随件重建，旧主控留在原格。
7. 队员：跟随/驻守切换、跟随补路、驻守收心在自己格。
8. B4 恢复：同局下线再进，英雄格/队伍格/控制权原样。
9. 雷击定身：定身期间点地无效；恢复后正常。
10. 战斗中：世界移动不响应（sim `battle_busy`）。

---

## 6. 已知差异与疑虑

1. **`hero_step` 的封格校验比旧视图严格**：旧视图 `_on_hero_step` 无条件写 `_hero_cell`；现在 sim 用 `_cell_error` 拒绝界外/封格格。正常路径（控制器已判可走）不会触发；极端情况（半格位置反推落在刚被封的格）下视图缓存会保持 sim 旧格，出现最多一格的视觉滞后，下一次合法上报纠正。
2. **`_sync_hero_cell_to_pixels` 仍让控制器用物理格**：这是"半格改道不许先弹回去"的既有保证；sim 拒绝物理格时缓存与控制器格会短暂分叉（同上一条）。
3. **到点事件的去重栅**：`_on_hero_move_finished` 与 sim 的 `hero_path_finished` 是同一件事的两条路径，用 `_arrival_cell + 500ms` 判重：同格且 500ms 内只补开战、不重复揭雾/提示。若实机出现"走完不揭雾/提示缺失"，先查这一处。
4. **`_member_ai`/`_member_cells` 是 sim 镜像**：`_sync_team_from_sim` 按需整表拉取（切队/刷新跟随件/上报回填）。若后续加"每帧读 `_member_ai`"，请改用 sim 的 `member_ai_map()`，别在视图写。
5. **`_range_edges` 是新增视图缓存**（绘制红边用），来源是 sim 同一次 `query_move_range`；`_close_move_range` 清空。
6. **队员 `member_step` 只校验界内**：走不走得动由视图控制器判（它持有网格与介质）；这样 sim 不重复实现 Locomotion 的介质规则。
7. **`assign_member_cells` 不写 `ai` 默认值时**：仅当该成员此前没有 ai 键才补 `hold`，与旧视图"缺省读 hold"等价。
8. **`hero_cell` 端口已从视图装配移除**：`state.hero.cell` 是唯一真源；`_hero_cell_now()` 仅在状态缺格时对老装配/探针做兜底。S2 的 `spawn_object` 英雄格判定因此改为读 sim 状态（S2 探针只读 `state.hero.cell`，不受影响）。
9. **未在实机验证**：所有表现（点地、点怪、切队、恢复）只在代码层推演，需按第 5 节走查。

---

# 返工 round 1（主会话实跑反馈）

ownership 120/120、fogclock 79/79、B4 52/52 均过（本次未改动这三条链路的任何代码，保持）。两条报错逐条修复如下；只动 `world_sim.gd` 与 hero 探针，B4 保护区、fog/clock 转接、S2/S3 接口均未触碰。

## 报错 1：hero 探针 `Cannot infer type of ...`

GDScript 不允许 `:=` 从 Variant 收窄，5 处全部补显式类型：

| 行 | 变量 | 修法 |
|---|---|---|
| 132 | `via_sim`（`sim.query_path` 经 Variant 实例调用） | `var via_sim: Array = ...` |
| 172 | `store_monster`（`sim.store().at(...)` 返回 Variant） | `var store_monster: Dictionary = ...` |
| 368 | `full`（同上） | `var full: Array = ...` |
| 382 | `pending_after`（`sim.path_pending()` 经 Variant） | `var pending_after: bool = ...` |
| 399 | `pending`（`sim.pending_encounter()` 经 Variant） | `var pending: String = ...` |

其余 `:=` 均为静态可推断（`WorldLogic.*` 有声明返回类型、`bool(...)`/`int(...)` 包裹、字典字面量），已逐条扫描确认。

## 报错 2：S1 探针 move 断言失配

根因不是"真 A* 与直线占位语义冲突"，而是**`setup()` 从不给 `_map_w/_map_h` 赋值**（S2 之前只有 `attach_world` 设置）。S1 只 `setup()` 不 `attach_world()`，于是 `_cmd_move` 的 `Logic.in_bounds(_map_w=0)` 把一切判成越界——连锁导致"封格→blocked / 成功 / data.target / 9 步 / 首尾 / rev=1"全部败。

选**方案一**（保持 S1 旧直线占位语义，不改 S1 探针期望），两处修：

1. `setup()` 收下 `map.w/h` 填 `_map_w/_map_h`（仅当尚未设置）：S1 装配也有界内判定依据。
2. `_cmd_move` 在 `_grid == null || not _grid_ready` 时继续走 `_legacy_move`（直线占位，先判封格 → blocked，与 S1 期望一致）；真实世界网格必建，永不走这条。

S1 各断言逐条复核：`[8,9]` 有界未封 → legacy 9 步、首 `[5,4]` 尾 `[8,9]`、`data.target=[8,9]`、rev=1、state_changed 一次；`[10,10]` → blocked；`[-1,0]`/`[32,32]` → out_of_range；`hero_id=2` → not_owner；`base_rev=99` → stale_rev；teleport 链路与 stun 闸门不变。S4 的真 A*（walk 全图 / click 窗口分帧）在 `attach_world + grid_build_*` 之后生效，两套语义由"网格是否就绪"严格分开，不互相污染。

## 本轮改动清单

| 文件 | 变更 |
|---|---|
| `Assets/Scripts/Adventure/sim/world_sim.gd` | `setup()` 补 `_map_w/_map_h` 取自地图尺寸 |
| `tests/sim/_netE_world_hero_probe.gd` | 5 处 `:=` 改显式类型 |

静态复核：括号配平、引号闭合、Tab 缩进、自调用存在性全绿；world_view.gd 本轮未改。

---

# 返工 round 2（精确修）

sim 131、ownership 120、fogclock 79、B4 52 全绿（本次未改这些链路）。两处残留逐条修复；只动 `world_sim.gd` / `world_view.gd` / hero 探针，B4 保护区未触碰。

## A. hero 探针 4 败

| 失败项 | 根因 | 修法 |
|---|---|---|
| 朝怪方向顶得到 / 顶到的就是那一格的怪 | **探针场景错**：怪刷在英雄 4 格外（`hero+(4,0)`），而 `bump_monster` 按既定规则只看**八方邻格** | 顶怪段单独在 `hero+(1,0)` 贴身处刷一只怪再断言（朝右点积=1.0 命中、背对 -1.0 不命中） |
| 名单外 id 不落账为受控 | **产品缺口**：`_cmd_control_switch` 不校验名单，名单外 id 也写入 `party.controlled_id` | sim 侧补名单门：`roster` 非空时 id 不在名单 → `ERR_NOT_OWNER`，状态不变（与视图旧口径一致） |
| 再点怪重新记意图 | **探针场景错**：settle 后英雄已站在怪旁，原地再点立刻走 settle 分支（开战并清意图，属正确行为） | 改为先传送到远处（清意图）再点同一只怪，断言意图重新记上 |
| （第 4 项同上两条合并，共 4 条断言） | — | — |

## B. world.tscn 门缝范围回归

根因：我上一轮把 `_compute_move_range` 的返回形状改成了 `{cells, edges}`，而 `tests/world.gd` 按旧 API 直接 `gate_range.has(gate_tower)`——字典键变成 `"cells"/"edges"`，门缝格必然查不到。

修法：**恢复旧 API 形状**
- `_compute_move_range(start)` 重新返回可达格字典（`cells`），规则与半径仍问 sim 的 `query_move_range`（门缝/塔基/矿洞放行全在 `Logic.compute_move_range` + `gate_pairs`，与旧实现同函数同输入，逐格一致）。
- `_paint_range` 恢复旧红边算法：从 `_range_cells` 直接 `WorldLogic.blocked_edge_cells` 推，不再另发一次查询。
- 删除视图成员 `_range_edges` 及其 clear。

`_toggle_move_range` 回到 `_range_cells = _compute_move_range(...)` 的旧写法；`_try_player_move` 的 `_range_cells.has(cell)` 因此恢复正确。

## 本轮改动清单

| 文件 | 变更 |
|---|---|
| `Assets/Scripts/Adventure/world_view.gd` | `_compute_move_range` 恢复裸 cells 返回；`_paint_range` 恢复旧红边算法；删 `_range_edges`；`_toggle_move_range` 回旧写法 |
| `Assets/Scripts/Adventure/sim/world_sim.gd` | `_cmd_control_switch` 补名单校验（名单外 → not_owner） |
| `tests/sim/_netE_world_hero_probe.gd` | 顶怪用例改贴身怪；再点怪意图改为"传送远处后再点" |

静态复核：括号配平、引号闭合、Tab 缩进、自调用存在性全绿。

---

# 返工 round 3（守卫口径单行修）

仅剩 1 败：`视图经 SimModel.WCMD_QUERY_MOVE_RANGE 委托`。属探针守卫口径问题，不是产品缺口——视图确实已把 A 范围委托给 sim，但走的是方法调用 `_sim.query_move_range(start)`（`world_view.gd:4670`）而非命令通道字符串。

修法（只改 `tests/sim/_netE_world_hero_probe.gd` 一行）：
- 委托点清单里的 `"SimModel.WCMD_QUERY_MOVE_RANGE"` 换成 `"_sim.query_move_range("`；守卫改为接受方法委托作为范围所有权转移的合法形态。
- 命令通道断言保留原样未动：`apply_command({"kind": Model.WCMD_QUERY_MOVE_RANGE, ...})` 的返回形状（cells/edges）与越界 → `out_of_range` 两条仍在用例 5 里校验（line 214–218），命令面的协议覆盖没有削弱。

world.tscn 53/2 的前提正是这条方法委托：`_compute_move_range` 返回裸 cells 字典、规则问 sim。本轮未改任何产品代码。

静态复核：括号配平、引号闭合、自调用存在性全绿。
