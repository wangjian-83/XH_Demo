# 任务书 E2-S5a：怪物 AI 所有权（只做怪物，NPC 留 S5b）

## 效率硬规则（违反即返工）
1. **禁止通读 world_view.gd（5818 行）**：只准 Read 下列指定区间：3249-3445、4110-4170、5780-5800、以及装载段 820-900（看一眼 _sim 接线）。其余靠函数名 grep 定位。
2. 禁止 diff 备份；开工前拍一次 `.bak_s5a` 即可，不参与排查。
3. 总工具调用预算 ≤60 次；**前 20 次内必须开始 Edit**。先改小文件（monster_brain/monster_world/sim），最后改 view 指定区间。
4. 代码写完只做静态核对（括号/类型/真实成员），不跑引擎。

## 目标
怪物 AI 的格决策/落账归 WorldSim；view 用 `monster_step` 事件做 token 插值与翻面。**NPC 一律不动**（npc_brain/npc_world/world_view 的 NPC 段留给 S5b）。行为与现状一致，不复制实现。

## 文件与锚点
- `monster_brain.gd`（995 行，可全读）：删 `_token/_pos/_face_token` 直连；`_advance_step` 拆成"到点提交格 + 发 step 事件"；RNG 按 (run_seed,uid) 派生，不用 randomize。
- `monster_world.gd`（44 行）：删视图端口 token_at/alpha_at/object_children/draws_in_front。
- `monster_scheduler.gd`（83 行）：CPU 预算只降载，不影响决策结果；sim 模式固定顺序。
- `sim/world_sim.gd`（2453 行）：新增 monsters 状态 + AI tick + `monster_step` 事件；AOI 活跃窗口径不变（只跑英雄身边）。
- `sim/world_sim_model_define.gd`：补事件/命令常量。
- `world_view.gd` **只改这些函数**：`_setup_monster_ai`(3249)、`_tick_monster_ai`(3319)、`_sync_monster_brains`(3347)、`_drop_monster_brain`(3384)、`_monster_cell_free`(3392)、`_move_monster`(3419) 改委托 sim；`_monster_at`(4119)、`_try_bump_monster`(4128)、`_request_monster_battle`(4141) 保留调用形状但判据来自 sim；`_on_monster_died`(5791)、`_on_clock_day_changed`(5783) 补刷半进 sim。
- 新探针 `tests/sim/_netE_world_monster_probe.gd` + `.tscn`。

## 不变式
1. 怪物 alive/cell 仍在 store（B4 快照不变）；恢复后 sim 重建 brain（AI 计时/RNG 不存属已知差异，S8 v2）。
2. 同 seed 10 分钟怪物格轨迹哈希相等；调度顺序固定；view 不再推进 AI 格（只推 token）。
3. B4 保护区、fog/clock export/import、NPC 段全部不动。

## 验收（主会话跑）
- 新探针：同 seed 轨迹/调度顺序/step 事件/sim 禁词/view 无 AI 格直写守卫。
- 回归：world 53/2；hero 126（其余结案时一次跑）。

## 硬约束
禁 git（.bak_s5a）；禁跑 Godot/headless/编辑器；只改本单文件；不碰 NPC/E1/kernel/topics/boot/save_store/net/social/battle/interaction/disaster_layer/tests/world.gd；Tab；不派子 agent。

## 报告
写 Temp/sdd_batch/E2-S5a-report.md。最终消息只回状态+一句话+疑虑。