extends Node

## 击杀任务探针：玩家胜利按实际敌方出战名单计数；重复结果不重复加；失败不计。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/QuestKillVictoryProbe.tscn

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	await Kernel.Boot()
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	var _quests = Kernel.GetService("quest")
	_quests.AttachHud(null, null)
	_quests.AcceptQuest("2", 1.0)
	var _store = _quests.Store()

	var _roster := [
		{"enemyId": "1", "uid": "red0"},
		{"enemyId": "2", "uid": "red1"},
		{"enemyId": "2", "uid": "red2"},
	]
	var _battleScript := load("res://Assets/Scripts/Battle/BattleService.gd")
	Check(_battleScript.has_method("CountEnemyRoster"), "战斗服务提供敌方阵容计数")
	if _battleScript.has_method("CountEnemyRoster"):
		var _counts: Dictionary = _battleScript.call("CountEnemyRoster", _roster)
		Check(int(_counts.get("1", 0)) == 1 and int(_counts.get("2", 0)) == 2,
			"1 个九尾 2 个麒麟计为 1 和 2")

	var _payload := {
		"playerVictory": true,
		"enemyRoster": {"1": 1, "2": 2},
	}
	Kernel.Events.Dispatch(Topics.BATTLE_FINISHED, _payload)
	Check(_store.ObjectiveCurrent("2", 0) == 2, "胜利后山魈击杀 +2")
	Check(_store.ObjectiveCurrent("2", 1) == 1, "胜利后白泽击杀 +1")
	Check(_quests.has_method("CanTurnIn"), "任务服务提供交付前检查")
	if _quests.has_method("CanTurnIn"):
		Check(bool(_quests.call("CanTurnIn", "2")), "纯击杀任务完成后可交付")

	Kernel.Events.Dispatch(Topics.BATTLE_FINISHED, _payload)
	Check(_store.ObjectiveCurrent("2", 0) == 2 and _store.ObjectiveCurrent("2", 1) == 1,
		"重复胜利结果不会重复计数")

	_quests.AcceptQuest("1", 1.0)
	Kernel.Events.Dispatch(Topics.BATTLE_FINISHED, {
		"playerVictory": false,
		"enemyRoster": {"1": 3},
	})
	Check(_store.ObjectiveCurrent("1", 0) == 0, "失败不计击杀")
	if _quests.has_method("CanTurnIn"):
		Check(not bool(_quests.call("CanTurnIn", "1")), "击杀未完成时不可交付")

	Finish()


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
