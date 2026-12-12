extends Node

## 临时定位探针：按指定 seed 重生成当前地图，打印出生点/城镇/组的坐标（1 基）。
## 用法：--headless --path <项目> res://tests/GroupLocationProbe.tscn -- --seed=933213648

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const MAP_DOC := preload("res://Assets/Scripts/Adventure/MapDocument.gd")


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _seedValue := 0
	for _raw in OS.get_cmdline_user_args():
		var _arg := str(_raw)
		if _arg.begins_with("--seed="):
			_seedValue = int(_arg.substr(7))
	var _document := MAP_DOC.new()
	var _opened := _document.Open()
	var _options: Dictionary = _document.Options()
	_options["contentMode"] = _document.ContentMode
	_options["fixedMonsters"] = _document.FixedMonsters
	_options["monsterDensity"] = _document.MonsterDensity
	_options["monsterRoster"] = _document.MonsterRoster
	_options["seed"] = _seedValue
	print("LOCATION opened=%s seed=%d size=%dx%d" % [
		str(_opened), _seedValue, int(_options.get("width", 0)), int(_options.get("height", 0))])
	var _map: Dictionary = GEN.Generate(_options)
	print("LOCATION generated objects=%d" % (_map.get("objects", []) as Array).size())
	for _raw in _map.get("starts", []):
		if _raw is Dictionary:
			var _start: Dictionary = _raw
			var _townId := str(_start.get("town", ""))
			var _townCell := Vector2i(-1, -1)
			for _objRaw in _map.get("objects", []):
				if _objRaw is Dictionary and str((_objRaw as Dictionary).get("id", "")) == _townId:
					_townCell = Vector2i(int((_objRaw as Dictionary).get("x", -1)),
						int((_objRaw as Dictionary).get("y", -1)))
			var _hero: Dictionary = _start.get("hero", {})
			print("LOCATION START owner=%s town=%s town_cell=(%d,%d) hero=(%d,%d)" % [
				str(_start.get("owner", "")), _townId,
				_townCell.x + 1, _townCell.y + 1,
				int(_hero.get("x", -1)) + 1, int(_hero.get("y", -1)) + 1])
	for _raw in _map.get("objects", []):
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("group", "")) != "":
			print("LOCATION GROUP_OBJ type=%s variant=%s group=%s cell=(%d,%d)" % [
				str(_obj.get("type", "")), str(_obj.get("variant", "")),
				str(_obj.get("group", "")),
				int(_obj.get("x", -1)) + 1, int(_obj.get("y", -1)) + 1])
	print("LOCATION done")
	get_tree().quit()
