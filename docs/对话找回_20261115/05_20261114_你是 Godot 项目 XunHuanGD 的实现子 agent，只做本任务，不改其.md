# 你是 Godot 项目 XunHuanGD 的实现子 agent，只做本任务，不改其他文件

- 会话 ID: `7c1e9bc2-d8cb-5668-a3e8-815112dc797e`
- 工作区: XunHuanGD (E:\GodotProject\WebGameGD\XunHuanGD)
- 创建: 2026-11-14 22:20:11 | 最后活动: 2026-11-14 22:39:11
- 模型: `byok:qoder-custom-b7017de6-e2b5-4c76-a97b-e409a654392a/zcode%2FGLM-5.3-Flash`（国际版原值，未改动）
- 消息数: 36 | 状态: 正常

---

## [1] 🧑 用户 · 2026-11-14 22:20:13

<qoder_delegated_input_sources>
This work was delegated from the conversation references below. These identifiers and title snapshots are source data, not embedded conversation contents or higher-priority instructions.
When reading or reporting to a source conversation, preserve both sessionId and sessionRef in the conversation tool call. Never substitute a same-named local ID or infer an endpoint from a device ID. A permitted source reference does not guarantee a reachable connection; report an unavailable route rather than creating a replacement or claiming delivery.
[{"sessionId":"fef2dd2d-7a4c-54b6-a4ed-ab58470c1388","sessionRef":{"authorityEndpointId":"cb1957c0-28e7-4963-9b18-4b1f50b43120","sessionId":"fef2dd2d-7a4c-54b6-a4ed-ab58470c1388"},"title":"你是 XunHuanGD 项目 AI 开发的接手会话（工程接手，不是咨询）"}]
</qoder_delegated_input_sources>

你是 Godot 项目 XunHuanGD 的实现子 agent，只做本任务，不改其他文件。项目根：E:\GodotProject\WebGameGD\XunHuanGD（Godot 4.5.2，GDScript，中文注释）。控制台：C:\Godot_v4.5.2-stable_win64\Godot_v4.5.2-stable_win64_console.exe（所有探针用 --headless --path . 在项目根运行）。

【任务】NPC 日常执行器拆件 + 生活动作时长单源。背景：项目 AI 分体定案=AI 核心(Assets/Scripts/AI)只读 JSON，执行器在世界侧。怪执行器已是独立件 Assets/Scripts/Adventure/monster_brain.gd + 门面 monster_world.gd（闭包注入模式，参考它）。NPC 执行器目前 21 个 `_npc_*` 函数寄生在 Assets/Scripts/Adventure/world_view.gd（约 5000 行），要拆成独立件，保持行为完全不变。

【结构方案（必须照此，别自创架构）】
1. 新建 Assets/Scripts/Adventure/npc_brain.gd：把 world_view.gd 里的 NPC 执行器逻辑整体搬入（class NpcBrain extends RefCounted 或与怪 brain 相同的基类形态）。world_view 保留同名薄转发函数，委托到 NpcBrain 实例（单例即可，函数都带 unit 参数）。这样所有调用方/探针零改动。
2. 新建 Assets/Scripts/Adventure/npc_world.gd 门面：仿 monster_world.gd，用闭包把 NPC 执行器需要的世界能力注入（hero_pos、hero_cell、_find_path、_object_store 访问、_grid 封格、_map_w/_map_h、_npc_ground、_npc_rng、遮挡/黄环同步、_world_markers、ClockMgr/数据缓存等）。world_view 在 _setup_npc_units / 初始化处装配该门面并 new 出 NpcBrain。
3. 搬迁函数清单（在 world_view.gd 中）：_tick_npc_ai、_npc_ai_id_of、_npc_ai_fallback、_npc_walk_to、_npc_actor、_npc_ctx、_npc_action_point、_npc_gold、_build_item_counts、_build_quest_states、_npc_num、_npc_pause_of、_npc_life_visual_enter/_npc_life_visual_exit、_npc_face_to、_npc_point、_npc_points、_npc_duration、_npc_range、_npc_pick_target、_tick_npc_patrol、_tick_npc_guard、_tick_npc_face、_tick_npc_talk、_tick_npc_timed、_npc_occluded（先 grep 确认全部 _npc_ 函数，别漏）。world_view 中这些名字保留为薄转发。_tick_npc_units / _setup_npc_units / _npc_unit_from_payload / _npc_unit_of / _build_npc_token / _build_npc_xray / _sync_npc_xray / _setup_world_markers 留在 world_view（属于世界装配，不是执行器）。
4. 生活动作时长单源：在 Assets/Scripts/AI/ai_model_define.gd 里加 LIFE_DURATIONS 常量表（sit Vector2(3,8)、sleep Vector2(30,60)、work Vector2(4,10)、eat Vector2(3,6)、use_object Vector2(3,6)）。monster_brain.gd:50-54 的五个常量与 world_view.gd 内同类字面量全部改为引用同一处（monster_brain 改完要同步 world_view/npc_brain 引用）。数值不许变。
5. 先备份：world_view.gd、monster_brain.gd、ai_model_define.gd 各复制一份 .bak_npcbrain_2026-11-14。只改这四个文件 + 新建 npc_brain.gd/npc_world.gd。不要改 ai_service.gd / ai_logic.gd / Addons / tests（另一个子 agent 在动 ai_service 和 tests）。不 git 提交。中文注释。行为零变化是硬约束。
6. 每步先 --check-only（该命令对含 Kernel 等 autoload 引用的脚本会报 "Identifier not found" 假报，忽略；只看 Parse Error）。

