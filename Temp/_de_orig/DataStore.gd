@tool
extends RefCounted

## 数据编辑器的磁盘层：按 schema 读取 / 保存 Assets/Config/data 下的 JSON。
## 写入必须由页面按钮触发；每次写盘前把旧文件复制为 <文件名>.bak，写完回读校验。
## base_dir 可换成 user:// 临时目录，测试用，不碰真实内容。

const SCHEMA = preload("res://Addons/DataEditor/DataSchema.gd")

const DEFAULT_DIR := "res://Assets/Config/data"
const BACKUP_SUFFIX := ".bak"

var baseDir := DEFAULT_DIR
var tables: Dictionary = {}
var loadErrors: Dictionary = {}
var lastBackup: Dictionary = {}


func _init(dir: String = DEFAULT_DIR) -> void:
	baseDir = dir


func PathFor(table: Dictionary) -> String:
	var _fileName := str(table.get("path", "")).get_file()
	return baseDir.path_join(_fileName)


func BackupPath(table: Dictionary) -> String:
	return PathFor(table) + BACKUP_SUFFIX


func LoadAll() -> Dictionary:
	tables.clear()
	loadErrors.clear()
	for _table in SCHEMA.AllTables():
		var _tableId := str(_table.get("id", ""))
		var _result := LoadTable(_table)
		if bool(_result.get("ok", false)):
			tables[_tableId] = _result.get("data")
		else:
			loadErrors[_tableId] = str(_result.get("error", "读取失败"))
	SCHEMA.NormalizeIntData(tables)
	return {"ok": loadErrors.is_empty(), "errors": loadErrors.duplicate()}


func LoadTable(table: Dictionary) -> Dictionary:
	var _path := PathFor(table)
	if not FileAccess.file_exists(_path):
		return {"ok": false, "error": "文件不存在：" + _path, "data": null}
	var _file := FileAccess.open(_path, FileAccess.READ)
	if _file == null:
		return {"ok": false, "error": "无法读取 %s（错误码 %d）" % [_path, FileAccess.get_open_error()], "data": null}
	var _text := _file.get_as_text()
	_file.close()
	var _parsed := JSON.new()
	var _err := _parsed.parse(_text)
	if _err != OK:
		return {
			"ok": false,
			"error": "JSON 解析失败（第 %d 行）：%s" % [_parsed.get_error_line(), _parsed.get_error_message()],
			"data": null,
		}
	var _value: Variant = _parsed.data
	var _kind := str(table.get("kind", SCHEMA.KIND_LIST))
	if _kind == SCHEMA.KIND_LIST:
		if not (_value is Array):
			return {"ok": false, "error": "根节点应为数组：%s" % _path, "data": null}
		var _rows: Array = _value
		for _index in range(_rows.size()):
			if not (_rows[_index] is Dictionary):
				return {"ok": false, "error": "第 %d 项不是对象：%s" % [_index + 1, _path], "data": null}
		return {"ok": true, "error": "", "data": _rows}
	if not (_value is Dictionary):
		return {"ok": false, "error": "根节点应为对象：%s" % _path, "data": null}
	return {"ok": true, "error": "", "data": _value}


func GetData(tableId: String) -> Variant:
	return tables.get(tableId, null)


func HasTable(tableId: String) -> bool:
	return tables.has(tableId)


func ExistingIds(tableId: String) -> Array:
	var _table := SCHEMA.GetTable(tableId)
	var _data: Variant = tables.get(tableId, null)
	var _result: Array = []
	if _table.is_empty() or _data == null:
		return _result
	if str(_table.get("kind", "")) == SCHEMA.KIND_DICT:
		for _key in (_data as Dictionary).keys():
			_result.append(str(_key))
		return _result
	if str(_table.get("kind", "")) == SCHEMA.KIND_SINGLE:
		var _rowId := SCHEMA.RowId(_table, _data)
		if not _rowId.is_empty():
			_result.append(_rowId)
		return _result
	for _row in (_data as Array):
		if _row is Dictionary:
			var _rowId := SCHEMA.RowId(_table, _row)
			if not _rowId.is_empty():
				_result.append(_rowId)
	return _result


## 表 id -> {行 id: 显示名}，引用下拉和校验共用。
func RefIndex() -> Dictionary:
	var _result: Dictionary = {}
	for _table in SCHEMA.AllTables():
		var _tableId := str(_table.get("id", ""))
		var _names: Dictionary = {}
		var _data: Variant = tables.get(_tableId, null)
		if _data == null:
			_result[_tableId] = _names
			continue
		if str(_table.get("kind", "")) == SCHEMA.KIND_DICT:
			for _key in (_data as Dictionary).keys():
				_names[str(_key)] = str(_key)
		elif str(_table.get("kind", "")) == SCHEMA.KIND_SINGLE:
			var _rowId := SCHEMA.RowId(_table, _data)
			if not _rowId.is_empty():
				_names[_rowId] = SCHEMA.RowName(_table, _data)
		else:
			for _row in (_data as Array):
				if _row is Dictionary:
					var _rowId := SCHEMA.RowId(_table, _row)
					if not _rowId.is_empty():
						_names[_rowId] = SCHEMA.RowName(_table, _row)
		_result[_tableId] = _names
	return _result


