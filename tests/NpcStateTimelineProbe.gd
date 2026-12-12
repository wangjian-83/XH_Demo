extends Node

## 临时诊断（只读）：真世界跑 16 秒，打印泼皮/贤妻/商贩的 ai_state 变化与持续时间，
## 用来核对“行为有持续时间 / 对话时双方站住”。不参与全量断言语义。
## 用法：godot --headless --path . res://tests/NpcStateTimelineProbe.tscn

var view: Node = null
var frames := 0
var started := false
var chatSeen := 0


func _ready() -> void:
	if not await Kernel.Boot():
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
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().create_timer(0.8).timeout
	view.get("inputView").call("TeleportHero", Vector2i(132, 295))
	var _units: Dictionary = view.get("_npc").get("npcUnits")
	var _watched: Dictionary = {}
	for _rawKey in _units.keys():
		var _unit: Dictionary = _units[_rawKey]
		var _ai := str(_unit.get("ai", ""))
		if _ai in ["泼皮Bt", "贤妻Bt", "商贩Bt"]:
			_watched[_ai] = {"unit": _unit, "state": "", "since": 0.0}
	var _elapsed := 0.0
	while _elapsed < 25.0:
		await get_tree().create_timer(0.1).timeout
		_elapsed += 0.1
		var _hud = view.get("hudView").get("hud")
		if _hud != null:
			var _history: Variant = _hud.get("chatHistory")
			if _history is Array and (_history as Array).size() > chatSeen:
				for _i in range(chatSeen, (_history as Array).size()):
					var _entry: Variant = (_history as Array)[_i]
					if _entry is Dictionary:
						print("CHAT  %5.1fs %s" % [_elapsed,
							str((_entry as Dictionary).get("text", ""))])
				chatSeen = (_history as Array).size()
		if absf(_elapsed - 10.0) < 0.06:
			for _ai in _watched.keys():
				var _u: Dictionary = _watched[_ai]["unit"]
				var _actor: Dictionary = view.get("_npc").call("NpcActor", _u)
				var _vals: Dictionary = AIMgr.Instance.EmotionValues(_actor)
				print("MOOD  %5.1fs %-10s angry=%.1f current=%s" % [_elapsed, _ai,
					float(_vals.get("angry", 0.0)), str(AIMgr.Instance.CurrentEmotion(_actor))])
		for _ai in _watched.keys():
			var _row: Dictionary = _watched[_ai]
			var _unit: Dictionary = _row["unit"]
			var _state := str(_unit.get("aiState", "")) + "/" + str(_unit.get("aiKind", ""))
			if _state != str(_row["state"]):
				if not str(_row["state"]).is_empty():
					print("STATE %-10s %-24s lasted %.1fs" %
						[_ai, str(_row["state"]), _elapsed - float(_row["since"])])
				print("STATE %-10s -> %-24s at %.1fs partner=%s" %
					[_ai, _state, _elapsed, str(_unit.get("socialPartner", ""))])
				_row["state"] = _state
				_row["since"] = _elapsed
			_watched[_ai] = _row
	print("STATE timeline done")
	get_tree().quit(0)
