extends Node

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"

var view: Node = null
var frames := 0
var started := false
var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	if not await Kernel.Boot():
		get_tree().quit(1)
		return
	var _packed := load(WORLD_SCENE) as PackedScene
	view = _packed.instantiate()
	add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if view.get("loaded") != true:
		if frames > 20000:
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	var _store = view.get("loader").get("objectStore")
	var _elite: Dictionary = {}
	for _raw in _store.All():
		if _raw is Dictionary and str((_raw as Dictionary).get("worldAi", "")) == "enemyHeroBt":
			_elite = _raw as Dictionary
			break
	Check(not _elite.is_empty(), "找到精英")
	if _elite.is_empty():
		Finish()
		return
	var _eliteCell := Vector2i(int(_elite.get("x", -1)), int(_elite.get("y", -1)))
	var _resourceCell := Vector2i(-1, -1)
	for _offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var _candidate := _eliteCell + _offset
		if _store.At(_candidate).is_empty():
			_resourceCell = _candidate
			break
	Check(_resourceCell.x >= 0, "精英旁有可放测试资源的空格")
	if _resourceCell.x < 0:
		Finish()
		return
	var _data = DataMgr.Instance
	var _itemsBefore := ItemCount(_data)
	var _resource := {"id": "enemyGatherProbe", "type": "resource", "x": _resourceCell.x,
		"y": _resourceCell.y, "resource": "mine", "name": "测试矿"}
	Check(_store.Add(_resource), "测试资源进入世界仓库")
	var _bridge = view.get("_monster")
	Check(_bridge.has_method("MonsterWorkPoint"), "怪物桥提供精英工作点查询")
	Check(_bridge.has_method("MonsterConsumeResource"), "怪物桥提供敌方资源消耗入口")
	if _bridge.has_method("MonsterWorkPoint"):
		var _point: Vector2i = _bridge.call("MonsterWorkPoint", _elite)
		Check(_point.x >= 0 and maxi(absi(_point.x - _resourceCell.x), absi(_point.y - _resourceCell.y)) <= 1,
			"工作点位于资源旁")
	if _bridge.has_method("MonsterConsumeResource"):
		Check(bool(_bridge.call("MonsterConsumeResource", _elite)), "敌方执行模仿采集")
	Check(_store.At(_resourceCell).is_empty(), "资源从共享世界消失")
	Check(ItemCount(_data) == _itemsBefore, "玩家背包不获得资源")
	Finish()


func ItemCount(data) -> int:
	var _total := 0
	for _row in data.Table("items"):
		if _row is Dictionary:
			_total += data.CountItem(str((_row as Dictionary).get("id", "")))
	return _total


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("PROBE %s FAIL" % label)


func Finish() -> void:
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
