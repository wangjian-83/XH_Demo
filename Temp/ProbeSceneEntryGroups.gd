extends SceneTree

## 只读探针：按角色选择页进游戏的真实入口取生成参数，核对组是否进局。
## 用法：--headless --script res://Temp/probe_scene_entry_groups.gd

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const MAP_DOC := preload("res://Assets/Scripts/Adventure/MapDocument.gd")

const SCENE_PATH := "user://scenes/scene_1024.json"


func _initialize() -> void:
	RunSceneEntry()
	RunTemplateEntry()
	quit(0)


func RunSceneEntry() -> void:
	var _doc = MAP_DOC.new()
	var _ok: bool = _doc.OpenMap(SCENE_PATH)
	Report("场景档", SCENE_PATH, _ok, _doc)


func RunTemplateEntry() -> void:
	var _doc = MAP_DOC.new()
	var _ok: bool = _doc.open()
	Report("当前模板", str(_doc.mapPath), _ok, _doc)


func Report(label: String, path: String, ok: bool, doc) -> void:
	var _options: Dictionary = doc._options()
	_options["contentMode"] = doc.ContentMode
	_options["fixedMonsters"] = doc.FixedMonsters
	_options["monsterDensity"] = doc.MonsterDensity
	_options["monsterRoster"] = doc.MonsterRoster
	_options["seed"] = 777
	var _groups: Array = _options.get("groups", [])
	print("ENTRY %s path=%s ok=%s size=%dx%d groups=%d" % [
		label, path, str(ok), int(_options["width"]), int(_options["height"]), _groups.size()])
	var _job: Variant = GEN.CreateJob(_options)
	var _steps := 0
	while not bool(_job.get("done")):
		_job.call("Step")
		_steps += 1
		if _steps > 40000:
			printerr("ENTRY %s 生成超时" % label)
			return
	var _objects: Array = _job.get("map").get("objects", [])
	var _npcs := 0
	var _grouped := 0
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) == "npc":
			_npcs += 1
		if not str(_obj.get("group", "")).is_empty():
			_grouped += 1
	print("ENTRY %s RESULT objects=%d npcs=%d grouped=%d" % [
		label, _objects.size(), _npcs, _grouped])
