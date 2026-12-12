extends Node

const BATTLE_SERVICE_SCRIPT := preload("res://Assets/Scripts/Battle/BattleService.gd")
const WORLD_BATTLE_BRIDGE := preload("res://Assets/Scripts/Adventure/WorldBattleBridge.gd")
const DIALOGUE_HOST := preload("res://Assets/Scripts/Adventure/NpcDialogueHost.gd")
const TOPICS := preload("res://Assets/Scripts/Core/events/Topics.gd")

var passCount := 0
var fail := 0
var battleRequests: Array = []


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _bootOk: bool = await Kernel.Boot()
	Check(_bootOk, "kernelBoot")
	if not _bootOk:
		Finish()
		return
	Kernel.Saves.Backend = null
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	var _meta = Kernel.GetService("meta")
	_meta.SetTeams(["剑客"], ["蚌精", "狐灵"])
	Kernel.Events.Subscribe(TOPICS.BATTLE_REQUESTED, OnBattleRequested, 0, false, self)

	var _service := BATTLE_SERVICE_SCRIPT.new()
	var _resolved: Dictionary = _service.ResolveRequestTeams({
		"controlledId": "蚌精", "enemies": [], "level": 1, "source": "dialogue",
	}, _meta)
	Check(PartyIds(_resolved.get("party", [])) == ["蚌精", "狐灵"],
		"对话按受控英雄只取所属分裂队（实际 %s）" % str(PartyIds(_resolved.get("party", []))))

	var _host := DIALOGUE_HOST.new()
	_host.set("_controlledId", "蚌精")
	battleRequests.clear()
	_host.RunBattle({"Name": "对话战斗", "Enemies": ["1"], "Level": 1})
	Check(battleRequests.size() == 1, "对话战斗发出一条请求")
	if not battleRequests.is_empty():
		Check(str((battleRequests[0] as Dictionary).get("controlledId", "")) == "蚌精",
			"对话请求携带 controlled_id")
	_host.free()

	var _bridge := WORLD_BATTLE_BRIDGE.new()
	var _mainDefeat := {
		"playerBattle": true, "partyWiped": true, "source": "dialogue",
		"partyAfter": [{"heroId": "剑客", "hp": 0.0}],
	}
	Check(_bridge.IsPlayerDefeat(_mainDefeat), "对话主角队全灭记 pending defeat")
	var _splitDefeat := {
		"playerBattle": true, "partyWiped": true, "source": "dialogue",
		"partyAfter": [{"heroId": "蚌精", "hp": 0.0}, {"heroId": "狐灵", "hp": 0.0}],
	}
	Check(not _bridge.IsPlayerDefeat(_splitDefeat), "对话分裂队全灭不记 pending defeat")
	_bridge.free()
	Finish()


func PartyIds(party: Array) -> Array:
	var _ids: Array = []
	for _raw in party:
		if _raw is Dictionary:
			_ids.append(str((_raw as Dictionary).get("heroId", "")))
	return _ids


func OnBattleRequested(payload: Variant) -> void:
	if payload is Dictionary:
		battleRequests.append(payload)


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("[DIALOGUE_PARTY_DEFEAT] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
