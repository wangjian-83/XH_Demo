extends Node

## 英雄经验结算探针（十四节第二步验收）：
##  1) 战斗核心：造成伤害计入 damage_dealt，并随 get_state 导出。
##  2) 玩家胜利：参战全员（含阵亡）都有基础经验；附加池按战功分配，出力多者更多，零战功仍有基础。
##  3) 等级差：敌方等级越高经验越多，越低越少，但任何等级差都至少 1 点。
##  4) 只胜利发放；失败/超时零经验；同一场结算重复调用不重复发；非参战英雄不变；存档标脏。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/HeroExpProbe.tscn

const BATTLE_SERVICE_SCRIPT := preload("res://Assets/Scripts/Battle/BattleService.gd")
const GRID_BATTLE_SCRIPT := preload("res://Assets/Scripts/Battle/core/GridBattle.gd")
const TOPICS := preload("res://Assets/Scripts/Core/events/Topics.gd")

var passCount := 0
var fail := 0
var firstFail := ""


class FakeData extends RefCounted:
	func GrantLoot(_key: String, _count: int) -> Array:
		return []
	func AddCurrency(_key: String, _value: int) -> void:
		pass
	func AddStat(_key: String, _value: int) -> void:
		pass
	func TakeItem(_key: String, _count: int) -> bool:
		return true


class StubModule extends Node:
	func Events() -> Variant:
		return Kernel.Events
	func Assets() -> Variant:
		return Kernel.Assets
	func Svc(_key: StringName) -> Variant:
		return null


class FakeRuntime extends RefCounted:
	var Winner := "blue"
	var reason := "redDead"
	var stateUnits: Array = []

	func GetResult() -> Dictionary:
		return {"winner": Winner, "rounds": 3, "reason": reason, "log": []}

	func GetState() -> Dictionary:
		return {"units": stateUnits.duplicate(true)}

	func ItemsUsed() -> Dictionary:
		return {}


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _bootOk: bool = await Kernel.Boot()
	Check(_bootOk, "kernelBoot")
	if not _bootOk:
		Finish()
		return
	var _meta = Kernel.GetService("meta")
	if _meta == null:
		Check(false, "meta 服务存在")
		Finish()
		return
	ProbeCoreDamage()
	await ProbeVictory(_meta)
	await ProbeNoReward(_meta)
	await ProbeLevelDiff(_meta)
	await ProbeLevelUp(_meta)
	Finish()


func ProbeCoreDamage() -> void:
	var _core = GRID_BATTLE_SCRIPT.new()
	var _party := [Unit("hero:heroSword", "剑客", 100.0, 100.0, "blue", 5)]
	var _enemies := [Unit("enemy:1", "", 80.0, 80.0, "red", 3)]
	_core.Setup(_party, _enemies, {"skills": {}, "statuses": {}, "combatRules": {}}, 1)
	var _target: Dictionary = _core.ByUid["enemy:1"]
	_core.call("ApplyDamage", _target, 7, "hero:heroSword", [])
	var _state: Dictionary = _core.GetState()
	var _dealt := 0
	for _raw in _state.get("units", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("uid", "")) == "hero:heroSword":
			_dealt = int((_raw as Dictionary).get("damageDealt", 0))
	Check(_dealt == 7, "战斗核心：伤害计入 damage_dealt（%d）" % _dealt)


