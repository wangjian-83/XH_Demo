# 施工单：灾害逻辑升格 disaster_layer（结构优化清单 10.3"搬家"）

日期：2026-11-01　执行：祝融　接线与探针修复：总管统一做
范式参照：`Assets/Scripts/Adventure/object_stream_layer.gd`（setup 注入 / configure_map / teardown / 引用共享 / 转发壳保接口），
次参照 `weather_layer.gd`（其头注释 L17-19 已预留"台风画面归灾害台风件"）、`fog_minimap_layer.gd`。

## 0. 本次已交付（总管不必重做）

| 文件 | 改动 |
| --- | --- |
| `Assets/Scripts/Adventure/disaster_layer.gd` | **新建**，788 行。灾害段从 world_view.gd 原样搬入，行为零改动，只改依赖来源 |

world_view.gd、tests/、object_stream_layer.gd 本次均未动。

## 1. disaster_layer.gd 公开接口

- `setup(objects_layer_node, pool_manager, object_stream_node, fog_layer_node, typhoon_node, tile, camera_zoom, game_hours, hero_cell, range_active, resort, setup_minimap, update_minimap, show_cell_info, set_hint, close_move_range)`（参数表见 §4）
- `configure_map(map_data, map_w, map_h, map_root_node, map_clip_node, objects_by_cell, grid_footprints, debris, type_image, type_texture)`
- `bind_walkability(grid: AStarGrid2D, gate_pairs: Array)` ← 原 `_grid`/`_gate_pairs` 直读改显式注入（见 §6.3）
- `trigger_disaster_at(kind, center, radius, duration_hours := 0.0)` ← 原 `_trigger_disaster_at`（装载守卫留在视图壳）
- `update_disasters(delta)` / `expire_disasters()` / `update_typhoon_visual(delta)` ← 原 `_update_disasters`/`_expire_disasters`/`_update_typhoon_visual`
- `scorched()` ← 雷击压暗登记活引用（**所有权归件**；视图转灌给物件件）
- `disasters()` ← 生效天灾活引用（探针口，见 §5；aftermath 探针会改 `d["until_hour"]`，必须活引用）
- `reset_for_map()` ← 原 `_build_objects_staged` 里 `_scorched.clear()` + `_disasters.clear()` 两行
- `is_wind_liftable(obj)` ← 原 `_is_wind_liftable`（视图留转发壳，`pick_disaster_cell`/`_area_has_liftable` 在用）
- `teardown()` ← 台风飞行 token 还池（先 kill tween）、清自有登记、放开共享引用

随件迁移的常量（视图经 `DisasterLayer.X` 类常量引用，无需实例）：`DISASTER_TEST_RADIUS`、`SCORCHED_TINT`、`TYPHOON_DURATION_HOURS`、`WIND_LIFT_PROPS`、`QUAKE_FALL_PROPS`、`CELL_DIAGONAL`。
随件迁移的共享引用（所有权仍在视图，件按原逻辑直读写）：`map`、`_objects_by_cell`、`_grid_footprints`、`_debris`、`_type_image`/`_type_texture`、`_grid`/`_gate_pairs`；`_scorched` 所有权归件。

## 2. 视图侧锚点删除/改壳清单（world_view.gd，行号按当前 2845 行版）

### 常量区

| # | 锚点 | 内容 | 处置 |
| --- | --- | --- | --- |
| C1 | L87 | `const DISASTER_TEST_RADIUS := 3` | 删除（壳改引 `_disaster_layer.DISASTER_TEST_RADIUS`，见 D1） |
| C2 | L89 | `const SCORCHED_TINT := Color(...)` | 删除（F2 改引 `DisasterLayer.SCORCHED_TINT`） |
| C3 | L91 | `const TYPHOON_DURATION_HOURS := 2.0` | 删除 |
| C4 | L93 | `const WIND_LIFT_PROPS := [...]` | 删除 |
| C5 | L95-96 | `const QUAKE_FALL_PROPS := [...]` | 删除 |
| C6 | L98 | `const CELL_DIAGONAL := 98.39` | 删除（视图仅台风 visual 一处使用） |
| C7 | L113 旁 | preload 区（`ObjectStreamLayer` 之后） | 新增 `const DisasterLayer := preload("res://Assets/Scripts/Adventure/disaster_layer.gd")` |

