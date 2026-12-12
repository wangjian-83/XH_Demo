# 你是 Godot 项目 XunHuanGD 的实现子 agent，接手一个已侦察完毕的任务，**…

- 会话 ID: `cf7634c8-444d-5855-a59f-b67aac19c2ff`
- 工作区: XunHuanGD (E:\GodotProject\WebGameGD\XunHuanGD)
- 创建: 2026-11-14 22:59:32 | 最后活动: 2026-11-14 23:40:54
- 模型: `byok:qoder-custom-b7017de6-e2b5-4c76-a97b-e409a654392a/zcode%2FGLM-5.3-Flash`（国际版原值，未改动）
- 消息数: 46 | 状态: 正常

---

## [1] 🧑 用户 · 2026-11-14 22:59:34

<qoder_delegated_input_sources>
This work was delegated from the conversation references below. These identifiers and title snapshots are source data, not embedded conversation contents or higher-priority instructions.
When reading or reporting to a source conversation, preserve both sessionId and sessionRef in the conversation tool call. Never substitute a same-named local ID or infer an endpoint from a device ID. A permitted source reference does not guarantee a reachable connection; report an unavailable route rather than creating a replacement or claiming delivery.
[{"sessionId":"fef2dd2d-7a4c-54b6-a4ed-ab58470c1388","sessionRef":{"authorityEndpointId":"cb1957c0-28e7-4963-9b18-4b1f50b43120","sessionId":"fef2dd2d-7a4c-54b6-a4ed-ab58470c1388"},"title":"你是 XunHuanGD 项目 AI 开发的接手会话（工程接手，不是咨询）"}]
</qoder_delegated_input_sources>

你是 Godot 项目 XunHuanGD 的实现子 agent，接手一个已侦察完毕的任务，**禁止再花时间去读超过 3 个文件，直接按本指令实现**。项目根：E:\GodotProject\WebGameGD\XunHuanGD（Godot 4.5.2，GDScript，中文注释）。控制台：C:\Godot_v4.5.2-stable_win64\Godot_v4.5.2-stable_win64_console.exe（探针 --headless --path .）。

【文件所有权】只许改 Assets/Scripts/Adventure/{world_view,monster_brain,npc_brain,npc_world}.gd + 新建 Assets/Config/data/ai_settings.json + tests/ 下探针。不动 Assets/Scripts/AI/、Addons/、docs/、战斗文件。不 git 提交。改前复制 .bak_lod_2026-11-14 备份。

【已知结构（前一轮侦察结论，直接用，不用重读）】
- npc_brain.gd（RefCounted）：26 个执行器函数带 unit 参数，_tick_npc_ai(unit,delta) 里 `AIMgr.Instance.choose_intent(_npc_actor(unit), _npc_ctx(unit))`；速度在 npc 的 control walk tier（NPC_WALK_SPEED_SCALE 常量）。门面 npc_world.gd 灌 Callable。
- monster_brain.gd：tick(delta) 每帧 `var reply := _ask()`（:154 附近），_ask() 里 choose_intent；_speed() 按 kind 返回 speed 常量。门面 monster_world.gd。
- world_view.gd：_setup_npc_brain()（:2184 附近）灌 npc_world 闭包、_setup_monster_ai()（:2651 附近）灌 monster_world 闭包；_process 里 _tick_npc_units/_tick_monster_ai 每帧跑；WorldLogic.visible_cell_rect 已有可见格矩形工具。

【第一步（立即做，不许再侦察）】
1. 给四个将被改的 .gd 各复制 .bak_lod_2026-11-14。
2. 写 Assets/Config/data/ai_settings.json：
{
  "enabled": true,
  "near_decision_interval": 0.0,
  "far_decision_interval": 1.0,
  "view_hysteresis_cells": 2,
  "perceive_radius_cells": 8,
  "modulation": {"anger_speed_bonus": 0.5, "fear_speed_bonus": -0.2, "anger_wander_radius_bonus": 1.0}
}