func SaveTable(tableId: String) -> Dictionary:
	var _table := SCHEMA.GetTable(tableId)
	if _table.is_empty():
		return {"ok": false, "error": "未知表：" + tableId}
	if not tables.has(tableId):
		return {"ok": false, "error": "表未加载：" + tableId}
	var _path := PathFor(_table)
	var _value: Variant = tables[tableId]
	var _text := JSON.stringify(_value, "  ", false) + "\n"
	if _text.is_empty() or _text == "\n":
		return {"ok": false, "error": "JSON 序列化失败：" + tableId}

	var _backupResult := WriteBackup(_table, _path)
	if not bool(_backupResult.get("ok", false)):
		return _backupResult

	var _file := FileAccess.open(_path, FileAccess.WRITE)
	if _file == null:
		return {"ok": false, "error": "无法写入 %s（错误码 %d）" % [_path, FileAccess.get_open_error()]}
	_file.store_string(_text)
	_file.flush()
	var _writeError := _file.get_error()
	_file.close()
	if _writeError != OK:
		return {"ok": false, "error": "写入 %s 失败（错误码 %d）" % [_path, _writeError]}

	var _verify := VerifyFile(_table, _path, _value)
	if not bool(_verify.get("ok", false)):
		var _restore := RestoreBackup(_table, _path)
		var _suffix := ""
		if bool(_restore.get("ok", false)):
			_suffix = "；已从 .bak 恢复旧文件"
		else:
			_suffix = "；恢复失败：" + str(_restore.get("error", ""))
		return {"ok": false, "error": str(_verify.get("error", "回读失败")) + _suffix}

	return {
		"ok": true,
		"error": "",
		"path": _path,
		"backup": str(_backupResult.get("backup", "")),
		"bytes": _text.to_utf8_buffer().size(),
	}


func WriteBackup(table: Dictionary, path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": true, "backup": ""}
	var _oldText := FileAccess.get_file_as_string(path)
	if _oldText.is_empty():
		return {"ok": false, "error": "旧文件为空，已拒绝覆盖：" + path}
	var _bak := BackupPath(table)
	var _file := FileAccess.open(_bak, FileAccess.WRITE)
	if _file == null:
		return {"ok": false, "error": "无法写备份 %s（错误码 %d）" % [_bak, FileAccess.get_open_error()]}
	_file.store_string(_oldText)
	_file.flush()
	var _err := _file.get_error()
	_file.close()
	if _err != OK:
		return {"ok": false, "error": "写备份失败 %s（错误码 %d）" % [_bak, _err]}
	lastBackup[table.get("id", "")] = _bak
	return {"ok": true, "backup": _bak}


func VerifyFile(table: Dictionary, path: String, expected: Variant) -> Dictionary:
	var _text := FileAccess.get_file_as_string(path)
	if _text.is_empty():
		return {"ok": false, "error": "写入后回读为空：" + path}
	var _parsed := JSON.new()
	if _parsed.parse(_text) != OK:
		return {
			"ok": false,
			"error": "写入后回读解析失败（第 %d 行）：%s" % [_parsed.get_error_line(), _parsed.get_error_message()],
		}
	var _actual: Variant = _parsed.data
	var _expectedKind := str(table.get("kind", ""))
	if _expectedKind == SCHEMA.KIND_LIST and not (_actual is Array):
		return {"ok": false, "error": "写入后回读根节点不是数组：" + path}
	if _expectedKind != SCHEMA.KIND_LIST and not (_actual is Dictionary):
		return {"ok": false, "error": "写入后回读根节点不是对象：" + path}
	var _expectedText := JSON.stringify(expected, "", false)
	var _expectedRoundtrip: Variant = JSON.parse_string(_expectedText)
	var _canonicalExpected := JSON.stringify(_expectedRoundtrip, "", false)
	var _actualText := JSON.stringify(_actual, "", false)
	if _canonicalExpected != _actualText:
		return {"ok": false, "error": "写入后回读内容与内存不一致：" + path}
	return {"ok": true, "error": ""}


func RestoreBackup(table: Dictionary, path: String) -> Dictionary:
	var _bak := BackupPath(table)
	if not FileAccess.file_exists(_bak):
		return {"ok": false, "error": "没有 .bak 可恢复：" + _bak}
	var _text := FileAccess.get_file_as_string(_bak)
	if _text.is_empty():
		return {"ok": false, "error": ".bak 为空：" + _bak}
	var _file := FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		return {"ok": false, "error": "恢复时无法写入 %s（错误码 %d）" % [path, FileAccess.get_open_error()]}
	_file.store_string(_text)
	_file.flush()
	var _err := _file.get_error()
	_file.close()
	if _err != OK:
		return {"ok": false, "error": "恢复写入失败（错误码 %d）" % _err}
	return {"ok": true, "error": ""}
