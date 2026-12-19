extends Node

## 洞（副本FB）编辑器与数据探针：验证「副本」数据表、交互画布键、随机地图「洞」模块折叠与存取往返。

const PANEL_SCENE := preload("res://Addons/RandomMapEditor/MapEditorPanel.tscn")
const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const DATA_STORE := preload("res://Addons/DataEditor/DataStore.gd")
const SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const DATA_EDITOR_PAGE := preload("res://Addons/DataEditor/DataEditorPage.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	TestSchema()
	TestDataStore()
	TestShapes()
	await TestPanel()
	Finish()


func TestSchema() -> void:
	var _table: Dictionary = SCHEMA.GetTable("caves")
	Check(not _table.is_empty(), "数据编辑器存在 caves 表")
	Check(str(_table.get("label", "")) == "副本", "caves 页签标签为 副本")
	var _fieldMap: Dictionary = SCHEMA.FieldMap(_table)
	for _key in ["id", "name", "variant", "icon", "sprite", "artWidth", "artHeight", "artOffsetX", "artOffsetY", "desc", "trigger", "interactRange", "clickRange", "interact", "sceneMode", "sceneId"]:
		Check(_fieldMap.has(_key), "caves 表含字段 " + _key)
	var _row: Dictionary = SCHEMA.MakeRow(_table)
	Check(str(_row.get("name", "")) == "新副本", "新建副本周默认名 新副本")
	Check(str(_row.get("sceneMode", "")) == "fixed", "新建副本周默认进入模式 fixed")
	Check(str(_row.get("trigger", "")) == "mouse", "新建副本周默认触发方式 mouse")
	var _page = DATA_EDITOR_PAGE.new()
	Check(bool(_page.IsShapeTable("caves")), "数据编辑器把 caves 表挂交互画布")
	_page.free()


func TestDataStore() -> void:
	var _dirPath := "user://cave_module_probe"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dirPath))
	var _filePath := _dirPath + "/caves.json"
	var _file := FileAccess.open(_filePath, FileAccess.WRITE)
	Check(_file != null, "临时 caves.json 可创建")
	if _file != null:
		_file.store_string("[]\n")
		_file.close()
	var _table: Dictionary = SCHEMA.GetTable("caves")
	var _store = DATA_STORE.new(_dirPath)
	var _loaded: Dictionary = _store.LoadTable(_table)
	Check(bool(_loaded.get("ok", false)), "DataStore 能读取临时 caves 表")
	var _row: Dictionary = SCHEMA.MakeRow(_table)
	_row["name"] = "测试洞"
	_row["variant"] = "testCave"
	_row["sprite"] = "art/world/props/cottage.webp"
	_row["sceneMode"] = "fixed"
	_row["sceneId"] = "RoomDefault"
	SCHEMA.PrepareForSave(_table, [_row])
	_store.tables["caves"] = [_row]
	var _saved: Dictionary = _store.SaveTable("caves")
	Check(bool(_saved.get("ok", false)), "DataStore 能保存 caves 表并回读校验")
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_filePath))
	Check(_parsed is Array and (_parsed as Array).size() == 1, "caves.json 落盘后回读 1 行")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_filePath))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_filePath + ".bak"))


func TestShapes() -> void:
	Check(SHAPES.WorldKeyForRow("caves", {"variant": "caveA"}) == "cave:caveA", "副本行世界键按 cave:<variant>")
	Check(SHAPES.WorldKeyForRow("caves", {"id": 7}) == "cave:7", "副本 variant 空时世界键退回 ID")
	Check(SHAPES.KeyOf({"type": "cave", "variant": "caveA"}) == "cave:caveA", "运行时洞穴物件键 cave:<variant>")
	Check(SHAPES.DefaultArt("cave:caveA") == "art/world/caves/caveA.webp", "副本默认立绘按 cave 键拼路径")
	var _entry: Dictionary = SHAPES.CanvasEntry("cave:caveA")
	Check(float(_entry.get("height", 0.0)) > 0.0 and float(_entry.get("scale", 0.0)) > 0.0, "副本画布规格有效")
	var _tables: Array = SHAPES.Tables("b", "r", "s")
	Check(_tables.size() == 4 and str((_tables[1] as Array)[0]) == "caves", "InteractShapes 四表加载含 caves")


