extends Node

## 端到端探针：NPC 交互按住 → 玩家在身边不动 → 离开 5 秒后恢复原 AI。
## 用法：--headless --path <项目> res://Temp/probe_npc_dialogue_pause.tscn -- --seed=777

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const SCENE_PATH := "user://scenes/scene_1024.json"
const TOPICS_CONST := preload("res://Assets/Scripts/Core/events/Topics.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("PAUSEPROBE PASS %s" % label)
	else:
		fail += 1
		print("PAUSEPROBE FAIL %s" % label)


func Run() -> void:
	get_tree().create_timer(360.0).timeout.connect(func() -> void:
		print("PAUSEPROBE WATCHDOG")
		get_tree().quit(1))
	Kernel.Saves.SlotId = "pauseProbe"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	await Kernel.Boot()
	AdventureMgr.Instance.SetPendingMapPath(SCENE_PATH)
	var _packed := load(WORLD_SCENE) as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	var _view: Node = _packed.instantiate()
	_host.add_child(_view)
	var _started := Time.get_ticks_msec()
	while not bool(_view.get("loaded")) and Time.get_ticks_msec() - _started < 300000:
		await get_tree().process_frame
	if not bool(_view.get("loaded")):
		print("PAUSEPROBE FAIL load")
		get_tree().quit(1)
		return
	var _npcView: Node = _view.get("_npc")
	var _units: Dictionary = _npcView.get("npcUnits")
	var _unit: Dictionary = {}
	for _key in _units.keys():
		var _u: Dictionary = _units[_key]
		if str((_u.get("row", {}) as Dictionary).get("id", "")) == "npcHerbMaster":
			_unit = _u
			break
	if _unit.is_empty():
		print("PAUSEPROBE FAIL no herb master")
		get_tree().quit(1)
		return
	var _control = _unit["control"]
	var _cell0: Vector2i = _control.CurrentCell()
	# 玩家先站到 NPC 身边（按住期间必须近距离）：直接传送到 NPC 格旁。
	Kernel.Events.Dispatch(TOPICS_CONST.TELEPORT_REQUESTED, {"cell": _cell0 + Vector2i(1, 0)})
	await get_tree().create_timer(0.3).timeout
	# 1) 交互请求（对话 / 直接触发商店·传授 / NPC 主动搭话都走这条）
	Kernel.Events.Dispatch(TOPICS_CONST.NPC_TALK_REQUESTED, {"object": _unit["obj"]})
	await get_tree().create_timer(0.2).timeout
	Check(bool(_unit.get("aiPaused", false)) and bool(_unit.get("holdByPlayer", false)),
		"交互后按住（paused=%s hold=%s）" % [
			str(_unit.get("aiPaused", false)), str(_unit.get("holdByPlayer", false))])
	var _cellA: Vector2i = _control.CurrentCell()
	await get_tree().create_timer(4.0).timeout
	Check(_control.CurrentCell() == _cellA and not _control.IsMoving(),
		"玩家在身边 4 秒：NPC 不动（%s → %s）" % [str(_cellA), str(_control.CurrentCell())])
	# 2) 玩家走开（传送到 30 格外）
	Kernel.Events.Dispatch(TOPICS_CONST.TELEPORT_REQUESTED, {"cell": _cell0 + Vector2i(30, 0)})
	await get_tree().create_timer(3.0).timeout
	Check(bool(_unit.get("holdByPlayer", false)) and bool(_unit.get("aiPaused", false)),
		"离开 3 秒：还没到 5 秒，仍按住（hold=%s paused=%s）" % [
			str(_unit.get("holdByPlayer", false)), str(_unit.get("aiPaused", false))])
	var _waitLeft := float(_unit.get("holdWait", -1.0))
	print("PAUSEPROBE 离开 3 秒后剩余 hold_wait=%.1f" % _waitLeft)
	await get_tree().create_timer(3.5).timeout
	Check(not bool(_unit.get("holdByPlayer", false)) and not bool(_unit.get("aiPaused", false)),
		"离开 6.5 秒：已放行（hold=%s paused=%s）" % [
			str(_unit.get("holdByPlayer", false)), str(_unit.get("aiPaused", false))])
	print("PAUSEPROBE RESULT %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
