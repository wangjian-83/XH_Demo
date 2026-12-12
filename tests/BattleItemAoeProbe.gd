extends SceneTree

const GRID_SCRIPT := preload("res://Assets/Scripts/Battle/core/GridBattle.gd")


func _initialize() -> void:
	var _battle: GridBattle = GRID_SCRIPT.new()
	var _blue := Unit("b1", "蓝方", "blue", Vector2i(4, 4))
	var _foeA := Unit("r1", "敌一", "red", Vector2i(6, 4))
	var _foeB := Unit("r2", "敌二", "red", Vector2i(7, 4))
	var _foeC := Unit("r3", "敌三", "red", Vector2i(6, 5))
	var _foeD := Unit("r4", "敌四", "red", Vector2i(9, 4))
	var _items := {
		"rune": {
			"id": 1, "tag": "rune", "name": "雷符", "category": "consumable",
			"battleItemType": "rune", "battleTarget": "enemy",
			"battleRange": 3, "battleShape": "cross", "battleRadius": 1,
			"battleDamageRatio": 1.0, "battleDamageFlat": 10,
		},
	}
	_battle.Setup([_blue], [_foeA, _foeB, _foeC, _foeD], {
		"skills": {}, "statuses": {}, "combatRules": {},
		"items": _items, "battleItems": {"rune": 1},
	}, 1)
	_battle.Occupied.clear()
	var _positions := {"b1": Vector2i(4, 4), "r1": Vector2i(6, 4), "r2": Vector2i(7, 4), "r3": Vector2i(6, 5), "r4": Vector2i(9, 4)}
	for _u in _battle.Units:
		_u["pos"] = _positions[str(_u.get("uid", ""))]
		_battle.Occupy(_u)
	_battle.CurrentUid = "b1"
	var _events: Array = _battle.UseItem("rune", "", Vector2i(6, 4))
	var _damaged: Array = []
	for _event in _events:
		if str(_event.get("type", "")) == "damage":
			_damaged.append(str(_event.get("targetUid", "")))
	_damaged.sort()
	var _expected := ["r1", "r2", "r3"]
	_expected.sort()
	print("ITEM_AOE damaged=%s expected=%s" % [str(_damaged), str(_expected)])
	quit(0 if _damaged == _expected else 1)


func Unit(uid: String, label: String, side: String, pos: Vector2i) -> Dictionary:
	return {
		"uid": uid, "name": label, "side": side, "pos": pos,
		"maxHp": 100.0, "hp": 100.0, "mp": 0.0, "maxMp": 0.0,
		"atk": 10.0, "speed": 10.0, "move": 1, "skills": [],
	}
