# E2-S5a 报告：怪物 AI 所有权（主会话自做）

## 结果
WorldSim 持有并驱动 MonsterBrain / MonsterScheduler；视图只注入门面（MonsterWorld）与只读别名。行为与现状一致，未复制实现。

## 改动
- `sim/world_sim.gd`：新增 S5a 段（`setup_monster_ai` / `tick_monster_ai` / `sync_monster_brains` / `drop_monster_brain` / `dispose_monster_ai` / `monster_brains()` / `monster_scheduler()`；uid 前缀用 run_id；活跃窗同步原视图口径搬入 sim，hero 格 Array→Vector2i 转换）。
- `world_view.gd`：
  - `_setup_monster_ai`：仍构建门面 Callable，末尾把门面+settings+AIMgr 注入 sim；视图 `_monster_brains/_monster_scheduler/_monster_world` 改为 sim 同引用别名（兼容旧探针）。
  - `_tick_monster_ai`：模态/战斗门卫后 `_sim.tick_monster_ai(delta)`。
  - `_sync_monster_brains` / `_drop_monster_brain`：委托 sim。
  - 拆卸段：`_sim.dispose_monster_ai()`。
- `tests/_monster_encounter_probe.gd`：冻结挂钩同时压 sim 的 `_monster_ai_timer`（所有权迁移后的测试适配）。

## 验收（主会话实跑）
- `_monster_world_probe` 8/0
- `_ai_world_window_probe` 5/0
- `_walk_cost_probe` 通过
- `_monster_encounter_probe` 13/0（修探针冻结挂钩后）
- `tests/world.tscn` 53/2（仅两条既有流式旧断言）
- `sim/_netE_world_hero_probe` 126/126

## 已知差异 / 边界
1. 门面仍由视图构建（Callable 指回视图，逻辑再走 sim 的 store/grid/clock）；后续 S8/服务器阶段再内指向 sim 或远程。
2. 执行器的 AIMgr 走注入 service（一期=AIMgr.Instance）；情绪调制仍是 brain 内部直调 AIMgr（brain 非 sim 源，禁词守卫不涉及）。
3. 未新增专属探针，复用既有怪物三支 + world + hero 作为闸门。
4. 未实机验证（走查见 E2-plan §S5：巡逻/追击/顶怪/NPC/对话暂停/日切补刷）。
