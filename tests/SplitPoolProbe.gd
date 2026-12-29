extends Node

const BATTLE_SERVICE_SCRIPT := preload("res://Assets/Scripts/Battle/BattleService.gd")
const TOPICS := preload("res://Assets/Scripts/Core/events/Topics.gd")

var passCount := 0
var fail := 0
var meta = null
var resetAfterSplitCleared: Array = []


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


class FakeRuntime extends RefCounted:
	func GetResult() -> Dictionary:
		return {"winner": "red", "rounds": 2, "reason": "blueDead", "log": []}

	func GetState() -> Dictionary:
		return {"units": [
			{"uid": "hero:heroShell", "heroId": "蚌精", "name": "蚌精", "side": "blue",
				"hp": 0.0, "maxHp": 300.0, "mp": 0.0, "maxMp": 60.0,
				"level": 1, "size": Vector2i(1, 1), "skills": [], "statuses": {}},
			{"uid": "hero:heroFox", "heroId": "狐灵", "name": "狐灵", "side": "blue",
				"hp": 0.0, "maxHp": 300.0, "mp": 0.0, "maxMp": 60.0,
				"level": 1, "size": Vector2i(1, 1), "skills": [], "statuses": {}},
			{"uid": "enemy:e1", "enemyId": "1", "name": "敌人", "side": "red",
				"hp": 50.0, "maxHp": 100.0, "mp": 0.0, "maxMp": 0.0,
				"level": 1, "size": Vector2i(1, 1), "skills": [], "statuses": {}},
		]}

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
	Kernel.Saves.Backend = null
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	meta = Kernel.GetService("meta")
	Kernel.Events.Subscribe(TOPICS.PROFILE_CHANGED, OnProfileChanged, 0, false, self)

	TestReturnWithVacancy()
	TestReturnWithFullTeam()
	await TestSplitDefeat()
	Finish()


func TestReturnWithVacancy() -> void:
	meta.SetTeams(["剑客"], ["蚌精", "狐灵"])
	meta.ReturnSplitToPool()
	Check(meta.Team() == ["剑客"], "有空位时分离队只回角色池，不自动上阵")
	Check(meta.SplitTeam().is_empty(), "有空位时分离队标记被收回")
	Check(meta.OwnsHero("蚌精") and meta.OwnsHero("狐灵"), "回池成员仍保留在 heroes")


func TestReturnWithFullTeam() -> void:
	for _i in range(4):
		var _heroId := "pool_extra_%d" % _i
		meta.Meta()["heroes"][_heroId] = {"level": 1, "exp": 0, "hp": 10.0, "mp": 1.0}
	var _fullTeam := ["剑客", "蚌精", "狐灵", "poolExtra0", "poolExtra1", "poolExtra2"]
	meta.SetTeams(_fullTeam, ["poolExtra3"])
	meta.ReturnSplitToPool()
	Check(meta.Team() == _fullTeam, "满 6 时主队编成不变")
	Check(meta.SplitTeam().is_empty(), "满 6 时分离队也回角色池")
	Check(meta.OwnsHero("poolExtra3"), "满 6 时溢出成员仍保留在 heroes")


func TestSplitDefeat() -> void:
	meta.SetTeams(["剑客"], ["蚌精", "狐灵"])
	for _heroId in ["蚌精", "狐灵"]:
		var _unit: Dictionary = meta.BuildHeroUnit(_heroId)
		meta.SetHeroBattleState(_heroId, float(_unit.get("maxHp", 0.0)), float(_unit.maxMp))
	resetAfterSplitCleared.clear()
	var _service := BATTLE_SERVICE_SCRIPT.new()
	_service.set("ModuleRef", StubModule.new())
	_service.set("data", FakeData.new())
	_service.set("meta", meta)
	_service.set("request", {"title": "分裂队战败探针", "level": 1, "source": "probe"})
	_service.set("Runtime", FakeRuntime.new())
	var _result: Dictionary = await _service.PrepareResult()
	Check(bool(_result.get("partyWiped", false)), "分裂队战斗按全灭结算")
	Check(meta.Team() == ["剑客"], "分裂队战败不改变主队编成")
	Check(meta.SplitTeam().is_empty(), "分裂队战败先收回整支队伍")
	Check(meta.OwnsHero("蚌精") and meta.OwnsHero("狐灵"), "战败成员回角色池且仍被拥有")
	Check(float(meta.HeroHp("蚌精")) == 1.0 and float(meta.HeroHp("狐灵")) == 1.0,
		"战败成员回池后 HP 置 1")
	Check(float(meta.HeroMp("蚌精")) == 1.0 and float(meta.HeroMp("狐灵")) == 1.0,
		"战败成员回池后 MP 置 1")
	Check(resetAfterSplitCleared.size() == 2 and resetAfterSplitCleared.all(func(value): return bool(value)),
		"置 1 发生在 split_team 已清空之后")
	Check(meta.WorldRoster() == ["剑客"], "回收后世界只剩主队代表")


func OnProfileChanged(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	var _event: Dictionary = payload
	if str(_event.get("action", "")) != "heroState":
		return
	var _detail: Variant = _event.get("payload", {})
	if not (_detail is Dictionary):
		return
	var _heroId := str((_detail as Dictionary).get("heroId", ""))
	if _heroId not in ["蚌精", "狐灵"] or float((_detail as Dictionary).get("hp", 0.0)) != 1.0:
		return
	resetAfterSplitCleared.append(meta.SplitTeam().is_empty())


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("[SPLIT_POOL] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