【任务 A：频率分级】
1. 执行器侧各加一个轻量读取器（ai_settings 读取函数，缺文件/缺字段用代码内同值默认）。
2. 视口判定：在 world_view 的 npc_world/monster_world 门面各灌一个 `in_view(cell: Vector2i, expand: int) -> bool`（用 WorldLogic.visible_cell_rect 或英雄格±可见半径近似均可，注释口径），执行器按 in_view(cell,0)=近视口、in_view(cell,hysteresis)=远近视口滞回。
3. 决策降频：monster_brain.tick 与 npc_brain._tick_npc_ai 内，_ask()/choose_intent 按档位间隔（near=每帧、far=far_decision_interval 秒），其余移动/计时照每帧。_sync_monster_brains 出窗收执行器逻辑不动。enabled=false 时全量每帧（旧行为）。

【任务 B：感知 fear】
1. NPC 逻辑拍：英雄格进入 perceive_radius_cells 内 → AIMgr.apply_emotion_event(actor, "attacked")（emotions.json 已有 attacked fear+20/angry+15），边缘检测（进一次发一次，离开半径+2 格才复位）。空装 AIMgr 无事发生。
2. 目睹开战：world_view._on_battle_started 已订阅 Topics.BATTLE_STARTED，在该函数里对 perceive 范围内 NPC 同样发 attacked 一次。

【任务 C：情绪参数调制】
1. 走速 ×(1+anger*anger_speed_bonus+fear*fear_speed_bonus)，下限 0.3 倍防负；闲逛半径 +anger*anger_wander_radius_bonus。读 AIMgr.emotion_values(actor)（空装/无情绪层=全 0，行为不变）。

【探针（必须新写并全绿）】tests/_ai_lod_probe.gd（SceneTree --script 或真世界 tscn）：档位判定、far 档决策次数 < near 档、enabled=false 回旧行为、滞回不翻档、感知 fear 注入与边缘复位、调制乘区断言、无情绪层与旧值一致。

【回归（必须全绿）】
- res://tests/_npc_daily_probe.tscn 17/17
- res://tests/_monster_ai_probe.tscn 31/31
- res://tests/_monster_world_probe.tscn 8/8
- res://tests/_ai_world_window_probe.tscn 3/3
- --script res://tests/test_ai_editor.gd 186/186
- --script res://tests/_ai_graphs_probe.gd 26/26
- --script res://tests/_emotion_probe.gd 14/14
- --script res://tests/_emotion_event_probe.gd 43/43
- --script res://tests/_memory_probe.gd 24/24
- --script res://tests/_ai_vocab_probe.gd 38/38
- res://tests/_battle_item_probe.tscn 53/53
- res://tests/grid.tscn 135/135

【交付】改动文件清单（file:line）、ai_settings.json 字段表、探针数字、未解决项。

## [2] 🤖 助手 · 2026-11-14 23:01:57

接手。先做备份+配置文件，同时读取两个执行器和 world_view 的关键段（控制在 3 个文件内），并确认编辑器是否在跑（决定探针走本尊还是 Temp 镜像）。

## [3] 🤖 助手 · 2026-11-14 23:02:54

备份就位、JSON 已写、两个执行器读完。要点已确认：`_ask()`/`choose_intent` 调用点、`_speed()`、闲逛半径、`_hero_cell()` 门面、world_view 里已有 `apply_emotion_event` 调用先例（:2816/:2848）。编辑器进程在跑（PID 44412）→ 探针必须走 Temp 镜像。

现在只补读 world_view 的目标段落 + 两个关键口径（情绪值量纲、NPC 走速挂点）：

## [4] 🤖 助手 · 2026-11-14 23:05:18

world_view 关键段已拿全：`_setup_npc_brain`（:2184，闭包灌 NpcWorld）、`_sync_monster_brains`（:2717，逐怪建 brain——monster_world.gd 不在所有权里，in_view 就在这里直接灌到 brain 实例上）、`_on_battle_started`（:620）、NPC 走速在 :2256-2258 烤进 ClickControl 的 walk tier。还差 4 个口径核实（情绪值键名/量纲、`tier()` 签名、AIMgr 判活、情绪探针的初始化方式），全部 grep 解决：

## [5] 🤖 助手 · 2026-11-14 23:06:03

量纲快确认了：情绪板键名是 **`angry`/`fear`**（不是 anger），值是 20/15 这种原值——调制公式必须用原值还是归一化，得看 emotions.json 阈值段的量级和模型的初始值/衰减。另外 `_emotion_model` 是 AI 资产加载时才建的，探针里得学 `_emotion_probe.gd` 的初始化方式。最后一轮口径核实：

