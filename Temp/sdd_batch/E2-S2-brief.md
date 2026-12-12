# 任务书 E2-S2：物件/刷怪/账本/行走网格 所有权夺权（第一节动 world_view）

## 依据
先 Read `Temp/sdd_batch/E2-plan.md` §0(总策略)/§S2/§4(与B4冲突规则)/§5.4(验收)。再 Read 实物：`world_view.gd`（B4 已合并，行号漂移，**以函数名为锚重新定位**）、`world_object_store.gd`、`world_spawner.gd`、`world_monster_ledger.gd`、`world_logic.gd`、`sim/world_sim.gd`、`sim/world_sim_model_define.gd`、`run_snapshot.gd`。

## 目标
把 `WorldStore/WorldSpawner/WorldMonsterLedger/AStarGrid2D/map` 的**唯一所有权**交给 WorldSim；world_view 对应代码改为委托/订阅 sim 事件。行为与现状完全一致（先影子比对零差异再夺权）。**不复制实现**（sim 接管后视图删掉对应逻辑）。

## 你独占的文件
- `Assets/Scripts/Adventure/sim/world_sim.gd`（扩展：持有 store/spawner/ledger/grid；物件增删挪/封格/寻路网格 API；发 object_added/removed/moved/footprint_changed 事件）
- `Assets/Scripts/Adventure/sim/world_sim_model_define.gd`（如需补常量）
- `Assets/Scripts/Adventure/world_view.gd`（只改 S2 范围：_load_world 建仓库/网格/账本改 sim 内建；_on_store_* 的 sim 半移走、视图留流式/鸟/交互覆盖；_build_grid_staged/_release_interact_passages 改调 sim；spawn_object/despawn_object 转发；_connect_object_store 改订阅 sim 事件）
- 新探针 `tests/sim/_netE_world_ownership_probe.gd` + `.tscn`
禁碰：B4 保护区（run_snapshot.gd 整文件、_load_world 顶部快照读取块、_capture_snapshot、快照Timer、_exit_tree 写盘分支、_on_back 清快照）；fog/clock/E1/kernel/topics/boot/save_store/net/social/battle/interaction/monster_brain/npc_brain/disaster（那些归 S3+）。

## 关键不变式
1. `_object_store` 保持**同一引用**（sim.store() 返回它），B4 的 `_object_store.all()` 零改动。
2. 视图不再直接 `_grid.set_point_solid`/直接写 store；物件增删只经 sim。
3. 同 seed 网格 solid 集合哈希与旧实现相等；spawn/despawn/move 语义不变；ledger 记死/日切补刷不变；物件事件顺序不变。
4. 每节先影子（sim 镜像+比对）零差异才切单一写入口；过渡期同字段只一个写者。

## 验收
- 新探针：同 seed 网格 solid 哈希相等；spawn/despawn/move/footprint 语义+事件顺序；ledger 记死/补刷；sim 无禁词。
- 回归（主会话跑，你写好不跑）：`tests/world.tscn` 应仍 53/2（既有两条旧断言，不新增）；`_netB_run_snapshot_probe` 52/52。
- 实机走查清单写进报告（进图→采树→开箱→小地图/层序；B4 恢复后物件一致）。

## 硬约束
禁 git；禁跑 Godot/headless/编辑器；只改独占文件；B4 块不动只旁边加调用；Tab 缩进；不派子 agent。每节开工前给 world_view 留 `.bak_s2`（用文件副本，不用 git）。

## 报告
写 `Temp/sdd_batch/E2-S2-report.md`：改动+影子比对结果+探针清单+已知差异+疑虑。最终消息只回状态+一句话+疑虑。