extends Node

## 真世界 NPC 会不会动：装好 WorldView，等读条完。
## 游戏时钟按系统时间走，**晚上 NPC 本来就该回家站着**——所以先把表拨成白天
## （_night_hour=25），再量 10 秒内的单元格变化，避免把"夜里不动"当成卡死。
## 用法：Godot --headless --path . res://tests/NpcMoveProbe.tscn

var view: Node = null
var started := false
var frames := 0


func _ready() -> void:
	if not await Kernel.Boot():
		print("PROBE boot fail")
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
		if frames > 20000:
			print("PROBE load timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().create_timer(0.5).timeout
	var _units: Dictionary = view.get("npc").get("NpcUnits")
	var _before := {}
	for _id in _units.keys():
		var _u: Dictionary = _units[_id]
		_before[_id] = {"cell": _u.get("cell"), "kind": _u.get("aiKind")}
	print("NPC 数=", _units.size())
	var _anyId: String = str(_units.keys()[0])
	var _u0: Dictionary = _units[_anyId]
	var _brain = view.get("npc").get("npcBrain")
	if _brain != null:
		var _actor = _brain.call("NpcActor", _u0)
		var _ctx = _brain.call("NpcCtx", _u0)
		var _svc = AIMgr.Instance
		var _got = _svc.call("ChooseIntent", _actor, _ctx)
		print("直接问一次=", str(_got).substr(0, 300))
		print("ai_paused=", _u0.get("aiPaused"), " near=", _u0.get("aiViewNear"), " walking=", _u0.get("walking"))
	var _clock = view.get("loader").get("clock")
	if _clock != null:
		print("时钟: isDay=", _clock.call("IsDay"), " time=", _clock.call("TimeText"))
		# 强制白天再看一遍：夜晚 NPC 回家站着是正确行为，别把"夜里不动"当成卡死。
		_clock.set("nightHour", 25.0)
	await get_tree().create_timer(10.0).timeout
	var _moved := 0
	for _id in _units.keys():
		var _u: Dictionary = _units[_id]
		var _b: Dictionary = _before.get(_id, {})
		var _movedFlag: bool = str(_b.get("cell")) != str(_u.get("cell"))
		if _movedFlag:
			_moved += 1
		print("  %-14s 移动=%s kind=%s cell=%s->%s" % [str(_id), str(_movedFlag),
			str(_u.get("aiKind")), str(_b.get("cell")), str(_u.get("cell"))])
	print("RESULT: %d/%d 个 NPC 在 10 秒内动过" % [_moved, _units.size()])
	get_tree().quit(0)
