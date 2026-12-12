# 任务书 E2-S3：雾/时钟/世界事件排班 所有权夺权

## 依据
Read `Temp/sdd_batch/E2-plan.md` §0/§S3/§4/§5.4。Read 实物：world_view.gd（函数名为锚）、fog_minimap_layer.gd、clock_service.gd、world_event_runtime.gd、sim/world_sim.gd、sim/world_sim_model_define.gd、run_snapshot.gd（只读，B4 保护）。

## 目标
`fog._explored`、clock 时间状态、world_event_runtime 排班 归 WorldSim；视图只订阅事件/读状态。行为与现状一致，不复制实现。

## 你独占的文件
- sim/world_sim.gd、sim/world_sim_model_define.gd（扩展：fog 状态+揭示规则、clock 状态推进、world_events 排班；发 fog_revealed/clock_*/weather_changed/disaster_started 等事件）
- world_view.gd（_process 1Hz 逻辑拍改 _sim.tick；_setup_world_events/_tick_world_events/pick_disaster_cell/_reveal_*/_on_clock_day_changed 补刷半 移 sim；视图留表现）
- fog_minimap_layer.gd（_explored 改 sim 状态只读副本+apply_explored；**export_explored/import_explored 保留且转接 sim**，B4 依赖）
- clock_service.gd（sim 拥有时间状态；ClockMgr 退显示壳；**export_state/import_state 保留转接 sim**，B4 依赖）
- world_event_runtime.gd（去 Node/Kernel.jobs/perf 改 RefCounted；pick_weather/pick_disaster/trigger_disaster 端口化）
- 新探针 tests/sim/_netE_world_fogclock_probe.gd + .tscn
禁碰：B4 保护区（run_snapshot.gd/_load_world 快照块/_capture_snapshot/快照Timer/_exit_tree 写盘/_on_back 清快照）；E1/kernel/topics/boot/save_store/net/social/battle/interaction/monster_brain/npc_brain/disaster_layer（灾状态归 S7）/tests/world.gd。

## 关键不变式
1. B4 的 fog export/import、clock export/import API 不变（值来源换 sim），_netB_run_snapshot_probe 必须仍 52/52。
2. 同 seed 跑 100 游戏小时排班序列相等；雾揭示集合逐格相等；时钟暂停/战斗暂停语义不变。
3. 视图不再写 _explored/clock 状态；单一写入口 sim。
4. 确定性：排班/天气/灾落点用 sim RNG（seed 随 run），不用全局 randi/randf。

## 验收
- 新探针：fog 揭示/位图往返、clock 推进/暂停/日切、排班同 seed 相等、sim 禁词。
- 回归（主会话跑）：world.tscn 53/2；_netB_run_snapshot_probe 52/52。
- 实机走查清单写报告（走图揭雾/小地图大图/世界事件文本/日切补刷/同局下线再进雾与时间原样）。

## 硬约束
禁 git（.bak_s3 副本回退）；禁跑 Godot/headless/编辑器；只改独占文件；B4 块不动只旁加；Tab；不派子 agent。收敛：限定排查深度，必须产出修改，不无限只读。

## 报告
写 Temp/sdd_batch/E2-S3-report.md。最终消息只回状态+一句话+疑虑。