### 成员区

| # | 锚点 | 内容 | 处置 |
| --- | --- | --- | --- |
| M1 | L187-188 | `_scorched` 声明+注释 | 删除（归件） |
| M2 | L189-190 | `_disasters` 声明+注释 | 删除（归件） |
| M3 | L191-192 | `_debris` 声明+注释 | **保留**（视图所有；件经共享引用写，注释可改为"灾害件写"） |
| M4 | L193-195 | `_typhoon_fade`/`_typhoon_visual_center` | 删除（归件） |
| M5 | L196-197 | `_last_disaster_center`/`_last_disaster_radius` | 删除（归件） |
| M6 | L206（`_object_stream` 之后） | — | 新增 `var _disaster_layer = null` |

### 装载/流程锚点

| # | 锚点 | 内容 | 处置 |
| --- | --- | --- | --- |
| F1 | L336-337 | `_object_stream.configure_map(..., _debris, _scorched)` | **之前**插入灾害件 configure_map（§3）；末参 `_scorched` 改 `_disaster_layer.scorched()` |
| F2 | L534 | `_object_stream.setup(...)` 实参 `SCORCHED_TINT` | 改 `DisasterLayer.SCORCHED_TINT` |
| F3 | L538（`build_progress.connect` 之后） | — | 新增：建 `_disaster_layer` + add_child + setup（§3） |
| F4 | L577-578 | `_scorched.clear()` + `_disasters.clear()` | 两行合并为 `_disaster_layer.reset_for_map()`（L579 `_debris.clear()` 保留原位，顺序不变） |
| F5 | L897 | `_gate_pairs = WorldLogic.gate_passages(...)` 之后 | 插入 `_disaster_layer.bind_walkability(_grid, _gate_pairs)` |
| F6 | L630 | `_exit_tree` 里 `_object_stream.teardown()` 之后 | 插入 `_disaster_layer.teardown()` |
| F7 | L443/448/461/467/468 | `_update_disasters`/`_expire_disasters`/`_update_typhoon_visual` 调用点 | **不动**（壳同名同签名；注意 L468 的每帧 delta 双调是原行为，勿"修复"） |

### 函数段（现行号）

| # | 锚点 | 内容 | 处置 |
| --- | --- | --- | --- |
| D1 | L1545-1547 | `_trigger_disaster(kind)` 测试壳 | **保留壳**；体改 `_trigger_disaster_at(kind, _hero_cell, _disaster_layer.DISASTER_TEST_RADIUS)` |
| D2 | L1549-1566 | `_trigger_disaster_at(...)` | **改壳**：保留 `if not _loaded or map.is_empty(): return` 守卫与原注释，体转 `_disaster_layer.trigger_disaster_at(kind, center, radius, duration_hours)` |
| D3 | L1569-1598 | `_disaster_blob` + `_cell_noise` | 删除（移件） |
| D4 | L1601-1628 | `_disaster_scar` | 删除（移件；件内 `_scatter_debris` 改直调 `_object_stream.scatter_debris(doomed, lane, _last_disaster_center)`） |
| D5 | L1631-1632 | `_scatter_debris` 转发壳 | 删除（灾心是件内状态，直调） |
| D6 | L1635-1644 | `_quake_lane` | 删除（移件） |
| D7 | L1647-1666 | `_clear_lane` | 删除（移件；件内 `_release_cell` 改直调 `_object_stream.release_cell`） |
| D8 | L1669-1678 | `_darken_objects` | 删除（移件） |
| D9 | L1681-1757 | `_disaster_typhoon` | 删除（移件；件内 `_ensure_pool_key`/`_apply_token`/`_release_cell`/`_acquire_cell` 全改 `_object_stream.*` 直调） |
| D10 | L1760-1803 | `_typhoon_item` | 删除（移件） |
| D11 | L1806-1810 | `_game_hours` | **保留在视图**（`_clock` 归视图；件收 Callable；4 个探针按 `_view.call("_game_hours")` 调） |
| D12 | L1813-1823 | `_update_disasters(delta)` | **改壳**：`if _disaster_layer != null: _disaster_layer.update_disasters(delta)` |
| D13 | L1826-1835 | `_expire_disasters()` | **改壳**：同上转 `expire_disasters()` |
| D14 | L1838-1858 | `_update_typhoon_visual(delta)` | **改壳**：同上转 `update_typhoon_visual(delta)` |
| D15 | L1861-1978 | `_simulate_typhoon`/`_sync_tornado_tokens`/`_spawn_tornado_token`/`_launch_tornado_token`/`_release_tornado_token` | 删除（移件） |
| D16 | L1981-2031 | `_end_typhoon` | 删除（移件；`_settle_debris.bind(...)` 改 `_object_stream.settle_debris.bind(control, item["land_cell"])`） |
| D17 | L2034-2035 | `_settle_debris` 转发壳 | 删除（直调） |
| D18 | L2038-2046 | `_is_wind_liftable` | **改壳**：`return _disaster_layer.is_wind_liftable(obj)`（L1526 `_area_has_liftable` 在用；`pick_disaster_cell`/`_area_has_liftable` 本体留视图） |
| D19 | L2049-2055 | `_is_quake_building` | 删除（移件） |
| D20 | L2058-2078 | `_collapse_buildings` | 删除（移件） |
| D21 | L2081-2088 | `_disaster_cells` | 删除（移件） |
| D22 | L2091-2100 | `_scar_terrain` | 删除（移件） |
| D23 | L2103-2105 | `_terrain_name` | 删除（移件；视图仅 L1628 一处使用，随移） |
| D24 | L2108-2121 | `_ensure_disaster_exit` | 删除（移件） |

