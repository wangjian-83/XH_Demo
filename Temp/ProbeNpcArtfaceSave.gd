extends SceneTree

## 用数据编辑器自己的 Store/校验链写人物表：给所有人物补 art_face=left，沈药师改 right。
## 用法：--headless --script res://Temp/probe_npc_artface_save.gd [-- --dry]

const DATA_STORE := preload("res://Addons/DataEditor/DataStore.gd")
const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const VALIDATOR := preload("res://Addons/DataEditor/DataValidator.gd")

const TABLE_ID := "npcs"
const RIGHT_FACING := ["npcHerbMaster"]


func _initialize() -> void:
	var _dry := OS.get_cmdline_user_args().has("--dry")
	var _store = DATA_STORE.new()
	var _loaded: Dictionary = _store.LoadAll()
	print("EDITOR tables=%d load_errors=%d" % [_store.tables.size(), (_loaded.get("errors", {}) as Dictionary).size()])
	if not _store.HasTable(TABLE_ID):
		printerr("EDITOR npcs 表未加载")
		quit(1)
		return
	var _rows: Array = _store.GetData(TABLE_ID)
	for _raw in _rows:
		if _raw is Dictionary:
			var _row: Dictionary = _raw
			_row["artFace"] = "right" if RIGHT_FACING.has(str(_row.get("id", ""))) else "left"
	var _table: Dictionary = SCHEMA.GetTable(TABLE_ID)
	SCHEMA.PrepareForSave(_table, _store.GetData(TABLE_ID))
	var _findings: Array = VALIDATOR.Validate(_store.tables, _store.baseDir, {})
	var _errors := VALIDATOR.CountLevel(_findings, "error")
	var _warnings := VALIDATOR.CountLevel(_findings, "warning")
	print("EDITOR validate errors=%d warnings=%d" % [_errors, _warnings])
	for _finding in _findings:
		if str(_finding.get("level", "")) == "error":
			print("EDITOR ERROR table=%s row=%s field=%s %s" % [
				str(_finding.get("table", "")), str(_finding.get("row", "")),
				str(_finding.get("field", "")), str(_finding.get("message", ""))])
		elif str(_finding.get("level", "")) == "warning":
			print("EDITOR WARN table=%s row=%s field=%s %s" % [
				str(_finding.get("table", "")), str(_finding.get("row", "")),
				str(_finding.get("field", "")), str(_finding.get("message", ""))])
	var _artRows := 0
	for _raw in _rows:
		if _raw is Dictionary and not str((_raw as Dictionary).get("artFace", "")).is_empty():
			_artRows += 1
	print("EDITOR art_face rows=%d/%d" % [_artRows, _rows.size()])
	if _dry:
		print("EDITOR dry：未写盘")
		quit(0)
		return
	if _errors > 0:
		printerr("EDITOR 有校验错误，按编辑器口径不写盘")
		quit(1)
		return
	var _result: Dictionary = _store.SaveTable(TABLE_ID)
	print("EDITOR save ok=%s path=%s backup=%s bytes=%d error=%s" % [
		str(_result.get("ok", false)), str(_result.get("path", "")),
		str(_result.get("backup", "")), int(_result.get("bytes", 0)),
		str(_result.get("error", ""))])
	quit(0 if bool(_result.get("ok", false)) else 1)
