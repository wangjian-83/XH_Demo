# 任务书 E2-S7：天灾 所有权夺权

## 依据
Read `Temp/sdd_batch/E2-plan.md` §0/§S7/§4/§5.4。Read 实物：disaster_layer.gd、world_view.gd（函数名为锚）、weather_layer.gd（仅落雷相关）、sim/world_sim.gd、sim/world_sim_model_define.gd、run_snapshot.gd（只读 B4 保护）。S2–S6 已结案。

## 目标
灾种决策/地表变化/封格/焦土/台风卷物落地/雷击定身归 WorldSim；view 播画面。行为与现状一致，不复制实现。

## 你独占的文件
- sim/world_sim.gd、sim/world_sim_model_define.gd（disasters 状态+触发/到期/卷物/落点/定身；disaster_started/ended、lightning_at、unit_stunned 事件）
- world_view.gd（_trigger_disaster_at/_apply_lightning_stun/_start_hero_stun/_end_hero_stun/_expire_disasters/_on_weather_lightning_strike 改委托 sim；画面留 view）
- disaster_layer.gd（trigger_disaster_at/_disaster_blob/_disaster_thunder/_disaster_scar/_quake_lane/_clear_lane/_darken_objects/_disaster_typhoon/expire_disasters/_end_typhoon 的状态半进 sim；token/风柱/闪电画面留 view）
- weather_layer.gd（仅：落雷"摇中/落点"判定移 sim，view 只播闪电；其余天气画面不动）
- 新探针 tests/sim/_netE_world_disaster_probe.gd + .tscn
禁碰：B4 保护区；fog/clock export/import；E1/kernel/topics/boot/save_store/net/social/battle/interaction/monster_brain/npc_brain/tests/world.gd。

## 关键不变式
1. 确定性：灾格/通道/封格/台风卷物集合与落点用 sim RNG（seed 随 run），不用全局 randi()/randf()；同 seed 相等。
2. 落雷焦土可走（只加效果）；地震塌方区/火山岩浆/台风垃圾挡路（用户 11-10 口径）。
3. B4：trees/debris/scorched 改由 sim resources 提供；`_capture_snapshot` 字段名不变，值来源换 sim，值须能恢复。
4. 编译干净：字典取值显式类型；只用真实成员；括号配平；RefCounted 不赋 Node。

## 验收
- 新探针：同 seed 灾格集合/通道/封格/台风卷物与落点相等；定身结束分钟；grid_rev 递增使寻路作废；sim 禁词；view 无 set_point_solid/改 tiles/删树 直写守卫。
- 回归（主会话跑）：world 53/2；B4 52；ownership 120；fogclock 79；hero 126。
- 实机走查清单写报告（调试面板雷击/地震/火山/台风；定身倒计时；小地图/迷雾；B4 恢复焦土/残骸/树）。

## 硬约束
禁 git（.bak_s7 回退）；禁跑 Godot/headless/编辑器；只改独占文件；B4 块不动只旁加；Tab；不派子 agent。收敛。

## 报告
写 Temp/sdd_batch/E2-S7-report.md。最终消息只回状态+一句话+疑虑。