# 施工单：鸟逻辑升格 bird_layer（结构优化清单 10.2"搬家"）

日期：2026-11-01　执行：精卫　接线与探针修复：总管统一做
范式参照：`Assets/Scripts/Adventure/object_stream_layer.gd`（setup 注入 / configure_map / teardown / 引用共享），
次参照 `fog_minimap_layer.gd`、`weather_layer.gd`。

## 0. 本次已交付（总管不必重做）

| 文件 | 改动 |
| --- | --- |
| `Assets/Scripts/Adventure/bird_layer.gd` | **新建**，628 行。鸟段从 world_view.gd 原样搬入，行为零改动，只改依赖来源 |
| `Assets/Scripts/Adventure/bird_brain.gd` | **收口注释改动**（2 处，L62-L66、L104-L106）：`_w` 的语义从"world_view"改为"bird_layer 实例，setup 注入"；代码体（`_w.bird_*` 调用）零改动 |

world_view.gd、tests/ 本次未动。

## 1. bird_layer.gd 公开接口

- `setup(objects_layer_node, fog_layer_node, pool_manager_node, rain_layer_node, tile, camera_zoom, pool_ttl)`
- `configure_map(map_data, map_w, map_h, map_root_node, map_clip_node, objects_by_cell, specs)`
- `tick(delta: float, hero_cell: Vector2i)` ← 原 `_update_bird_flight(delta)`（hero_cell 见 §6.4）
- `reset()` ← 原 `_bird_timer 重摇 + _bird_reset()` 两行合并
- `teardown()` ← 鸟全部还池、清自有状态、放开共享引用
- 供 bird_brain 的数据 API（原名原样搬入，brain 动态调用不变）：
  `bird_cell / bird_fly_z / bird_actor_dist / bird_enemy_dist / bird_in_rain / bird_rain_away /
  bird_threat_away / bird_away_target / bird_wander_target / bird_in_view / bird_landing_near /
  bird_perch_dist / bird_z_for_y`

## 2. 视图侧锚点删除清单（world_view.gd，行号按当前 2845 行版）

| # | 锚点（行号） | 内容 | 处置 |
| --- | --- | --- | --- |
| D1 | L55-85 | 鸟常量块（`## 飞鸟：…` 注释起，到 `const BIRD_Z := 4096`），含 L57-58 `BIRD_FX`/`BIRD_BRAIN` preload | 删除（归件；preload 移入 bird_layer L23-27） |
| D2 | L21 | `const POOL_TTL := 300.0` | **保留**（见 §4） |
| D3 | L246-260 | 鸟状态变量块：`_bird_timer`…`_bird_seq`（连续 15 行，无夹杂） | 删除 |
| D4 | L457 | `_update_bird_flight(delta)` | 改为 `_bird_layer.tick(delta, _hero_cell)`（与 D7 同一提交，见 §7） |
| D5 | L575-576 | `_bird_timer = randf_range(...)` + `_bird_reset()` | 改为 `_bird_layer.reset()` |
| D6 | L2316-2782 | 鸟函数段：`## 飞鸟：一批 1~2 只…` 起，`_bird_spawn_point` 止（2784 行起 `_is_open_water` 是鱼，保留） | 删除 |
| D7 | L2407-2447 中的 `_spawn_bird`/`_acquire_bird`/`_make_bird_node`/`_release_bird` | 内含鸟池注册与 `brain.setup(self, …)` 调用点 | 随 D6 整体删除；件内 `_spawn_bird` 已改为 `brain.setup(self_layer, …)` |

保留不动：`func _pool(): return PoolMgr.Instance`（L603-604，L1912/L1974 台风/灾害还在用）；
`weather_rain`（L161）、`objects_layer`（L146）、`_objects_by_cell`、`map/map_root/map_clip`、`_hero_cell`。

## 3. 视图侧新增接线

