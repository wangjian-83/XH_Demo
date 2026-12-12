# E2-S1 报告：WorldSim 骨架/状态文档/codec

状态：DONE（7 个文件全新建；探针已写好，未运行 —— 按任务书由主会话统一跑）

## 改动文件（全部新建，未改任何既有文件）

1. `Assets/Scripts/Adventure/sim/world_sim_model_define.gd`（`class_name WorldSimModel`）
   - `WCMD_*`：hero_step / hero_settle / hero_teleport / control_switch / member_ai / dig /
     gather_cancel / dialogue / emotion / spawn / despawn / trigger_disaster / set_weather /
     battle_finished / query_move_range / query_path / snapshot / load_checkpoint。
   - `WEVT_*`：plan §3.4 全部事件（object_moved、footprint_changed、hero_*、monster_step、
     npc_step、fog_revealed、interaction_*、battle_request、monster_died、npc_talk、emotion、
     resource_gathered、world_event_text、clock_*、weather_changed、disaster_*、respawned、notice）。
   - `WKEY_*`：v/run/config/map/party/npcs/monsters/resources/weather/disasters/world_events/
     encounter/flags/rng；hero/objects/clock/fog 复用 E1 `Protocol.STATE_*`，不抢名。
   - 错误码：plan §3.3 十个固定值 + `not_implemented`（仅"kind 已知、本轮未实现"）；
     `ERROR_CODE` 数字表 + `code_of()`；`known_cmd_kinds()/is_known_cmd()` 区分
     bad_command 与 not_implemented。
   - RNG 流名 map/ai/events/disaster + 固定派生偏移 `RNG_SEED_OFFSETS`。

2. `Assets/Scripts/Adventure/sim/world_sim.gd`（`class_name WorldSim`，
   `extends "res://Assets/Scripts/Core/authority/world_authority.gd"` 路径继承，复用 E1 的
   `events_out/state_changed` 信号与 `Protocol` 常量）
   - `setup(config, ports)`：装配 run 元信息、规则值（hero_speed_px / reveal_every /
     npc_walk_scale / monster_battle_rounds / tuning / ai_settings / day_minutes / night_minutes）
     与假 map（w/h/tiles/starts/objects/solid）；端口只存引用，S1 仅用 `rng_seeds`
     （非 0 才覆盖 run seed 派生，探针传空表）。
   - `load_checkpoint(state) -> bool`：v=1 + 五个核心键校验，失败不动现状态；成功则
     深拷贝、补骨架缺键、重建占位封格、按 `rng.*` 恢复四条流（缺键回 run seed 派生）。
   - `apply_command(cmd) -> Dictionary`：统一返回 `{ok, error, code, data, rev}`；
     可选 `base_rev` 与 `flags.grid_rev` 不等 → stale_rev；battle_active 时移动命令 →
     battle_busy；`hero_id` 非控制英雄 → not_owner。
   - 本轮落账语义：`move` 校验目标格并写 `hero.path`（S1 占位直线路径，先 x 后 y，不含起点；
     正式寻路归 S4），`hero_step` 落 `hero.cell` 并清路径（重复同格幂等、rev 不变），
     `hero_teleport` 落格；三者成功各 `grid_rev + 1` 并发一次 `state_changed{keys:["hero"]}`。
     `snapshot` 命令返回 `{state}`；`load_checkpoint` 命令转方法。其余已知 kind →
     not_implemented，未知 kind → bad_command。
   - `tick(dt) -> Array`：running 且非 battle_paused 时推进 clock，跨日夜发
     clock_day_changed、分钟桶变化发 clock_minute_changed；每拍 `events_out` 一次（含空数组，
     按 plan §3.1 字面）。
   - `get_state()`：深拷贝 + 实时 RNG state；`get_frame()`：rev/clock/hero 轻量只读；
     `snapshot()` = `get_state()`（S1 同体，S8 再拆静态地图/动态子集）；
     `authority_mode()` 读 run.authority（经 `Protocol.mode_from_flags`）。
   - scene-free：无全局管理器、无场景树、无输入/系统接口、无全局随机；注释与代码均不含
     探针禁词。

3. `Assets/Scripts/Adventure/sim/world_sim_codec.gd`（`class_name WorldSimCodec`）
   - `cell_to_wire/cell_from_wire`（Vector2i、[x,y]、{x,y}、"x,y" 四种来源，失败回
     `INVALID_CELL`）；`cell_to_key/key_to_cell`。
   - `cells_to_wire/cells_from_wire`：Vector2i 键 ↔ "x,y" 字符串键，非格键保留。
   - `to_wire/from_wire`：递归；Vector2i 值 → [x,y]，Vector2i 键 → "x,y"；
     `from_wire` 把格键字符串与"恰好两个整数的数组"还原 Vector2i（协议约定：世界状态里
     这种数组只表示格），其余类型原样。
   - `fog_pack/fog_unpack`：行优先 1 bit/格 + base64，格式与 B4 `RunSnapshot.pack_fog`
     逐字节一致（探针交叉比对）；`fog_state_to_wire/fog_state_from_wire` 处理
     `{w,h,bits}` 子文档。
   - `rng_to_wire/rng_from_wire`：state 数字归一（数字保 int、非数字回 0），其余键保留。

