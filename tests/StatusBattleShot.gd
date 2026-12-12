extends Node

## 真实战斗内状态表现：发起战斗后给双方挂状态，刷新棋子并截图到 res://tests/_status_battle.png。
## 运行：Godot_v4.5.2-stable_win64.exe --path <项目> res://tests/StatusBattleShot.tscn

const STATUS_SCRIPT := preload("res://Assets/Scripts/Battle/core/BattleStatusService.gd")


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	Kernel.Saves.SlotId = "statusBattle"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	if not await Kernel.Boot():
		print("STATUS_BATTLE boot failed")
		get_tree().quit(1)
		return
	Kernel.Events.Dispatch(Topics.BATTLE_REQUESTED, {
		"title": "荒村试炼",
		"enemies": ["白泽", "白泽", "妖蛮"],
		"level": 1,
		"loot": "battleCommon",
		"lootCount": 1,
		"seed": Time.get_ticks_usec(),
		"source": "probe",
	})
	for _i in range(90):
		await get_tree().process_frame
	var _battle: Variant = Kernel.GetService("battle")
	var _runtime: Variant = _battle.GetRuntime() if _battle != null else null
	if _runtime == null:
		print("STATUS_BATTLE runtime missing")
		get_tree().quit(1)
		return
	var _board: Control = get_tree().root.find_child("Board", true, false) as Control
	if _board == null:
		print("STATUS_BATTLE board missing")
		get_tree().quit(1)
		return
	var _statuses: Dictionary = _runtime.get("statusBook")
	var _plan := ["petrify", "freeze", "frozen", "burn", "poison", "paralyze"]
	var _seq := 0
	for _unit in _runtime.Units:
		if float(_unit.get("hp", 0.0)) <= 0.0:
			continue
		var _statusId := str(_plan[_seq % _plan.size()])
		if _seq == 4:
			STATUS_SCRIPT.Apply(_unit, "burn", _statuses, 3, 1, {"seq": _seq * 2 + 1})
			STATUS_SCRIPT.Apply(_unit, "paralyze", _statuses, 3, 1, {"seq": _seq * 2 + 2})
		else:
			STATUS_SCRIPT.Apply(_unit, _statusId, _statuses, 3, 1, {"seq": _seq * 2 + 1})
		_seq += 1
	_board.call("UpdateTokens", _runtime.GetState().get("units", []))
	for _i in range(20):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var _image := get_viewport().get_texture().get_image()
	var _result := _image.save_png("res://tests/statusBattle.png")
	print("STATUS_BATTLE_SAVE ", _result, " ", _image.get_width(), "x", _image.get_height(), " units=", _seq)
	get_tree().quit(0 if _result == OK else 1)
