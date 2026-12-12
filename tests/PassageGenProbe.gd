extends Node

## 通道生成探针：通道保留格内其他物件被清掉；城镇/怪/山石/矿洞保留；无配置零改动。
## 运行：godot --headless --path <项目> res://tests/PassageGenProbe.tscn

const MAP_JOB := preload("res://Assets/Scripts/Adventure/MapGenJob.gd")

var passCount := 0
var fail := 0
var done := false


func _process(_delta: float) -> void:
	if done:
		return
	done = true
	Run()
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Run() -> void:
	var _shapes := {"version": 1, "shapes": {
		"prop:inn": {"passage": [[0, 1], [0, 2], [1, 0], [-1, 0], [2, 0], [-1, 1], [1, 1]]},
		"prop:pavilion": {"passage": [[0, 1]]},
	}}
	var _objects: Array = [
		Obj("inn1", "prop", 10, 10, "inn"),
		Obj("tree1", "prop", 10, 11, "treePine"),
		Obj("mine1", "mine", 10, 12, ""),
		Obj("mon1", "monster", 11, 10, ""),
		Obj("mtn1", "mountain", 9, 10, ""),
		Obj("chest1", "chest", 10, 14, ""),
		Obj("pav1", "prop", 12, 10, "pavilion"),
		Obj("bush1", "prop", 9, 11, "bushClump", false),
		Obj("res1", "resource", 11, 11, ""),
	]
	var _job = Job(_objects)
	_job.ClearInteractPassages(_shapes)
	var _left: Array = _job.get("objects")
	var _ids := Ids(_left)
	Check(not _ids.has("tree1"), "通道内的封路树被清掉")
	Check(_ids.has("bush1"), "通道内的不封路灌木保留")
	Check(_ids.has("res1"), "通道内的资源点保留")
	Check(_ids.has("mine1"), "通道内的矿洞保留（11-05 矿洞规则：压红格也不删）")
	Check(_ids.has("inn1"), "通道主人自己保留")
	Check(_ids.has("pav1"), "自己也有通道的物件不删（防同类互删成片）")
	Check(_ids.has("mon1"), "通道内的怪保留")
	Check(_ids.has("chest1"), "通道外的宝箱保留")
	Check(_ids.has("mtn1"), "通道内的山体不删（地形件）")
	var _occupied: Dictionary = _job.get("occupied")
	Check(not _occupied.has(Vector2i(10, 11)), "_occupied 清掉树格")
	Check(_occupied.has(Vector2i(10, 12)), "_occupied 保留矿洞格")
	Check(_occupied.has(Vector2i(10, 14)), "_occupied 宝箱格保留")

	var _noShapes: Array = [
		Obj("inn1", "prop", 10, 10, "inn"),
		Obj("tree1", "prop", 10, 11, "treePine"),
	]
	var _job2 = Job(_noShapes)
	_job2.ClearInteractPassages({"version": 1, "shapes": {}})
	Check((_job2.get("objects") as Array).size() == 2, "没通道配置时物件数不变")

	var _pointOnly: Array = [
		Obj("inn1", "prop", 10, 10, "inn"),
		Obj("tree1", "prop", 10, 11, "treePine"),
	]
	var _job3 = Job(_pointOnly)
	_job3.ClearInteractPassages({"version": 1, "shapes": {
		"prop:inn": {"point": [0, 1]},
	}})
	# 交互点所在格也要站得住：封路的树占着门点会被清掉。
	Check((_job3.get("objects") as Array).size() == 1, "只设交互点：点格也挡封路物件")


func Job(objects: Array):
	var _job = MAP_JOB.new()
	_job.set("_objects", objects)
	_job.set("_width", 64)
	_job.set("_height", 64)
	var _occupied := {}
	for _raw in objects:
		var _obj: Dictionary = _raw
		_occupied[Vector2i(int(_obj["x"]), int(_obj["y"]))] = str(_obj["id"])
	_job.set("_occupied", _occupied)
	return _job


func Obj(id: String, type: String, x: int, y: int, variant: String, block := true) -> Dictionary:
	var _obj := {"id": id, "type": type, "x": x, "y": y, "name": id}
	if type == "prop":
		_obj["block"] = block
	if not variant.is_empty():
		_obj["variant"] = variant
	return _obj


func Ids(objects: Array) -> Dictionary:
	var _out := {}
	for _raw in objects:
		if _raw is Dictionary:
			_out[str((_raw as Dictionary).get("id", ""))] = true
	return _out


func Check(ok: bool, message: String) -> void:
	if ok:
		passCount += 1
		print("  ok %s" % message)
	else:
		fail += 1
		print("  FAIL %s" % message)