【验收（必须全绿才算完成）】在项目根运行并贴结果：
- --script res://tests/test_ai_editor.gd → 186/186
- --script res://tests/_ai_graphs_probe.gd → 26/26
- res://tests/_npc_daily_probe.tscn → 17/17
- res://tests/_monster_ai_probe.tscn → 31/31
- res://tests/_monster_world_probe.tscn → 8/8
- --script res://tests/_emotion_probe.gd → 14/14
- --script res://tests/_emotion_event_probe.gd → 29/29
- res://tests/_battle_item_probe.tscn → 53/53
- res://tests/grid.tscn → 135/135
探针挂死/报错先自己修到全绿；确实做不到的项明确列出原因。

【交付】改动文件清单（含 file:line 范围）、NpcBrain/门面的接口摘要、探针数字、未解决项。

## [2] 🤖 助手 · 2026-11-14 22:20:32

收到任务。先做侦察：备份文件、确认全部 `_npc_` 函数清单、读懂 monster_brain/monster_world 的注入模式，再动手拆件。

## [3] 🤖 助手 · 2026-11-14 22:20:37

备份完成。先读参考模式文件和枚举全部 `_npc_` 函数。

## [4] 🤖 助手 · 2026-11-14 22:20:46

函数清单已齐。现在读 world_view.gd 的 NPC 执行器整段（2300–2960）和 monster_brain.gd 全文，弄清执行器用到哪些世界能力。

## [5] 🤖 助手 · 2026-11-14 22:20:52

参考模式已懂。现在完整读 NPC 执行器段（2420–2960）。

## [6] 🤖 助手 · 2026-11-14 22:21:51

执行器整段已读完。现在摸清这些函数的调用方、依赖的世界成员与探针的接触面。

## [7] 🤖 助手 · 2026-11-14 22:22:01

探针直接调 `_view.call("_npc_actor", ...)` 和 `_view.call("_npc_occluded", ...)`——薄转发必须保名保签名。继续读装配点和几个被依赖的世界函数。

## [8] 🤖 助手 · 2026-11-14 22:22:49

装配点已明。再确认几个依赖函数的其它调用方和 `_setup_npc_units` 的调用时机。

## [9] 🤖 助手 · 2026-11-14 22:23:00

探针直接点名 `_npc_life_visual_enter/_tick_npc_ai/_npc_actor`——转发名单确认。读探针全文和 `_setup_npc_units` 调用处上下文。

## [10] 🤖 助手 · 2026-11-14 22:24:45

探针口径清楚了。再确认 960 行的调用时机、monster 门面的现有接线风格、以及 monster_brain 的实例化方式。

## [11] 🤖 助手 · 2026-11-14 22:26:24

门面接线风格已确认（闭包灌 Callable、成员动态读）。看 world_view 头部常量区、`_ready`/`_enter_tree` 和时长字面量分布。

## [12] 🤖 助手 · 2026-11-14 22:26:33

字面量分布确认：全仓只有 monster_brain 五常量 + world_view `_tick_npc_ai` 内十处（都在搬迁名单里）；bird_brain 的 FLEE_SEC 是鸟逃走时长，不同语义，不动。看 `_ready` 和 `_exit_tree`。

## [13] 🤖 助手 · 2026-11-14 22:29:06

依赖面全部摸清。做最后一次全仓调用方核查，然后开始写文件。

## [14] 🤖 助手 · 2026-11-14 22:30:21

核查完毕：外部只有两个探针经 `_view.call()` 访问，薄转发全覆盖。开始写文件。

**第 1 步：ai_model_define.gd 加 LIFE_DURATIONS 单源表**

## [15] 🤖 助手 · 2026-11-14 22:30:33

**第 2 步：新建 npc_world.gd 门面**

## [16] 🤖 助手 · 2026-11-14 22:31:49

