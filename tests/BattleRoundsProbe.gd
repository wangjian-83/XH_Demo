extends Node

## 战斗核心回合探针（纯数据，手动驱动，不依赖 AI 规划）：
##  1) 走位回合不算死局：第 1 回合只有移动没有掉血 → 必须推进到第 2 回合、不判平（2026-11-14 回归）；
##  2) 真死局仍能收场：双方连续等待、无血无位移动 → 下一回合判 stalemate（终止保险还在）；
##  3) set_max_rounds(1)：打满 1 回合即超时，结算回合数记 1（不是 2）；
##  4) 规则表 combat_rules.max_rounds 同样生效；
##  5) 射程 9 的对轰：打到分胜负，不以超时/死局收场。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/BattleRoundsProbe.tscn

const BATTLE_SCRIPT := preload("res://Assets/Scripts/Battle/core/GridBattle.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	# 1) 走位回合：第 1 回合双方各走一步（不掉血）→ 推进到第 2 回合，不判死局。
	var _walkBattle = MakeBattle({}, 1)
	_walkBattle.Start()
	_walkBattle.MoveCurrent(StepToward(_walkBattle, "blue1", "red1"))
	_walkBattle.EndTurn()
	_walkBattle.MoveCurrent(StepToward(_walkBattle, "red1", "blue1"))
	_walkBattle.EndTurn()
	Check(not _walkBattle.IsFinished(), "走位回合（没掉血）不判死局")
	Check(int(_walkBattle.get("Round")) == 2, "推进到第 2 回合（round=%d）" % int(_walkBattle.get("Round")))

	# 2) 真死局：此后双方连续等待、不血不动 → 下一回合判 stalemate（终止保险仍有效）。
	var _staleGuard := 0
	while not _walkBattle.IsFinished() and _staleGuard < 20:
		_staleGuard += 1
		_walkBattle.EndTurn()
	var _staleResult: Dictionary = _walkBattle.GetResult()
	Check(str(_staleResult.get("reason", "")) == "stalemate", "真死局仍能判 stalemate 收场")

	# 3) 按场回合上限：1 回合即超时，回合数记 1（不记 2）。
	var _capped = MakeBattle({}, 1)
	_capped.SetMaxRounds(1)
	_capped.Start()
	var _capGuard := 0
	while not _capped.IsFinished() and _capGuard < 20:
		_capGuard += 1
		_capped.EndTurn()
	var _cappedResult: Dictionary = _capped.GetResult()
	Check(str(_cappedResult.get("reason", "")) == "timeout", "set_max_rounds(1) → 超时收场")
	Check(int(_cappedResult.get("rounds", -1)) == 1, "超时结算回合数 = 1（不是 2）")

	# 4) 规则表来源：combat_rules.max_rounds = 1 同样生效。
	var _rulesBattle = MakeBattle({"maxRounds": 1}, 1)
	_rulesBattle.Start()
	var _rulesGuard := 0
	while not _rulesBattle.IsFinished() and _rulesGuard < 20:
		_rulesGuard += 1
		_rulesBattle.EndTurn()
	var _rulesResult: Dictionary = _rulesBattle.GetResult()
	Check(str(_rulesResult.get("reason", "")) == "timeout", "规则表 max_rounds=1 → 超时收场")

	# 5) 射程 9 对轰：每回合双方互射，打到分胜负（不是超时、不是死局）。
	var _duel = MakeBattle({}, 9)
	_duel.Start()
	var _duelGuard := 0
	while not _duel.IsFinished() and _duelGuard < 200:
		_duelGuard += 1
		var _unit: Dictionary = _duel.CurrentUnit()
		if _unit.is_empty():
			break
		var _foe := "red1" if str(_unit.get("side", "")) == "blue" else "blue1"
		_duel.UseSkill("1", _foe)
		_duel.EndTurn()
	var _duelResult: Dictionary = _duel.GetResult()
	Check(str(_duelResult.get("winner", "draw")) != "draw",
		"对轰分出胜负（winner=%s / reason=%s）" % [
			str(_duelResult.get("winner", "")), str(_duelResult.get("reason", ""))])
	Check(str(_duelResult.get("reason", "")) != "timeout", "不限回合 → 不以超时收场")
	Check(str(_duelResult.get("reason", "")) != "stalemate", "不限回合 → 不以死局收场")
	Check(int(_duelResult.get("rounds", 0)) >= 2, "对轰至少 2 回合（rounds=%d）" % int(_duelResult.get("rounds", 0)))

	Finish()


## 最小双方：甲（先手）对乙，隔半场开局；带一条近战/远程普攻（range 控制射程）。
func MakeBattle(rules: Dictionary, skillRange: int):
	var _battle = BATTLE_SCRIPT.new()
	var _attack := {"id": "1", "name": "普通攻击", "category": "basic",
		"target": "enemy", "targetMode": "single", "targetSide": "enemy",
		"mode": "selectedUnit", "targetSlot": 0, "shape": "point",
		"aoeRadius": 0, "maxTargets": 1, "minRange": 0, "maxRange": skillRange,
		"gridRange": skillRange,
		"effects": [{"type": "damage", "ratio": 1.0, "flat": 0}]}
	var _party := [{"uid": "blue1", "name": "甲", "hp": 60.0, "maxHp": 60.0,
		"atk": 30.0, "def": 0.0, "speed": 20.0, "skills": [{"id": "1"}]}]
	var _enemies := [{"uid": "red1", "name": "乙", "hp": 60.0, "maxHp": 60.0,
		"atk": 30.0, "def": 0.0, "speed": 10.0, "skills": [{"id": "1"}]}]
	_battle.Setup(_party, _enemies, {"skills": {"1": _attack}, "statuses": {}, "combatRules": rules}, 12345)
	return _battle


## 当前单位朝另一侧走一步（找一个离目标更近的可达格；没有就原地）。
func StepToward(battle, uid: String, foeUid: String) -> Vector2i:
	var _unit: Dictionary = battle.UnitByUid(uid)
	var _foe: Dictionary = battle.UnitByUid(foeUid)
	if _unit.is_empty() or _foe.is_empty():
		return Vector2i(-1, -1)
	var _target: Vector2i = _foe.get("pos", Vector2i(-1, -1))
	var _best := _unit.get("pos", Vector2i(-1, -1))
	var _bestDist := _target.distance_squared_to(_best)
	for _cell in battle.ReachableCells(_unit):
		var _dist := _target.distance_squared_to(_cell)
		if _dist < _bestDist:
			_best = _cell
			_bestDist = _dist
	return _best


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
