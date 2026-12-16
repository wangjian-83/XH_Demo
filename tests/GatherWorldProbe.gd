extends Node

## 采集读条世界探针：真实世界找树/石 → 传送到旁边 → input_interact → 读条出现 →
## 读条结束物件被删，奖励入账。运行 headless。
## Godot_v4.5.2... --headless --path <项目> res://tests/GatherWorldProbe.tscn

const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

var view: Node = null
var frames := 0
var started := false
var passCount := 0
var fail := 0


func _ready() -> void:
	if not await Kernel.Boot():
		push_error("Kernel 启动失败")
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	view = _packed.instantiate()
	add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if view.get("loaded") != true:
		if frames > 12000:
			print("PROBE timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().create_timer(0.5).timeout
	var _store = view.get("loader").get("objectStore")
	var _target: Dictionary = {}
	for _raw in _store.All():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _type := str(_obj.get("type", ""))
		if _type == "prop" and MODEL_DEFINE.TREE_PROPS.has(str(_obj.get("variant", ""))):
			_target = _obj
			break
		if _type == "rock" or _type == "mountain":
			_target = _obj
			break
	Check(not _target.is_empty(), "世界里能找到可采的树/石")
	if _target.is_empty():
		Finish()
		return
	var _cell := Vector2i(int(_target.get("x", -1)), int(_target.get("y", -1)))
	var _stand := Vector2i(-1, -1)
	for _radius in range(1, 3):
		for _offset in [
			Vector2i(_radius, 0), Vector2i(-_radius, 0), Vector2i(0, _radius), Vector2i(0, -_radius),
			Vector2i(_radius, _radius), Vector2i(-_radius, _radius),
			Vector2i(_radius, -_radius), Vector2i(-_radius, -_radius),
		]:
			var _candidate: Vector2i = _cell + (_offset as Vector2i)
			if view.call("InteractionCellWalkable", _candidate) == true and not _store.Has(_candidate):
				_stand = _candidate
				break
		if _stand.x >= 0:
			break
	Check(_stand.x >= 0, "目标旁边有可站格")
	if _stand.x < 0:
		Finish()
		return
	var _before: int = int(_store.Count())
	view.get("inputView").call("TeleportHero", _stand)
	await get_tree().process_frame
	await get_tree().process_frame
	var _ok = view.call("InputInteract")
	Check(_ok == true, "E 受理采集")
	await get_tree().create_timer(0.25).timeout
	var _loading = view.get("hudView").get("gatherLoading")
	Check(_loading != null and is_instance_valid(_loading)
		and _loading.call("IsRunning") == true, "采集读条正在跑")
	await get_tree().create_timer(1.5).timeout
	Check(_store.Count() == _before - 1, "读条结束后物件被采集掉（%d → %d）" % [_before, _store.Count()])
	if _loading != null and is_instance_valid(_loading):
		Check(_loading.call("IsRunning") == false, "读条已结束")
	Finish()


func Finish() -> void:
	print("PROBE gather_world done pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		print("PROBE %s FAIL" % label)
