extends Node

## 场景物体表探针：山脉/山丘/石堆/单石四档的键口径、画布预览尺寸，
## 以及「编辑器手画红格 -> 运行时占地 -> 生成期刷山岩」这条链是否真的贯通。
## 只读不改：全部断言按 res 里当前的表来，跑一次不会动他的数据。
## 运行：godot --headless --path <项目> res://tests/SceneObjectProbe.tscn

const SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const VALIDATOR := preload("res://Addons/DataEditor/DataValidator.gd")
const STREAM_SCRIPT := preload("res://Assets/Scripts/Adventure/ObjectStreamLayer.gd")
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

const REAL_SCENE := "res://Assets/Config/data/sceneObjects.json"
const SIZE := 64

var passed := 0
var failed := 0
var done := false


func _process(_delta: float) -> void:
	if done:
		return
	done = true
	Run()
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)


func Run() -> void:
	Check(not SCHEMA.GetTable("sceneObjects").is_empty(), "数据编辑器有「场景物体」这张表")
	Check(SHAPES.LoadRows(REAL_SCENE).size() >= 4, "表里至少 4 行山石")

	# —— 键口径：行 -> 世界键、运行时物件 -> 世界键，两边必须撞在一起 ——
	Check(SHAPES.WorldKeyForRow("sceneObjects", {"worldKey": "mountain:big"}) == "mountain:big",
		"场景物体行 -> mountain:big")
	Check(SHAPES.KeyOf({"type": "mountain", "variant": "big"}) == "mountain:big"
			and SHAPES.KeyOf({"type": "mountain", "variant": "hill"}) == "mountain:small"
			and SHAPES.KeyOf({"type": "mountain"}) == "mountain:big",
		"山：大山/小丘拆成两个键（缺省按大山）")
	Check(SHAPES.KeyOf({"type": "rock", "variant": "group"}) == "rock:group"
			and SHAPES.KeyOf({"type": "rock"}) == "rock:one",
		"石：石堆/单石拆成两个键（缺省按单石）")

	# —— 画布预览尺寸 = 运行时出规格尺寸，否则刷出来的格子跟画面对不上 ——
	var _bigEntry: Dictionary = SHAPES.CanvasEntry("mountain:big")
	Check(is_equal_approx(float(_bigEntry.get("height", 0.0)), 285.0)
			and is_equal_approx(float(_bigEntry.get("widthCap", 0.0)), 360.0),
		"大山画布 360×285")
	var _oneEntry: Dictionary = SHAPES.CanvasEntry("rock:one")
	Check(is_equal_approx(float(_oneEntry.get("height", 0.0)), 71.0)
			and is_equal_approx(float(_oneEntry.get("widthCap", 0.0)), 98.0),
		"单石画布 98×71")
	Check(SHAPES.DefaultArt("mountain:small").ends_with("hillSmall.webp")
			and SHAPES.DefaultArt("rock:group").ends_with("rockGroup.webp"),
		"四档默认立绘路径")

	# —— 表 -> 生成期占地：画过红格用手画格，没画用常量表 ——
	var _shapes: Dictionary = SHAPES.LoadShapes()
	GEN.SetManualMassFootprints(_shapes)
	var _paintedCount := 0
	for _key in SHAPES.MASS_ART.keys():
		var _massKey := str(_key)
		var _shape := SHAPES.ShapeOf(_shapes, _massKey)
		var _type := "mountain" if _massKey.begins_with("mountain:") else "rock"
		var _variant := "big" if _massKey == "mountain:big" else ("hill" if _massKey == "mountain:small"
				else ("group" if _massKey == "rock:group" else "one"))
		var _got: Array = GEN.MassFootprintOf(_type, _variant)
		if SHAPES.HasBlocked(_shape):
			_paintedCount += 1
			# 生成期永远把锚点格算进来（湖畔筛山/矿位都按"锚点=山岩"做事），运行时才按手画原样。
			var _expect: Array = SHAPES.BlockedOf(_shape).duplicate()
			if not _expect.has(Vector2i.ZERO):
				_expect.append(Vector2i.ZERO)
			Check(Same(_got, _expect),
				"%s 已手画 -> 生成期占地 = 手画 %d 格 + 锚点" % [_massKey, SHAPES.BlockedOf(_shape).size()])
		else:
			var _fallback: Array = GEN.MOUNTAIN_FOOTPRINT_BIG if _massKey == "mountain:big" \
					else (GEN.MOUNTAIN_FOOTPRINT_SMALL if _massKey == "mountain:small" else [Vector2i.ZERO])
			Check(Same(_got, _fallback), "%s 未手画 -> 沿用自动占地 %d 格" % [_massKey, _fallback.size()])
	print("  （当前表里有 %d 档画过红格）" % _paintedCount)

	# —— 八行都得接得上世界里的实物：四档山石 + 四种石头景物；键不许重复 ——
	var _seenKeys: Dictionary = {}
	var _dupReal := 0
	for _raw in SHAPES.LoadRows(REAL_SCENE):
		var _row: Dictionary = _raw
		var _rowKey := str(_row.get("worldKey", ""))
		if _seenKeys.has(_rowKey):
			_dupReal += 1
		_seenKeys[_rowKey] = true
		Check(SHAPES.WorldKeyForRow("sceneObjects", _row) == _rowKey,
			"行「%s」-> %s" % [str(_row.get("name", "")), _rowKey])
	Check(_dupReal == 0, "表里没有重复的场景物体键（重复 %d）" % _dupReal)
	for _propKey in ["prop:rockery", "prop:rockFormation", "prop:rocksA", "prop:bushRock"]:
		var _propEntry: Dictionary = SHAPES.CanvasEntry(_propKey)
		var _wantHeight := float(ADVENTURE_MODEL_DEFINE.PROP_HEIGHTS.get(
			_propKey.trim_prefix("prop:"), 0.0))
		Check(is_equal_approx(float(_propEntry.get("height", 0.0)), _wantHeight)
				and is_equal_approx(float(_propEntry.get("widthCap", 0.0)), 430.0),
			"%s 画布高 %.0f / 宽上限 430，与运行时间一档" % [_propKey, _wantHeight])

	# —— 两行同键的坑：后一行只盖立绘，红格仍归前一行 -> 校验器必须报出来 ——
	var _dup: Array = [
		{"id": 1, "name": "石堆", "worldKey": "rock:group", "tag": "rockGroup",
			"interact": {"blocked": [[0, 0]]}},
		{"id": 2, "name": "假山", "worldKey": "rock:group", "tag": "jiaShan"},
	]
	var _dupFindings: Array = []
	VALIDATOR.ValidateSceneObjects(SCHEMA.GetTable("sceneObjects"), _dup, _dupFindings)
	Check(_dupFindings.size() == 1
			and str(_dupFindings[0].get("message", "")).find("重复") >= 0,
		"同键两行会被校验器抓出（实际 %d 条）" % _dupFindings.size())

	# —— 运行时那一头也吃同一份：手画过红格的山石，占地就是手画那几格，不再采样立绘 ——
	var _stream = STREAM_SCRIPT.new()
	_stream.SetInteractShapes(_shapes)
	for _entry in [["mountain", "big", "art/world/mountains/mountainBig.webp", Vector2(360, 285)],
			["mountain", "hill", "art/world/mountains/hillSmall.webp", Vector2(260, 167)],
			["rock", "group", "art/world/mountains/rockGroup.webp", Vector2(140, 89)]]:
		var _obj := {"type": str(_entry[0]), "variant": str(_entry[1]), "x": 5, "y": 5}
		var _spec := {"texture": null, "drawn": Rect2(Vector2.ZERO, _entry[3]), "size": _entry[3]}
		var _runtime: Array = _stream.ObjectFootprint(_obj, _spec)
		var _massKey := SHAPES.MassKey(str(_entry[0]), str(_entry[1]))
		var _shape := SHAPES.ShapeOf(_shapes, _massKey)
		if SHAPES.HasBlocked(_shape):
			Check(Same(_runtime, SHAPES.BlockedOf(_shape)),
				"运行时 %s 占地 = 手画 %d 格" % [_massKey, SHAPES.BlockedOf(_shape).size()])
		else:
			Check(_runtime is Array and _runtime.size() >= 1,
				"运行时 %s 未手画 -> 走自动占地" % _massKey)
	# 四种石头景物走同一条手画优先：跑一遍 prop 分支
	_stream.SetInteractShapes({"version": 1,
		"shapes": {"prop:rockery": {"blocked": [[0, 0], [1, 0], [0, -1]]}}})
	var _propFp: Array = _stream.ObjectFootprint({"type": "prop", "variant": "rockery", "x": 5, "y": 5},
		{"texture": null, "drawn": Rect2(Vector2.ZERO, Vector2(180, 180)), "size": Vector2(180, 180)})
	Check(Same(_propFp, [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, -1)]),
		"运行时 prop:rockery 手画 -> 占地 = 手画 3 格")
	_stream.free()

	# —— 端到端：用当前这张表生成地图，占地格应当刷成山岩 ——
	# 山口开凿、湖沉岛、城镇压格都会把少数山岩改写掉，所以这里只要求
	# 「至少有一台山整块占地全是山岩」+「整体漏格率不超过 25%」，抓的是链路断掉的粗错。
	var _map: Dictionary = GEN.Generate({"width": SIZE, "height": SIZE, "seed": 7})
	var _tiles: Array = _map.get("tiles", [])
	var _massCount := 0
	var _cleanMasses := 0
	var _checked := 0
	var _missed := 0
	for _raw in _map.get("objects", []):
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _type := str(_obj.get("type", ""))
		if _type != "mountain" and _type != "rock":
			continue
		_massCount += 1
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		var _variant := str(_obj.get("variant", "big" if _type == "mountain" else "one"))
		var _dirty := false
		for _rawOff in GEN.MassFootprintOf(_type, _variant):
			var _cell: Vector2i = _anchor + (_rawOff as Vector2i)
			if _cell.x < 0 or _cell.y < 0 or _cell.x >= SIZE or _cell.y >= SIZE:
				continue
			_checked += 1
			if int(_tiles[_cell.y][_cell.x]) != ADVENTURE_MODEL_DEFINE.ROCK:
				_missed += 1
				_dirty = true
		if not _dirty:
			_cleanMasses += 1
	Check(_massCount > 0, "小图里有山石件（%d 件）" % _massCount)
	Check(_cleanMasses > 0, "至少一台山石整块占地都是山岩（%d/%d 件干净）" % [_cleanMasses, _massCount])
	Check(_checked == 0 or float(_missed) / float(_checked) <= 0.25,
		"占地格漏刷比例 %d/%d" % [_missed, _checked])


func Same(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for _index in range(a.size()):
		if not (a[_index] is Vector2i) or not (b[_index] is Vector2i) \
				or (a[_index] as Vector2i) != (b[_index] as Vector2i):
			return false
	return true


func Check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
		print("  ok  %s" % label)
	else:
		failed += 1
		print("  FAIL %s" % label)
