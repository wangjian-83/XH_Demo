extends Node

## 世界级 NPC 交互探针：加载真实世界 → 传送到 NPC 旁边 → 走 WorldInput 的 E 动作，
## 确认 NPC_TALK_REQUESTED 真的发出来（不是只在假仓库里过）。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/NpcInteractWorldProbe.tscn

const TOPICS_SCRIPT := preload("res://Assets/Scripts/Core/events/Topics.gd")

var view: Node = null
var frames := 0
var started := false
var talkEvents: Array = []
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
	if not (view.get("loaded") == true):
		if frames > 12000:
			print("PROBE timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func OnTalk(payload: Variant) -> void:
	talkEvents.append(payload)


func Run() -> void:
	await get_tree().create_timer(0.4).timeout
	var _kernel := get_node_or_null("/root/Kernel")
	if _kernel != null and _kernel.Events != null:
		_kernel.Events.Subscribe(TOPICS_SCRIPT.NPC_TALK_REQUESTED, OnTalk, 0, false, self)
	# 停掉散步，NPC 停在原地，探针才能稳定站到旁边。
	var _walker = view.get("npcWalk")
	if _walker != null and is_instance_valid(_walker):
		_walker.set_process(false)
	var _units: Dictionary = view.get("npc").get("NpcUnits")
	print("PROBE npc_units=%d" % _units.size())
	for _key in _units.keys():
		var _unit: Dictionary = _units[_key]
		var _token := _unit.get("token") as Control
		if _token != null:
			print("PROBE unit=%s token_visible=%s pos=%s" % [
				str(_key), str(_token.visible), str(_token.position)])
	var _store = view.get("loader").get("ObjectStore")
	var _npc: Dictionary = {}
	for _raw in _store.All():
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "npc":
			_npc = _raw
			break
	Check(not _npc.is_empty(), "世界里能找到一个 NPC")
	if _npc.is_empty():
		Finish()
		return
	var _npcCell := Vector2i(int(_npc.get("x", -1)), int(_npc.get("y", -1)))
	var _stand := Vector2i(-1, -1)
	for _radius in range(1, 3):
		for _offset in [
			Vector2i(_radius, 0), Vector2i(-_radius, 0), Vector2i(0, _radius), Vector2i(0, -_radius),
			Vector2i(_radius, _radius), Vector2i(-_radius, _radius),
			Vector2i(_radius, -_radius), Vector2i(-_radius, -_radius),
		]:
			var _cell: Vector2i = _npcCell + (_offset as Vector2i)
			if (view.call("InteractionCellWalkable", _cell) == true) and not _store.Has(_cell):
				_stand = _cell
				break
		if _stand.x >= 0:
			break
	Check(_stand.x >= 0, "NPC 旁边有可站格")
	if _stand.x < 0:
		Finish()
		return
	view.get("InputView").call("TeleportHero", _stand)
	await get_tree().process_frame
	await get_tree().process_frame
	# 先绕开输入映射直接调世界入口：定位是"交互判定"还是"键位映射"。
	var _direct = view.call("InputInteract")
	print("PROBE interact_events=%s" % str(InputMap.action_get_events(&"gameInteract")))
	Check(_direct == true, "直接调 input_interact 能触发 NPC")
	if talkEvents.size() > 0:
		talkEvents.clear()
	var _inputUnit: Node = view.find_child("WorldInput", true, false)
	Check(_inputUnit != null, "世界输入单元存在")
	# 诊断：第一次交谈会弹对话窗——确认窗是开的、模态守卫/pause 状态，
	# 以及第二次直接调 input_interact 是否还能触发（区分“守卫挡住”vs“键路断了”）。
	await get_tree().process_frame
	print("PROBE diag modal=%s paused=%s" % [str(UIMgr.Instance.IsModalBlocking()), str(get_tree().paused)])
	var _second: Variant = view.call("InputInteract")
	print("PROBE diag second_interact=%s talks=%d" % [str(_second), talkEvents.size()])
	if _second == true:
		talkEvents.clear()
	if _inputUnit != null:
		Check(_inputUnit.call("InputActive") == true, "世界输入单元处于激活状态")
		var _ev := InputEventKey.new()
		_ev.keycode = KEY_E
		_ev.physical_keycode = KEY_E
		_ev.pressed = true
		var _handled = _inputUnit.call("HandleInput", _ev)
		Check(_handled == true, "WorldInput 接住 E 动作")
		print("PROBE diag modal_before_e=%s" % str(UIMgr.Instance.IsModalBlocking()))
	await get_tree().process_frame
	Check(talkEvents.size() == 1, "E 触发了 NPC_TALK_REQUESTED（%d 次）" % talkEvents.size())
	Finish()


func Finish() -> void:
	print("PROBE npc_interact_world done pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		print("PROBE %s FAIL" % label)
