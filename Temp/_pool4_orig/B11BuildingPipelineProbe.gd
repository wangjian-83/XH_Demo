extends Node

## 建筑管线通用性探针（B11）：不管哪张图、哪种建筑变体，都必须满足
##   ① 数据驱动：建筑表里的每一行都算"建筑"（新加变体自动生效，不靠代码白名单）；
##   ② 占地：手画红格优先；没画红格的建筑按立绘落地采样自动封格；
##   ③ 显示：立绘缺失时留可见占位（有障碍必须看得见）；
##   ④ 实测：真世界里每栋建筑的占地都封、树不长在占地格上。

const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")

var passCount := 0
var fail := 0
var view: Node = null


func _ready() -> void:
	Run.call_deferred()


func Check(ok: bool, label: String, detail: String = "") -> void:
	if ok:
		passCount += 1
	else:
		fail += 1
		print("PROBE FAIL %s %s" % [label, detail])


func Run() -> void:
	if not await Kernel.Boot():
		print("PROBE boot failed")
		get_tree().quit(2)
		return
	# ---- ① 数据驱动：建筑表每一行都进 buildings 集合 ----
	var _shapes: Dictionary = INTERACT_SHAPES.LoadShapes()
	var _buildingKeys: Dictionary = _shapes.get("buildings", {})
	print("PROBE building_keys=", _buildingKeys.keys())
	for _variant in ADVENTURE_MODEL_DEFINE.CITY_BUILDINGS:
		Check(_buildingKeys.has("prop:%s" % _variant), "table_key_" + _variant)
	Check(_buildingKeys.has("town:blue"), "tableKeyTownBlue")
	Check(_buildingKeys.has("town:gold"), "tableKeyTownGold")
	# buildings.json 里出现的每个 variant 都要在集合里（含以后新加的）
	for _raw in BuildingRows():
		var _row: Dictionary = _raw
		var _variant := str(_row.get("variant", ""))
		var _sprite := str(_row.get("sprite", ""))
		if _variant == "town" or (_variant.is_empty() and _sprite.ends_with("town_blue.webp")):
			Check(INTERACT_SHAPES.IsBuildingKey(_shapes, INTERACT_SHAPES.WorldKeyForRow("buildings", _row)),
				"row_key_%s_%s" % [_variant, _sprite.get_file()])
	# ---- 起一个真世界（全新随机图，不走玩家存档） ----
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	add_child(_host)
	view = _packed.instantiate()
	_host.add_child(view)
	var _deadline := Time.get_ticks_msec() + 180000
	while Time.get_ticks_msec() < _deadline:
		var _v: Variant = view.get("loaded")
		if _v != null and bool(_v):
			break
		await get_tree().process_frame
	var _v2: Variant = view.get("loaded")
	if _v2 == null or not bool(_v2):
		print("PROBE world load timeout")
		get_tree().quit(2)
		return
	await get_tree().create_timer(1.0).timeout
	var _loader = view.get("loader")
	var _stream = _loader.get("ObjectStream")
	var _store = _loader.get("ObjectStore")
	var _sim = _loader.get("sim")
	var _liveShapes: Dictionary = _loader.get("interactShapes")

	# ---- ② 占地规则（单元级，模拟"以后新加的建筑变体"） ----
	ProbeFootprintRules(_stream, _liveShapes)

	# ---- ④ 实测：真世界里所有建筑 ----
	var _buildingTotal := 0
	var _buildingSampled := 0
	var _badFp := 0
	var _badSolid := 0
	var _badData := 0
	for _raw in _store.All():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "prop":
			continue
		var _variant := str(_obj.get("variant", ""))
		var _key := INTERACT_SHAPES.KeyOf(_obj)
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _anchor.x < 0 or not bool(_obj.get("block", false)):
			continue
		if not INTERACT_SHAPES.IsBuildingKey(_liveShapes, _key):
			continue
		_buildingTotal += 1
		var _shape: Dictionary = INTERACT_SHAPES.ShapeOf(_liveShapes, _key)
		var _dataBlocked: Array = INTERACT_SHAPES.BlockedOf(_shape)
		var _footprint: Array = _store.FootprintAt(_anchor)
		var _expected: Array = _dataBlocked if INTERACT_SHAPES.HasBlocked(_shape) else _footprint
		if not INTERACT_SHAPES.HasBlocked(_shape):
			_buildingSampled += 1
			if _footprint.is_empty():
				_badFp += 1
				print("PROBE sampled_no_footprint %s@%s" % [_variant, str(_anchor)])
		else:
			var _fpSet := {}
			for _rawOff in _footprint:
				_fpSet[_rawOff] = true
			var _dataSet := {}
			for _rawOff in _dataBlocked:
				_dataSet[_rawOff] = true
			if _fpSet != _dataSet:
				_badData += 1
				print("PROBE data_mismatch %s@%s fp=%s data=%s" % [_variant, str(_anchor),
					str(_footprint), str(_dataBlocked)])
		for _rawOff in _expected:
			var _cell: Vector2i = _anchor + (_rawOff as Vector2i)
			if not _sim.Grid().is_point_solid(_cell):
				_badSolid += 1
				print("PROBE not_solid %s@%s off=%s group=%s terrain=%d" % [_variant,
					str(_anchor), str(_rawOff), str(_obj.get("group", "")),
					int((_loader.get("Map").get("tiles", [])[_cell.y] as Array)[_cell.x])])
				var _gridFp: Variant = _sim.get("gridFootprints").get(_anchor, "MISSING")
				print("PROBE   store_fp=", _store.FootprintAt(_anchor), " grid_fp=", _gridFp)
				WhoOpens(_liveShapes, _store, _cell)
	print("PROBE live buildings=%d sampled=%d bad_fp=%d bad_solid=%d bad_data=%d" % [
		_buildingTotal, _buildingSampled, _badFp, _badSolid, _badData])
	Check(_buildingTotal > 0, "liveHasBuildings", str(_buildingTotal))
	Check(_badFp == 0, "liveSampledFootprints", str(_badFp))
	Check(_badSolid == 0, "liveAllSolid", str(_badSolid))
	Check(_badData == 0, "liveDataMatches", str(_badData))

	# 树不长在占地格上（已铺开的视野里抽查）
	Check(NoTreesOnCover(_stream), "liveNoTreeOnFootprint")

	print("PROBE done pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func BuildingRows() -> Array:
	var _path := INTERACT_SHAPES.BUILDINGS_PATH
	if not FileAccess.file_exists(_path):
		return []
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
	if _parsed is Array:
		return _parsed
	if _parsed is Dictionary and (_parsed as Dictionary).get("rows", []) is Array:
		return (_parsed as Dictionary)["rows"]
	return []


## 单元级占地规则：把 shapes 复制一份，注入一个"以后才会加"的假建筑变体。
func ProbeFootprintRules(stream, liveShapes: Dictionary) -> void:
	var _fake: Dictionary = liveShapes.duplicate(true)
	var _keys: Dictionary = _fake.get("buildings", {})
	_keys["prop:manor_probe"] = true
	_fake["buildings"] = _keys
	var _rows: Dictionary = _fake.get("shapes", {})
	var _obj := {"type": "prop", "variant": "manorProbe", "block": true, "x": 10, "y": 10}
	var _tex: Texture2D = load("res://Assets/Resources/Texture/world/props/inn.webp")
	var _spec := {"texture": _tex, "drawn": Rect2(Vector2.ZERO, Vector2(300, 400)),
		"type": "prop", "size": Vector2(300, 400)}
	# 没画红格 → 按立绘落地采样，必须给出非空占地
	_rows["prop:manor_probe"] = {}
	stream.SetInteractShapes(_fake)
	var _sampled: Array = stream.ObjectFootprint(_obj, _spec)
	Check(not _sampled.is_empty(), "unitSampledFootprint", str(_sampled))
	Check(_sampled.has(Vector2i.ZERO) or _sampled.size() >= 1, "unitSampledHasCells")
	# 画了红格 → 必须原样用数据
	_rows["prop:manor_probe"] = {"blocked": [[0, 0], [1, 0], [0, 1]]}
	var _dataFp: Array = stream.ObjectFootprint(_obj, _spec)
	var _okData := _dataFp.size() == 3 and _dataFp.has(Vector2i(0, 0)) \
		and _dataFp.has(Vector2i(1, 0)) and _dataFp.has(Vector2i(0, 1))
	Check(_okData, "unitDataBlockedWins", str(_dataFp))
	# 缺图：占位可见、path 清空
	var _placeholderSpec: Dictionary = stream.ObjectSpec(
		{"type": "prop", "variant": "noSuchVariantProbe", "block": true, "x": 0, "y": 0})
	var _badge: Dictionary = _placeholderSpec.get("badge", {})
	Check(not _badge.is_empty() and str(_placeholderSpec.get("path", "")) == "",
		"unitMissingArtPlaceholder", str(_badge._keys()))
	# 非建筑道具（树）占地规则不变：空
	var _treeSpec := {"texture": _tex, "drawn": Rect2(Vector2.ZERO, Vector2(120, 240)),
		"type": "prop", "size": Vector2(120, 240)}
	_rows["prop:tree_probe"] = {}
	stream.SetInteractShapes(_fake)
	var _treeFp: Array = stream.ObjectFootprint(
		{"type": "prop", "variant": "treeProbe", "block": true, "x": 5, "y": 5}, _treeSpec)
	Check(_treeFp.is_empty(), "unitNonBuildingUntouched", str(_treeFp))
	stream.SetInteractShapes(liveShapes)


## 谁可能把这格放行：列出附近 passage/交互点/点击点覆盖它的物件。
func WhoOpens(shapes: Dictionary, store, cell: Vector2i) -> void:
	for _raw in store.All():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _anchor.x < 0 or maxi(absi(_anchor.x - cell.x), absi(_anchor.y - cell.y)) > 8:
			continue
		var _shape: Dictionary = INTERACT_SHAPES.ShapeOf(shapes, INTERACT_SHAPES.KeyOf(_obj))
		if _shape.is_empty():
			continue
		var _off := cell - _anchor
		var _hits: Array = []
		if INTERACT_SHAPES.PassageOf(_shape).has(_off):
			_hits.append("passage")
		for _rawPoint in [INTERACT_SHAPES.PointOf(_shape), INTERACT_SHAPES.ClickPointOf(_shape)]:
			if _rawPoint is Vector2 and INTERACT_SHAPES.PointCell(_rawPoint) == _off:
				_hits.append("point")
		if not _hits.is_empty():
			print("PROBE   opener %s %s@%s off=%s via=%s" % [str(_obj.get("type", "")),
				str(_obj.get("variant", "")), str(_anchor), str(_off), str(_hits)])


func NoTreesOnCover(stream) -> bool:
	var _covered: Dictionary = stream.CoverAnchors()
	for _rawCell in _covered.keys():
		var _cell: Vector2i = _rawCell
		for _rawT in stream.CellTokens().get(_cell, []):
			if _rawT != null and is_instance_valid(_rawT) \
					and str(_rawT.get_meta("poolKey", "")).begins_with("tree:"):
				print("PROBE tree_on_footprint ", _cell, " ", _rawT.get_meta("poolKey"))
				return false
	return true
