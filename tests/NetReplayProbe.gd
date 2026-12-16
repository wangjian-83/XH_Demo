extends Node

## 服务端复跑可行性探针（只读产品代码，不写存档，不跑 UI，不依赖 Kernel）。
##
## 验证的架构假设：「战斗内核可以被服务端原样复用」。
## 如果成立 → 联机校验不需要重写一套战斗规则，也不需要帧同步。
##
## 断言：
##  A) 内核可隔离：RefCounted，不依赖场景树 / UI / Kernel。
##  B) 同 seed + 同策略 → 同结果（可复现）。
##  C) 纯内核能跑完一整场并收敛。
##  D) 换 seed 结果会变（seed 真被使用）。
##  E) 外部脚本化决策能逐步驱动内核（= 客户端提交动作，服务端复算）。
##
## 运行：
##   Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/NetReplayProbe.tscn

const BATTLE_SCRIPT := preload("res://Assets/Scripts/Battle/core/GridBattle.gd")

const SEED_A := 20261116
const SEED_B := 20261117

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	CheckIsolated()

	var _trace1: Array = Replay(SEED_A)
	var _trace2: Array = Replay(SEED_A)
	var _trace3: Array = Replay(SEED_B)

	Check(not _trace1.is_empty(), "同 seed 能跑完整场（%d 步收敛）" % _trace1.size())
	Check(Digest(_trace1) == Digest(_trace2), "同 seed 两次复跑逐字节一致（可复现）")
	Check(Digest(_trace1) != Digest(_trace3), "不同 seed 结果不同（seed 真的驱动随机）")
	Check(HasAction(_trace1), "外部可逐步下指令驱动内核（服务端复算可行）")

	print("DIGEST_A=", Digest(_trace1))
	print("DIGEST_B=", Digest(_trace3))
	print("REPLAY_FAILED=", fail, " REPLAY_PASSED=", passCount)
	get_tree().quit(1 if fail > 0 else 0)


## 扫全部 AI 行为树：出现 randomEnemy / randomAlly 就会用 AIService._rng 抽样。
## 只要 AIService 已支持 set_seed，这条就不必失败；这里断言的是「没有漏网」，
## 即：用随机目标的树必须能被服务端固定种子——目前的做法是全部禁止，
## 将来放开时把这里改成「读了 AIService.get_seed() 非 0」即可。
func AiTreesAreReplayable() -> bool:
	var _dir := DirAccess.open("res://Assets/Config/ai")
	if _dir == null:
		return true
	_dir.list_dir_begin()
	var _offenders: Array = []
	while true:
		var _name := _dir.get_next()
		if _name.is_empty():
			break
		if _dir.current_is_dir():
			continue
		if _name.get_extension().to_lower() != "json":
			continue
		var _text := FileAccess.get_file_as_string("res://Assets/Config/ai/" + _name)
		if _text.contains("randomEnemy") or _text.contains("randomAlly"):
			_offenders.append(_name)
	_dir.list_dir_end()
	if not _offenders.is_empty():
		print("    随机选敌的树: ", _offenders)
	return _offenders.is_empty()


func CheckIsolated() -> void:
	var _instance: Variant = BATTLE_SCRIPT.new()
	Check(_instance is RefCounted, "内核继承 RefCounted（脱离场景树）")
	var _src := ""
	var _f := FileAccess.open("res://Assets/Scripts/Battle/core/GridBattle.gd", FileAccess.READ)
	if _f != null:
		_src = _f.get_as_text()
		_f.close()
	Check(_src != "", "能读到内核源码")
	Check(not _src.contains("get_tree()"), "内核不调用 get_tree()")
	Check(not _src.contains("get_node("), "内核不调用 get_node(")
	Check(not _src.contains("Kernel."), "内核不引用 Kernel 全局")
	Check(AiTreesAreReplayable(), "AI 行为树不含未固定种子的随机选敌")


## 用固定策略驱动一场完整战斗，返回动作轨迹（每步一条）。
func Replay(seed: int) -> Array:
	var _battle: Variant = BATTLE_SCRIPT.new()
	_battle.Setup(Party(), Enemies(), Content(), seed)
	_battle.Start()
	var _trace: Array = []
	var _guard := 0
	while not _battle.IsFinished() and _guard < 400:
		_guard += 1
		var _unit: Dictionary = _battle.CurrentUnit()
		if _unit.is_empty():
			break
		var _step := PolicyStep(_battle, _unit)
		_trace.append(_step)
		_battle.EndTurn()
	return _trace if _battle.IsFinished() else []