4. `tests/sim/_netE_world_sim_probe.gd` + `.tscn`（根 Node，deferred 运行）
   - 静态禁词守卫：扫三个 sim 源码，禁 `Kernel./DataMgr./QuestMgr./AIMgr./ClockMgr./
     UIMgr./PoolMgr./Input./OS./get_tree()/Node/add_child/randi(/randf(/randomize(`。
   - 未装配形状（not_loaded/空状态/空 tick）；状态文档 18 键齐全 + clock/hero 初值 +
     四条 RNG state 为 int 且互异 + get_state 深拷贝 + 缺 hero_cell 时用 map.starts。
   - get_frame 只读、snapshot = get_state。
   - 错误码：未知/空命令、dig/interact 未实现、缺 cell/字符串 cell、负格/越界、封格、
     not_owner、stale_rev、battle_busy；失败一律不改状态、不发 state_changed。
   - move/hero_step/hero_teleport 落账：路径首尾/步数、rev 递增、hero.cell 不动/落格、
     重复 hero_step 幂等、失败不改状态。
   - checkpoint：往返整份相等、hero/grid_rev/RNG 恢复、空/错版本/缺键拒绝且不改现状、
     snapshot 命令、load_checkpoint 命令通道。
   - tick：61 秒分钟事件、日切回卷、事件形状、battle_paused / running=false 停表、
     每拍 events_out 一次。
   - 确定性：同 seed 同命令日志两次运行 `get_state` SHA256 相同、状态逐项相等、事件轨迹
     相同；换 seed 哈希不同。
   - 结尾 `[NETE_WORLD_SIM] RESULT pass=%d fail=%d` + `quit(非 0 失败)`。
   - 断言：全绿时 131 条（按探针内循环次数静态折算，以运行输出为准）。

5. `tests/sim/_netE_world_codec_probe.gd` + `.tscn`
   - 单格四来源/非法哨兵/负格键；格键字典往返与非格键保留。
   - 嵌套文档（Vector2i 值、格键字典、嵌套 path、RNG int、base64、普通数组）往返逐项相等；
     输出无 Vector2i 残留；wire/from_wire 幂等；两整数数组按协议还原成格。
   - 迷雾位图：与 B4 pack_fog 同串、四角/越界/空集/截断、32×32=128 字节、JSON 往返。
   - fog 子文档往返；RNG state 大整数（含 INT64_MAX）/负数/浮点/非法值归一。
   - 结尾 `[NETE_WORLD_CODEC] RESULT pass=%d fail=%d` + `quit`。
   - 断言：全绿时 49 条（同上口径）。

## 运行命令（主会话统一跑）

```
Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/sim/_netE_world_sim_probe.tscn
Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/sim/_netE_world_codec_probe.tscn
```

## 自验（未运行引擎，仅静态核对）

- 缩进：五个 `.gd` 无行首空格，全 Tab；LF 换行。
- 禁词：shell grep 三个 sim 源码，14 个禁词零命中；探针运行时再做一次。
- 括号：五个文件 `[] () {}` 计数配平（探针字符串里的 `randi(` 等三处开括号已计入）。
- 引用：全部用路径 `preload` / 路径 `extends`，不依赖 `.godot/global_script_class_cache.cfg`
  里尚未刷新的新 `class_name`（与 E1 同策略）。
- 边界：`world_view/fog/clock/B4/E1/kernel/topics/boot/save_store/net/social/battle`
  零改动；未接任何视图/服务，未搬任何现有逻辑。

## 未做 / 边界

- 不接线、不搬逻辑：物件/网格/雾/天灾/NPC/怪物/交互仍归原代码；WorldSim 只持有自己的 `_state`。
- `map.solid` 是 S1 占位封格集（真网格所有权归 S2）；`move` 的路径是直线占位（归 S4）。
- `snapshot()` 与 `get_state()` 同体（含地图），B4 4MB/16MB 上限的静态/动态拆分归 S8。
- 新目录尚无 `.gd.uid`（本批禁跑引擎，Godot 首次导入自行生成，与 E1/A6 同状况）。
- 端口 `content/inventory/quests/ai/perf` 只保存不调用（后续小节接线）。

## 疑虑

1. **两整数数组 → Vector2i 的协议约定**：`from_wire` 按 plan §3.2「格值一律 [x,y]」把所有
   恰好两个整数的数组还原为格。若将来世界状态出现"恰好两整数的非格数组"会被误还原；
   已写进 codec 注释，若需要可改为显式标签或按 schema 解码。
2. **RNG state 的 int64 精度**：四条流 state 超过 2^53，B4 `world_cache` 走 JSON（读回是
   double）会丢精度。S1 只做内存往返；正式落盘前（S8/B4 v2）需改用字符串/字节或单独编码，
   否则同档恢复的 RNG 流会漂移。
3. **tick 空拍也发 events_out**：按 plan §3.1「同时 events_out 一次」的字面实现（空数组也发）。
   接线时如认为空拍不该发，需要主会话定调改一行。
4. **端口 rng_seeds 覆盖**：非 0 值会覆盖 run seed 派生的流种子（探针传空表，不影响确定性）。
   若希望"只认 run seed"，接线时把该分支去掉即可。


## 返工 round 1（2026-11-19）

- **问题**：主会话实跑 codec 探针 48 过 1 败（FAIL 空集 pack 空串）。B4 `RunSnapshot.pack_fog`
  已修为"没有任何有效格返回空字符串（不产全零位图）"，WorldSim codec 仍返回全零位图 base64。
- **修复**：只改 `Assets/Scripts/Adventure/sim/world_sim_codec.gd` 的 `fog_pack`——按有效格计数，
  `marked == 0` 时返回 `""`；非空路径的字节写入/遍历顺序/base64 编码不变，仍与 B4 非空输出
  逐字节一致；`fog_unpack("")` 仍返回 `{}`，探针"空串 unpack 为 {}"不受影响。
- **未改**：探针、sim 主脚本、model define、B4/E1 及全部禁碰文件零改动；未跑引擎、未用 git。
- **预期**：codec 探针 49/49；sim 探针不受影响（其空集断言本就在等空串）。

