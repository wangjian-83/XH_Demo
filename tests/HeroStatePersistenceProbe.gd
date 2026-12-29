extends Node

## 角色状态探针：HP/MP 跨战斗保留，战后写回，0 血不参战，法力药品日常恢复。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/HeroStatePersistenceProbe.tscn

const BATTLE_SERVICE_SCRIPT := preload("res://Assets/Scripts/Battle/BattleService.gd")

var passCount := 0
var fail := 0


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
		return {"winner": Winner, "rounds": 2, "reason": reason, "log": []}

	func GetState() -> Dictionary:
		return {"units": stateUnits.duplicate(true)}

	func ItemsUsed() -> Dictionary:
		return {}


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	await Kernel.Boot()
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	var _data = Kernel.GetService("data")
	var _meta = Kernel.GetService("meta")
	Check(_meta.has_method("HeroMp"), "角色服务提供当前法力")
	if _meta.has_method("HeroMp"):
		var _maxMp := float(_meta.BuildHeroUnit("剑客").maxMp)
		Check(float(_meta.HeroMp("剑客")) == _maxMp, "新英雄当前法力等于上限")

	_meta.Meta()["heroes"]["剑客"]["hp"] = 123.0
	_meta.Meta()["heroes"]["剑客"]["mp"] = 17.0
	var _party: Array = _meta.BuildWorldParty()
	var _sword := HeroRow(_party, "剑客")
	Check(not _sword.is_empty() and float(_sword.get("hp", -1)) == 123.0, "下一场按保存生命开场")
	Check(not _sword.is_empty() and float(_sword.get("mp", -1)) == 17.0, "下一场按保存法力开场")

	_meta.Meta()["heroes"]["剑客"]["hp"] = 0.0
	_party = _meta.BuildWorldParty()
	Check(HeroRow(_party, "剑客").is_empty(), "0 血英雄不参战")
	_meta.Meta()["heroes"]["剑客"]["hp"] = 123.0
	for _heroId in ["剑客", "蚌精", "狐灵"]:
		_meta.Meta()["heroes"][_heroId]["hp"] = 0.0
	Check(_meta.BuildWorldParty().is_empty(), "全队 0 血时没有可上场队伍")

	_meta.Meta()["heroes"]["剑客"]["hp"] = 300.0
	_meta.Meta()["heroes"]["剑客"]["mp"] = 0.0
	_data.AddItem("次级法力药水", 1)
	var _used: Dictionary = _meta.UseConsumableOnHero("剑客", "次级法力药水", 1)
	Check(bool(_used.get("ok", false)), "法力药品可日常使用")
	Check(float(_meta.Meta()["heroes"]["剑客"].get("mp", -1)) == 25.0, "日常使用实际恢复法力")

	ResetState(_meta)
	var _service = MakeService(_meta)
	var _result: Dictionary = await _service.PrepareResult()
	Check(bool(_result.get("victory", false)), "战后结算探针战斗胜利")
	Check(float(_meta.HeroHp("剑客")) == 123.0, "胜利后写回当前生命（含战后 1% 恢复）")
	if _meta.has_method("HeroMp"):
		Check(float(_meta.HeroMp("剑客")) == 15.0, "胜利后写回当前法力")
	var _hpBefore := float(_meta.HeroHp("剑客"))
	await _service.PrepareResult()
	Check(float(_meta.HeroHp("剑客")) == _hpBefore, "重复结算不重复写状态")

	ResetState(_meta)
	var _defeat = MakeService(_meta, "red", "blueDead")
	await _defeat.PrepareResult()
	Check(float(_meta.HeroHp("剑客")) == 0.0, "失败后保留剩余生命")
	if _meta.has_method("HeroMp"):
		Check(float(_meta.HeroMp("剑客")) == 0.0, "失败后保留剩余法力")
	Finish()


func MakeService(meta, winner: String = "blue", reason: String = "redDead"):
	var _service = BATTLE_SERVICE_SCRIPT.new()
	_service.set("ModuleRef", StubModule.new())
	_service.set("data", FakeData.new())
	_service.set("meta", meta)
	_service.set("request", {"title": "状态探针", "level": 1, "source": "probe"})
	var _fake := FakeRuntime.new()
	_fake.Winner = winner
	_fake.reason = reason
	_fake.stateUnits = [
		{
			"uid": "hero:heroSword", "heroId": "剑客", "name": "剑客", "side": "blue",
			"hp": 120.0 if winner == "blue" else 0.0, "maxHp": 300.0,
			"mp": 15.0 if winner == "blue" else 0.0, "maxMp": 60.0,
			"level": 1, "size": Vector2i(1, 1), "skills": [], "statuses": {},
			"damageDealt": 1, "healingDone": 0,
		},
		{
			"uid": "enemy:e1", "enemyId": "1", "name": "敌人", "side": "red",
			"hp": 0.0 if winner == "blue" else 50.0, "maxHp": 100.0,
			"mp": 0.0, "maxMp": 0.0, "level": 1, "size": Vector2i(1, 1),
			"skills": [], "statuses": {}, "damageDealt": 0, "healingDone": 0,
		},
	]
	_service.set("Runtime", _fake)
	return _service


func ResetState(meta) -> void:
	for _heroId in ["剑客", "蚌精", "狐灵"]:
		var _entry: Dictionary = meta.Meta()["heroes"][_heroId]
		_entry["hp"] = float(meta.BuildHeroUnit(_heroId).get("maxHp", 0.0))
		_entry["mp"] = float(meta.BuildHeroUnit(_heroId).maxMp)


func HeroRow(rows: Array, heroId: String) -> Dictionary:
	for _raw in rows:
		if _raw is Dictionary and str((_raw as Dictionary).get("heroId", "")) == heroId:
			return _raw
	return {}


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