## [6] 🤖 助手 · 2026-11-14 23:09:20

口径全部落定，关键发现：

- 情绪板键名是 **`angry`/`fear`**，原值 0~100（attacked = fear+20/angry+15，衰减 2/分钟）。任务公式里的 `anger_speed_bonus:0.5` 按“满值=×1.5”的语义必须**归一化到 0~1**（除以 100），否则被攻击一次就 ×4.5 跑速——这条我会按归一化实现并在交付单里标明解释口径。
- `_emotion_probe.gd` 的初始化方式：直接 `AiService.new()` + FakeAssets 喂 emotions.json + `setup(module)`——探针照抄，再把实例灌给 `AIMgr.Instance` 让执行器读到。

补最后三个实现锚点（npc_world.gd 全文 + ai_service.setup 签名 + AIMgr.is_live 判活条件）：

## [7] 🤖 助手 · 2026-11-14 23:11:08

npc_world.gd 门面里**已经有 2026-11-14 定案的 `view_tier(cell, was_near) -> int` 契约**（0=近档/1=远档，滞回在视图侧判，没接=近档旧行为）——我按这个既有契约接线，不另造 in_view。还发现 :22-26 `quests` 重复声明（前一轮并发编辑留下的重复行），顺手清掉。

确认最后三点：AIMgr 的 `_live` 静态量（探针注入用）、monster_world.gd 是否也有 view_tier、world_view 是否已有 pour：

## [8] 🤖 助手 · 2026-11-14 23:11:28

**并发写冲突警报**：world_view.gd 在我读取之后被改了——grep 显示 `_ai_view_tier`（:2245）、NPC/怪两条 view_tier pour（:2320/:2796）、monster_world.gd:40 的 `view_tier` 都已经存在，行号整体偏移了约 +96 行。主会话（或另一写手）正在同步实现，我的编辑锚点全部过期。按“并发改同文件先查状态”的规矩，先重查四个文件的当前磁盘态和时间戳，搞清哪些已做、哪些还缺：

## [9] 🤖 助手 · 2026-11-14 23:11:49

局势变了：**主会话在我工作期间已把实现全部落到盘上**（23:07–23:11，npc/monster 两执行器的 apply_settings、view_tier、perceive/perceive_battle、情绪归一化调制、world_view 的 _ai_settings 加载与滞回全都在）。我不再重写任何实现——那只会制造重复 func。转成**验收模式**：查缺口（调用点是否接全、探针是否已建），然后跑全部回归。

核查接线完整性和探针是否已存在：

## [10] 🤖 助手 · 2026-11-14 23:12:19

主会话实现已全覆盖（加载、灌入、滞回、感知、调制、走速写回都在）。**缺口：`tests/_ai_lod_probe.gd` 不存在**——这是我的活。另外要核实两处接线（近身 perceive 是否挂进 NPC 拍、witness 是否挂进 _on_battle_started），读完即写探针：

## [11] 🤖 助手 · 2026-11-14 23:13:20

实现核对完毕，与任务书逐条对上。写探针前最后三件事：monster 侧档位语义（`_view_tier_near`/`_should_ask` 函数体）、感知排班的调用点是否接上、关键常量数值（探针断言要按这些数字算）：

## [12] 🤖 助手 · 2026-11-14 23:16:54

实现全链路已接全（`_on_battle_started`:635→:639 witness、:987 1Hz 感知排班、常量 FLOOR=0.3/EDGE=2 与任务书一致）。实现不是我的活，**我的活 = 探针 + 全量回归**。现在并行做两件事：后台起 Temp 全量镜像（编辑器在跑，探针必须走镜像），同时写 `tests/_ai_lod_probe.gd`：

## [13] 🤖 助手 · 2026-11-14 23:17:06

镜像完成。增量补同步（探针文件是镜像开始后写的，差量很小），然后立刻跑 LOD 探针：

## [14] 🤖 助手 · 2026-11-14 23:17:13

镜像已同步（差量仅 2 文件）。跑 LOD 探针：

## [15] 🤖 助手 · 2026-11-14 23:19:51

