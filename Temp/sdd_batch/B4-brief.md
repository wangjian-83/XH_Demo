# 任务书 B4：地图+跑局进度 本地快照恢复（一期全本地，不碰服务器/数据库）

## 目标（用户定案）
- 开新一局 → 新随机地图。
- 同局下线（哪怕进程被杀）再进 → 原样恢复：地图+物件状态(怪死/宝箱开/资源采)+主角格+探雾+游戏内时间。
- 回营地 / 开新局 → 快照作废。
- 快照只存本地 user://，加密，不进服务器/数据库/存档。本地丢失=该局结束，账号数据不受影响。

## 你独占的文件
- 新建 `Assets/Scripts/Adventure/run_snapshot.gd`
- `Assets/Scripts/Adventure/world_view.gd`（只加钩子/分支，不重构）
- `Assets/Scripts/Adventure/fog_minimap_layer.gd`（加导出/导入探雾）
- `Assets/Scripts/Clock/clock_service.gd`（加导出/导入时间）
- 新探针 `tests/_netB_run_snapshot_probe.gd` + `.tscn`
禁碰：kernel/const_define/topics/boot/modules/catalog/save_store/net/social/其它路文件。

## 先读懂（务必 Read）
- `Assets/Scripts/Core/worldcache/world_cache.gd` + `world_cache_model_define.gd`：现有单张加密缓存（write/read/delete，gzip+AES，MAX_RAW 16MB/MAX_FILE 4MB）。**复用它存整份快照 dict**（它 JSON 序列化任意 dict，read 的 _normalize 只修 tiles/counts，额外键原样保留）。
- `world_view.gd`：`_load_world()`(~730) 现在总是 `Gen.create_job(_map_options())` 生成；`_object_store.load_from(map.objects)`；`_build_hero()`(~878) 设 `_hero_cell`；`_on_back()`(~5699) 回营地；`_exit_tree()`(~1328)。WorldStore 是内部类（自行定位），需加"导出当前活物件"方法。
- `fog_minimap_layer.gd`：`_explored: Dictionary`(cell→true)。
- `clock_service.gd`：`_start_date_unix/_total_seconds/_days`；`time_hours()/days_elapsed()`。

## 规格
### run_snapshot.gd（RefCounted）
包装 world_cache，存一个 dict：
```
{ "v":1, "map":<当前map含活objects>, "hero":[x,y],
  "fog":<base64 位图>, "fog_w":w,"fog_h":h,
  "clock":{...}, "trees":[...],"debris":[...],"scorched":[...] }
```
- `save(dict)->bool` = world_cache.write(dict)；`load()->Dictionary` = world_cache.read()（空/损坏返回{}）；`clear()->bool`=world_cache.delete()；`has()->bool`=world_cache.exists()。
- 探雾位图 helper：`pack_fog(explored:Dictionary,w,h)->String`(base64 of PackedByteArray 位图) 与 `unpack_fog(s,w,h)->Dictionary`。65k 格≈8KB，别存 65k 数组。
### fog_minimap_layer.gd
加 `func export_explored()->Dictionary: return _explored.duplicate()` 与 `func import_explored(d:Dictionary)->void`（清空后灌入并刷新迷雾纹理/小地图，复用现有 reveal 刷新路径）。
### clock_service.gd
加 `func export_state()->Dictionary`（_start_date_unix/_total_seconds/_days）与 `func import_state(d)->void`（赋值后重算 _seconds_per_hour 等并同步显示，复用 _refresh_cycle/_sync_real_time 口径）。
### world_view.gd（只加钩子）
1. WorldStore 内部类加 `func snapshot_objects()->Array`：返回当前活物件（含状态），供快照 map.objects。
2. `_load_world()` 顶部：`var snap = RunSnapshot.load()`；若 snap 非空且含 map → `map = snap.map`（跳过生成 job），记 `_restored=true`；否则走原生成。物件仍走 `_object_store.load_from(map.objects)`（快照 map.objects 已是活状态）。
3. 加载尾（hero/fog/clock 建好后）：若 `_restored` → 设 `_hero_cell` 并重摆英雄/镜头；`_fog_layer.import_explored(unpack)`；`_clock.import_state(snap.clock)`；恢复 trees/debris/scorched（若层接口齐全）。
4. 打包 `func _capture_snapshot()->Dictionary`：map(用 snapshot_objects 替换 objects)+hero+_fog_layer.export_explored 打包+clock.export_state+trees/debris/scorched。
5. 写触发：`_snapshot_dirty` 标志（物件仓库变化/英雄移动置真）+ 一个 10 秒 Timer（dirty 才写）+ `tt.on_hide` + `NOTIFICATION_WM_CLOSE_REQUEST` 写。`_exit_tree` 仅在非 `_run_ended` 时写。
6. 作废：`_on_back()` 先置 `_run_ended=true` 再 `RunSnapshot.clear()`；新生成（无快照）建好后写一次初始快照。
7. 树/残骸/灾害：尝试导出/恢复；若某层接口不全，先恢复 物件/雾/位置/时间，把未恢复项写进报告"已知差异"，不要硬造接口。

## 验收探针（写好不跑，主会话跑）
`_netB_run_snapshot_probe`：构造假 map+objects+explored+clock → save → load 逐项相等；fog pack/unpack 往返相等（含边界格）；clear 后 has()==false；损坏文件 load 返回{}。fog/clock 的 export/import 用真实例往返断言。结尾 RESULT+quit。

## 硬约束
禁 git；禁跑 Godot/headless/编辑器；只改独占文件；不重构 world_view；GDScript Tab 缩进；不派子 agent。

## 报告
写 `Temp/sdd_batch/B4-report.md`：改动文件+每处摘要+探针断言清单+已知差异(未恢复项)+疑虑。最终消息只回状态+一句话+疑虑。