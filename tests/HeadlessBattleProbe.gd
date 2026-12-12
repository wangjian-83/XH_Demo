extends Node

const TOPICS := preload("res://Assets/Scripts/Core/events/Topics.gd")

var passCount := 0
var fail := 0
var firstFail := ""
var startedEvents := 0
var finishedEvents := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	if not await Kernel.Boot():
		Check(false, "kernelBoot")
		Finish()
		return
	Kernel.Events.Subscribe(TOPICS.BATTLE_STARTED, OnStarted, 0, false, self)
	Kernel.Events.Subscribe(TOPICS.BATTLE_FINISHED, OnFinished, 0, false, self)
	var _service: BattleService = Kernel.GetService("battle")
	Check(_service.has_method("StartHeadlessBattle"), "战斗服务提供独立无头入口")
	if not _service.has_method("StartHeadlessBattle"):
		Finish()
		return
	var _data = DataMgr.Instance
	var _goldBefore: int = _data.GetCurrency("gold")
	var _statsBefore: Dictionary = _data.Statistics().duplicate(true)
	var _itemsBefore := ItemCount(_data)
	var _framesBefore := Engine.get_process_frames()
	var _request := {
		"title": "精英打野怪",
		"seed": 20261124,
		"maxRounds": 40,
		"source": "headlessProbe",
		"headless": true,
		"ownerTeam": "heroTeam",
		"attackerTeam": {"id": "heroTeam", "kind": "enemy", "units": [
			{"uid": "world:heroA", "worldMemberId": "heroA", "enemyId": "白泽", "level": 2},
			{"uid": "world:heroB", "worldMemberId": "heroB", "enemyId": "妖蛮", "level": 2},
		]},
		"defenderTeam": {"id": "wildTeam", "kind": "enemy", "units": [
			{"uid": "world:wildA", "worldMemberId": "wildA", "enemyId": "白泽", "level": 1},
			{"uid": "world:wildB", "worldMemberId": "wildB", "enemyId": "妖蛮", "level": 1},
		]},
	}
	var _result: Dictionary = await _service.StartBattle(_request)
	Check(bool(_result.get("ok", false)), "无头战斗返回成功")
	Check(bool(_result.get("headless", false)), "结果明确标记无头")
	Check(str(_result.get("winner", "")) in ["blue", "red", "draw"], "无头战斗产生最终结果")
	Check(int(_result.get("rounds", 0)) >= 1, "无头战斗至少完成一回合")
	Check(not (_result.get("log", []) as Array).is_empty(), "无头战斗保留战斗日志")
	Check(startedEvents == 0 and finishedEvents == 0, "不发玩家侧战斗事件")
	Check(not UIMgr.Instance.IsModalOpen(), "不打开战斗界面")
	Check(not _service.IsActive() and _service.GetRuntime() == null, "不占用玩家战斗状态")
	Check(_data.GetCurrency("gold") == _goldBefore, "玩家金币不变")
	Check(_data.Statistics() == _statsBefore, "玩家胜场与战斗次数不变")
	Check(ItemCount(_data) == _itemsBefore, "玩家背包物品不变")
	Check(Engine.get_process_frames() > _framesBefore, "无头战斗按帧让出世界继续推进")
	Finish()


func ItemCount(data) -> int:
	var _total := 0
	for _row in data.Table("items"):
		if _row is Dictionary:
			_total += data.CountItem(str((_row as Dictionary).get("id", "")))
	return _total


func OnStarted(_payload: Variant) -> void:
	startedEvents += 1


func OnFinished(_payload: Variant) -> void:
	finishedEvents += 1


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
