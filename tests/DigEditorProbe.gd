extends SceneTree

const SCHEMA = preload("res://Addons/DataEditor/DataSchema.gd")
const STORE = preload("res://Addons/DataEditor/DataStore.gd")
const OUTPUTS_EDITOR = preload("res://Addons/DataEditor/GatherOutputsEditor.gd")
const MAP_GEN_JOB = preload("res://Assets/Scripts/Adventure/MapGenJob.gd")

var passCount := 0
var fail := 0


func _initialize() -> void:
	var _typeTable := SCHEMA.GetTable("dig")
	var _typeFields: Array = []
	for _group in _typeTable.get("groups", []):
		for _field in (_group as Dictionary).get("fields", []):
			_typeFields.append(str((_field as Dictionary).get("key", "")))
	Check(_typeFields.has("id") and _typeFields.has("name") and _typeFields.has("icon"), "挖掘类型表保留类型元数据")
	Check(not _typeFields.has("glowColor"), "挖掘类型表不再选颜色")

	var _dataTable := SCHEMA.GetTable("digLevels")
	var _dataFields: Array = []
	for _group in _dataTable.get("groups", []):
		for _field in (_group as Dictionary).get("fields", []):
			_dataFields.append(str((_field as Dictionary).get("key", "")))
	Check(_dataFields.has("type") and _dataFields.has("quality") and _dataFields.has("outputs"), "挖掘数据表有类型/品级/内容")
	Check(_dataFields.has("outputMode"), "挖掘数据表有内容模式")
	Check(_dataFields.has("levelRange") and not _dataFields.has("levelMin") and not _dataFields.has("levelMax"),
		"等级上下限合并为一个横排字段")
	var _glowHidden := false
	for _group in _dataTable.get("groups", []):
		for _field in (_group as Dictionary).get("fields", []):
			if str((_field as Dictionary).get("key", "")) == "glowColor":
				_glowHidden = bool((_field as Dictionary).get("hidden", false))
	Check(_glowHidden, "旧光晕颜色字段隐藏，不再可编辑")

	var _editor := OUTPUTS_EDITOR.new()
	_editor.Setup({"outputs": []}, ["matWood", "bpAlchemyHealing"], ["木材", "治疗药水图纸"])
	_editor.AddOutput()
	_editor.SetOutputValue(0, "chance", 0.5)
	_editor.SetOutputValue(0, "quantityMode", "random")
	_editor.SetOutputValue(0, "min", 2)
	_editor.SetOutputValue(0, "max", 4)
	var _outputs: Array = _editor.Outputs()
	Check(_outputs.size() == 1, "添加一条盒内内容")
	var _entry: Dictionary = _outputs[0] if not _outputs.is_empty() else {}
	Check(is_equal_approx(float(_entry.get("chance", 0.0)), 0.5), "内容概率写入 0.5")
	Check(str(_entry.get("quantityMode", "")) == "random", "内容数量模式随机")
	Check(int(_entry.get("min", 0)) == 2 and int(_entry.get("max", 0)) == 4, "内容数量范围 2~4")

	var _dir := "user://digEditorTest"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dir))
	var _source := "res://Assets/Config/data/digLevels.json"
	var _target := _dir.path_join("digLevels.json")
	var _file := FileAccess.open(_target, FileAccess.WRITE)
	_file.store_string(FileAccess.get_file_as_string(_source))
	_file.close()
	var _store := STORE.new(_dir)
	_store.LoadAll()
	var _rows: Array = _store.GetData("digLevels")
	Check(not _rows.is_empty(), "临时挖掘数据表加载")
	if not _rows.is_empty():
		_rows[0]["type"] = "宝藏"
		_rows[0]["quality"] = 7
		_rows[0]["outputMode"] = "random"
		_rows[0]["outputs"] = _outputs
		var _saved := _store.SaveTable("digLevels")
		Check(bool(_saved.get("ok", false)), "写盘+回读校验通过")
		var _readback = JSON.parse_string(FileAccess.get_file_as_string(_target))
		var _savedRow: Dictionary = _readback[0] if _readback is Array and not (_readback as Array).is_empty() else {}
		var _savedOutputs: Array = _savedRow.get("outputs", [])
		var _savedEntry: Dictionary = _savedOutputs[0] if not _savedOutputs.is_empty() else {}
		Check(str(_savedRow.get("type", "")) == "宝藏", "读回类型=宝藏")
		Check(int(_savedRow.get("quality", 0)) == 7, "读回品级=7（金）")
		Check(str(_savedRow.get("outputMode", "")) == "random", "读回内容模式=random")
		Check(int(_savedEntry.get("max", 0)) == 4, "读回内容数量上限=4")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_target))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_target + ".bak"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_dir))

	var _job = MAP_GEN_JOB.new()
	var _goldEntry: Dictionary = _job.call("DigEntry", {
		"type": "宝藏", "quality": 7, "hits": 1, "loot": "", "respawnDays": 3,
	}, 1)
	Check(str(_goldEntry.get("glowColor", "")) == "fbbf24", "品级 7 自动取金色光晕")
	var _whiteEntry: Dictionary = _job.call("DigEntry", {
		"type": "宝藏", "quality": 1, "hits": 1, "loot": "", "respawnDays": 3,
	}, 1)
	Check(str(_whiteEntry.get("glowColor", "")) == "ffffff", "品级 1 自动取白色光晕")
	print("DIG_EDITOR_PROBE checks=%d failed=%d" % [passCount, fail])
	quit(0 if fail == 0 else 1)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("PASS " + label)
	else:
		fail += 1
		print("FAIL " + label)