保留不动：`_pool()`（L603-604，L2409/L2443 鸟/鱼等其余段还在用）、`_ensure_pool_key`/`_apply_token` 转发壳（L599-610）若视图已无调用方可顺带删除（grep 确认：搬走后仅剩定义），`_release_cell`/`_acquire_cell`（L617-622，L1280 粒子/其他段还在用则保留，删除后同样 grep 确认）。

## 3. 视图侧新增接线

```gdscript
# C7：preload（L113 ObjectStreamLayer 之后）
const DisasterLayer := preload("res://Assets/Scripts/Adventure/disaster_layer.gd")

# M6：成员声明（挨着 _object_stream，L206 之后）
var _disaster_layer = null

# F3：_setup_layers() 里，_object_stream.setup(...)(L532-537) + build_progress.connect(L538) 之后：
_disaster_layer = DisasterLayer.new()
add_child(_disaster_layer)
_disaster_layer.setup(objects_layer, PoolMgr.Instance, _object_stream, _fog_layer,
	weather_typhoon, TILE, CAMERA_ZOOM,
	Callable(self, "_game_hours"), Callable(self, "_hero_cell_now"), Callable(self, "_range_active_now"),
	Callable(self, "_resort_sprites"), Callable(self, "_setup_minimap"), Callable(self, "_update_minimap"),
	Callable(self, "_show_cell_info"), Callable(self, "_set_hint"), Callable(self, "_close_move_range"))

# F1：_load_world() 里，_setup_layers()（L334）之后、_object_stream.configure_map（L336）之前：
_disaster_layer.configure_map(map, _map_w, _map_h, map_root, map_clip,
	_objects_by_cell, _grid_footprints, _debris, _type_image, _type_texture)
# 然后 L336-337 末参 _scorched 改为 _disaster_layer.scorched()。

# F5：_build_grid_staged() 里 _gate_pairs = ...（L897）之后：
_disaster_layer.bind_walkability(_grid, _gate_pairs)

# F4：_build_objects_staged() 里（L577-578 两行替换为）：
_disaster_layer.reset_for_map()

# F6：_exit_tree() 里 _object_stream.teardown()（L630）之后：
if _disaster_layer != null:
	_disaster_layer.teardown()

# 新适配壳（Callable 注入用，各一行）：
func _hero_cell_now() -> Vector2i:
	return _hero_cell

func _range_active_now() -> bool:
	return _range_active

# 改壳后的转发体（探针/排班件按原名调视图不改口）：
func _update_disasters(delta: float) -> void:
	if _disaster_layer != null:
		_disaster_layer.update_disasters(delta)

func _expire_disasters() -> void:
	if _disaster_layer != null:
		_disaster_layer.expire_disasters()

func _update_typhoon_visual(delta: float) -> void:
	if _disaster_layer != null:
		_disaster_layer.update_typhoon_visual(delta)

func _is_wind_liftable(obj: Dictionary) -> bool:
	return _disaster_layer.is_wind_liftable(obj)

# 新公开访问器（探针断链修复用，见 §5）：
func disasters() -> Array:
	return _disaster_layer.disasters() if _disaster_layer != null else []
```

