extends Node

## 防守胜利奖励探针：怪主动袭击玩家时玩家赢了，也要按玩家发战利品并显示名称/数量。

const BATTLE_SERVICE_SCRIPT := preload("res://Assets/Scripts/Battle/BattleService.gd")
const TACTICS_VIEW_SCRIPT := preload("res://Assets/Scripts/Battle/TacticsView.gd")

var passCount := 0
var fail := 0


class FakeData extends RefCounted:
	var granted: Array = []
	var gold := 0
	var dust := 0
	var wins := 0

	func GrantLootEntries(entries: Array, _count: int = 1, _rng = null) -> Array:
		granted = []
		for _raw in entries:
			if _raw is Dictionary:
				granted.append({
					"id": str((_raw as Dictionary).get("id", "")),
					"qty": int((_raw as Dictionary).get("qty", 1)),
				})
		return granted.duplicate(true)

	func GrantLoot(_key: String, _count: int) -> Array:
		return []

	func AddCurrency(key: String, value: int) -> void:
		if key == "gold":
			gold += value
		elif key == "enchantDust":
			dust += value

	func AddStat(key: String, value: int) -> void:
		if key == "wins":
			wins += value

	func TakeItem(_key: String, _count: int) -> bool:
		return true


class StubModule extends Node:
	func Events() -> Variant:
		return Kernel.Events


class FakeRuntime extends RefCounted:
	func GetResult() -> Dictionary:
		return {"winner": "blue", "rounds": 2, "reason": "redDead", "log": []}

	func GetState() -> Dictionary:
		return {"units": [
			{"uid": "hero:heroSword", "heroId": "剑客", "name": "剑客", "side": "blue",
				"hp": 50.0, "maxHp": 100.0, "mp": 10.0, "maxMp": 50.0, "rp": 0.0, "maxRp": 10.0,
				"level": 1, "size": Vector2i(1, 1), "skills": [], "statuses": {},
				"damageDealt": 10, "healingDone": 0},
			{"uid": "enemy:e1", "enemyId": "白泽", "name": "白泽", "side": "red",
				"hp": 0.0, "maxHp": 100.0, "level": 1, "size": Vector2i(1, 1),
				"skills": [], "statuses": {}, "damageDealt": 0, "healingDone": 0},
		]}

	func ItemsUsed() -> Dictionary:
		return {}


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _ok: bool = await Kernel.Boot()
	Check(_ok, "kernelBoot")
	if not _ok:
		Finish()
		return
	var _data = Kernel.GetService("data")
	var _service = BATTLE_SERVICE_SCRIPT.new()
	_service.set("ModuleRef", StubModule.new())
	_service.set("data", FakeData.new())
	_service.set("meta", null)
	_service.set("Runtime", FakeRuntime.new())
	_service.set("request", {
		"title": "怪物袭击",
		"source": "worldMonster",
		"level": 1,
		"attackerTeam": {"id": "monsterTeam", "kind": "enemy", "units": []},
		"defenderTeam": {"id": "player", "kind": "player"},
		"ownerTeam": "monsterTeam",
		"lootLists": [[
			{"id": "木材", "weight": 1, "qty": 3},
			{"id": "兽肉", "weight": 1, "qty": 2},
		]],
		"lootCount": 1,
	})
	var _result: Dictionary = await _service.PrepareResult()
	Check(bool(_result.get("victory", false)), "防守方胜利")
	Check(bool(_result.get("playerVictory", false)), "标记为玩家胜利")
	Check((_result.get("rewards", []) as Array).size() == 2, "防守胜利也发战利品")
	Check(int((_result.get("currencyRewards", {}) as Dictionary).get("gold", 0)) > 0,
		"防守胜利也发金币")
	var _text := str(TACTICS_VIEW_SCRIPT.FormatResultRewards(_result, _data))
	Check(_text.contains("木材 ×3"), "结算显示木材数量（%s）" % _text)
	Check(_text.contains("兽肉 ×2"), "结算显示兽肉数量（%s）" % _text)
	Check(not _text.contains("没有获得战利品"), "有战利品时不走空提示")

	var _merged := {
		"victory": true,
		"rewards": [
			{"id": "木材", "qty": 2},
			{"id": "木材", "qty": 3},
			{"id": "兽肉", "qty": 1},
		],
		"currencyRewards": {"gold": 28},
		"expRewards": [],
	}
	var _mergedText := str(TACTICS_VIEW_SCRIPT.FormatResultRewards(_merged, _data))
	Check(_mergedText.contains("木材 ×5"), "同类战利品合并数量（%s）" % _mergedText)
	Check(_mergedText.contains("兽肉 ×1"), "其他战利品保留（%s）" % _mergedText)
	Check(_mergedText.contains("金币 ×28"), "金币仍显示（%s）" % _mergedText)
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