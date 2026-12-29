extends Node

## P0-4 静态扫描探针：扫描 Assets/Scripts 下非 authority 目录的所有 *Async( 调用，
## 排除函数定义（func ...）与注释行；若未包含 await 关键字则判失败。

const SCAN_ROOT := "res://Assets/Scripts"
const EXCLUDED_DIRS := ["/authority/", "/Core/authority/"]

var violations: Array[String] = []
var checkedCalls := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _regex := RegEx.new()
	_regex.compile("\\b[A-Za-z_][A-Za-z0-9_]*Async\\(")
	ScanDir(SCAN_ROOT, _regex)
	for _v in violations:
		print("[ASYNC_AWAIT_LINT] FAIL missing await: " + _v)
	print("[ASYNC_AWAIT_LINT] checked=%d violations=%d" % [checkedCalls, violations.size()])
	get_tree().quit(0 if violations.is_empty() else 1)


func IsExcluded(path: String) -> bool:
	for _frag in EXCLUDED_DIRS:
		if path.contains(_frag):
			return true
	return false


func ScanDir(dirPath: String, regex: RegEx) -> void:
	var _dir := DirAccess.open(dirPath)
	if _dir == null:
		return
	_dir.list_dir_begin()
	var _name := _dir.get_next()
	while not _name.is_empty():
		if _name.begins_with("."):
			_name = _dir.get_next()
			continue
		var _full := dirPath.path_join(_name)
		if _dir.current_is_dir():
			ScanDir(_full, regex)
		elif _name.ends_with(".gd") and not IsExcluded(_full):
			ScanFile(_full, regex)
		_name = _dir.get_next()
	_dir.list_dir_end()


func ScanFile(filePath: String, regex: RegEx) -> void:
	var _file := FileAccess.open(filePath, FileAccess.READ)
	if _file == null:
		return
	var _lineNo := 0
	while not _file.eof_reached():
		_lineNo += 1
		var _raw := _file.get_line()
		var _trimmed := _raw.strip_edges()
		if _trimmed.is_empty() or _trimmed.begins_with("#"):
			continue
		if _trimmed.begins_with("func ") or _trimmed.begins_with("static func "):
			continue
		var _hit := regex.search(_trimmed)
		if _hit == null:
			continue
		checkedCalls += 1
		if not _trimmed.contains("await "):
			violations.append("%s:%d: %s" % [filePath, _lineNo, _trimmed])
	_file.close()
