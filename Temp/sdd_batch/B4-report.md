# B4 报告：地图+跑局进度 本地快照恢复（一期全本地）

## 状态

完成（代码+探针已写好，未运行——按任务书约束，探针由主会话统一跑）。未做任何 git 操作，未运行 Godot/headless/编辑器，未派子 agent。

## 交付文件

| 文件 | 类型 | 内容 |
|---|---|---|
| `Assets/Scripts/Adventure/run_snapshot.gd` | 新建 | `extends RefCounted`：包装 E 路 `world_cache`（save/load/clear/has）+ 迷雾位图 `pack_fog()/unpack_fog()` |
| `Assets/Scripts/Adventure/world_view.gd` | 只加钩子/分支 | 快照读取/恢复、打包、写触发、作废；未重构 |
| `Assets/Scripts/Adventure/fog_minimap_layer.gd` | 加两方法 | `export_explored()` / `import_explored()` |
| `Assets/Scripts/Clock/clock_service.gd` | 加两方法 | `export_state()` / `import_state()` |
| `tests/_netB_run_snapshot_probe.gd` | 新建 | B4 验收探针 |
| `tests/_netB_run_snapshot_probe.tscn` | 新建 | Node 根挂脚本（同 `_netE_world_cache_probe.tscn` 格式） |

## 实现摘要（与规格逐条对应）

### run_snapshot.gd
- 负载：`{v:1, map, hero:[x,y], fog:<base64>, fog_w, fog_h, clock, trees, debris, scorched}`。
- `save(dict)->bool` = `world_cache.write`；`load()->Dictionary` = `world_cache.read` + **嵌套 map 的 tiles/counts 收回 int**（缓存层 `_normalize` 只看顶层，快照的 map 是嵌套的，包装层按同口径补一次；空/损坏 `{}`）；`clear()->bool` = `world_cache.delete`；`has()->bool` = `world_cache.exists`。全部走 `user://world_cache/world.bin`（gzip+AES，E 路原有 16MB/4MB 护栏不变）。
- `pack_fog(explored,w,h)`：行优先 1 bit/格，`Marshalls.raw_to_base64`；键认 `Vector2i` 与 `[x,y]`，越界跳过。65k 格≈8KB。
- `unpack_fog(s,w,h)`：`Marshalls.base64_to_raw`，空串/尺寸非法/截断（字节数不足）返回 `{}`。
- `load` 与全局函数重名：加了 `@warning_ignore("shadowed_global_identifier")`。

### fog_minimap_layer.gd
- `export_explored()`：`_explored.duplicate()`（浅拷贝，键 Vector2i）。
- `import_explored(d)`：先清 `_explored`、`_fog_image.fill(透明)`，逐格写回并 `set_pixel(白)`，`_fog_texture.update()` 一次；材质已建时补刷小地图标记。**不发 `cells_revealed`**（立绘挂载由首轮流式按已探索判定铺开，不逐格播放动画）。

### clock_service.gd
- `export_state()`：`{start_date_unix, total_seconds, days}`。
- `import_state(d)`：赋值后 `_refresh_cycle()` 重算、`_days` 落值、`_minute` 落值并 `minute_changed.emit()` 同步表盘/压色；**置 `_initialized = true`**，使随后的 `_ready` 里 `start_run()` 不再按系统时间 `_sync_real_time` 覆盖恢复时间。空字典直接返回。