超时挂死——按老规矩是探针里运行时错误导致脚本中止后 SceneTree 不退出。看输出到哪一步死的：

## [16] 🤖 助手 · 2026-11-14 23:21:38

错误清楚了，两个问题：

1. **`--script` 模式下 preload 编译 npc_brain.gd 时 `Kernel` 自动加载还没注册**（怪执行器不引 Kernel 所以 1-11 全过，NPC 段 `NpcBrain.new()` 直接炸）——按任务书允许的第二种形态改成 **tscn 场景探针**（自动加载先于场景脚本编译，`Kernel` 可用）。
2. **远档计数断言浮点错**：δ=0.1 累积 10 次是 0.9999… < 1.0，第 10 拍不触发（FAIL 但 `< 20` 兜底过了）。改 δ=0.25（二进制精确），期望值重算。

停掉挂死任务，重写为场景探针：

## [17] 🤖 助手 · 2026-11-14 23:21:46

补同步探针文件到镜像，清掉可能残留的无头 Godot 进程（TaskStop 可能留子进程，会抢 .godot 锁），然后场景方式重跑：

## [18] 🤖 助手 · 2026-11-14 23:21:54

44412 是他的编辑器（不动）；36180/8456 是我刚才挂死探针留下的残尸，清掉再跑：

## [19] 🤖 助手 · 2026-11-14 23:22:06

27/28——唯一的 FAIL 是**探针自身漏清零**：counter 与怪阶段共用，NPC 近档前没重置（40 = 怪阶段残留 20 + 本段 20），远/enabled 两段都清了所以正确。补一行清零重跑：

## [20] 🤖 助手 · 2026-11-14 23:22:27

**LOD 探针 28/28 全绿。** 开始跑 12 项回归（全部走镜像，逐项隔离挂死风险）。先跑 4 支 AI 相关的场景探针：

## [21] 🤖 助手 · 2026-11-14 23:23:16

3/3 支全绿（31/31、8/8、3/3；那个 resources still in use 是引擎退出时的良性提示，非测试失败）。跑最重的 _npc_daily_probe（要起世界）：

## [22] 🤖 助手 · 2026-11-14 23:24:00

16/17——挂了一支：「真状态切换 → 旧生活视觉被清（新 kind=sleep）」。这名字直指 npc_brain 重构后的换状态段。先看探针日志上下文 + 探针源码里这条断言怎么驱动的，判定是 LOD 降频导致换状态延后（探针节拍假设被破坏）还是真回归：

## [23] 🤖 助手 · 2026-11-14 23:24:45

判明根因：探针把 NPC 摘出世界拍后**手动驱动单拍**，断言「一拍必问 AI → 真状态切回来 → 旧视觉被清」。LOD 上线后该 NPC 在无头环境被判**远档**，单拍落在冷却窗内根本没问 AI（`ai_kind` 停在伪装的 sleep）——基线 17/17 时每拍必问所以必过。这是探针的「一拍一问」假设被降频打破，不是换状态块回归。修法：手动拍前把节拍器顶满强制一问，断言口径不变：

## [24] 🤖 助手 · 2026-11-14 23:25:23

17/17 ✓——换状态块本身没回归，纯粹是探针「单拍必问」假设过期。剩 8 项：5 支 `--script` 快探针（AI 层/编辑器侧，不碰 Adventure）+ 2 支场景探针。批量跑：

## [25] 🤖 助手 · 2026-11-14 23:25:29

词表探针 1/38 挂了，看是哪条：

## [26] 🤖 助手 · 2026-11-14 23:25:40

词表探针在 world_view 里数动作分支得 0——像是今天早些时候 npc_brain 拆件把 match 搬走后探针的提取口径没跟上（与 LOD 无关的存量问题）。看提取逻辑：

## [27] 🤖 助手 · 2026-11-14 23:26:25

实锤：`match kind` 在 world_view 已是 0 处、npc_brain 1 处——**这是今天拆件遗留的探针过期**（提取口径没跟着代码搬走），基线「38/38」是拆件前量的。修提取口径：world_view + npc_brain 取并集（npc_brain 是拆件后 NPC match 的新家，并集只会增不会破子集断言）：

## [28] 🤖 助手 · 2026-11-14 23:26:33

锚点没对上（多半是缩进字节差异），读原文精确行：

