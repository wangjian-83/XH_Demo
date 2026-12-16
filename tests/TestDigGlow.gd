extends SceneTree

## 挖掘光晕层自测：默认不亮；开透视才显示；数量=有货格；颜色来自等级；挖空格不亮。
## 运行：godot --headless --path <项目> --script res://tests/TestDigGlow.gd

const GLOW_LAYER := preload("res://Assets/Scripts/Adventure/DigGlowLayer.gd")
const LEDGER := preload("res://Assets/Scripts/Adventure/WorldDigLedger.gd")

var passCount := 0
var fail := 0


func _initialize() -> void:
	print("=== 挖掘光晕自测 ===")
	var _root := Node2D.new()
	get_root().add_child(_root)
	var _glow = GLOW_LAYER.new()
	_root.add_child(_glow)
	_glow.Setup(Vector2(176, 88), 64)

	var _ledger := LEDGER.new()
	_ledger.Setup([
		{"x": 5, "y": 5, "type": "遗珍", "level": 3, "hits": 1, "loot": "starter",
			"lootCount": 1, "respawnDays": 5, "glowColor": "4ade80"},
		{"x": 6, "y": 5, "type": "宝藏", "level": 2, "hits": 1, "loot": "starter",
			"lootCount": 1, "respawnDays": 5, "glowColor": "ffd27a"},
	], func() -> int: return 1)

	var _cells := {}
	for _rawCell in _ledger.GoodsCells().keys():
		var _cell: Vector2i = _rawCell
		var _info: Dictionary = _ledger.GoodsAt(_cell)
		_cells[_cell] = {"type": _info.get("type", ""), "level": _info.get("level", 1),
			"glowColor": _info.get("glowColor", "ffffff")}

	Check(_glow.GlowCount() == 0, "未开透视不建光晕")
	Check(not bool(_glow.visible), "未开透视层不可见")

	_glow.SetGoods(_cells)
	Check(_glow.GlowCount() == 0, "只给数据，未开透视仍不亮")

	_glow.SetReveal(true)
	Check(bool(_glow.visible), "开透视后层可见")
	Check(_glow.GlowCount() == 2, "有货几格就几圈光晕（实测 %d）" % _glow.GlowCount())
	var _nodesBefore: Variant = _glow.get("_nodes")
	Check(_nodesBefore is Dictionary, "光晕按格缓存节点")
	var _keepCell := Vector2i(6, 5)
	var _keepId := -1
	if _nodesBefore is Dictionary:
		var _keepNode: Variant = (_nodesBefore as Dictionary).get(_keepCell, null)
		if _keepNode != null:
			_keepId = int(_keepNode.get_instance_id())
	var _colors: Array = []
	for _node in _glow.get_children():
		var _material: ShaderMaterial = (_node as ColorRect)._material
		if _material != null:
			var _color := _material.get_shader_parameter("glowColor") as Color
			_colors.append("%02x%02x%02x" % [int(_color.r * 255), int(_color.g * 255), int(_color.b * 255)])
	Check(_colors.has("4ade80"), "绿色遗珍取到绿光（%s）" % str(_colors))
	Check(_colors.has("ffd27a"), "宝藏取到金光（%s）" % str(_colors))

	# 挖空一格后重建，只剩一格亮
	_ledger.dig(Vector2i(5, 5))
	var _after := {}
	for _rawCell in _ledger.GoodsCells().keys():
		var _cell: Vector2i = _rawCell
		var _info: Dictionary = _ledger.GoodsAt(_cell)
		_after[_cell] = {"type": _info.get("type", ""), "level": _info.get("level", 1),
			"glowColor": _info.get("glowColor", "ffffff")}
	_glow.SetGoods(_after)
	Check(_glow.GlowCount() == 1, "挖空那格不亮（剩 %d）" % _glow.GlowCount())
	var _nodesAfter: Variant = _glow.get("_nodes")
	var _keepAfterId := -1
	if _nodesAfter is Dictionary:
		var _keepAfter: Variant = (_nodesAfter as Dictionary).get(_keepCell, null)
		if _keepAfter != null:
			_keepAfterId = int(_keepAfter.get_instance_id())
	Check(_keepId >= 0 and _keepAfterId == _keepId, "移除一格不重建另一格光晕")

	_glow.SetReveal(false)
	Check(_glow.GlowCount() == 1 and not bool(_glow.visible), "关透视只隐藏，不重算")

	print("\nRESULT: %d passed, %d failed" % [passCount, fail])
	quit(0 if fail == 0 else 1)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)