```gdscript
# 成员声明（挨着 _fog_layer / _object_stream，L205-206 附近）：
var _bird_layer = null

# _ready 里登记（对齐 fog/weather 件的现行登记写法；必须在 _setup_layers() 之后）：
_bird_layer = preload("res://Assets/Scripts/Adventure/bird_layer.gd").new()
add_child(_bird_layer)
_bird_layer.setup(objects_layer, _fog_layer, PoolMgr.Instance, weather_rain,
    TILE, CAMERA_ZOOM, POOL_TTL)

# 装载流程：_object_stream.configure_map(...)（L336-337）之后、await _build_objects_staged()（L346）之前：
_bird_layer.configure_map(map, _map_w, _map_h, map_root, map_clip,
    _objects_by_cell, _object_stream.specs())

# 摘件路径（对齐 fog/weather 件的 teardown 调用点，且先于物件/迷雾摘件）：
_bird_layer.teardown()
```

## 4. 鸟池注册如何归件（BIRD_POOL_KEY / BIRD_POOL_RESIDENT / POOL_TTL）

- 注册点随 `_acquire_bird` 原样进件（bird_layer L259-275）：首次取鸟时懒注册
  `register_factory("bird_fly", _make_bird_node, 2, 2, _pool_ttl, 6)`，`_bird_pool_ready` 一次性旗标语义不变。
- **POOL_TTL 视图保留一份**（L21 不删）：接线后视图侧这份是鸟池 TTL 的唯一定义源，
  经 `setup(..., pool_ttl)` 传给本件；物件池那份 TTL 在 object_stream_layer 自持。两处不得各改各的。
- `_pool()` 助手在件内改为返回 `_pool_manager`（同 object_stream_layer 手法），视图侧 `_pool()` 因有非鸟读者（L1912/L1974）保留。
- teardown 不撤销池子注册、不复位 `_bird_pool_ready`（保持原实现"每次运行只注册一次"）。

## 5. `_build_objects_staged` 壳的鸟重置段如何归件

- 原壳 L566-580 注释已写明"鸟的重置各归其主"。归件后该壳剩：鱼段 + `_scorched/_disasters/_debris` 清理 +
  `await _object_stream.build_objects_staged()`。
- 鸟的两行（L575-576）替换为 `_bird_layer.reset()`，**位置不动**（仍在壳开头、`await build` 之前）：
  它要清 `_bird_spots_ready`，保证分帧装载完、specs 重建后由下一次刷鸟懒建落点索引。
- 时序语义：`reset()` 里重摇计时原样保留（鸟不会在装载动画期间立刻扑出来）。

## 6. 时序约束（硬）

1. **setup 晚于场景 ready**：`objects_layer`/`weather_rain` 是 @onready，`_fog_layer` 由 `_setup_layers()` 建 → setup 必须在视图 `_ready` 的 `_setup_layers()` 之后。
2. **configure_map 晚于 object_stream.setup()**：`specs` 参数收的是 `_object_stream.specs()` 活引用（该件 L89 `_specs`）；引用有效靠的是物件件 `build_objects_staged` 里 `_specs.clear()` 是原地清空——调用顺序上只要在视图首次 `configure_map` 前物件件已 setup 即可，推荐紧跟 L336-337。
3. **reset() 保持在 build 壳内、await 之前**（原位替换 D5）：若在 build 完成后调，落点索引会引用已清空的 specs 与已迁移的敌人格。
4. **tick 的 hero_cell**：`_hero_cell` 在装载流程 L355 才赋真值；此前传 `ZERO` 与原行为等价（原 bird_actor_dist 同样读该变量），无新增约束。
5. **teardown 顺序**：`_bird_layer.teardown()` 先于物件件/迷雾件摘件（鸟节点挂在 objects_layer 下、读 fog.is_explored）。
6. **同帧双驱动禁令**：D4 的删除与 tick 接线必须同一提交（见 §7-断链1）。

## 7. 探针断链清单

