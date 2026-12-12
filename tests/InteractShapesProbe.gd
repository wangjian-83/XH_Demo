extends Node

## 交互设定数据层探针：表行 -> world key / 形状 / 立绘；互斥规则；读写 round-trip。
## 运行：godot --headless --path <项目> res://tests/InteractShapesProbe.tscn

const SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const TMP_BUILDINGS := "user://interact_probe_buildings.json"
const TMP_RESOURCES := "user://interact_probe_resources.json"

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
	Check(SHAPES.WorldKeyForRow("buildings", {"variant": "inn"}) == "prop:inn", "建筑 inn -> prop:inn")
	Check(SHAPES.WorldKeyForRow("buildings", {"variant": "town"}) == "town:gold", "建筑 town（默认金图）-> town:gold")
	Check(SHAPES.WorldKeyForRow("buildings", {"variant": "", "sprite": "art/world/towns/townBlue.webp"}) == "town:blue",
		"府衙行（variant 空 + 蓝城图）-> town:blue")
	Check(SHAPES.KeyOf({"type": "town", "owner": "blue"}) == "town:blue"
		and SHAPES.KeyOf({"type": "town", "owner": "red"}) == "town:gold", "城堡 key 按 owner 分蓝/金")
	Check(SHAPES.WorldKeyForRow("resources", {"kind": "mine"}) == "mine", "资源 mine -> mine")
	Check(SHAPES.WorldKeyForRow("resources", {"kind": "prop", "variant": "treePine"}) == "prop:treePine",
		"资源 tree -> prop:tree_pine")
	Check(SHAPES.KeyOf({"type": "prop", "variant": "inn"}) == "prop:inn", "物件 key")
	Check(SHAPES.KeyOf({"type": "mine", "resource": "gold"}) == "mine", "矿洞 key")

	var _sprites: Dictionary = SHAPES.LoadSprites()
	Check(not _sprites.has("town"), "默认图不产生 town 覆盖（城堡仍按蓝/金各用各的）")

	var _innEntry: Dictionary = SHAPES.CanvasEntry("prop:inn")
	Check(is_equal_approx(float(_innEntry.get("height", 0.0)), 320.0)
		and is_equal_approx(float(_innEntry.get("scale", 0.0)), 1.4), "客栈画布尺寸 320×1.4")
	var _treeEntry: Dictionary = SHAPES.CanvasEntry("prop:treePine")
	Check(is_equal_approx(float(_treeEntry.get("height", 0.0)), 250.0)
		and is_equal_approx(float(_treeEntry.get("scale", 0.0)), 1.0), "松树画布尺寸 250×1.0")
	Check(SHAPES.DefaultArt("town").ends_with("townGold.webp"), "默认城堡图")
	Check(SHAPES.DefaultArt("prop:treePine").ends_with("tree_pine.webp"), "默认树图")

	WriteJson(TMP_BUILDINGS, [{
		"id": "inn", "variant": "inn", "sprite": "art/world/props/innCustom.webp",
		"trigger": "key", "interactRange": 4, "clickRange": 3,
		"interact": {"point": [0, 1], "passage": [[0, 1], [0, 2]],
			"blocked": [[0, 0], [0, 1], [0, 2]]},
	}])
	WriteJson(TMP_RESOURCES, [{
		"id": "mine", "kind": "mine", "variant": "", "sprite": "art/world/towns/mine.webp",
	}])
	var _overrideSprites2 := SHAPES.LoadSprites(TMP_BUILDINGS, TMP_RESOURCES)
	Check(str(_overrideSprites2.get("prop:inn", "")) == "art/world/props/innCustom.webp",
		"行里改成非默认图才产生覆盖")
	var _loaded: Dictionary = SHAPES.LoadShapes(TMP_BUILDINGS, TMP_RESOURCES)
	var _innShape: Dictionary = SHAPES.ShapeOf(_loaded, "prop:inn")
	Check(SHAPES.PointOf(_innShape) == Vector2(0, 1), "表行交互点回读")
	Check(SHAPES.PassageOf(_innShape).size() == 2, "表行通道回读 2 格")
	Check(SHAPES.TriggerOf(_innShape) == "key", "表行触发方式回读 key")
	Check(is_equal_approx(SHAPES.InteractRangeOf(_innShape), 4.0)
		and is_equal_approx(SHAPES.ClickRangeOf(_innShape), 3.0), "表行双半径回读 4/3")
	var _bare := {"point": [0, 1]}
	Check(SHAPES.TriggerOf(_bare) == "mouse", "没写触发方式默认 mouse")
	Check(is_equal_approx(SHAPES.InteractRangeOf(_bare), 3.0), "没写外圈默认 3")
	Check(is_equal_approx(SHAPES.ClickRangeOf(_bare), 2.0), "没写内圈默认 2")
	var _innBlocked: Array = SHAPES.BlockedOf(_innShape)
	Check(_innBlocked.size() == 1 and _innBlocked[0] == Vector2i(0, 0),
		"点/通道把同格障碍剔掉，只剩 (0,0)")
	Check(not SHAPES.HasShape(_loaded, "mine"), "没配 interact 的矿洞不产生形状")
	var _loadedSprites: Dictionary = SHAPES.LoadSprites(TMP_BUILDINGS, TMP_RESOURCES)
	Check(str(_loadedSprites.get("prop:inn", "")) == "art/world/props/innCustom.webp", "表行立绘回读")

	var _rows: Array = []
	for _i in range(6):
		_rows.append({"id": _i + 1, "tag": "t%d" % (_i + 1)})
	_rows.remove_at(4)  # 删掉原 ID 5
	SCHEMA.RenumberIds({"kind": SCHEMA.KIND_LIST, "idKey": "id"}, _rows)
	var _idsOk := true
	for _i in range(_rows.size()):
		if int((_rows[_i] as Dictionary).get("id", 0)) != _i + 1:
			_idsOk = false
	Check(_idsOk and _rows.size() == 5, "删第 5 行后 ID 重排 1..5")
	Check(str((_rows[4] as Dictionary).get("tag", "")) == "t6", "ID 重排但 tag 不变")

	var _overlap := SHAPES.NormalizeShape({"point": [0, 1], "passage": [[0, 1]]})
	Check(SHAPES.PointOf(_overlap) == Vector2(0, 1)
		and SHAPES.PassageOf(_overlap).size() == 1, "交互点和通道可以重叠")
	# 交互点/点击点不再剔同格红格：点只是圆心落点，寻路不用站上去；
	# 剔掉会把建筑立绘中间凿成可走的洞（用户 11-14：从建筑后面走进屋内）。
	var _pointKept := SHAPES.NormalizeShape({"point": [0, 1], "blocked": [[0, 0], [0, 1]]})
	var _keptBlocked: Array = SHAPES.BlockedOf(_pointKept)
	Check(_keptBlocked.size() == 2 and _keptBlocked.has(Vector2i(0, 1)),
		"交互点压着的红格保留，屋内不再被凿洞")
	var _doorPlain := SHAPES.NormalizeShape({
		"point": [0, 1], "door": [0, 0], "blocked": [[0, 0], [0, 1]]})
	var _doorBlocked: Array = SHAPES.BlockedOf(_doorPlain)
	Check(_doorBlocked.size() == 2 and _doorBlocked.has(Vector2i(0, 0)),
		"门不覆盖设定：障碍+门仍是障碍（想可走请叠加通道）")
	var _gateOpen := SHAPES.NormalizeShape({
		"door": [0, 0], "passage": [[0, 0]], "blocked": [[0, 0], [0, 1]]})
	var _gateBlocked: Array = SHAPES.BlockedOf(_gateOpen)
	Check(_gateBlocked.size() == 1 and _gateBlocked[0] == Vector2i(0, 1),
		"通道+门：通道剔同格红格（门可走）")
	var _emptyBlocked := SHAPES.NormalizeShape({"blocked": []})
	Check(SHAPES.HasBlocked(_emptyBlocked), "空 blocked 键保留 = 手动无占地")
	var _tuned := SHAPES.NormalizeShape({
		"point": [0, 1], "trigger": "enter", "interactRange": 5, "clickRange": 4})
	Check(SHAPES.TriggerOf(_tuned) == "enter"
		and is_equal_approx(SHAPES.InteractRangeOf(_tuned), 5.0)
		and is_equal_approx(SHAPES.ClickRangeOf(_tuned), 4.0),
		"normalize 保留触发方式与双半径")

	for _path in [TMP_BUILDINGS, TMP_RESOURCES]:
		if FileAccess.file_exists(_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(_path))


func WriteJson(path: String, data: Array) -> void:
	var _file := FileAccess.open(path, FileAccess.WRITE)
	_file.store_string(JSON.stringify(data, "\t"))
	_file.close()


func Check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
		print("  ok %s" % message)
	else:
		failed += 1
		print("  FAIL %s" % message)
