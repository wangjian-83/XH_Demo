# E2-S5b 报告：NPC AI 所有权（主会话自做）

## 结果
NpcBrain 由 WorldSim 持有并驱动；NPC unit（含视图控制器/token）与表现仍归视图。
行为不变：视图的 `_tick_npc_ai/_npc_ai_fallback/_tick_npc_perception/_npc_witness_battle` 只把调用转给 sim；门面 `actor_of_npc` 经别名仍指向同一个脑。

## 改动
- `sim/world_sim.gd`：新增 S5b 段（`setup_npc_ai/npc_brain/tick_npc_ai/npc_ai_fallback/tick_npc_perception/npc_witness_battle/dispose_npc_ai`，预载 npc_brain.gd）。
- `world_view.gd`：`_setup_npc_brain` 末尾把门面+settings 注入 sim 并取回脑别名（sim 为空时走旧路径）；四个转发函数加 sim 分支；拆卸段 `dispose_npc_ai()`。

## 验收（主会话实跑）
- `tests/world.tscn` 53/2（仅两条既有流式旧断言）
- `sim/_netE_world_hero_probe` 126/126
- `_npc_daily_probe` 22/23：唯一失败为“重逢涨幅口径（数据/期望口径）”，非脑所有权；日常行为/移动/感知其余全过
- `_npc_group_probe` 失败项为“NPC 表为空/测试绑定/首节点说话人”，属陈旧测试前提（与脑所有权无关）

## 已知差异 / 边界
1. NPC unit 里带 Control/token，仍属视图；sim 只持有脑并按 unit 字典驱动（不存 Node 引用到状态）。
2. 与 S5a 相同：门面由视图构建；S8/服务器阶段再内指。
3. 未实机走查（散步/生活动作/对话暂停/情绪）。
