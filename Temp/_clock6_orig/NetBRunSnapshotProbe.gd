extends Node

## B4 跑局快照探针（写好不跑，主会话统一跑）：
##  A) run_snapshot.save → load 整份逐项相等（含地图 Vector2i 城格的存档口径）
##  B) 迷雾位图 pack/unpack 往返（四角边界格、越界键、空集、截断、JSON 往返）
##  C) clear 后 has()==false、load()=={}；损坏/空文件 load 返回 {}
##  D) 真实 fog_minimap_layer 实例 export/import 往返（越界跳过、二次导入先清空、像素刷新）
##  E) 真实 clock_service 实例 export/import 往返 + start_run 不覆盖恢复时间
##
## 运行（主会话统一跑；本探针会先清掉 user://world_cache/world.bin 再自建数据）：
##   Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/_netB_run_snapshot_probe.tscn

const RUN_SNAP := preload("res://Assets/Scripts/Adventure/RunSnapshot.gd")
const FOG_LAYER := preload("res://Assets/Scripts/Adventure/FogMinimapLayer.gd")
const CLOCK_SCRIPT := preload("res://Assets/Scripts/Clock/ClockService.gd")
const CACHE_PATH := "user://world_cache/world.bin"

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _snap = RUN_SNAP.new()
	_snap.Clear()
	Check(not _snap.Has(), "初始没有快照 has()==false")
	Check(_snap.Load().is_empty(), "没有快照 load()=={}")

	var _fake := FakeSnapshot()
	var _packedFog := str(_fake["fog"])
	Check(not _packedFog.is_empty(), "fog 位图 base64 非空")
	Check(_snap.Save(_fake), "save 返回 true")
	Check(_snap.Has(), "写入后 has()==true")
	var _back: Dictionary = _snap.Load()
	Check(not _back.is_empty(), "load 读回非空")
	Check(int(_back.get("v", 0)) == RUN_SNAP.VERSION, "版本 v 一致")
	Check(Canon(_fake) == Canon(_back), "save→load 整份逐项相等")
	Check(str(_back.get("fog", "")) == _packedFog, "fog 位图原样保留")
	Check(int(_back.get("fogW", 0)) == 8 and int(_back.get("fogH", 0)) == 8, "fog 尺寸读回")
	var _backMap: Dictionary = _back.get("map", {})
	var _backObjects: Array = _backMap.get("objects", [])
	Check(_backObjects.size() == 3, "物件数组读回 3 件")
	Check(str((_backObjects[2] as Dictionary).get("gate", "")) == "(6, 4)", "Vector2i 城格按存档口径读回字符串")
	var _backTiles: Array = _backMap.get("tiles", [])
	Check(typeof((_backTiles[0] as Array)[0]) == TYPE_INT, "tiles 读回 int")
	Check((_back.get("hero", []) as Array).size() == 2, "hero 坐标读回")

	# 位图 pack/unpack：四角边界 + 越界键 + 空集 + 截断
	var _explored := {
		Vector2i(0, 0): true, Vector2i(7, 0): true,
		Vector2i(0, 7): true, Vector2i(7, 7): true,
		Vector2i(3, 4): true, Vector2i(-1, 0): true, Vector2i(8, 0): true,
	}
	var _packed2 := RUN_SNAP.PackFog(_explored, 8, 8)
	var _unpacked := RUN_SNAP.UnpackFog(_packed2, 8, 8)
	Check(_unpacked.size() == 5, "pack/unpack 往返 5 格（越界键跳过）")
	for _cell in [Vector2i(0, 0), Vector2i(7, 0), Vector2i(0, 7), Vector2i(7, 7), Vector2i(3, 4)]:
		Check(_unpacked.has(_cell), "边界/内部格 %s 往返命中" % str(_cell))
	Check(not _unpacked.has(Vector2i(-1, 0)), "越界格 (-1,0) 不落图")
	Check(RUN_SNAP.PackFog({}, 8, 8) == "", "空探索集 pack 为空串")
	Check(RUN_SNAP.UnpackFog("", 8, 8).is_empty(), "空串 unpack 为 {}")
	var _truncated := _packed2.substr(0, maxi(1, _packed2.length() - 4))
	Check(RUN_SNAP.UnpackFog(_truncated, 8, 8).is_empty(), "截断位图 unpack 为 {}")
	var _jsonObj: Variant = JSON.parse_string(JSON.stringify({"fog": _packed2}))
	var _jsonFog := str((_jsonObj as Dictionary).get("fog", ""))
	Check(SameCells(_unpacked, RUN_SNAP.UnpackFog(_jsonFog, 8, 8)), "JSON 往返后位图仍还原")

	# 真实迷雾件 → 位图 → save/load → unpack → 逐格相等
	var _fogA = FOG_LAYER.new()
	_fogA.ConfigureFog(8, 8)
	_fogA.RevealWithRadius(Vector2i(0, 0), 1, false)
	_fogA.RevealWithRadius(Vector2i(4, 4), 2, false)
	var _exploredA: Dictionary = _fogA.ExportExplored()
	Check(_exploredA.has(Vector2i(0, 0)), "真实迷雾件揭开边界格 (0,0)")
	Check(_exploredA.has(Vector2i(4, 4)), "真实迷雾件揭开中心格 (4,4)")
	Check(_exploredA.size() > 5, "真实迷雾件探索格数 > 5")
	var _fake2 := FakeSnapshot()
	_fake2["fog"] = RUN_SNAP.PackFog(_exploredA, 8, 8)
	Check(_snap.Save(_fake2), "真实雾快照 save")
	var _loaded2: Dictionary = _snap.Load()
	var _viaSnapshot := RUN_SNAP.UnpackFog(str(_loaded2.get("fog", "")), 8, 8)
	Check(SameCells(_exploredA, _viaSnapshot), "真实雾经快照落盘/读回后逐格相等")

	# 真实迷雾件 import：灌回 / 越界跳过 / 二次导入先清空 / 像素刷新
	var _fogB = FOG_LAYER.new()
	_fogB.ConfigureFog(8, 8)
	_fogB.ImportExplored(_exploredA)
	Check(SameCells(_exploredA, _fogB.ExportExplored()), "fog export/import 往返相等")
	Check(_fogB.IsExplored(Vector2i(0, 0)) and _fogB.IsExplored(Vector2i(4, 4)), "import 后 is_explored 命中")
	var _imgB: Image = _fogB.get("fogImage")
	Check(_imgB != null and _imgB.get_pixel(0, 0).a > 0.5, "import 后迷雾纹理边界格变白")
	var _fogC = FOG_LAYER.new()
	_fogC.ConfigureFog(8, 8)
	_fogC.ImportExplored({Vector2i(7, 7): true, Vector2i(-1, 0): true, Vector2i(8, 8): true})
	var _replaced: Dictionary = _fogC.ExportExplored()
	Check(_replaced.size() == 1 and _replaced.has(Vector2i(7, 7)), "import 先清空且跳过越界格")
	_fogB.ImportExplored({Vector2i(1, 1): true})
	var _again: Dictionary = _fogB.ExportExplored()
	var _imgB2: Image = _fogB.get("fogImage")
	Check(_again.size() == 1 and _again.has(Vector2i(1, 1)), "二次 import 清掉旧探索")
	Check(_imgB2.get_pixel(0, 0).a <= 0.0, "二次 import 旧格像素回黑")

	# 真实时钟 export/import
	var _clock = CLOCK_SCRIPT.new()
	add_child(_clock)
	_clock.SetDayNight(4.0, 2.0)
	_clock.ImportState({"startDateUnix": 86400, "totalSeconds": 12345.5, "days": 34})
	var _expectHours := fmod(12345.5 / _clock.HourSeconds(), 24.0)
	Check(absf(_clock.TimeHours() - _expectHours) < 0.001, "clock import 后 time_hours 对齐")
	Check(_clock.DaysElapsed() == 34, "clock import 后 days_elapsed=34")
	var _stateOut: Dictionary = _clock.ExportState()
	Check(int(_stateOut.get("startDateUnix", 0)) == 86400, "clock export start_date_unix")
	Check(absf(float(_stateOut.get("totalSeconds", 0.0)) - 12345.5) < 0.0001, "clock export total_seconds")
	Check(int(_stateOut.get("days", -1)) == 34, "clock export days")
	var _beforeHours := _clock.TimeHours()
	_clock.StartRun()
	Check(absf(_clock.TimeHours() - _beforeHours) < 0.0001, "start_run 不覆盖恢复时间")
	_clock.StopRun()
	var _beforeState: Dictionary = _clock.ExportState()
	_clock.ImportState({})
	Check(Canon(_beforeState) == Canon(_clock.ExportState()), "import 空字典不改状态")
	var _clock2 = CLOCK_SCRIPT.new()
	add_child(_clock2)
	_clock2.SetDayNight(4.0, 2.0)
	_clock2.ImportState(_stateOut)
	Check(absf(_clock2.TimeHours() - _clock.TimeHours()) < 0.0001, "clock 二次实例往返 time_hours 一致")
	Check(_clock2.DaysElapsed() == _clock.DaysElapsed(), "clock 二次实例往返 days 一致")
	_clock.queue_free()
	_clock2.queue_free()

	# clear / 损坏文件 / 空文件
	Check(_snap.Clear(), "clear 有文件时返回 true")
	Check(not _snap.Has(), "clear 后 has()==false")
	Check(_snap.Load().is_empty(), "clear 后 load()=={}")
	Check(not _snap.Clear(), "再 clear 返回 false")
	var _file := FileAccess.open(CACHE_PATH, FileAccess.WRITE)
	Check(_file != null, "能写损坏文件做破坏测试")
	if _file != null:
		_file.store_buffer("B4 corrupt snapshot".to_utf8_buffer())
		_file.close()
	Check(_snap.Load().is_empty(), "损坏文件 load 返回 {}")
	var _blank := FileAccess.open(CACHE_PATH, FileAccess.WRITE)
	if _blank != null:
		_blank.close()
	Check(_snap.Load().is_empty(), "空文件 load 返回 {}")
	_snap.Clear()

	print("RESULT_RUN_SNAPSHOT PASSED=%d FAILED=%d" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Check(condition: bool, message: String) -> void:
	if condition:
		passCount += 1
		print("PASS: ", message)
	else:
		fail += 1
		print("FAIL: ", message)


## 规范化比较口径：两边都过一遍 JSON 往返，int/float 与 Vector2i→字符串的存档口径对齐。
func Canon(value: Variant) -> String:
	var _parsed: Variant = JSON.parse_string(JSON.stringify(value))
	if _parsed == null:
		return ""
	return JSON.stringify(_parsed)


func SameCells(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for _key in a.keys():
		if not b.has(_key):
			return false
	return true


func FakeSnapshot() -> Dictionary:
	var _tiles: Array = []
	for _y in range(8):
		var _row: Array = []
		for _x in range(8):
			_row.append((_x * 3 + _y) % 7)
		_tiles.append(_row)
	var _map := {
		"version": 1,
		"id": "runtime",
		"name": "探针地图",
		"seed": 424242,
		"width": 8,
		"height": 8,
		"players": 1,
		"zones": [{"id": 0, "x": 1, "y": 1}],
		"tiles": _tiles,
		"objects": [
			{"type": "monster", "id": "mon1", "x": 2, "y": 3, "enemyId": "baize", "level": 2},
			{"type": "chest", "id": "chest1", "x": 5, "y": 6, "loot": "battleCommon"},
			{"type": "town", "id": "town0", "x": 4, "y": 4, "owner": "blue",
				"cluster": [Vector2i(5, 4), Vector2i(4, 5)], "gate": Vector2i(6, 4)},
		],
		"starts": [{"owner": "blue", "hero": {"x": 3, "y": 3}}],
		"counts": [1, 2, 3, 4, 5, 6, 7],
	}
	var _explored := {
		Vector2i(0, 0): true,
		Vector2i(7, 7): true,
		Vector2i(3, 3): true,
		Vector2i(4, 5): true,
	}
	return {
		"v": 1,
		"map": _map,
		"hero": [3, 3],
		"fog": RUN_SNAP.PackFog(_explored, 8, 8),
		"fogW": 8,
		"fogH": 8,
		"clock": {"startDateUnix": 86400, "totalSeconds": 150.5, "days": 0},
		"trees": [[1, 2], [6, 6]],
		"debris": [],
		"scorched": [[2, 2]],
	}