## 4. setup 参数表

| 参数 | 传什么 | 原来是 |
| --- | --- | --- |
| `objects_layer_node` | `%Objects`（`objects_layer`） | @onready，`_spawn_tornado_token` 挂树父层 |
| `pool_manager` | `PoolMgr.Instance` | 原 `_pool()` |
| `object_stream_node` | `_object_stream`（先建物件件） | 原视图成员；specs/cell_tokens 活引用 + 散落/落地/池键/挂装/取还直调 |
| `fog_layer_node` | `_fog_layer` | 台风卷走 rock 时 `unmark_rock_cell` |
| `typhoon_node` | `%Typhoon`（`weather_typhoon`） | 台风屏幕风柱 ColorRect |
| `tile` | `TILE` | 常量 |
| `camera_zoom` | `CAMERA_ZOOM` | 常量 |
| `game_hours` | `Callable(self, "_game_hours")` | 原 `_game_hours()`（**留视图**，探针口不变） |
| `hero_cell` | `Callable(self, "_hero_cell_now")` | 原 `_hero_cell` 成员（新适配壳） |
| `range_active` | `Callable(self, "_range_active_now")` | 原 `_range_active` 成员（新适配壳） |
| `resort` | `Callable(self, "_resort_sprites")` | 原 `_resort_sprites()` |
| `setup_minimap` | `Callable(self, "_setup_minimap")` | 原 `_setup_minimap()` |
| `update_minimap` | `Callable(self, "_update_minimap")` | 原 `_update_minimap()` |
| `show_cell_info` | `Callable(self, "_show_cell_info")` | 原 `_show_cell_info(cell)`（件传 `_hero_cell.call()`） |
| `set_hint` | `Callable(self, "_set_hint")` | 原 `_set_hint(text)` |
| `close_move_range` | `Callable(self, "_close_move_range")` | 原 `_close_move_range()`（守卫 `if _range_active` 在件内，判 `range_active.call()`） |

configure_map 参数表：`map_data`=map、`map_w`/`map_h`、`map_root_node`/`map_clip_node`（%MapRoot/%MapClip）、`objects_by_cell`/`grid_footprints`/`debris`（共享登记引用）、`type_image`/`type_texture`（地表类型图，`_scar_terrain` 打点用，可为 null）。

## 5. 探针断链清单（tests/ 由总管修复）

### 断链：`_view.get("_disasters")` → 灾害清单归件

| 探针 | 位置 | 用途 |
| --- | --- | --- |
| `_disaster_probe.gd` | L77、L113、L142 | 读空中件数/结束判定/排班时长验证 |
| `_typhoon_shot.gd` | L71、L82 | 数飞行件/截图判定 |
| `_aftermath_probe.gd` | L36、L49 | **改活引用字段 `d["until_hour"]`** 制造到期 |
| `_liftables_probe.gd` | L58 | 卷走件数验证 |
| `_clock_probe.gd` | L63 | 台风到期时钟验证 |

修法二选一（推荐 A）：
- **A**：视图加 `disasters()` 访问器（§3），探针改 `_view.call("disasters")`；
- **B**：探针改 `_view.get("_disaster_layer").get("_disasters")`。
两法都拿活引用，`_aftermath_probe` 改 `until_hour` 的写路径不受影响。

### 不断链（视图壳按原名保留）