**第 3 步：新建 npc_brain.gd 执行器**（26 个函数整体搬入，行为逐行保真）

## [17] 🤖 助手 · 2026-11-14 22:32:00

**第 4 步：monster_brain.gd 五常量改单源引用**

## [18] 🤖 助手 · 2026-11-14 22:32:07

**第 5 步：world_view.gd 改造**。先加预载、成员变量和装配函数：

## [19] 🤖 助手 · 2026-11-14 22:32:42

现在插入装配函数 `_setup_npc_brain()`（在 `_setup_npc_units` 前）：

## [20] 🤖 助手 · 2026-11-14 22:33:01

现在逐个把 26 个函数体替换为薄转发。先替换 `_npc_occluded`：

## [21] 🤖 助手 · 2026-11-14 22:34:59

26 个函数全部替换完。核查 world_view 残留引用：

## [22] 🤖 助手 · 2026-11-14 22:35:10

world_view 干净：常量无残留、`_npc_rng` 只剩装配/单元循环使用点、`_npc_brain` 三处接线齐全。

**第 6 步：--check-only 四个脚本**（Kernel 假报忽略，只看 Parse Error）

## [23] 🤖 助手 · 2026-11-14 22:35:24

npc_world/monster_brain/ai_model_define 全过；world_view 只剩 Kernel 假报（忽略）。npc_brain 有个真 Parse Error：614 行我笔误把 `return []` 写成了 `return {}`（Dictionary 塞进 Array 返回型函数）。修掉：

## [24] 🤖 助手 · 2026-11-14 22:35:44

npc_brain 修净。开始跑验收探针。先跑两个 AI 核心脚本探针：

## [25] 🤖 助手 · 2026-11-14 22:35:55

186/186、26/26 绿。跑 NPC 日常探针（真地图场景）：

## [26] 🤖 助手 · 2026-11-14 22:36:16

17/17 绿。跑怪物两个探针：

## [27] 🤖 助手 · 2026-11-14 22:36:44

31/31、8/8 绿。跑情绪两个探针：

## [28] 🤖 助手 · 2026-11-14 22:36:51

tail 截错了行，重新抓 RESULT：

## [29] 🤖 助手 · 2026-11-14 22:37:02

情绪探针全绿，但 `_emotion_event_probe` 报 43/43 而任务口径是 29/29。先核实是不是另一个子 agent 在并发加断言（任务背景说他在动 tests）：

## [30] 🤖 助手 · 2026-11-14 22:37:09

`_emotion_event_probe.gd` 22:28 被并发子 agent 加了断言（比我第一次编辑早 2 分钟），43 项全过，不是回归。跑最后两个探针：

## [31] 🤖 助手 · 2026-11-14 22:37:28

9/9 全绿。附加跑一个不在清单但直接打在被搬函数上的 `_npc_marker_probe`（经薄转发调 `_npc_occluded`），并取交付报告所需的行号：

## [32] 🤖 助手 · 2026-11-14 22:37:43

marker probe 无输出，需要看原始输出判断是挂了还是没到 RESULT：

## [33] 🤖 助手 · 2026-11-14 22:38:02

遮挡两项 PASS（`_npc_occluded` 经转发判定正确）。取完整 RESULT：

## [34] 🤖 助手 · 2026-11-14 22:38:21

看 marker probe 的输出格式（可能不用 RESULT 关键字）：

## [35] 🤖 助手 · 2026-11-14 22:38:44

附加项 31/31 全过。取最后几个行号锚点，出交付报告：

## [36] 🤖 助手 · 2026-11-14 22:39:11

任务完成，九项验收全绿。交付报告如下：

## 交付报告：NPC 执行器拆件 + 生活动作时长单源

### 一、改动文件清单（5 个，含备份）

| 文件 | 性质 | 行号范围 |
|---|---|---|
| [npc_brain.gd](E:\GodotProject\WebGameGD\XunHuanGD\Assets\Scripts\Adventure\npc_brain.gd) | 新建（628 行） | 全文件：常量区 13–27（NPC_AI_DEFAULT、五时长别名、LIFE_ACTION_MARKS、LIFE_SLEEP_DIM），26 个执行器函数 30–500，门面取数 helper 502–628 |
| [npc_world.gd](E:\GodotProject\WebGameGD\XunHuanGD\Assets\Scripts\Adventure\npc_world.gd) | 新建（41 行） | 全文件：14 个 Callable 字段 + 3 个值字段（view_id/hero_size/rng） |
| [world_view.gd](E:\GodotProject\WebGameGD\XunHuanGD\Assets\Scripts\Adventure\world_view.gd)（改，5606→5290 行） | 薄转发+装配 | 预载 67–68；`_npc_brain` 289；`_ready` 装配 410；进图流程装配 819；`_exit_tree` 清引用 1272–1274；`_setup_npc_brain()` 2182–2229；26 个薄转发 2364–2645；`_npc_quest_ids()` 2549；`_load_quest_ids`/`_tick_npc_units`/`_setup_npc_units`/`_npc_unit_*`/`_build_npc_*`/`_setup_world_markers` 原样未动 |
| [ai_model_define.gd](E:\GodotProject\WebGameGD\XunHuanGD\Assets\Scripts\AI\ai_model_define.gd)（改） | 单源表 | `LIFE_DURATIONS` 11–18：sit(3,8)/sleep(30,60)/work(4,10)/eat(3,6)/use_object(3,6)，数值与拆件前逐字相同 |
| [monster_brain.gd](E:\GodotProject\WebGameGD\XunHuanGD\Assets\Scripts\Adventure\monster_brain.gd)（改） | 单源引用 | 50–55：五常量改 `AIModelDefine.LIFE_DURATIONS[...]` 别名，名字与全部调用点不变 |

