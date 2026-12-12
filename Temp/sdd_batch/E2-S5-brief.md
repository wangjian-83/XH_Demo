# 任务书 E2-S5：NPC/怪物 AI 格级权威 所有权夺权

## 依据
Read `Temp/sdd_batch/E2-plan.md` §0/§S5/§4/§5.4。Read 实物：world_view.gd（函数名为锚）、monster_brain.gd、npc_brain.gd、monster_world.gd、npc_world.gd、monster_scheduler.gd、sim/world_sim.gd、sim/world_sim_model_define.gd、run_snapshot.gd（只读 B4 保护）。S2/S3/S4 已结案。

## 目标
sim 跑 monster_scheduler/monster_brain/npc_brain 的**格决策与落账**；view 用 monster_step/npc_step/npc_facing 事件做 token 插值/翻面/遮挡。行为与现状一致，不复制实现。活跃窗(AOI)口径不变（只跑英雄身边怪）。

## 你独占的文件
- sim/world_sim.gd、sim/world_sim_model_define.gd（monsters/npcs 状态+AI tick+monster_step/npc_step/npc_facing/dialogue 暂停事件；monster/npc 命令）
- world_view.gd（_setup_monster_ai/_tick_monster_ai/_sync_monster_brains/_move_monster/_monster_cell_free/_setup_npc_units/_tick_npc_units/_on_dialogue_started/_on_dialogue_ended/_on_emotion_event 改委托 sim；token/遮挡/生活字/气泡留 view）
- monster_brain.gd（删 _token/_pos/_face_token 直连；_advance_step 拆"到点提交格+发 step 事件"）
- npc_brain.gd（同样拆；set_facing 改事件）
- monster_world.gd/npc_world.gd（删视图端口 token_at/alpha_at/object_children/draws_in_front）
- 新探针 tests/sim/_netE_world_ai_probe.gd + .tscn
禁碰：B4 保护区；fog/clock export/import；E1/kernel/topics/boot/save_store/net/social/battle/interaction/disaster_layer/tests/world.gd。

## 关键不变式
1. 怪物 alive/cell 仍在 store（B4 快照不变）；恢复后 sim 重建 brain（AI 计时/RNG 不存属已知差异，S8 v2 补）。
2. 同 seed 10 分钟怪物格轨迹哈希相等；NPC 日常轨迹相等；对话暂停/恢复；调度顺序固定（CPU 预算只降载不影响结果）。
3. 怪物 RNG 按 (run_seed,uid) 派生，不用 randomize()；view 不再推进 AI 格（只推 token）。
4. 编译干净：字典取值显式类型；只用真实成员；括号配平；RefCounted 不赋 Node。

## 验收
- 新探针：同 seed 轨迹/对话暂停/调度顺序/step 事件/sim 禁词/view 无 AI 格直写守卫。
- 回归（主会话跑）：world 53/2；B4 52；ownership 120；fogclock 79；hero 126。
- 实机走查清单写报告（巡逻/追击/顶怪/NPC散步/生活动作/模态暂停/对话暂停/日切补刷/B4恢复怪不瞬移）。

## 硬约束
禁 git（.bak_s5 回退）；禁跑 Godot/headless/编辑器；只改独占文件；B4 块不动只旁加；Tab；不派子 agent。收敛。

## 报告
写 Temp/sdd_batch/E2-S5-report.md。最终消息只回状态+一句话+疑虑。