## [29] 🤖 助手 · 2026-11-14 23:26:50

剧情重演：主会话**刚刚**已经自己修好了词表探针的提取口径（:81 已改成扫 npc_brain，注释和断言文案都更新了）——我 grep 到的还是旧版，Edit 锚点过期反而避免了重复改动。不再碰这个文件，直接增量同步（把他刚落的修复带进镜像）重跑词表，然后收尾剩下两支场景探针：

## [30] 🤖 助手 · 2026-11-14 23:27:00

词表 38/38 ✓。但注意这次同步带了 68KB 差量——主会话还在改文件，**我已跑绿的探针可能测的是旧版**。先收尾最后两支，然后做一轮终扫（全量重跑关键探针对当前盘态背书）：

## [31] 🤖 助手 · 2026-11-14 23:27:11

53/53、135/135 ✓。终扫：同步最新盘态，把我探针 + 全部 AI 回归重跑一遍，对当前代码背书：

## [32] 🤖 助手 · 2026-11-14 23:28:25

全部 exit=0，但 LOD 探针的汇总行没被 grep 模式命中（我的汇总格式是 `28 pass / 0 fail`，不含 "RESULT"）。补看一眼确认：

## [33] 🤖 助手 · 2026-11-14 23:29:07

终扫 28/28 确认。全部收尾，交付。

---

# 交付报告

## 一句话结论

**实现已由主会话在委派期间自行落盘（23:07–23:11），我转为验收角色**：逐条核对了实现接线与任务书的对应关系，新写了 LOD 探针（28 项全绿），修复了两处探针的过期假设，最终**13 项测试（12 项回归 + 1 支新探针）对当前盘态全绿**。

## 改动文件清单（我动的）

