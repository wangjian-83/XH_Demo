extends SceneTree

## 配方表探针：表定义齐全、JSON 可加载、新建行默认字段齐全、编辑器脚本能编译。


func _initialize() -> void:
	var _ok := true
	var _schema = load("res://Addons/DataEditor/DataSchema.gd")
	if _schema == null:
		printerr("schema 加载失败")
		quit(1)
		return
	var _wanted := {
		"alchemyRecipes": "alchemy",
		"forgeRecipes": "forge",
		"tailorRecipes": "tailor",
		"talismanRecipes": "talisman",
		"synthRecipes": "synth",
	}
	var _tableIds: Array = []
	for _table in _schema.AllTables():
		_tableIds.append(str(_table.get("id", "")))
	print("表定义数量: ", _tableIds.size())
	for _id in _wanted.keys():
		if not _tableIds.has(_id):
			printerr("缺少表定义: ", _id)
			_ok = false
			continue
		var _path := "res://Assets/Config/data/%s.json" % _id
		if not FileAccess.file_exists(_path):
			printerr("缺少数据文件: ", _path)
			_ok = false
			continue
		var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
		if not (_parsed is Array):
			printerr("根节点不是数组: ", _path)
			_ok = false
		var _table: Dictionary = _schema.GetTable(_id)
		var _row: Dictionary = _schema.MakeRow(_table)
		for _key in ["id", "tag", "name", "door", "output", "materials", "blueprint", "durationSeconds", "workbench"]:
			if not _row.has(_key):
				printerr("make_row 缺字段: %s / %s" % [_id, _key])
				_ok = false
		if str(_row.get("door", "")) != str(_wanted[_id]):
			printerr("门类默认值不对: %s / %s" % [_id, str(_row.get("door", ""))])
			_ok = false
		print("%s: 字段 %d 个, door=%s, workbench=%s" % [
			_id, _row.size(), str(_row.get("door", "")), str(_row.get("workbench", ""))])
	var _page = load("res://Addons/DataEditor/DataEditorPage.gd")
	if _page == null:
		printerr("data_editor_page.gd 编译失败")
		_ok = false
	else:
		print("data_editor_page.gd 编译通过")
	print("CRAFT_SCHEMA_PROBE ", "pASS" if _ok else "fAIL")
	quit(0 if _ok else 1)