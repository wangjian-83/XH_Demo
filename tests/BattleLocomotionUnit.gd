extends SceneTree

## 战斗内核的移动介质接线单测：地面单位照常、air 没接入就不能移动。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> --script res://tests/BattleLocomotionUnit.gd

const GRID_SCRIPT := preload("res://Assets/Scripts/Battle/core/GridBattle.gd")

var passCount := 0
var fail := 0


func _initialize() -> void:
	var _runtime = GRID_SCRIPT.new()
	var _ground := {
		"uid": "g1", "name": "地面", "side": "blue",
		"sizeW": 1, "sizeH": 1, "maxHp": 10, "hp": 10, "speed": 16, "skills": [],
	}
	var _air := {
		"uid": "a1", "name": "空中", "side": "blue",
		"sizeW": 1, "sizeH": 1, "maxHp": 10, "hp": 10, "speed": 16, "skills": [],
		"locomotion": {"modes": ["ground", "air"], "active": "air"},
	}
	var _foe := {
		"uid": "r1", "name": "怪", "side": "red",
		"sizeW": 1, "sizeH": 1, "maxHp": 10, "hp": 10, "speed": 16, "skills": [],
	}
	_runtime.Setup([_ground, _air], [_foe], {}, 1)
	var _g: Dictionary = _runtime.ByUid.get("g1", {})
	var _a: Dictionary = _runtime.ByUid.get("a1", {})
	Check(not _g.is_empty() and not _a.is_empty(), "双方单位已上场")
	Check(_runtime.ReachableCells(_g).size() > 0, "地面单位照常可达")
	Check(_runtime.ReachableCells(_a).is_empty(), "空中未接入时不能移动")
	Check(_runtime.PathTo(_a, _a.get("pos", Vector2i.ZERO) + Vector2i(1, 0)).is_empty(), "空中单位没有路径")
	Check(_runtime.MoveCurrent(_a.get("pos", Vector2i.ZERO) + Vector2i(1, 0)).is_empty(), "空中单位移动结算为空")

	print("")
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	quit(0 if fail == 0 else 1)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
	else:
		fail += 1
	print("  %s %s" % ["PASS" if ok else "FAIL", label])