### world_view.gd（只加钩子/分支）
- 常量：`RunSnapshot` 预载、`RUN_SNAPSHOT_VERSION=1`、`RUN_SNAPSHOT_SECONDS=10`。
- 成员：`_run_snapshot/_snapshot_enabled/_snapshot_dirty/_snapshot_timer/_restored/_run_ended`。
- `_load_world()` 顶部：`_take_run_snapshot()`；有快照→ `_map_options()`（编辑器配置副作用照读）+ `map = snap.map` + `_restored=true`，跳过 `Gen.create_job`；无快照走原生成。物件仍走 `_object_store.load_from(map.objects)`。
- 时间：时钟接线后、怪物账本/世界事件之前 `import_state(snap.clock)`（日切/排班口径一致）。
- 主角格：`starts[0].hero` 之后用 `snap.hero` 覆盖（仍走原来的 solid 格迁就与 `_setup_hero_locomotion`）。
- 加载尾：`_apply_run_snapshot()` 恢复雾/树/雷击压暗；**雾缺失或尺寸不符时退回正常开局重揭**，不会整图全黑。恢复局跳过 `_reveal_buildings/reveal_start`（快照雾已含开局圈）。
- `_capture_snapshot()`：map 顶层浅拷贝（tiles 大数组不复制），`objects` 换成 `_object_store.all()` 活数组；hero `[x,y]`；`pack_fog`；`clock.export_state`；`trees`（已探索区内"树哈希命中但当前无树"的格）；`debris:[]`；`scorched`（灾害件 `scorched()` 活字典的格列表）。
- 写触发：`_snapshot_dirty` 由仓库增/删/挪、英雄踏格、交互有结果、天灾落点置真；10 秒 `Timer` 仅 dirty 写；`/root/tt.on_hide` 与 `NOTIFICATION_WM_CLOSE_REQUEST` 直接写；`_exit_tree` 在 `not _run_ended` 时先写再 teardown。
- 作废：`_on_back()` 先 `_run_ended=true` 再 `RunSnapshot.clear()`；新生成（无快照）装载完成后立即写一次初始快照。
- 隔离：`room_mode`（房间迷你世界）不读不写不作废；`--seed=`（临时固定种子）、pending map（试玩图）、命令行含 `res://tests/`（探针场景）一律不读不写，避免污染/还原玩家的跑局快照。

## 验收探针断言清单（`tests/_netB_run_snapshot_probe.gd`）

A. 快照整体
1. 初始 `has()==false`、`load()=={}`。
2. `save(fake)` 返回 true、`has()==true`、`load` 非空。
3. `v==1`；`save→load` 整份 JSON 规范化逐项相等（map/hero/fog/clock/trees/debris/scorched）。
4. `fog` base64 原样保留；`fog_w/fog_h` 读回 8。
5. 物件数组 3 件读回；城镇 `gate`（Vector2i）按存档口径读回字符串 `"(6, 4)"`；`tiles` 读回 int；`hero` 两元素。

B. 迷雾位图
6. 8×8 含四角边界 + 内部格 + 越界键的 pack/unpack 往返 5 格、边界格逐格命中、越界不落图。
7. 空集 pack 空串、空串 unpack `{}`。
8. 截断 base64 unpack `{}`。
9. 位图经 JSON 往返（模拟落盘）后逐格还原。

C. 真实迷雾件
10. `configure_fog(8,8)` + 两次 `reveal_with_radius`（含 (0,0) 边界）→ `export_explored` 命中边界/中心，格数>5。
11. 真实雾经 `pack→save→load→unpack` 后逐格相等。
12. `import_explored` 后 `export` 与原表相等、`is_explored` 命中、迷雾图边界格像素 alpha>0.5。
13. import 先清空且跳过越界格；同实例二次 import 清掉旧探索、旧格像素回黑。

D. 真实时钟
14. `set_day_night(4,2)` + `import_state({start_date_unix:86400,total_seconds:12345.5,days:34})` → `time_hours()` 对齐公式、`days_elapsed()==34`。
15. `export_state` 三字段回读一致。
16. `start_run()` 不覆盖恢复时间（`_initialized` 生效）。
17. `import_state({})` 不改状态；第二个实例 import 同一状态后 time/days 一致。

E. 作废/损坏
18. `clear()` 有文件 true、`has()==false`、`load()=={}`、再 clear false。
19. 直接写垃圾到 `user://world_cache/world.bin` → `load()=={}`；空文件 → `load()=={}`。
20. 结束 `print("RESULT_RUN_SNAPSHOT PASSED=%d FAILED=%d")` + `quit(1 if 失败)`。

运行命令（主会话）：
```
Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/_netB_run_snapshot_probe.tscn
```

## 已知差异 / 未恢复项