- `_view.call("_trigger_disaster_at", ...)`：`_disaster_probe` L69、`_typhoon_shot` L64、`_clock_probe` L61（排班 `Callable(self, "_trigger_disaster_at")` 同口，D2 壳保留守卫与签名）；
- `_view.call("_game_hours")`：`_disaster_probe` L146、`_clock_probe` L40/42/68/72、`_schedule_probe` L37、`_aftermath_probe` L45；
- `_view.get("_debris")`：`_disaster_probe` L114、`_typhoon_shot` L80、`_aftermath_probe` L49（留在视图）；
- `_view.get("_object_stream").specs()/cell_tokens()`：`_disaster_probe` L36/133、`_typhoon_shot` L35；
- `_view.get("_grid")`、`_fog_layer`、`_hero_cell`、`_world_events`、`_view.call("pick_disaster_cell")`（`_liftables_probe` L40）、`_view.call("_reveal_around"/"_center_on")`：均不动。

## 6. 时序约束

1. **建件顺序**（`_setup_layers` 内）：`_object_stream.setup(...)`（其 `SCORCHED_TINT` 实参用类常量 `DisasterLayer.SCORCHED_TINT`，无实例依赖）→ 建 `_disaster_layer` + setup（要收 `_object_stream` 实例，故必须在其后）。
2. **configure_map 顺序**（`_load_world` 内）：`_disaster_layer.configure_map(...)` 在 `_object_stream.configure_map(..., _disaster_layer.scorched())` **之前**——物件件要拿到与灾害件同一份 `_scorched` Dictionary 引用；两者都在 `_setup_ground()`（`_type_image`/`_type_texture` 已建）之后。
3. **bind_walkability 时机**：必须在 `_build_grid_staged` 内 `_gate_pairs = WorldLogic.gate_passages(...)`（L897）之后。`_gate_pairs` 是整组重赋值不是原地改，早绑会拿到空数组；`_grid` 是同一实例原地改 region/solid，何时绑都行，跟 `_gate_pairs` 绑一起。落灾触发被 D2 壳的 `_loaded` 守卫挡住，不会早于绑定。
4. **渲染节拍原样**：`_process` 里台风画面 L461（移动中只吃 render_step 拍）与 L467+L468（静止时 render_step 拍 + 每帧 delta 双调）是原行为，勿合并勿"修复"；`update_disasters` 吃 render_step 两帧累计 delta，`expire_disasters` 走每秒逻辑拍。
5. **壳判空**：`_update_disasters`/`_expire_disasters`/`_update_typhoon_visual` 三个壳要 `if _disaster_layer != null` 短路——`_process` 早于 `_setup_layers` 就在跑，原实现靠内部状态天然 no-op，壳转发后空引用会炸。
6. **引用不许换绑**：`_scorched`（件所有）与 `_debris`（视图所有）都只许 clear/写键，不许整体重新赋值，否则物件件 configure_map 拿到的引用变陈；`disasters()` 必须返回活数组（aftermath 探针要改字段）。
7. **teardown**：`_object_stream.teardown()` 与 `_disaster_layer.teardown()` 各还各的 token——台风飞行 token 不在 `_cell_tokens` 里（直接 `pool.acquire` 到 `%Objects`），归灾害件还池（先 kill tween）；共享登记 clear 归视图，件只置空引用。reset_for_map 只清登记不还飞行 token（原行为：每场景装载一次，装载期无飞行件）。
8. **`_game_hours` 留视图**：件经 Callable 调；视图实现与探针口都不动。件内 `_expire_disasters` 的 `ClockMgr.is_live()` 是 autoload 直调（同 object_stream 用 DataMgr 的先例）。

## 7. 自检结果（grep 实测）

- 前导空格：`grep -n "^ "` → **0 命中**（全文制表符缩进）；
- `res://` 字面量：**仅 2 处**，均为范式允许的 preload（`world_logic.gd`、`adventure_model_define.gd`，带 `@warning_ignore("shadowed_global_identifier")`）；
- Kernel 引用：`grep -n "Kernel"` → **0 命中**；
- world_view 类型引用：**0**（仅注释提及出处）；
- 无 `class_name`；有 `teardown()`；`##` 中文注释覆盖头注与各函数。