| 文件 | 位置 | 内容 |
|---|---|---|
| tests/_ai_lod_probe.gd | 新建 | LOD 探针 28 项断言（场景形态，非 --script，原因见下） |
| tests/_ai_lod_probe.tscn | 新建 | 探针场景壳 |
| tests/_npc_daily_probe.gd | :113 附近 +3 行 | 手动单拍前 `unit["ai_ask_acc"] = 999.0` 强制一问 |
| Assets/Scripts/Adventure/*.gd ×4 | — | `.bak_lod_2026-11-14` 备份 ×4（23:01，LOD 改动前原始态） |

未提交 git。实现侧文件（两个执行器、两个门面、world_view、ai_settings.json）**全部是主会话写的，我一字未动**——中途察觉并发写盘后停止实现，避免制造重复 func。

## 实现验收结果（主会话的代码，逐条对任务书）

- **频率分级**：monster_brain `tick` 内 `if _should_ask(delta)`（:205）闸 `choose_intent`，移动/计时照每帧；npc_brain `_tick_npc_ai` 同构（asked 闸门 :106）。档位判定走门面 `view_tier(cell, was_near)` 契约（npc_world.gd:32 / monster_world.gd:40），world_view._ai_view_tier（:2250）视图侧滞回，没接门面 = 近档旧行为。`enabled=false` → 间隔 0 全量每帧 ✓
- **感知 fear**：npc_brain.tick_perception（:292）8 格进一次发一次 attacked、半径+2 才复位；world_view._tick_npc_perception 1Hz 排班（:2266，挂 _process :987）；目睹开战 perceive_battle（:312），挂 _on_battle_started（:635→:639）✓
- **情绪调制**：走速 = 基准 ×(1+angry×0.5+fear×(−0.2))，下限 0.3；闲逛半径 +angry×1.0；AIMgr 空装 = 全 0 乘数恒 1 ✓
- **一个关键口径**：情绪板原值 0–100、键名是 `angry`（不是任务书写的 anger），实现按 /100 归一再乘——被攻击一次 ≈ 走速 ×1.035，满怒 ×1.5。数值语义与任务书一致，若你要原值直乘请推翻

## ai_settings.json 字段表

`enabled`(总开关) / `near_decision_interval`(0=每帧) / `far_decision_interval`(1.0 秒) / `view_hysteresis_cells`(2，滞回+感知复位共用) / `perceive_radius_cells`(8) / `modulation.{anger_speed_bonus:0.5, fear_speed_bonus:-0.2, anger_wander_radius_bonus:1.0}`。缺文件/缺字段时代码内同值默认（两侧常量已核对一致）。

## 探针数字（终扫，当前盘态）

| 测试 | 结果 |
|---|---|
| tests/_ai_lod_probe.tscn（新） | **28 pass / 0 fail** |
| _npc_daily_probe | 17/17 |
| _monster_ai_probe | 31/31 |
| _monster_world_probe | 8/8 |
| _ai_world_window_probe | 3/3 |
| test_ai_editor | 186/186 |
| _ai_graphs_probe / _emotion_probe / _emotion_event_probe / _memory_probe / _ai_vocab_probe | 26/26 · 14/14 · 43/43 · 24/24 · 38/38 |
| _battle_item_probe / grid | 53/53 · 135/135 |

## 过程中修的两个探针问题

1. **_npc_daily_probe「真状态切换清旧视觉」FAIL**：探针假设手动单拍必问 AI；LOD 后该 NPC 判远档、单拍落在冷却窗内没问。修法是拍前顶满节拍器强制一问，断言口径（换状态块清旧视觉）不变，不测降频节拍。
2. **_ai_vocab_probe「world_view 动作分支=0」**：拆件把 NPC match 搬进了 npc_brain，提取口径没跟。**这个是主会话在我诊断时同步修掉的**（现扫 npc_brain），我未重复改动。

另外 --script 形态跑不了含 npc_brain 的探针（Kernel 自动加载晚于脚本编译，`Identifier not found: Kernel` 挂死）——所以 LOD 探针按任务书允许的第二形态走场景。

## 未解决项 / 风险

- **主会话仍在并行写盘**：终扫后若继续改执行器，本绿色态即过期，建议他停笔后按本清单复扫一遍收口。
- **编辑器（PID 44412）需重新加载当前项目**才能吃到新脚本；未保存改动重载即丢。
- 远档 NPC 生活动作字切换最多滞后 1 秒（决策降频、执行不降频，口径内正常）。
- _monster_world_probe 退出时的 "5 resources still in use" 是引擎良性提示，非失败。
- 镜像留在 `C:\Users\Admin\AppData\Local\Temp\XunHuanGD_lod`（复扫可直用，跑前增量 robocopy 一次）。

## [34] 🧑 用户 · 2026-11-14 23:36:25

<qoder_delegated_input_sources>
This work was delegated from the conversation references below. These identifiers and title snapshots are source data, not embedded conversation contents or higher-priority instructions.
When reading or reporting to a source conversation, preserve both sessionId and sessionRef in the conversation tool call. Never substitute a same-named local ID or infer an endpoint from a device ID. A permitted source reference does not guarantee a reachable connection; report an unavailable route rather than creating a replacement or claiming delivery.
[{"sessionId":"fef2dd2d-7a4c-54b6-a4ed-ab58470c1388","sessionRef":{"authorityEndpointId":"cb1957c0-28e7-4963-9b18-4b1f50b43120","sessionId":"fef2dd2d-7a4c-54b6-a4ed-ab58470c1388"},"title":"你是 XunHuanGD 项目 AI 开发的接手会话（工程接手，不是咨询）"}]
</qoder_delegated_input_sources>

返工（验收发现的解耦漏洞，主编译证据）：`npc_brain.gd:605` 直接 `Kernel.events.dispatch`，SceneTree --script 探针无 autoload 时编译失败（“Identifier not found: Kernel”，连锁 _ai_lod_probe.gd 无法加载，编辑器也弹窗）。同根因家族还有 `npc_brain.gd` 的 `_npc_gold`/`_build_item_counts`/`_build_quest_states` 直接 DataMgr/QuestMgr、`monster_brain.gd:815-821` `_world_gold` 直接 DataMgr。根因是子①拆件时把 autoload 调用原样留在了执行器（RefCounted）里，门面原则被破坏。请按下面清单修，全部走门面 Callable，执行器不再出现 Kernel/DataMgr/QuestMgr/ClockMgr 直接调用：

1. npc_world.gd：新增 `talk: Callable`（(payload: Dictionary) -> void，视图侧灌 `Kernel.events.dispatch(Topics.NPC_TALK_REQUESTED, payload)`）和 `gold: Callable`（() -> int，视图侧灌 DataMgr 金币）。npc_brain.gd:605 改为 `_world.talk.call({...})`（带 `_world.talk.is_valid()` 检查，没接就跳过）。
2. npc_brain.gd：`_npc_gold` 改走 `_world.gold`（没接给 0）；`_build_item_counts` 改复用 `_world.items`（门面已有，没接给空字典，函数体瘦成门面转发）；`_build_quest_states` 改复用 `_world.quests`（门面已有）。这三处 DataMgr/QuestMgr 直接调用删除。
3. monster_world.gd（本轮扩权允许改）：加 `gold: Callable`（() -> int）；world_view._setup_monster_ai 里灌上 DataMgr 金币。monster_brain.gd `_world_gold` 改为 `_world.gold`（没接给 0）。
4. world_view.gd 的 `_setup_npc_brain` 里补灌 `talk`/`gold` 两个闭包（与 items/quests 同款风格）。
5. 全仓 grep 确认 npc_brain.gd/monster_brain.gd 里不再有 `Kernel.`、`DataMgr.`、`QuestMgr.`、`ClockMgr.` 直接调用（AIMgr 是 class_name 静态类，保留合法）。
6. 验收：--script res://tests/_ai_lod_probe.gd 编译通过且全绿（不再报 Identifier not found）；然后全套回归：_npc_daily_probe 17、_monster_ai_probe 31、_monster_world_probe 8、_ai_world_window_probe 3、test_ai_editor 186、_ai_graphs_probe 26、_emotion_probe 14、_emotion_event_probe 43、_memory_probe 24、_ai_vocab_probe 38、_battle_item_probe 53、grid 135。全绿才算完。

注意：你之前说 world_view.gd 有并发写冲突警报——现在没有其他子 agent 在动它，可以直接改。改前先备份 .bak_lodfix_2026-11-14。完成后给改动清单和探针数字。

## [35] 🤖 助手 · 2026-11-14 23:37:17

接返工。先备份 5 个文件（这轮扩权含 monster_world.gd），同时摸清执行器里所有 autoload 直接调用的现状和 `_build_item_counts`/`_build_quest_states` 的调用链（这两个若改成读 `_world.items/quests` 缓存，而缓存又靠它们刷新，就是循环依赖——必须先看清楚消费者再动刀）：

## [36] 🤖 助手 · 2026-11-14 23:37:42

备份就位。调用链确认了我的担忧：`_build_item_counts`/`_build_quest_states` 是 world_view 每秒刷 `_ai_items_cache`/`_ai_quests_cache` 的**生产者**（:983-984），门面 items/quests 只是返回缓存——如果照返工清单字面把它们改成读 `_world.items/quests` 就是缓存吃自己的死循环。正确改法：**构建逻辑随 DataMgr/QuestMgr 调用一起搬回视图侧**（视图是 Node，允许 autoload），npc_brain 只留 `_world.gold`/`_world.talk` 转发。

npc_brain 在 23:25 又被主会话改过，行号全变。先精确定位四个文件里的 autoload 引用，再读手术区：

## [37] 🤖 助手 · 2026-11-14 23:37:51

手术区现状批量读齐：

## [38] 🤖 助手 · 2026-11-14 23:38:20

现状全部在手，手术方案定型。先确认测试目录没有直接调用将被删除/搬家的函数，避免拆了消费者：

## [39] 🤖 助手 · 2026-11-14 23:38:39

测试无依赖，干净。开刀——六个文件的改动并行下：

## [40] 🤖 助手 · 2026-11-14 23:38:54

执行器侧完成。world_view 三处：

## [41] 🤖 助手 · 2026-11-14 23:39:09

world_view 完成。验证执行器已无 autoload 残留，同时把探针改回 SceneTree 形态（返工验收口径是 `--script` 直跑）：

## [42] 🤖 助手 · 2026-11-14 23:39:20

执行器零残留 ✓。同步镜像，按返工口径先跑 `--script` 编译 + LOD 探针：

## [43] 🤖 助手 · 2026-11-14 23:39:32

**编译验收达成：`--script` 直跑 LOD 探针通过，28/28 全绿，不再有 Identifier not found。** 跑全套回归（分两批，先 4 支重的场景探针）：

## [44] 🤖 助手 · 2026-11-14 23:40:20

4 支场景探针全绿。剩 6 支轻探针 + 2 支场景：

## [45] 🤖 助手 · 2026-11-14 23:40:37

13 项全绿。给改动清单前抓一下改后精确行号：

## [46] 🤖 助手 · 2026-11-14 23:40:54

# 返工交付报告

## 结论

门面解耦完成：**两个执行器（npc_brain / monster_brain）里 Kernel/DataMgr/QuestMgr/ClockMgr 直接调用清零**（grep 验证），全部走门面 Callable。`--script res://tests/_ai_lod_probe.gd` 编译通过（不再报 Identifier not found）且 28/28 全绿，**13 项测试全绿**。

## 改动清单

| 文件 | 位置 | 内容 |
|---|---|---|
| npc_world.gd | :27 / :29 | 新增 `talk`（payload→void，视图灌 dispatch）+ `gold`（→int） |
| monster_world.gd | :32 | 新增 `gold`（→int） |
| npc_brain.gd | :604-608 | `Kernel.events.dispatch` → `_world.talk.call({...})`，带 `is_valid()` 守卫；没接时静默跳过（talk_fired 已置位防重发刷屏） |
| npc_brain.gd | :422-426 | `_npc_gold` → `_world.gold` 门面转发，没接给 0 |
| npc_brain.gd | 删除 :432-466 | `_build_item_counts` / `_build_quest_states` 两个 DataMgr/QuestMgr 直调函数**从执行器删除** |
| monster_brain.gd | :815-818 | `_world_gold` → `_world.gold` 门面转发，没接给 0 |
| world_view.gd | :2315-2325 | `_setup_npc_brain` 补灌 `talk`/`gold` 闭包（Kernel/DataMgr 调用落在这里，与 items/quests 同款风格） |
| world_view.gd | :2843-2849 | `_setup_monster_ai` 补灌 `gold` 闭包 |
| world_view.gd | :2663-2694 | `_build_item_counts`/`_build_quest_states` 由薄转发改为**真实现**（构建逻辑搬回视图），函数名与 :983-984 的每秒刷新调用点零变化 |
| tests/_ai_lod_probe.gd | 改写 | 改回 SceneTree 形态走 `--script` 验收；`_ai_lod_probe.tscn` 已删（避免双形态漂移） |
| 备份 ×5 | — | 五个 .gd 均有 `.bak_lodfix_2026-11-14` |

## 一处对清单的有意偏离（说明理由）

清单第 2 条的字面做法「`_build_item_counts` 改复用 `_world.items`、函数体瘦成门面转发」会形成**缓存自喂死循环**：这两个函数是 world_view 每秒刷 `_ai_items_cache`/`_ai_quests_cache` 的生产者（world_view:983-984），门面 items/quests 返回的正是这两份缓存。所以改为把构建逻辑随 DataMgr/QuestMgr 调用一起搬回视图侧（视图是 Node，允许 autoload），执行器侧函数删除、视图侧函数名不变、调用方零改动——门面原则达成且功能不变。

## 探针数字（本轮全部实跑）

| 测试 | 结果 |
|---|---|
| _ai_lod_probe（--script，编译+28 断言） | **28 pass / 0 fail** |
| _npc_daily_probe | 17/17 |
| _monster_ai_probe | 31/31 |
| _monster_world_probe | 8/8 |
| _ai_world_window_probe | 3/3 |
| test_ai_editor | 186/186 |
| _ai_graphs_probe | 26/26 |
| _emotion_probe | 14/14 |
| _emotion_event_probe | 43/43 |
| _memory_probe | 24/24 |
| _ai_vocab_probe | 38/38 |
| _battle_item_probe | 53/53 |
| grid | 135/135 |

## 备注

- AIMgr 按清单口径保留（class_name 静态类，--script 编译期可解析，非 autoload）。
- `--script` 模式下探针的假世界不灌 `talk`/`gold` → is_valid 走守卫分支（跳过发布 / 金币 0），与旧行为（模块没装）等价，已被 LOD 探针 28 项覆盖。
- 编辑器需重新加载项目后才吃到新脚本；镜像 `Temp\XunHuanGD_lod` 已同步至本轮终态，可直接复扫。