func TestPanel() -> void:
	# 临时副本表: 第一行带空 tag(数据编辑器保存的新行格式), 第二行带 tag
	var _tempPath := "user://cave_module_probe/caves_table.json"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://cave_module_probe"))
	var _file := FileAccess.open(_tempPath, FileAccess.WRITE)
	if _file != null:
		_file.store_string(JSON.stringify([
			{"id": 1, "name": "测试洞", "tag": "", "variant": "testCave"},
			{"id": 2, "name": "测试洞二", "tag": "tagCave", "variant": ""},
		]))
		_file.close()
	var _panel = PANEL_SCENE.instantiate()
	add_child(_panel)
	await get_tree().process_frame
	_panel.set("cavesPath", _tempPath)
	var _rowsLoaded: Array = _panel.call("CaveTableRows")
	Check(_rowsLoaded.size() == 2, "空 tag 的副本行不会被过滤（读回 2 行）")
	var _toggle = _panel.get("caveToggle")
	var _body = _panel.get("caveBody")
	var _list = _panel.get("caveList")
	var _addButton = _panel.get("addCaveButton")
	Check(_toggle != null and _body != null and _list != null and _addButton != null, "面板存在洞模块折叠开关/容器/列表/添加按钮")
	if _toggle == null or _body == null or _list == null or _addButton == null:
		_panel.queue_free()
		return
	Check(not _body.visible, "洞模块默认收起")
	_toggle.emit_signal("pressed")
	Check(_body.visible, "点折叠开关展开洞模块")
	_toggle.emit_signal("pressed")
	Check(not _body.visible, "再点折叠开关收起洞模块")
	_toggle.emit_signal("pressed")
	_panel.call("ApplyCaves", [{"caveId": "测试洞", "npc": "npcXingjiao", "x": 12, "y": 34, "npcX": 1, "npcY": 2}])
	Check(_list.get_child_count() == 1, "ApplyCaves 回填 1 条洞元素")
	var _rows: Array = _panel.call("CollectCaveRows")
	Check(_rows.size() == 1, "CollectCaveRows 收集 1 条")
	if _rows.size() == 1:
		var _row: Dictionary = _rows[0]
		Check(str(_row.get("caveId", "")) == "测试洞", "收集 caveId")
		Check(str(_row.get("npc", "")) == "npcXingjiao", "收集附加 NPC")
		Check(int(_row.get("x", -1)) == 12 and int(_row.get("y", -1)) == 34, "收集洞固定坐标 X/Y")
		Check(int(_row.get("npcX", -1)) == 1 and int(_row.get("npcY", -1)) == 2, "收集附加 NPC 局部坐标")
	var _card = _list.get_child(0)
	var _fix = _card.get_meta("fix", null)
	if _fix is CheckBox:
		_fix.set_pressed_no_signal(false)
		_fix.emit_signal("toggled", false)
	var _attach = _card.get_meta("attach", null)
	if _attach is OptionButton:
		_attach.select(0)
		_attach.emit_signal("item_selected", 0)
	var _rows2: Array = _panel.call("CollectCaveRows")
	Check(_rows2.size() == 1 and not (_rows2[0] as Dictionary).has("x") and not (_rows2[0] as Dictionary).has("y"), "未定位时不写 x/y")
	Check(_rows2.size() == 1 and not (_rows2[0] as Dictionary).has("npc") and not (_rows2[0] as Dictionary).has("npcX"), "取消附加后不写 NPC 字段")
	_addButton.emit_signal("pressed")
	Check(_list.get_child_count() == 2, "点 + 洞 能新增一条元素行")
	var _map := {"options": {}}
	_panel.set("map", _map)
	_panel.call("ApplyParamsToMap")
	var _mapAfter: Dictionary = _panel.get("map")
	Check(_mapAfter.get("caves") is Array and (_mapAfter.get("caves") as Array).size() == 2, "ApplyParamsToMap 把洞模块写进地图 caves")
	_panel.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_tempPath))


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