- **tests/ 无直连**：全 tests/ 目录 grep `bird`，命中的只有 `world_view.tscn` 装载行（`_we_probe`、`_warmup_probe`、`_typhoon_shot`、`_teleport_probe`、`_schedule_probe`、`_realtime_probe`、`_liftables_probe`、`_eventlog_probe`、`wind_fog_probe`、`_aftermath_probe`、`world_npc_size_probe`、`stone_region_shot`、`world`、`glow_probe`、`_chat_probe`、`_clock_probe`、`hero_glow_shot`、`hero_walk_shot`、`_disaster_probe`），无 `bird_*` API 直调，接线完成后不需要改探针。
- **断链1（双驱动）**：若 D4 漏删，鸟会被视图旧段与件内 tick 同帧喂两次 delta → 移速/节拍翻倍。验收：`grep -n "_update_bird_flight" world_view.gd` 零命中。
- **断链2（brain 收到旧视图）**：D6 漏删视图旧段时 `brain.setup(self…)` 仍传视图，行为碰巧不炸但依赖未收口；验收：`grep -n "brain.setup\|BIRD_BRAIN" world_view.gd` 零命中。
- **断链3（验收探针）**：接线后 `grep -n "bird" Assets/Scripts/Adventure/world_view.gd` 应仅剩 `_bird_layer` 接线行与 POOL_TTL 注释；`grep -n "bird_" Assets/Scripts/Adventure/bird_layer.gd` 的数据 API 名与 brain 调用名一一对应（brain 是动态调用，改名即静默断裂，禁止改名）。
- **断链4（未来探针）**：探针如需直接驱动/观察鸟，取 `view._bird_layer`（tick/reset/数据 API 都在件上），不再有视图侧 bird_* 可调。

## 8. 自检记录（交付时已跑，grep 证据）

- `^ `（前导空格）：bird_layer.gd、bird_brain.gd 均 **零命中**（全制表符缩进）。
- `res://`：bird_layer.gd 仅 4 处，全为范式允许的 preload（L23/25/26/27）。
- `Kernel|PoolMgr\.|AIMgr|DataMgr|ClockMgr|class_name`：bird_layer.gd 代码 **零命中**（仅 3 处注释提及来源：L63、L107、L258，与 object_stream_layer 同风格）。
- `world_view` 字样：bird_brain.gd 已清零；bird_layer.gd 仅注释里描述"原 world_view 于此"，无类型/成员引用。
- `teardown()`：已具备（L138-151）。


## 自定义进场轨迹（2026-11-17 用户需求，已落地）

- **面板**：随地图存的「飞鸟」段最后新增一折「自定义飞行轨迹」：列表 + 添加/编辑/删除。
  编辑窗口（`Addons/RandomMapEditor/bird_track_window.gd`）中间白框 = 当前屏幕，
  左键点空白加点、按住已有点拖动、右键删最近点；连线可选折线 / 曲线（曲率 0~1）。
  起点/终点就是点列的第一/最后一个点（首点绿、末点红）。
- **数据**：`bird.tracks = [{"mode":"polyline"|"curve","curve":0~1,"points":[[nx,ny],…]}]`，
  点是相对当前视野矩形的比例（0=左/上边，1=右/下边，允许超出 → 画面外起飞）。
- **运行时**：`bird_layer.configure_flight` 读 tracks；每次出生在「默认进场线 + 每条自定义」
  之间随机抽一条；抽不到/点列非法（<2 点、首点出图）就退回默认。曲线用 `path_task.smooth_path`
  按曲率插值；曲线模式点数会变多。
- **默认不被覆盖**：没配 tracks 或 tracks 为空 = 完全走 11-03 那套默认进场线。
- 探针：`res://tests/_bird_cfg_probe.tscn` 的 i1~i6（读入/坐标换算/曲线插值/抽中自定义/清空复位），
  `--script res://tests/_map_bird_track_probe.gd`（面板读写往返 + 列表文案）。