1. **树木**：只恢复"已探索区内"被采/被台风卷走的树（树不在仓库，按树哈希命中但无树反推）。未探索区被卷走的树恢复后会重新长回；恢复只做"删树"（`remove_tree_at`），不做"补树"。
2. **台风残骸（debris）**：不恢复（快照里恒为 `[]`）。落点条目里的 `spec` 持有 Texture2D/Rect2D 等引擎类型，物件件的复现路径没有导入接口，硬造会碰其它路文件；恢复后地上的垃圾消失。
3. **怪物账本排班**：不恢复。已死怪不在快照物件里（仍为死），但"死亡天/补刷到期"丢失；恢复后本局的补刷从新账本重新起算。
4. **队员/跟随件**：只恢复主控格；分离队员与跟随件按 `_refresh_followers` 重新落位到主控附近，AI 驻守/跟随设置（`_member_ai`）不恢复。
5. **世界事件运行时**：进行中的天气/天灾（含雷击定身计时、台风飞行物）不恢复。
6. **地图配置来源**：恢复局的地图本身来自快照，但昼夜分钟、飞鸟参数、交互设定仍读当前 `world.json` 入口（与"同一张图"一致；若玩家改了编辑器地图配置，恢复局按新配置跑）。
7. **debris/trees 的 JSON 口径**：地图里城镇 `cluster/gate` 是 Vector2i，落盘变 `"(x, y)"` 字符串（与编辑器存图同口径）；代码里现有消费者（fog 的 `_cell_from_variant`）两种都认，不受影响。
8. **有意的守卫**：`room_mode`、`--seed=`、pending map 试玩、命令行含 `res://tests/` 的探针场景全部不读不写。试玩图不会覆盖玩家主跑局快照（同样也不会替玩家作废旧快照）。

## 疑虑 / 需要主会话关注

1. **`world_object_store.gd` 未改**：任务书说"WorldStore 内部类加 `snapshot_objects()`"，实际它是独立文件 `world_object_store.gd`（不在独占文件清单里，按硬约束不能碰）。改为在 `world_view._capture_snapshot()` 里直接用 `_object_store.all()` 取活数组替换 `map["objects"]`（正式路径两者本来就是同一引用，行为等价）。如需方法落在仓库文件上，请主会话另行派工。
2. **写盘成本**：定时器 10 秒 + dirty（NPC 散步/怪移动都会置 dirty）意味着站着不动也可能每 10 秒做一次整图 `JSON.stringify + gzip + AES`。当前运行时地图是 512×512（≈1.9MB JSON），桌面可接受，手机上有帧尖峰风险；如实测卡顿，建议把间隔调大或后续做增量/延迟写（本任务按任务书未擅自改口径）。
3. **探针会清 `user://world_cache/world.bin`**：与 E 路共用同一张缓存（任务书指定复用）。主会话跑探针前若用户有真实跑局快照，会被清掉；跑完探针也会清空。
4. **未跑，语法靠人工审查**：重点风险点是 `run_snapshot.gd` 的 `func load()`（与全局 `load` 重名，已加 warning_ignore；Godot 4.5 二进制里未发现"函数与内置函数重名"的解析错误文案，判断为仅告警）、`Marshalls.raw_to_base64/base64_to_raw`、`Image.fill`、`tt.on_hide` 连接。探针已避开世界场景，只做数据层+两件真实例。
5. **`_exit_tree` 写点**：世界被 `Main._free_world()` 释放即写（除回营地/开新局）。目前 `open_camp()` 的唯一调用点是 `_on_back()`，所以"回营地作废"闭环成立；若以后有别的进营地入口，需同样先置 `_run_ended`。
6. **探针不覆盖 world_view 集成**：按任务书探针只验快照/雾/时钟数据层。world_view 的装载分支建议主会话真跑一次闭环：进世界→走两步/杀怪/开箱→杀进程→再进（应还原）→回营地→再进（应是新图、且 `user://world_cache/world.bin` 已删）。

## 返工 round 1

- 主会话实跑探针：51 过 1 败，唯一失败项 `空探索集 pack 为空串`。
- 根因：`pack_fog({})` 会先分配全零位图再返回 base64（非空串），与规格"空集返回空串"不符。
- 修复（只改 `Assets/Scripts/Adventure/run_snapshot.gd` 的 `pack_fog`）：循环里统计有效格 `marked`，为 0（空集或全是越界键）时直接返回 `""`；非空集逻辑不变。`unpack_fog("")` 原本就返回 `{}`，两头口径一致。
- 未跑 Godot、未做 git、未派子 agent；其余文件零改动。