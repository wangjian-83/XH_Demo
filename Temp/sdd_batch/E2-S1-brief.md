# 任务书 E2-S1：WorldSim 骨架/状态文档/codec（纯新增，不接线）

## 依据
先 Read `Temp/sdd_batch/E2-plan.md` 的 §3（接口/状态文档/命令/事件/端口/确定性）与 §S1。再 Read E1 实物：`Assets/Scripts/Core/authority/world_authority.gd`、`authority_model_define.gd`（以实物常量名为准）。

## 目标
照 GridBattle 的 scene-free 形状建 WorldSim 骨架。本轮只立骨架+最小状态（时钟/主角格）+RNG 流+codec+错误码，不搬任何现有逻辑、不接视图。

## 你独占的文件（全新建）
- `Assets/Scripts/Adventure/sim/world_sim.gd`
- `Assets/Scripts/Adventure/sim/world_sim_model_define.gd`
- `Assets/Scripts/Adventure/sim/world_sim_codec.gd`
- `tests/sim/_netE_world_sim_probe.gd` + `.tscn`
- `tests/sim/_netE_world_codec_probe.gd` + `.tscn`
禁碰：world_view/fog/clock/B4 全部/E1 文件/kernel/topics/boot/save_store/net/social/battle。

## 规格
world_sim.gd：`extends "res://Assets/Scripts/Core/authority/world_authority.gd"`（路径 extends，避全局类缓存）。实现：
- `setup(config, ports)`、`load_checkpoint(state)->bool`、`apply_command(cmd)->Dictionary`、`tick(dt)->Array`、`get_state()->Dictionary`、`get_frame()->Dictionary`、`snapshot()->Dictionary`、`authority_mode()`。
- 状态文档按 plan §3.2 骨架（v/run/config/map/clock/hero/party/objects/npcs/monsters/fog/resources/weather/disasters/world_events/encounter/flags/rng），本轮填充 clock+hero 最小可运行状态，其余键留空结构。
- 命令错误码固定（plan §3.3）：bad_command/not_loaded/out_of_range/blocked/no_path/no_target/busy/battle_busy/stale_rev/not_owner。本轮实现 move/hero_step/hero_teleport/snapshot/load_checkpoint 的最小语义（hero 格校验+落账），其余返回 bad_command 或 not_implemented 但错误码规范。
- RNG 流：map/ai/events/disaster 四个 RandomNumberGenerator，seed 由 run seed 派生；tick/命令不得用全局 randi()/randf()。
- **scene-free 守卫**：源码不得出现 Kernel./DataMgr./QuestMgr./AIMgr./ClockMgr./UIMgr./PoolMgr./Input./OS./get_tree()/Node/add_child。ports 注入（plan §3.5）。
world_sim_model_define.gd：WCMD_* 命令常量 + 事件常量 + 状态键 + 错误码（复用 E1 基础常量不抢名）。
world_sim_codec.gd：to_wire/from_wire（Vector2i→[x,y]、格键字典→"x,y"、fog 位图 base64、RNG state），往返无损。

## 验收探针（写好不跑）
- sim 探针：32×32 假 map+假 ports+固定 seed；get_state 结构齐全；命令错误码；move/hero_step/teleport 落账；tick 事件形状；**同 seed 同命令日志两次运行 get_state 哈希相同**；静态禁词 grep 守卫。
- codec 探针：to_wire/from_wire 往返（Vector2i/fog 位图/RNG state/嵌套字典）相等。
结尾 RESULT+quit。

## 硬约束
禁 git；禁跑 Godot/headless/编辑器；只改独占文件；Tab 缩进；不派子 agent。

## 报告
写 `Temp/sdd_batch/E2-S1-report.md`。最终消息只回状态+一句话+疑虑。