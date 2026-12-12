# 任务书 E2-S6：交互结算 所有权夺权

## 依据
Read `Temp/sdd_batch/E2-plan.md` §0/§S6/§4/§5.4。Read 实物：world_view.gd（函数名为锚）、interaction_service.gd、interactions/*_provider.gd、sim/world_sim.gd、sim/world_sim_model_define.gd、run_snapshot.gd（只读 B4 保护）。S2–S5 已结案。

## 目标
交互网关/范围/待办/结算/计时归 WorldSim；view 只发命令、放读条、显示结果。行为与现状一致，不复制实现。

## 你独占的文件
- sim/world_sim.gd、sim/world_sim_model_define.gd（interact/dig/gather_cancel/dialogue/emotion 命令；effect 半：删物件/发奖/请求；interaction_timed_begin/end 事件）
- world_view.gd（_start_gather_loading/_cancel_gather_on_move/_dig_ground/input_interact/点击交互路径 改委托 sim；读条/提示/面板留 view）
- interaction_service.gd（网关/范围/待办/结算/计时进 sim；rebuild_cover/_art_of/_point_info 留 view 作为几何输入）
- interactions/*_provider.gd（chest/gather/dig/enter/forest_tree/npc_talk 的 effect 半进 sim；notify/读条/面板留 view）
- 新探针 tests/sim/_netE_world_interaction_probe.gd + .tscn
禁碰：B4 保护区；fog/clock export/import；E1/kernel/topics/boot/save_store/net/social/battle/monster_brain/npc_brain/disaster_layer/tests/world.gd。

## 关键不变式
1. 发奖走 ports.inventory（一期本地适配器转 DataMgr），sim 不直接扣背包。
2. 删物件仍经 store 信号触发视图 dirty（B4 快照不变）。
3. 范围边界（白圈/黄圈/门格）、计时完成/取消、对话请求与现状一致。
4. 编译干净：字典取值显式类型；只用真实成员；括号配平；RefCounted 不赋 Node。

## 验收
- 新探针：宝箱/采集/挖矿/开门奖励与删件结果；范围边界；计时完成/取消；NPC 对话请求；sim 禁词；view 无直接 remove_object/grant_rewards 守卫。
- 回归（主会话跑）：world 53/2；B4 52；ownership 120；fogclock 79；hero 126。
- 实机走查清单写报告（采树/矿/石、开箱、进门、NPC对话、挖掘、移动打断采集、B4 恢复已开箱/已采）。

## 硬约束
禁 git（.bak_s6 回退）；禁跑 Godot/headless/编辑器；只改独占文件；B4 块不动只旁加；Tab；不派子 agent。收敛。

## 报告
写 Temp/sdd_batch/E2-S6-report.md。最终消息只回状态+一句话+疑虑。