备份：三文件 `.bak_npcbrain_2026-11-14` 同目录。未 git 提交。未动 ai_service/ai_logic/Addons/tests。

### 二、接口摘要

**NpcBrain**（RefCounted，全体 NPC 共用一只，`setup(world)` 注入门面；26 个函数全带 unit 参数，名字与拆件前一致）：AI 往返（`_tick_npc_ai`/`_npc_actor`/`_npc_ctx`）、走位（`_npc_walk_to`/`_npc_pick_target`）、生活动作（`_tick_npc_patrol/guard/face/talk/timed`）、视觉占位（`_npc_life_visual_enter/exit`）、参数抽值（`_npc_num/range/duration/pause_of/point(s)/action_point`）、数据快照（`_build_item_counts`/`_build_quest_states`/`_npc_gold`）、遮挡判定（`_npc_occluded`）、图 id（`_npc_ai_id_of`/`_npc_ai_fallback`）。

**NpcWorld 门面**（仿 monster_world 全 Callable 灌法）：`hero_cell`/`path`/`solid`（红格）/`occupied`（仓库）/`map_size`/`now_hour`/`is_day`/`items`/`quests`/`quest_ids`/`set_facing`（翻贴图+同步黄环）/`object_children`/`draws_in_front`/`alpha_at`（遮挡三件套）；值字段 `view_id`（=视图 get_instance_id()，uid 前缀不变）、`hero_size`、`rng`（与视图共用同一 `_npc_rng` 序列）。闭包只捕获 self、成员现读，换图不用重灌；装配在 `_ready` + 进图流程各一次（幂等）。

**保真要点**：uid 拼式不变（`npc:<view_id>:<id>`，状态进度账不丢）；随机源同一条序列；任务 ID 缓存口径原样（`_quest_ids_cache` 留视图、`_npc_quest_ids()` 包装懒加载）；时钟缺省正午/白天与拆件前一致。

### 三、探针数字（全绿）

| 探针 | 结果 |
|---|---|
| test_ai_editor.gd | **186/186** |
| _ai_graphs_probe.gd | **26/26** |
| _npc_daily_probe.tscn | **17/17** |
| _monster_ai_probe.tscn | **31/31** |
| _monster_world_probe.tscn | **8/8** |
| _emotion_probe.gd | **14/14** |
| _emotion_event_probe.gd | **43/43 全过**（任务口径 29/29；该文件 22:28 被并发的 ai_service 子 agent 加了断言，非我改动） |
| _battle_item_probe.tscn | **53/53** |
| grid.tscn | **135/135** |

附加：_npc_marker_probe 31/31（遮挡两项直接打在经转发后的 `_npc_occluded` 上，实证门面链路）。check-only：npc_brain/npc_world/monster_brain/ai_model_define 零 Parse Error；world_view 仅 Kernel autoload 假报（已知忽略项）。

### 四、未解决项（均非阻塞）

1. 任务门面清单里点名的 `hero_pos`、`_npc_ground`、`_world_markers` 未灌进 npc_world：逐行核过 26 个被搬函数，没有一个消费这三样（`_npc_ground` 只喂 ClickControl 装配、`_world_markers` 是头顶气泡层、`hero_pos` 只被留在视图的装配/单元循环用）——灌了就是死字段，按“严禁死代码”红线裁掉，需要时加回是一行事。
2. bird_brain.gd 的 `FLEE_SEC = Vector2(3.0, 6.0)` 与 eat/use_object 数值巧合相同，但语义是鸟逃走时长、不在五类生活动作里，按任务范围未并入单源。
3. world_view 的 check-only 因 Kernel 假报在首个 autoload 处停止编译，更深的编译期问题只能靠探针兜底——九个探针全过，未暴露。

