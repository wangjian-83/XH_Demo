# 任务书 E2-S4：主角/队伍逻辑格 + 寻路命令 所有权夺权

## 依据
Read `Temp/sdd_batch/E2-plan.md` §0/§S4/§4/§5.4。Read 实物：world_view.gd（函数名为锚）、sim/world_sim.gd、sim/world_sim_model_define.gd、world_logic.gd、run_snapshot.gd（只读 B4 保护）。S2/S3 已结案，sim 已持有 store/grid/fog/clock/排班。

## 目标
`hero.cell / party.members / pending_encounter / move_range` 归 WorldSim；视图控制器（ClickControl/HeroController/Locomotion）只做表现，每踏一格发 hero_step，sim 回 hero_moved；点怪意图由 sim 保存并在 hero_path_finished 结算。行为与现状一致，不复制实现。

## 你独占的文件
- sim/world_sim.gd、sim/world_sim_model_define.gd（hero/party 状态+move/hero_step/hero_settle/hero_teleport/control_switch/member_ai/query_move_range/query_path 命令；发 hero_moved/hero_path_started/finished/blocked 事件）
- world_view.gd（move_hero_to/_monster_cell_approach/_try_bump_monster/_request_hero_move/_tick_path_job/_finish_path_job/_cancel_path_job/_on_hero_step/_on_hero_move_finished/_teleport_hero/_switch_control_to/_assign_member_cells/_compute_move_range/_on_member_ai_changed 改委托 sim；_hero_cell/_member_cells 降为 sim 事件驱动只读缓存，删所有视图直写）
- 新探针 tests/sim/_netE_world_hero_probe.gd + .tscn
禁碰：B4 保护区（run_snapshot.gd/_load_world 快照块/_capture_snapshot/快照Timer/_exit_tree 写盘/_on_back 清快照）；fog/clock 的 export/import（S3 已转 sim，保持）；E1/kernel/topics/boot/save_store/net/social/battle/interaction/monster_brain/npc_brain/disaster_layer/tests/world.gd。

## 关键不变式
1. B4 恢复英雄格：先 sim.load_checkpoint/apply_command 设 hero，再视图从 sim 读；B4 块本身不改。
2. 视图不再直接写 _hero_cell/_member_cells（只读缓存）；单一写入口 sim。
3. 同 seed 200 组随机起终点路径与旧 WorldLogic 相等；点怪接近格/顶怪判定不变；A 范围 cells/edges 不变；重复 hero_step 幂等。
4. _path_window 保留为本地命令参数（远程模式 sim 用固定窗口，S8）。
5. 编译干净：字典取值加显式类型（避免 := 推断失败）；只用 WorldLogic/ClockLogic 真实存在的成员（先 grep 核对，不臆造常量）；括号配平。

## 验收
- 新探针：路径相等/点怪/A范围/hero_step 幂等/control_switch/member_ai/sim 禁词/视图无直写守卫。
- 回归（主会话跑）：world 53/2；B4 52/52；S2 ownership 120；S3 fogclock 79。
- 实机走查清单写报告（点地走/半格改道/点怪开战/直走顶怪/A范围/切队//m/B4恢复英雄格）。

## 硬约束
禁 git（.bak_s4 回退）；禁跑 Godot/headless/编辑器；只改独占文件；B4 块不动只旁加；Tab；不派子 agent。收敛：限定排查深度，必须产出修改。

## 报告
写 Temp/sdd_batch/E2-S4-report.md。最终消息只回状态+一句话+疑虑。