func ProbeVictory(meta) -> void:
	ResetSave()
	meta.Meta()["heroes"]["heroExtra"] = {"level": 1, "exp": 0}
	var _units := [
		Unit("hero:heroSword", "剑客", 100.0, 100.0, "blue", 1, 100, 0),
		Unit("hero:heroArcher", "蚌精", 60.0, 60.0, "blue", 1, 20, 50),
		Unit("hero:heroMage", "狐灵", 0.0, 80.0, "blue", 1, 0, 0),
		Unit("enemy:e1", "", 0.0, 100.0, "red", 3),
	]
	var _service = MakeService("blue", "redDead", _units)
	var _result: Dictionary = await _service.PrepareResult()
	Check(bool(_result.get("victory", false)), "胜利：outcome = victory")
	var _rows: Array = _result.get("expRewards", [])
	Check(_rows.size() == 3, "胜利：参战三人都有经验（%d）" % _rows.size())
	var _sword := Row(_rows, "剑客")
	var _archer := Row(_rows, "蚌精")
	var _mage := Row(_rows, "狐灵")
	Check(int(_sword.get("exp", 0)) >= 1 and int(_archer.get("exp", 0)) >= 1 and int(_mage.get("exp", 0)) >= 1,
		"胜利：人人至少 1 点")
	Check(int(_sword.get("exp", 0)) > int(_archer.get("exp", 0)), "战功：伤害最高者经验最多")
	Check(int(_archer.get("exp", 0)) > int(_mage.get("exp", 0)), "战功：伤害+治疗者高于零战功者")
	Check(not bool(_mage.get("levelUp", false)), "阵亡且零战功：只拿基础，不升级")
	Check(int(meta.HeroExp("剑客")) == int(_sword.get("exp", 0)), "经验写入存档")
	Check(int(meta.HeroExp("heroExtra")) == 0, "非参战英雄不变")
	var _partyAfter: Array = _result.get("partyAfter", [])
	Check(_partyAfter.size() == 3, "party_after 回传三人")
	var _mageAfter := UnitRow(_partyAfter, "狐灵")
	Check(not _mageAfter.is_empty() and bool(_mageAfter.get("alive", false)), "非全灭：阵亡成员战后回到 1% 生命")
	Check(float(_mageAfter.get("hp", 0.0)) > 0.0 and float(_mageAfter.get("hp", 0.0)) < 2.0,
		"阵亡成员只补到 1%% 生命（%.2f）" % float(_mageAfter.get("hp", 0.0)))
	Check(int(_mageAfter.get("level", 0)) == 1 and _mageAfter.has("exp"), "party_after 带 level/exp")
	Check(Kernel.Saves.Dirty, "发经验后存档标脏")
	var _expBefore := int(meta.HeroExp("剑客"))
	await _service.PrepareResult()
	Check(int(meta.HeroExp("剑客")) == _expBefore, "同一场结算重复调用不重复发经验")


func ProbeNoReward(meta) -> void:
	ResetSave()
	var _units := [
		Unit("hero:heroSword", "剑客", 0.0, 100.0, "blue", 1, 30, 0),
		Unit("enemy:e1", "", 50.0, 100.0, "red", 3),
	]
	var _defeat = MakeService("red", "blueDead", _units)
	var _defeatResult: Dictionary = await _defeat.PrepareResult()
	Check((_defeatResult.get("expRewards", []) as Array).is_empty(), "失败：不发经验")
	Check(int(meta.HeroExp("剑客")) == 0, "失败：存档经验为零")
	var _defeatParty: Array = _defeatResult.get("partyAfter", [])
	var _defeatSword := UnitRow(_defeatParty, "剑客")
	Check(not _defeatSword.is_empty() and float(_defeatSword.get("hp", -1.0)) == 0.0,
		"全队死亡：战后不恢复")
	Check(bool(_defeatResult.get("partyWiped", false)), "全队死亡：判失败")

	ResetSave()
	var _timeout = MakeService("blue", "timeout", _units)
	var _timeoutResult: Dictionary = await _timeout.PrepareResult()
	Check((_timeoutResult.get("expRewards", []) as Array).is_empty(), "超时：不发经验")
	Check(int(meta.HeroExp("剑客")) == 0, "超时：存档经验为零")


