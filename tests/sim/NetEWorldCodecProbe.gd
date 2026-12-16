extends Node

## E2-S1 codec 探针：to_wire / from_wire 往返（Vector2i，格键字典，嵌套文档）
## + 迷雾位图（与 B4 RunSnapshot.pack_fog 同格式）+ RNG state 整数归一。
## 不跑世界场景，不 boot Kernel；写好不跑，由主会话统一执行。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/sim/NetEWorldCodecProbe.tscn

const CODEC = preload("res://Assets/Scripts/Adventure/sim/WorldSimCodec.gd")
const RUN_SNAP = preload("res://Assets/Scripts/Adventure/RunSnapshot.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestCells()
	TestCellMaps()
	TestDocumentRoundtrip()
	TestFogBitmap()
	TestFogState()
	TestRngStates()
	print("[NETE_WORLD_CODEC] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


## ---- 用例 1：单格三种来源 ----

func TestCells() -> void:
	Check(CODEC.CellToWire(Vector2i(3, 4)) == [3, 4], "Vector2i → [x, y]")
	Check(CODEC.CellFromWire([3, 4]) == Vector2i(3, 4), "[x, y] → Vector2i")
	Check(CODEC.CellFromWire(Vector2i(1, 2)) == Vector2i(1, 2), "Vector2i 原样")
	Check(CODEC.CellFromWire({"x": 5, "y": 6}) == Vector2i(5, 6), "{x, y} → Vector2i")
	Check(CODEC.CellFromWire("7,8") == Vector2i(7, 8), "格键字符串 → Vector2i")
	Check(CODEC.CellFromWire("x,y") == CODEC.INVALID_CELL, "非法格键回哨兵")
	Check(CODEC.CellFromWire([1]) == CODEC.INVALID_CELL, "短数组回哨兵")
	Check(CODEC.CellToKey(Vector2i(-3, 7)) == "-3,7", "负格键格式")
	Check(CODEC.KeyToCell("-3,7") == Vector2i(-3, 7), "负格键解析")
	Check(CODEC.KeyToCell("3,4,5") == CODEC.INVALID_CELL, "三段键拒绝")


## ---- 用例 2：格键字典 ----

func TestCellMaps() -> void:
	var _cells := {Vector2i(1, 2): true, Vector2i(-3, 7): true}
	var _wire: Dictionary = CODEC.CellsToWire(_cells)
	Check(Canon(_wire) == Canon({"1,2": true, "-3,7": true}), "格键字典 → x,y 字符串键")
	var _back: Dictionary = CODEC.CellsFromWire(_wire)
	Check(Canon(_back) == Canon(_cells), "格键字典往返相等")
	var _mixed: Dictionary = CODEC.CellsFromWire({"npc1": 1, "2,3": true})
	Check(str(_mixed.get("npc1", "")) == "1" and bool(_mixed.get(Vector2i(2, 3), false)), "非格键保留，格键还原")


## ---- 用例 3：嵌套文档往返 ----

func TestDocumentRoundtrip() -> void:
	var _src := {
		"cell": Vector2i(3, 4),
		"cells": {Vector2i(1, 2): true, Vector2i(5, 6): false},
		"nested": {"hero": {"cell": Vector2i(0, 0), "path": [Vector2i(1, 1), Vector2i(2, 2)]}},
		"rng": {"map": 123456789012345, "ai": -7},
		"fog": "AAAA",
		"flags": [true, false],
		"name": "run1",
		"plain": [1, 2, 3],
		"mixed": ["x", 2],
	}
	var _wire: Dictionary = CODEC.ToWire(_src)
	Check(_wire.get("cell", []) == [3, 4], "to_wire 把 Vector2i 值写成数组")
	Check((_wire.get("cells", {}) as Dictionary).has("1,2"), "to_wire 把格键写成字符串")
	Check(not HasVector2i(_wire), "to_wire 输出无 Vector2i（键与值）")
	var _back: Dictionary = CODEC.FromWire(_wire)
	Check(Canon(_back) == Canon(_src), "嵌套文档往返逐项相等")
	Check((_back.get("cells", {}) as Dictionary).has(Vector2i(1, 2)), "from_wire 还原格键")
	Check(Canon(CODEC.ToWire(_back)) == Canon(_wire), "线上形式二次编码不变（wire 幂等）")
	Check(Canon(CODEC.FromWire(_wire)) == Canon(_back), "from_wire 幂等")
	Check(CODEC.FromWire([7, 8]) == Vector2i(7, 8), "两整数数组按协议还原为格")
	Check(CODEC.FromWire([1, 2, 3]) == [1, 2, 3], "非两整数数组原样")
	Check(CODEC.FromWire("plain") == "plain", "字符串原样")


## ---- 用例 4：迷雾位图（与 B4 同格式） ----

func TestFogBitmap() -> void:
	var _explored := {
		Vector2i(0, 0): true, Vector2i(7, 0): true,
		Vector2i(0, 7): true, Vector2i(7, 7): true, Vector2i(3, 4): true,
		Vector2i(-1, 0): true, Vector2i(8, 0): true,
	}
	var _bits: String = CODEC.FogPack(_explored, 8, 8)
	Check(_bits == str(RUN_SNAP.PackFog(_explored, 8, 8)), "与 B4 RunSnapshot.pack_fog 同格式")
	Check(not _bits.is_empty(), "8x8 位图非空")
	var _cells: Dictionary = CODEC.FogUnpack(_bits, 8, 8)
	Check(_cells.size() == 5, "位图往返 5 格（越界键跳过）")
	for _cell in [Vector2i(0, 0), Vector2i(7, 0), Vector2i(0, 7), Vector2i(7, 7), Vector2i(3, 4)]:
		Check(_cells.has(_cell), "边界/内部格 %s 往返命中" % str(_cell))
	Check(not _cells.has(Vector2i(-1, 0)) and not _cells.has(Vector2i(8, 0)), "越界格不落图")
	Check(CODEC.FogPack({}, 8, 8) == "", "空集 pack 空串")
	Check(CODEC.FogUnpack("", 8, 8).is_empty(), "空串 unpack 为 {}")
	var _truncated := _bits.substr(0, maxi(1, _bits.length() - 4))
	Check(CODEC.FogUnpack(_truncated, 8, 8).is_empty(), "截断位图 unpack 为 {}")
	var _big := {Vector2i(0, 0): true, Vector2i(31, 31): true}
	var _bigBits: String = CODEC.FogPack(_big, 32, 32)
	Check(Marshalls.base64_to_raw(_bigBits).size() == 128, "32x32 位图 128 字节")
	var _bigBack: Dictionary = CODEC.FogUnpack(_bigBits, 32, 32)
	Check(_bigBack.size() == 2 and _bigBack.has(Vector2i(31, 31)), "32x32 边角格往返")
	var _parsed: Variant = JSON.parse_string(JSON.stringify({"fog": _bits}))
	Check(_parsed is Dictionary, "base64 能进 JSON")
	var _jsonBits := str((_parsed as Dictionary).get("fog", ""))
	Check(_jsonBits == _bits, "base64 经 JSON 往返不坏")
	Check(CODEC.FogUnpack(_jsonBits, 8, 8).size() == 5, "JSON 后 unpack 仍 5 格")


## ---- 用例 5：状态文档 fog 子文档 ----

func TestFogState() -> void:
	var _explored := {Vector2i(0, 0): true, Vector2i(3, 4): true}
	var _fog: Dictionary = CODEC.FogStateToWire(_explored, 8, 8)
	Check(int(_fog.get("w", 0)) == 8 and int(_fog.get("h", 0)) == 8, "fog 状态尺寸")
	Check(str(_fog.get("bits", "")) == CODEC.FogPack(_explored, 8, 8), "fog 状态位图")
	var _back: Dictionary = CODEC.FogStateFromWire(_fog)
	Check(Canon(_back) == Canon(_explored), "fog 状态往返逐格相等")
	Check(CODEC.FogStateFromWire({}).is_empty(), "空 fog 状态回 {}")


## ---- 用例 6：RNG state 整数 ----

func TestRngStates() -> void:
	var _states := {"map": 123456789012345678, "ai": -42, "events": 7, "disaster": 9223372036854775807}
	Check(Canon(CODEC.RngToWire(_states)) == Canon(_states), "RNG state → 线上保持 int")
	Check(Canon(CODEC.RngFromWire(_states)) == Canon(_states), "RNG state ← 线上保持 int")
	Check(Canon(CODEC.FromWire(CODEC.ToWire(_states))) == Canon(_states), "RNG state 走通用编解码往返")
	Check(Canon(CODEC.RngFromWire({"map": "bad"})) == Canon({"map": 0}), "非数字 state 归零")
	Check(Canon(CODEC.RngToWire({"map": 1.9})) == Canon({"map": 1}), "浮点 state 取整")


## ---- 工具 ----

func HasVector2i(value: Variant) -> bool:
	if typeof(value) == TYPE_VECTOR2I:
		return true
	if value is Dictionary:
		var _dict: Dictionary = value
		for _key in _dict.keys():
			if typeof(_key) == TYPE_VECTOR2I:
				return true
			if HasVector2i(_dict[_key]):
				return true
	if value is Array:
		var _arr: Array = value
		for _item in _arr:
			if HasVector2i(_item):
				return true
	return false


func Canon(value: Variant) -> String:
	return var_to_str(value)


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)