## 确定性策略：能打到就打，打不到就朝敌人走一步。
## 注意：策略本身不含随机，随机只来自内核（暴击/浮动）。
func PolicyStep(battle: Variant, unit: Dictionary) -> String:
	var _uid := str(unit.get("uid", ""))
	var _foeUid := NearestFoe(battle, unit)
	if _foeUid.is_empty():
		return "wait:" + _uid
	for _skill in unit.get("skills", []):
		var _sid := ""
		if _skill is Dictionary:
			_sid = str((_skill as Dictionary).get("id", ""))
		else:
			_sid = str(_skill)
		if _sid.is_empty():
			continue
		var _events: Array = battle.UseSkill(_sid, _foeUid)
		if not _events.is_empty():
			return "skill:%s->%s" % [_uid, _foeUid]
	var _cell := StepToward(battle, unit, _foeUid)
	if _cell.x >= 0:
		var _moved: Array = battle.MoveCurrent(_cell)
		if not _moved.is_empty():
			return "move:%s->%d,%d" % [_uid, _cell.x, _cell.y]
	return "wait:" + _uid


func NearestFoe(battle: Variant, unit: Dictionary) -> String:
	var _mySide := str(unit.get("side", ""))
	var _best := ""
	var _bestD := 1 << 30
	var _pos: Vector2i = unit.get("pos", Vector2i.ZERO)
	for _raw in battle.Units:
		if not (_raw is Dictionary):
			continue
		var _u := _raw as Dictionary
		if str(_u.get("side", "")) == _mySide:
			continue
		if int(_u.get("hp", 0)) <= 0:
			continue
		var _d := _pos.distance_squared_to(_u.get("pos", Vector2i.ZERO))
		if _d < _bestD:
			_bestD = _d
			_best = str(_u.get("uid", ""))
	return _best


func StepToward(battle: Variant, unit: Dictionary, foeUid: String) -> Vector2i:
	var _foe: Dictionary = battle.UnitByUid(foeUid)
	if _foe.is_empty():
		return Vector2i(-1, -1)
	var _target: Vector2i = _foe.get("pos", Vector2i(-1, -1))
	var _best: Vector2i = unit.get("pos", Vector2i(-1, -1))
	var _bestD := _target.distance_squared_to(_best)
	for _cell in battle.ReachableCells(unit):
		var _d := _target.distance_squared_to(_cell)
		if _d < _bestD:
			_best = _cell
			_bestD = _d
	return _best if _best != unit.get("pos", Vector2i(-1, -1)) else Vector2i(-1, -1)


func HasAction(trace: Array) -> bool:
	for _step in trace:
		var _text := str(_step)
		if _text.begins_with("skill:") or _text.begins_with("move:"):
			return true
	return false


func Digest(trace: Array) -> String:
	var _ctx := HashingContext.new()
	_ctx.start(HashingContext.HASH_SHA256)
	for _step in trace:
		_ctx.update(str(_step).to_utf8_buffer())
		_ctx.update("\n".to_utf8_buffer())
	return _ctx.finish().hex_encode().substr(0, 16)


func Party() -> Array:
	return [
		{"uid": "blue1", "name": "甲", "hp": 120.0, "maxHp": 120.0,
			"atk": 30.0, "def": 0.0, "speed": 20.0, "skills": [{"id": "1"}]},
		{"uid": "blue2", "name": "丙", "hp": 120.0, "maxHp": 120.0,
			"atk": 28.0, "def": 0.0, "speed": 14.0, "skills": [{"id": "1"}]},
	]


func Enemies() -> Array:
	return [
		{"uid": "red1", "name": "乙", "hp": 110.0, "maxHp": 110.0,
			"atk": 26.0, "def": 0.0, "speed": 10.0, "skills": [{"id": "1"}]},
		{"uid": "red2", "name": "丁", "hp": 110.0, "maxHp": 110.0,
			"atk": 24.0, "def": 0.0, "speed": 9.0, "skills": [{"id": "1"}]},
	]


func Content() -> Dictionary:
	return {
		"skills": {
			"1": {"id": "1", "name": "普通攻击", "category": "basic",
				"target": "enemy", "targetMode": "single", "targetSide": "enemy",
				"mode": "selectedUnit", "targetSlot": 0, "shape": "point",
				"aoeRadius": 0, "maxTargets": 1, "minRange": 0, "maxRange": 1,
				"gridRange": 1,
				"effects": [{"type": "damage", "ratio": 1.0, "flat": 0}]},
		},
		"statuses": {},
		"combatRules": {},
		"items": {},
		"battleItems": {},
	}


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)