func ProbeLevelDiff(meta) -> void:
	ResetSave()
	SetHeroLevels(meta, 5)
	var _lowUnits := [
		Unit("hero:heroSword", "剑客", 100.0, 100.0, "blue", 5, 40, 0),
		Unit("enemy:e1", "", 0.0, 100.0, "red", 1),
	]
	var _lowResult: Dictionary = await MakeService("blue", "redDead", _lowUnits).PrepareResult()
	var _lowTotal := SumExp(_lowResult.get("expRewards", []))
	ResetSave()
	SetHeroLevels(meta, 5)
	var _highUnits := [
		Unit("hero:heroSword", "剑客", 100.0, 100.0, "blue", 5, 40, 0),
		Unit("enemy:e1", "", 0.0, 100.0, "red", 9),
	]
	var _highResult: Dictionary = await MakeService("blue", "redDead", _highUnits).PrepareResult()
	var _highTotal := SumExp(_highResult.get("expRewards", []))
	Check(_lowTotal >= 1, "等级差：低等级敌人也给经验（%d）" % _lowTotal)
	Check(_highTotal > _lowTotal, "等级差：高级敌人经验更多（%d > %d）" % [_highTotal, _lowTotal])


func ProbeLevelUp(meta) -> void:
	ResetSave()
	meta.Meta()["heroes"]["剑客"]["exp"] = 38
	var _units := [
		Unit("hero:heroSword", "剑客", 100.0, 100.0, "blue", 1, 40, 0),
		Unit("enemy:e1", "", 0.0, 100.0, "red", 1),
	]
	var _result: Dictionary = await MakeService("blue", "redDead", _units).PrepareResult()
	var _row := Row(_result.get("expRewards", []), "剑客")
	Check(bool(_row.get("levelUp", false)), "升级：经验跨阈值触发升级")
	Check(int(_row.get("levelAfter", 0)) == 2, "升级：等级到 2")
	Check(int(meta.HeroLevel("剑客")) == 2, "升级：写入存档")
	var _after := UnitRow(_result.get("partyAfter", []), "剑客")
	Check(int(_after.get("level", 0)) == 2, "升级：party_after 回传新等级")


func MakeService(winner: String, reason: String, units: Array):
	var _service = BATTLE_SERVICE_SCRIPT.new()
	_service.set("ModuleRef", StubModule.new())
	_service.set("data", FakeData.new())
	_service.set("meta", Kernel.GetService("meta"))
	_service.set("request", {"title": "经验探针", "level": 1, "source": "probe"})
	var _fake := FakeRuntime.new()
	_fake.Winner = winner
	_fake.reason = reason
	_fake.stateUnits = units
	_service.set("Runtime", _fake)
	return _service


func Unit(uid: String, heroId: String, hp: float, maxHp: float, side: String,
		level: int, damage: int = 0, healing: int = 0) -> Dictionary:
	return {
		"uid": uid,
		"heroId": heroId,
		"name": heroId if not heroId.is_empty() else uid,
		"side": side,
		"hp": hp,
		"maxHp": maxHp,
		"level": level,
		"size": Vector2i(1, 1),
		"skills": [],
		"statuses": {},
		"damageDealt": damage,
		"healingDone": healing,
	}


func ResetSave() -> void:
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false


func SetHeroLevels(meta, level: int) -> void:
	for _heroId in ["剑客", "蚌精", "狐灵"]:
		meta.Meta()["heroes"][_heroId]["level"] = level


func Row(rows: Array, heroId: String) -> Dictionary:
	for _raw in rows:
		if _raw is Dictionary and str((_raw as Dictionary).get("heroId", "")) == heroId:
			return _raw
	return {}


func UnitRow(units: Array, heroId: String) -> Dictionary:
	for _raw in units:
		if _raw is Dictionary and str((_raw as Dictionary).get("heroId", "")) == heroId:
			return _raw
	return {}


func SumExp(rows: Array) -> int:
	var _total := 0
	for _raw in rows:
		if _raw is Dictionary:
			_total += int((_raw as Dictionary).get("exp", 0))
	return _total


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("  FAIL  " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	if not firstFail.is_empty():
		print("FIRST FAIL: " + firstFail)
	get_tree().quit(0 if fail == 0 else 1)
