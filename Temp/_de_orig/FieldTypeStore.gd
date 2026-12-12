@tool
extends RefCounted

## 属性字段的类型定义。只给编辑器用，不写 Assets/Config/data，也不参与运行时。
##
## 结构：
##   {
##     "items": {
##       "stats": {
##         "atk":  {"type": "int"},
##         "crit": {"type": "float"},
##         "tag":  {"type": "enum", "options": ["flame", "ice"]}
##       }
##     }
##   }
##
## 类型只约束“值怎么编辑 / 怎么校验”；值本身仍按原 JSON 结构存放。
## enum 的 options 为空时允许先保存，但校验会给 warning。

const DEFAULT_PATH := "res://Addons/data_editor/field_types.json"
const TYPES := ["string", "int", "float", "enum"]

var path := DEFAULT_PATH
var data: Dictionary = {}
var dirty := false
var loadError := ""


func _init(typePath: String = DEFAULT_PATH) -> void:
	path = typePath


func LoadTypes() -> Dictionary:
	data = {}
	dirty = false
	loadError = ""
	if not FileAccess.file_exists(path):
		return {"ok": true, "error": ""}
	var _text := FileAccess.get_file_as_string(path)
	if _text.strip_edges().is_empty():
		return {"ok": true, "error": ""}
	var _parser := JSON.new()
	if _parser.parse(_text) != OK:
		loadError = "字段类型文件解析失败（第 %d 行）：%s" % [_parser.get_error_line(), _parser.get_error_message()]
		return {"ok": false, "error": loadError}
	if not (_parser.data is Dictionary):
		loadError = "字段类型文件根节点不是对象：" + path
		return {"ok": false, "error": loadError}
	data = _parser.data
	return {"ok": true, "error": ""}


func Entry(tableId: String, fieldKey: String, mapKey: String) -> Dictionary:
	var _table: Variant = data.get(tableId, null)
	if not (_table is Dictionary):
		return {}
	var _field: Variant = (_table as Dictionary).get(fieldKey, null)
	if not (_field is Dictionary):
		return {}
	var _spec: Variant = (_field as Dictionary).get(mapKey, null)
	return _spec if _spec is Dictionary else {}


func TypeFor(tableId: String, fieldKey: String, mapKey: String) -> String:
	return str(Entry(tableId, fieldKey, mapKey).get("type", ""))


func OptionsFor(tableId: String, fieldKey: String, mapKey: String) -> Array:
	var _spec := Entry(tableId, fieldKey, mapKey)
	var _options: Variant = _spec.get("options", [])
	if not (_options is Array):
		return []
	var _result: Array = []
	for _option in (_options as Array):
		_result.append(str(_option))
	return _result


func HasTable(tableId: String) -> bool:
	if not data.has(tableId):
		return false
	var _table: Variant = data[tableId]
	return _table is Dictionary and not (_table as Dictionary).is_empty()


func SetEntry(tableId: String, fieldKey: String, mapKey: String, typeName: String, options: Array = []) -> void:
	if not TYPES.has(typeName):
		return
	if not data.has(tableId) or not (data[tableId] is Dictionary):
		data[tableId] = {}
	var _table: Dictionary = data[tableId]
	if not _table.has(fieldKey) or not (_table[fieldKey] is Dictionary):
		_table[fieldKey] = {}
	var _field: Dictionary = _table[fieldKey]
	var _spec: Dictionary = {}
	if _field.get(mapKey, null) is Dictionary:
		_spec = (_field[mapKey] as Dictionary).duplicate(true)
	_spec["type"] = typeName
	if typeName == "enum" or not options.is_empty():
		_spec["options"] = options.duplicate()
	_field[mapKey] = _spec
	dirty = true


func RenameKey(tableId: String, fieldKey: String, oldKey: String, newKey: String) -> void:
	if oldKey == newKey:
		return
	var _table: Variant = data.get(tableId, null)
	if not (_table is Dictionary):
		return
	var _field: Variant = (_table as Dictionary).get(fieldKey, null)
	if not (_field is Dictionary):
		return
	var _fieldDict: Dictionary = _field
	if not _fieldDict.has(oldKey):
		return
	var _rebuilt: Dictionary = {}
	for _key in _fieldDict.keys():
		if str(_key) == oldKey:
			_rebuilt[newKey] = _fieldDict[_key]
		else:
			_rebuilt[_key] = _fieldDict[_key]
	_fieldDict.clear()
	for _key in _rebuilt.keys():
		_fieldDict[_key] = _rebuilt[_key]
	dirty = true


func RemoveKey(tableId: String, fieldKey: String, mapKey: String) -> void:
	var _table: Variant = data.get(tableId, null)
	if not (_table is Dictionary):
		return
	var _field: Variant = (_table as Dictionary).get(fieldKey, null)
	if not (_field is Dictionary):
		return
	var _fieldDict: Dictionary = _field
	if not _fieldDict.has(mapKey):
		return
	_fieldDict.erase(mapKey)
	dirty = true


func Snapshot() -> Dictionary:
	return data.duplicate(true)


func SaveTypes() -> Dictionary:
	var _text := JSON.stringify(data, "  ", false) + "\n"
	if _text.is_empty():
		return {"ok": false, "error": "字段类型序列化失败"}
	if FileAccess.file_exists(path):
		var _oldText := FileAccess.get_file_as_string(path)
		if not _oldText.is_empty():
			var _bak := FileAccess.open(path + ".bak", FileAccess.WRITE)
			if _bak == null:
				return {"ok": false, "error": "无法写类型备份（错误码 %d）" % FileAccess.get_open_error()}
			_bak.store_string(_oldText)
			_bak.flush()
			var _bakError := _bak.get_error()
			_bak.close()
			if _bakError != OK:
				return {"ok": false, "error": "写类型备份失败（错误码 %d）" % _bakError}
	var _file := FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		return {"ok": false, "error": "无法写入 %s（错误码 %d）" % [path, FileAccess.get_open_error()]}
	_file.store_string(_text)
	_file.flush()
	var _writeError := _file.get_error()
	_file.close()
	if _writeError != OK:
		return {"ok": false, "error": "写入 %s 失败（错误码 %d）" % [path, _writeError]}
	var _parser := JSON.new()
	if _parser.parse(FileAccess.get_file_as_string(path)) != OK:
		return {"ok": false, "error": "写入后回读解析失败：" + path}
	if JSON.stringify(_parser.data, "", false) != JSON.stringify(data, "", false):
		return {"ok": false, "error": "写入后回读内容与内存不一致：" + path}
	dirty = false
	return {"ok": true, "error": "", "path": path}
