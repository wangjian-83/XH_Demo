extends Node

## 方格战旗内核自测：站位、移动范围、路径、行动序、技能、反击、治疗、AI 自动战、胜负。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/Grid.tscn

const GRID_SCRIPT := preload("res://Assets/Scripts/Battle/core/GridBattle.gd")
const STATUS_SCRIPT := preload("res://Assets/Scripts/Battle/core/BattleStatusService.gd")


class FakeAI:
	var calls := 0

	func ChooseAction(_actor: Dictionary, _context: Dictionary) -> Dictionary:
		calls += 1
		return {"skillId": "6", "targetUid": "b1"}

var passCount := 0
var fail := 0
var skills: Dictionary = {}
var statuses: Dictionary = {}
var rules: Dictionary = {}


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _bootOk: bool = await Kernel.Boot()
	Check(_bootOk, "Kernel.boot")
	var _data: DataService = Kernel.GetService("data")
	for _row in _data.Table("skills"):
		skills[str(_row.get("tag", DataService.IdText(_row.get("id", ""))))] = _row
	for _row in _data.Table("statuses"):
		statuses[str(_row.get("tag", _row.get("id", "")))] = _row
	rules = (Kernel.Assets.LoadJson("data/combatRules.json", {}) as Dictionary).duplicate(true)
	TestPlacement()
	TestMovement()
	TestFacing()
	TestTurnOrder()
	TestAttackAndCounter()
	TestHeal()
	TestStatusRules()
	TestStatusWiring()
	TestFootprints()
	TestShapes()
	TestSkillRanges()
	TestAiSystem()
	TestRealLineup()
	TestAutoBattle()
	Finish()


func Content() -> Dictionary:
	return {"skills": skills, "statuses": statuses, "combatRules": rules}


func Unit(uid: String, side: String, stats: Dictionary, skillIds: Array, move: int, sizeW: int = 1, sizeH: int = 1) -> Dictionary:
	var _skills: Array = []
	for _skillId in skillIds:
		_skills.append({"id": str(_skillId), "level": 1})
	return {
		"uid": uid,
		"name": uid,
		"side": side,
		"maxHp": float(stats.get("maxHp", 200)),
		"hp": float(stats.get("hp", stats.get("maxHp", 200))),
		"mp": float(stats.get("mp", 0)),
		"maxMp": float(stats.get("maxMp", 0)),
		"atk": float(stats.get("atk", 20)),
		"def": float(stats.get("def", 0)),
		"speed": float(stats.get("speed", 10)),
		"crit": 0.0,
		"critDamage": 1.5,
		"dodge": 0.0,
		"hitRateBonus": 1.0,
		"move": move,
		"skills": _skills,
		"statuses": {},
		"sizeW": sizeW,
		"sizeH": sizeH,
	}


func TestPlacement() -> void:
	var _party: Array = [
		Unit("b1", "blue", {"speed": 18}, ["1"], 4),
		Unit("b2", "blue", {"speed": 22}, ["1"], 4),
		Unit("b3", "blue", {"speed": 15}, ["1"], 4),
	]
	var _enemies: Array = [
		Unit("r1", "red", {"speed": 15}, ["1"], 4),
		Unit("r2", "red", {"speed": 15}, ["1"], 4),
		Unit("r3", "red", {"speed": 13}, ["1"], 4),
	]
	var _battle: GridBattle = GRID_SCRIPT.new()
	_battle.Setup(_party, _enemies, Content(), 1)
	var _state: Dictionary = _battle.GetState()
	var _blueRows: Array = []
	var _redRows: Array = []
	for _unit in _state["units"]:
		var _pos: Vector2i = _unit["pos"]
		if str(_unit["side"]) == "blue":
			_blueRows.append(_pos)
			Check(_pos.x <= 2, "蓝方在左侧 x=%d" % _pos.x)
		else:
			_redRows.append(_pos)
			Check(_pos.x >= 9, "红方在右侧 x=%d" % _pos.x)
	Check(_blueRows.size() == 3, "蓝方 3 人上场")
	Check(_redRows.size() == 3, "红方 3 人上场")
	var _positions := {}
	for _pos in _blueRows + _redRows:
		Check(not _positions.has(_pos), "站位不重叠 " + str(_pos))
		_positions[_pos] = true


func TestMovement() -> void:
	var _party: Array = [Unit("b1", "blue", {"speed": 16}, ["1"], 4)]
	var _enemies: Array = [Unit("r1", "red", {"speed": 10}, ["1"], 4)]
	var _battle: GridBattle = GRID_SCRIPT.new()
	_battle.Setup(_party, _enemies, Content(), 2)
	_battle.Start()
	var _unit: Dictionary = _battle.CurrentUnit()
	Check(str(_unit["uid"]) == "b1", "移动测试轮到 b1")
	var _reach: Array = _battle.ReachableCells(_unit)
	Check(_reach.size() == 30, "移动 4 格可达 30 格，菱形裁掉越界行（实际 %d）" % _reach.size())
	Check(_reach.has(Vector2i(5, 4)) and not _reach.has(Vector2i(5, 3)), "移动范围是曼哈顿菱形，不含斜角远格")
	var _path: Array = _battle.PathTo(_unit, Vector2i(5, 4))
	Check(_path.size() == 5, "到 (5,4) 路径 5 格（实际 %d）" % _path.size())
	Check(_path[0] == _unit["pos"], "路径起点是当前格 %s" % str(_unit["pos"]))
	Check(_path[_path.size() - 1] == Vector2i(5, 4), "路径终点是目标格")
	var _blocked := _battle.ReachableCells(_unit)
	Check(not _blocked.has(Vector2i(10, 3)), "敌方格不可走")
	_battle.MoveCurrent(Vector2i(5, 4))
	var _moved: Dictionary = _battle.CurrentUnit()
	Check(_moved["pos"] == Vector2i(5, 4), "移动后位置更新")
	Check(_battle.ReachableCells(_moved).is_empty(), "一回合只能移动一次")


func TestFacing() -> void:
	print("-- 移动朝向")
	var _battle: GridBattle = GRID_SCRIPT.new()
	_battle.Setup(
		[Unit("b1", "blue", {"speed": 30}, ["1"], 6)],
		[Unit("r1", "red", {"speed": 10}, ["1"], 6)],
		Content(), 11)
	var _blue: Dictionary = _battle.ByUid["b1"]
	var _red: Dictionary = _battle.ByUid["r1"]
	Check(int(_blue["facing"]) == 1, "蓝方初始朝右")
	Check(int(_red["facing"]) == -1, "红方初始朝左")
	_battle.Occupied.clear()
	_blue["pos"] = Vector2i(1, 4)
	_battle.Occupy(_blue)
	_red["pos"] = Vector2i(10, 4)
	_battle.Occupy(_red)
	_battle.Start()
	_battle.MoveCurrent(Vector2i(1, 7))
	Check(int(_blue["facing"]) == -1, "向屏幕左移动后朝左")

	var _battle2: GridBattle = GRID_SCRIPT.new()
	_battle2.Setup(
		[Unit("b2", "blue", {"speed": 10}, ["1"], 6)],
		[Unit("r2", "red", {"speed": 30}, ["1"], 6)],
		Content(), 12)
	var _blue2: Dictionary = _battle2.ByUid["b2"]
	var _red2: Dictionary = _battle2.ByUid["r2"]
	_battle2.Occupied.clear()
	_blue2["pos"] = Vector2i(1, 4)
	_battle2.Occupy(_blue2)
	_red2["pos"] = Vector2i(10, 4)
	_battle2.Occupy(_red2)
	_battle2.Start()
	_battle2.MoveCurrent(Vector2i(11, 4))
	Check(int(_red2["facing"]) == 1, "红方向屏幕右移动后翻朝右")

	var _battle3: GridBattle = GRID_SCRIPT.new()
	_battle3.Setup(
		[Unit("b3", "blue", {"speed": 10}, ["1"], 6)],
		[Unit("r3", "red", {"speed": 30}, ["1"], 6)],
		Content(), 13)
	var _blue3: Dictionary = _battle3.ByUid["b3"]
	var _red3: Dictionary = _battle3.ByUid["r3"]
	_battle3.Occupied.clear()
	_blue3["pos"] = Vector2i(1, 4)
	_battle3.Occupy(_blue3)
	_red3["pos"] = Vector2i(8, 1)
	_battle3.Occupy(_red3)
	_battle3.Start()
	_battle3.MoveCurrent(Vector2i(10, 3))
	Check(int(_red3["facing"]) == -1, "纯纵深移动保持原朝向")
	var _stateFacing := 0
	for _entry in _battle3.GetState()["units"]:
		if str(_entry["uid"]) == "r3":
			_stateFacing = int(_entry.get("facing", 0))
	Check(_stateFacing == -1, "状态里带朝向")


func TestTurnOrder() -> void:
	var _party: Array = [Unit("slow", "blue", {"speed": 10}, ["1"], 4)]
	var _enemies: Array = [Unit("fast", "red", {"speed": 30}, ["1"], 4)]
	var _battle: GridBattle = GRID_SCRIPT.new()
	_battle.Setup(_party, _enemies, Content(), 3)
	_battle.Start()
	Check(str(_battle.CurrentUnit()["uid"]) == "fast", "速度高者先手")
	Check(_battle.GetState()["order"].size() == 2, "行动序含 2 人")


func TestAttackAndCounter() -> void:
	rules["counterChance"] = 1.0
	var _party: Array = [Unit("b1", "blue", {"speed": 30, "atk": 20, "maxHp": 300}, ["1"], 9)]
	var _enemies: Array = [Unit("r1", "red", {"speed": 10, "atk": 12, "maxHp": 400}, ["1"], 0)]
	var _battle: GridBattle = GRID_SCRIPT.new()
	_battle.Setup(_party, _enemies, Content(), 4)
	_battle.Start()
	Check(not _battle.CanUseSkill(_battle.CurrentUnit(), "6"), "没学的技能不能使用")
	var _events: Array = _battle.MoveCurrent(Vector2i(9, 4))
	Check(not _events.is_empty(), "移动到目标身旁")
	var _redBefore: Dictionary = _battle.UnitAt(Vector2i(10, 4))
	var _redHpBefore := float(_redBefore["hp"])
	print("DEBUG skills keys=", skills.keys())
	print("DEBUG unit skills=", _battle.CurrentUnit().get("skills", []))
	print("DEBUG usable=", _battle.UsableSkills(_battle.CurrentUnit()))
	print("DEBUG skill1=", skills.get("1", {}).get("id"))
	print("DEBUG targets=", _battle.TargetsFor(_battle.CurrentUnit(), skills.get("1", {})))
	var _skillEvents: Array = _battle.UseSkill("1", "r1")
	var _hasDamage := false
	var _hasCounter := false
	for _event in _skillEvents:
		if str(_event.get("type", "")) == "damage":
			if bool(_event.get("counter", false)):
				_hasCounter = true
			else:
				_hasDamage = true
	Check(_hasDamage, "攻击产生伤害事件")
	Check(_hasCounter, "近战攻击触发反击")
	var _redAfter: Dictionary = _battle.UnitAt(Vector2i(10, 4))
	Check(float(_redAfter["hp"]) < _redHpBefore, "目标掉血")
	Check(float(_battle.ByUid["b1"]["hp"]) < 300.0, "攻击者被反击掉血")
	Check(bool(_battle.GetState()["units"].filter(func(u: Dictionary) -> bool: return str(u["uid"]) == "b1")[0]["hasActed"]), "行动后标记已行动")


func TestHeal() -> void:
	var _party: Array = [Unit("healer", "blue", {"speed": 30, "atk": 10, "maxHp": 200, "hp": 80, "mp": 40, "maxMp": 40}, ["4"], 4)]
	var _enemies: Array = [Unit("dummy", "red", {"speed": 10, "atk": 1}, ["1"], 4)]
	var _battle: GridBattle = GRID_SCRIPT.new()
	_battle.Setup(_party, _enemies, Content(), 5)
	_battle.Start()
	var _events: Array = _battle.UseSkill("4", "healer")
	var _healed := false
	for _event in _events:
		if str(_event.get("type", "")) == "heal" and int(_event.get("amount", 0)) > 0:
			_healed = true
	Check(_healed, "治疗产生回血事件")
	Check(float(_battle.ByUid["healer"]["hp"]) > 80.0, "治疗目标回血")
	Check(float(_battle.ByUid["healer"]["mp"]) < 40.0, "治疗消耗法力")


func TestStatusRules() -> void:
	print("-- 状态规则：石化 / 冰冻 / 冻结 / 麻痹")
	var _petrified := Unit("p", "blue", {"maxHp": 200, "hp": 120}, ["1"], 0)
	STATUS_SCRIPT.Apply(_petrified, "petrify", statuses, 2, 1)
	Check(STATUS_SCRIPT.BlocksAction(_petrified), "石化封锁行动")
	Check(not STATUS_SCRIPT.CanReceiveEffect(_petrified, {"type": "heal"}, statuses), "石化不能接受治疗")
	Check(not STATUS_SCRIPT.CanReceiveEffect(_petrified, {"type": "status", "status": "invincible"}, statuses), "石化不吃增益状态")
	Check(STATUS_SCRIPT.CanReceiveEffect(_petrified, {"type": "damage"}, statuses), "石化仍会受到伤害")
	Check(STATUS_SCRIPT.CanReceiveEffect(_petrified, {"type": "status", "status": "poison"}, statuses), "石化仍会吃负面状态")

	var _chilled := Unit("c", "blue", {"maxHp": 200}, ["1"], 0)
	STATUS_SCRIPT.Apply(_chilled, "freeze", statuses, 2, 1)
	Check(not STATUS_SCRIPT.BlocksAction(_chilled), "冰冻不封锁行动")
	Check(absf(STATUS_SCRIPT.SpeedMultiplier(_chilled, statuses, rules) - 0.8) < 0.001, "冰冻降速 20%")
	Check(STATUS_SCRIPT.CanReceiveEffect(_chilled, {"type": "heal"}, statuses), "冰冻能接受治疗")
	var _frozen := Unit("f", "blue", {"maxHp": 200}, ["1"], 0)
	STATUS_SCRIPT.Apply(_frozen, "burn", statuses, 3, 1)
	STATUS_SCRIPT.Apply(_frozen, "frozen", statuses, 2, 1)
	Check(not STATUS_SCRIPT.CanReceiveEffect(_frozen, {"type": "damage"}, statuses), "冻结不吃伤害")
	Check(not STATUS_SCRIPT.CanReceiveEffect(_frozen, {"type": "heal"}, statuses), "冻结不接受治疗")
	Check(STATUS_SCRIPT.BlocksAction(_frozen), "冻结封锁行动")
	var _burnDamage := 0
	for _entry in STATUS_SCRIPT.TickRound(_frozen, statuses):
		var _tick: Dictionary = _entry
		if str(_tick.get("status", "")) == "burn":
			_burnDamage = int(_tick.get("damage", 0))
	Check(_burnDamage > 0, "冻结时身上已有的灼烧照常结算")

	var _numb := Unit("n", "blue", {"maxHp": 200}, ["1"], 0)
	STATUS_SCRIPT.Apply(_numb, "paralyze", statuses, 2, 1)
	Check(STATUS_SCRIPT.BlocksSkill(_numb, skills["1"]), "麻痹禁止普攻")
	Check(STATUS_SCRIPT.BlocksSkill(_numb, skills["2"]), "麻痹禁止物理技能")
	Check(not STATUS_SCRIPT.BlocksSkill(_numb, skills["3"]), "麻痹仍可释放法术")
	Check(absf(STATUS_SCRIPT.SpeedMultiplier(_numb, statuses, rules) - 1.0) < 0.001, "麻痹不再降速")


func TestStatusWiring() -> void:
	print("-- 技能带状态")
	var _wiring := {"3": "freeze", "5": "paralyze", "8": "petrify", "13": "freeze", "15": "paralyze"}
	for _skillId in _wiring.keys():
		var _found := false
		for _raw in (skills[_skillId] as Dictionary).get("effects", []):
			var _effect: Dictionary = _raw
			if str(_effect.get("status", "")) == str(_wiring[_skillId]):
				_found = true
		Check(_found, "技能 %s 带状态 %s" % [_skillId, str(_wiring[_skillId])])
	var _novaFrozen := false
	for _raw in (skills["13"] as Dictionary).get("effects", []):
		var _effect: Dictionary = _raw
		if str(_effect.get("status", "")) == "frozen":
			_novaFrozen = true
	Check(_novaFrozen, "冰霜新星带冻结")

	var _frost: Dictionary = (skills["3"] as Dictionary).duplicate(true)
	_frost["id"] = "tFrost"
	for _raw in _frost.get("effects", []):
		var _effect: Dictionary = _raw
		if str(_effect.get("type", "")) == "status":
			_effect["chance"] = 1.0
	skills["tFrost"] = _frost
	var _battle := ShapeBattle("tFrost", Vector2i(2, 4), {"e": Vector2i(5, 4)})
	_battle.ByUid["caster"]["mp"] = 50.0
	_battle.ByUid["caster"]["maxMp"] = 50.0
	var _target: Dictionary = _battle.ByUid["e"]
	Check(not STATUS_SCRIPT.HasStatus(_target, "freeze"), "施法前目标没有冰冻")
	CastAt(_battle, "tFrost", "e", Vector2i(-1, -1))
	Check(STATUS_SCRIPT.HasStatus(_target, "freeze"), "寒冰箭必中时给目标挂上冰冻")


func TestFootprints() -> void:
	print("-- 多格占地")
	var _party: Array = [
		Unit("b1", "blue", {"speed": 30, "maxHp": 500, "mp": 99, "maxMp": 99}, ["5", "1"], 4, 2, 2),
		Unit("b2", "blue", {"speed": 10, "maxHp": 300}, ["1"], 4, 1, 1),
	]
	var _enemies: Array = [
		Unit("huge", "red", {"speed": 10, "maxHp": 8}, ["1"], 4, 2, 3),
		Unit("wide", "red", {"speed": 9, "maxHp": 200}, ["1"], 4, 3, 1),
	]
	var _battle: GridBattle = GRID_SCRIPT.new()
	_battle.Setup(_party, _enemies, Content(), 7)
	var _byUid := {}
	for _unit in _battle.GetState()["units"]:
		_byUid[str(_unit["uid"])] = _unit
	Check(int((_byUid["b1"]["size"] as Vector2i).x) == 2 and int((_byUid["b1"]["size"] as Vector2i).y) == 2, "2×2 占地登记")
	Check((_byUid["huge"]["cells"] as Array).size() == 6, "2×3 占 6 格")
	Check((_byUid["wide"]["cells"] as Array).size() == 3, "3×1 占 3 格")
	var _outside := 0
	var _wrongOwner := 0
	var _overlap := 0
	var _seen := {}
	for _uid in _byUid.keys():
		for _raw in _byUid[_uid]["cells"]:
			var _cell: Vector2i = _raw
			if _cell.x < 0 or _cell.y < 0 or _cell.x >= 12 or _cell.y >= 8:
				_outside += 1
			if str(_battle.UnitAt(_cell).get("uid", "")) != str(_uid):
				_wrongOwner += 1
			if _seen.has(_cell):
				_overlap += 1
			_seen[_cell] = true
	Check(_outside == 0, "占地全部在 12×8 内")
	Check(_wrongOwner == 0, "每个占地格 unit_at 都回到同一个角色")
	Check(_overlap == 0, "占地互不重叠")

	print("-- 最近格距离")
	var _duelParty: Array = [Unit("c", "blue", {"speed": 30, "atk": 5}, ["1"], 4, 1, 1)]
	var _duelEnemies: Array = [Unit("tall", "red", {"speed": 10, "maxHp": 100}, ["1"], 0, 1, 3)]
	var _duel: GridBattle = GRID_SCRIPT.new()
	_duel.Setup(_duelParty, _duelEnemies, Content(), 8)
	_duel.Start()
	_duel.Occupied.clear()
	var _caster: Dictionary = _duel.ByUid["c"]
	_caster["pos"] = Vector2i(1, 5)
	_duel.Occupy(_caster)
	var _tall: Dictionary = _duel.ByUid["tall"]
	_tall["pos"] = Vector2i(2, 3)
	_duel.Occupy(_tall)
	var _targets: Array = _duel.TargetsFor(_caster, _duel.SkillById("1"))
	Check(_targets.size() == 1, "锚点隔 2 格但尾部相邻，1 格攻击仍够得着目标")
	var _castEvents: Array = _duel.UseSkill("1", "tall")
	Check(not _castEvents.is_empty(), "大体积目标锚点超距但身体够得着时能施法")

	print("-- 整块移动")
	var _moveParty: Array = [Unit("m", "blue", {"speed": 30}, ["1"], 4, 2, 2)]
	var _moveEnemies: Array = [Unit("e", "red", {"speed": 10}, ["1"], 0, 1, 1)]
	var _mover: GridBattle = GRID_SCRIPT.new()
	_mover.Setup(_moveParty, _moveEnemies, Content(), 10)
	_mover.Start()
	var _unit: Dictionary = _mover.CurrentUnit()
	var _anchors: Array = _mover.ReachableCells(_unit)
	Check(not _anchors.is_empty(), "2×2 有可走锚点")
	if not _anchors.is_empty():
		var _anchor: Vector2i = _anchors[0]
		var _beforeCells: Array = _mover.UnitCells(_unit).duplicate()
		var _clickCell: Vector2i = _anchor + Vector2i(1, 1)
		_mover.MoveCurrent(_clickCell)
		var _landed: Vector2i = _unit["pos"]
		var _landedBlock: Array = _mover.BlockCells(_landed, Vector2i(2, 2))
		Check(_anchors.has(_landed) and _landedBlock.has(_clickCell), "点块内任意格落到覆盖该格的锚点")
		var _afterCells: Array = _mover.UnitCells(_unit)
		Check(_afterCells.size() == 4, "移动后仍占 4 格")
		var _released := 0
		for _raw in _beforeCells:
			var _cell: Vector2i = _raw
			if not _afterCells.has(_cell) and _mover.UnitAt(_cell).is_empty():
				_released += 1
		Check(_released > 0, "离开的格子已释放（%d 格）" % _released)

	print("-- 全屏只结算一次 + 死亡清整块")
	var _aoeParty: Array = [Unit("caster", "blue", {"speed": 40, "atk": 20, "mp": 99, "maxMp": 99}, ["5"], 4, 1, 1)]
	var _aoeEnemies: Array = [
		Unit("fat", "red", {"speed": 10, "maxHp": 6}, ["1"], 4, 2, 3),
		Unit("thin", "red", {"speed": 10, "maxHp": 300}, ["1"], 4, 1, 1),
	]
	var _aoe: GridBattle = GRID_SCRIPT.new()
	_aoe.Setup(_aoeParty, _aoeEnemies, Content(), 9)
	_aoe.Start()
	Check(str(_aoe.CurrentUnit().get("uid", "")) == "caster", "全屏测试轮到施法者")
	var _fatCells: Array = _aoe.UnitCells(_aoe.ByUid["fat"]).duplicate()
	var _events: Array = _aoe.UseSkill("5")
	var _hits := {}
	for _event in _events:
		if str(_event.get("type", "")) == "damage":
			var _targetUid := str(_event.get("targetUid", ""))
			_hits[_targetUid] = int(_hits.get(_targetUid, 0)) + 1
	Check(int(_hits.get("fat", 0)) == 1, "占 6 格的角色只吃 1 次伤害（实际 %d）" % int(_hits.get("fat", 0)))
	Check(int(_hits.get("thin", 0)) == 1, "1 格角色吃 1 次伤害")
	Check(_hits.size() == 2, "全屏只对 2 个角色结算")
	Check(float(_aoe.ByUid["fat"]["hp"]) <= 0.0, "6 格角色被击杀")
	var _leftover := 0
	for _raw in _fatCells:
		if not _aoe.UnitAt(_raw).is_empty():
			_leftover += 1
	Check(_leftover == 0, "死亡后 6 格全部释放")


func TestShapes() -> void:
	print("-- 形状偏移表")
	var _battle: GridBattle = GRID_SCRIPT.new()
	var _origin := Vector2i(5, 4)
	Check(ShapeCells(_battle, _origin, "point", 0).size() == 1, "点 = 1 格")
	var _row := ShapeCells(_battle, _origin, "row", 2)
	Check(_row.size() == 5 and _row.has(Vector2i(3, 4)) and _row.has(Vector2i(7, 4)) \
		and not _row.has(Vector2i(5, 5)), "横排 r=2 = 同行 5 格")
	var _column := ShapeCells(_battle, _origin, "column", 1)
	Check(_column.size() == 3 and _column.has(Vector2i(5, 3)) and _column.has(Vector2i(5, 5)) \
		and not _column.has(Vector2i(4, 4)), "竖列 r=1 = 同列 3 格")
	var _cross := ShapeCells(_battle, _origin, "cross", 1)
	Check(_cross.size() == 5 and _cross.has(Vector2i(4, 4)) and _cross.has(Vector2i(5, 3)) \
		and not _cross.has(Vector2i(4, 3)), "十字 r=1 = 5 格，不含斜角")
	var _diag := ShapeCells(_battle, _origin, "diagCross", 1)
	Check(_diag.size() == 5 and _diag.has(Vector2i(4, 3)) and _diag.has(Vector2i(6, 5)) \
		and not _diag.has(Vector2i(4, 4)), "斜十字 r=1 = 5 格，不含正角")
	var _diamond := ShapeCells(_battle, _origin, "diamond", 3)
	Check(_diamond.size() == 25 and _diamond.has(Vector2i(2, 4)) and _diamond.has(Vector2i(7, 5)) \
		and not _diamond.has(Vector2i(7, 6)), "菱形 r=3 = 25 格，曼哈顿半径 3")
	var _circle := ShapeCells(_battle, _origin, "circle", 3)
	Check(_circle.size() == 29 and _circle.has(Vector2i(7, 6)) and _circle.has(Vector2i(8, 4)) \
		and not _circle.has(Vector2i(8, 5)), "圆形 r=3 = 29 格，欧氏半径 3")
	var _rect := ShapeCells(_battle, _origin, "rect", 1)
	Check(_rect.size() == 9 and _rect.has(Vector2i(4, 3)) and _rect.has(Vector2i(6, 5)), "矩形 r=1 = 3×3")
	var _edge := ShapeCells(_battle, Vector2i(0, 0), "row", 2)
	Check(_edge.size() == 3 and not _edge.has(Vector2i(-1, 0)), "越界格被裁掉")

	print("-- 十字施法")
	skills["tCross"] = ShapeSkill("tCross", "cross", 1, 4)
	var _crossBattle := ShapeBattle("tCross", Vector2i(2, 4), {
		"e": Vector2i(5, 3), "n": Vector2i(5, 2), "w": Vector2i(4, 3), "s": Vector2i(5, 4),
		"d": Vector2i(4, 2), "f": Vector2i(8, 3),
	})
	var _farEvents := CastAt(_crossBattle, "tCross", "", Vector2i(11, 7))
	Check(_farEvents.is_empty(), "基点在射程外不施放")
	var _crossHits := DamageUids(CastAt(_crossBattle, "tCross", "", Vector2i(5, 3)))
	Check(_crossHits.size() == 4, "十字命中 4 人（实际 %d）" % _crossHits.size())
	Check(_crossHits.has("e") and _crossHits.has("n") and _crossHits.has("w") and _crossHits.has("s"), "十字命中基点与上下左右")
	Check(not _crossHits.has("d") and not _crossHits.has("f"), "十字不打斜角与形状外")

	print("-- 横排施法")
	skills["tRow"] = ShapeSkill("tRow", "row", 2, 5)
	var _rowBattle := ShapeBattle("tRow", Vector2i(2, 4), {
		"a": Vector2i(3, 3), "b": Vector2i(4, 3), "c": Vector2i(5, 3), "d": Vector2i(6, 3),
		"e": Vector2i(7, 3), "off": Vector2i(5, 2),
	})
	var _rowHits := DamageUids(CastAt(_rowBattle, "tRow", "", Vector2i(5, 3)))
	Check(_rowHits.size() == 5, "横排命中 5 人（实际 %d）" % _rowHits.size())
	Check(_rowHits.has("a") and _rowHits.has("e") and not _rowHits.has("off"), "横排只打同一行")

	print("-- 连锁施法")
	skills["tChain"] = ShapeSkill("tChain", "chain", 1, 5, 3, 0.5)
	var _chainBattle := ShapeBattle("tChain", Vector2i(2, 4), {
		"e": Vector2i(5, 3), "n": Vector2i(5, 2), "nn": Vector2i(5, 1),
	})
	var _chainEvents := CastAt(_chainBattle, "tChain", "", Vector2i(5, 3))
	var _chainOrder: Array = []
	var _chainDamage: Dictionary = {}
	for _raw in _chainEvents:
		var _event: Dictionary = _raw
		if str(_event.get("type", "")) != "damage" or bool(_event.get("counter", false)):
			continue
		var _uid := str(_event.get("targetUid", ""))
		if _chainDamage.has(_uid):
			continue
		_chainOrder.append(_uid)
		_chainDamage[_uid] = int(_event.get("amount", 0))
	Check(_chainOrder.size() == 3, "连锁命中 3 人（实际 %d）" % _chainOrder.size())
	if _chainOrder.size() == 3:
		Check(str(_chainOrder[0]) == "e", "连锁首击是基点单位")
		Check(int(_chainDamage[_chainOrder[0]]) > int(_chainDamage[_chainOrder[1]]) \
			and int(_chainDamage[_chainOrder[1]]) > int(_chainDamage[_chainOrder[2]]), "连锁伤害按 0.5 衰减")

	print("-- AI 选择基点")
	skills["tAiCross"] = ShapeSkill("tAiCross", "cross", 1, 5)
	var _aiBattle := ShapeBattle("tAiCross", Vector2i(2, 4), {
		"e": Vector2i(5, 3), "n": Vector2i(5, 2), "w": Vector2i(4, 3),
	})
	var _plan := _aiBattle.AiPlan(_aiBattle.CurrentUnit())
	Check(str(_plan.get("action", "")) == "skill", "AI 使用形状技能")
	var _aiHits := DamageUids(CastAt(_aiBattle, str(_plan.get("skillId", "")),
		str(_plan.get("targetUid", "")), _plan.get("targetCell", Vector2i(-1, -1))))
	Check(_aiHits.size() == 3, "AI 基点命中 3 人（实际 %d）" % _aiHits.size())


func TestSkillRanges() -> void:
	print("-- 选择范围按菱形")
	skills["tPoint4"] = ShapeSkill("tPoint4", "point", 0, 4)
	var _pointBattle := ShapeBattle("tPoint4", Vector2i(2, 4), {
		"near": Vector2i(4, 6), "diag": Vector2i(5, 6),
	})
	var _selectable: Array = _pointBattle.TargetsFor(_pointBattle.CurrentUnit(),
		_pointBattle.SkillById("tPoint4"))
	var _selectableUids: Array = []
	for _candidate in _selectable:
		_selectableUids.append(str(_candidate.get("uid", "")))
	Check(_selectableUids.has("near"), "曼哈顿 4 的敌人可选")
	Check(not _selectableUids.has("diag"), "曼哈顿 5 的斜角敌人不可选")
	Check(not _pointBattle.IsValidTarget("tPoint4", "diag"), "超距敌人无法选定为目标")
	var _rangeCells: Array = _pointBattle.SkillRangeCells(_pointBattle.CurrentUnit(),
		_pointBattle.SkillById("tPoint4"))
	Check(_rangeCells.has(Vector2i(6, 4)) and not _rangeCells.has(Vector2i(7, 4)),
		"射程格按曼哈顿半径 4 展开（实际 %d 格）" % _rangeCells.size())
	Check(_rangeCells.has(Vector2i(2, 4)), "射程含自身格，可以原地释放")

	print("-- 空地也能施法，按形状命中")
	skills["tCrossUnit"] = ShapeSkill("tCrossUnit", "cross", 1, 5)
	var _emptyBattle := ShapeBattle("tCrossUnit", Vector2i(2, 4), {
		"e": Vector2i(5, 3), "n": Vector2i(5, 2),
	})
	var _emptyHits := DamageUids(CastAt(_emptyBattle, "tCrossUnit", "", Vector2i(6, 3)))
	Check(_emptyHits.has("e"), "空格作为基点时，形状内的敌人照样挨打")
	var _unitBattle := ShapeBattle("tCrossUnit", Vector2i(2, 4), {
		"e": Vector2i(5, 3), "n": Vector2i(5, 2),
	})
	var _unitHits := DamageUids(CastAt(_unitBattle, "tCrossUnit", "", Vector2i(5, 3)))
	Check(_unitHits.has("e") and _unitHits.has("n"), "单位格作为基点按形状展开")

	print("-- 原地释放")
	var _selfBattle := ShapeBattle("tCrossUnit", Vector2i(2, 4), {"e": Vector2i(3, 4)})
	var _selfHits := DamageUids(CastAt(_selfBattle, "tCrossUnit", "", Vector2i(2, 4)))
	Check(_selfHits.has("e"), "点自身格子原地释放，形状内的敌人挨打")

	print("-- 空地空放")
	var _whiffBattle := ShapeBattle("tPoint4", Vector2i(2, 4), {"e": Vector2i(5, 3)})
	var _whiffEvents := CastAt(_whiffBattle, "tPoint4", "", Vector2i(2, 1))
	var _hasSkillEvent := false
	var _hasDamageEvent := false
	for _raw in _whiffEvents:
		var _ev: Dictionary = _raw
		if str(_ev.get("type", "")) == "skill":
			_hasSkillEvent = true
		if str(_ev.get("type", "")) == "damage":
			_hasDamageEvent = true
	Check(_hasSkillEvent and not _hasDamageEvent, "空地空放也产生施法事件，不造成伤害")
	Check(_whiffBattle.HasActed(_whiffBattle.CurrentUnit()), "空放消耗行动")

	print("-- 全体技能双方都吃")
	skills["tAllSide"] = ShapeSkill("tAllSide", "cross", 1, 5)
	skills["tAllSide"]["targetSide"] = "all"
	skills["tAllSide"]["target"] = "all"
	var _bothBattle := ShapeBattle("tAllSide", Vector2i(2, 4), {
		"e": Vector2i(5, 3),
	})
	_bothBattle.AddUnit(Unit("ally", "blue", {"speed": 1, "atk": 1, "maxHp": 500}, ["1"], 0), "blue")
	PlaceUnit(_bothBattle, "ally", Vector2i(5, 4))
	var _allyBefore := float(_bothBattle.ByUid["ally"].get("hp", 0.0))
	var _bothHits := DamageUids(CastAt(_bothBattle, "tAllSide", "", Vector2i(5, 3)))
	Check(_bothHits.has("e") and _bothHits.has("ally"), "全体技能敌我双方都命中")
	Check(float(_bothBattle.ByUid["ally"].get("hp", 0.0)) < _allyBefore, "友方确实掉血")


func ShapeCells(battle: GridBattle, origin: Vector2i, shape: String, radius: int) -> Array:
	if not battle.has_method("ShapeCells"):
		return []
	return battle.ShapeCells(origin, shape, radius)


func ShapeSkill(id: String, shape: String, radius: int, reach: int,
		maxTargets: int = 1, decay: float = 1.0) -> Dictionary:
	return {
		"id": id, "name": id, "category": "special", "target": "enemy", "targetSide": "enemy",
		"shape": shape, "aoeRadius": radius, "gridRange": reach, "maxTargets": maxTargets,
		"chainDecay": decay, "minRange": 0, "maxRange": 9,
		"power": 1.0, "flat": 0.0, "cooldown": 0, "tags": ["attack"],
		"effects": [{"type": "trueDamage", "ratio": 1.0, "flat": 0}],
	}


func ShapeBattle(skillId: String, casterCell: Vector2i, enemyAt: Dictionary,
		rngSeed: int = 77) -> GridBattle:
	var _party: Array = [Unit("caster", "blue", {"speed": 99, "atk": 200, "maxHp": 500}, [skillId], 4)]
	var _enemies: Array = []
	for _rawUid in enemyAt.keys():
		_enemies.append(Unit(str(_rawUid), "red", {"speed": 1, "atk": 1, "maxHp": 500}, ["1"], 0))
	var _battle: GridBattle = GRID_SCRIPT.new()
	_battle.Setup(_party, _enemies, Content(), rngSeed)
	_battle.Start()
	_battle.Occupied.clear()
	PlaceUnit(_battle, "caster", casterCell)
	for _rawUid in enemyAt.keys():
		PlaceUnit(_battle, str(_rawUid), enemyAt[_rawUid])
	return _battle


func PlaceUnit(battle: GridBattle, uid: String, cell: Vector2i) -> void:
	var _unit: Dictionary = battle.ByUid[uid]
	_unit["pos"] = cell
	battle.Occupy(_unit)


func CastAt(battle: GridBattle, skillId: String, targetUid: String, cell: Vector2i) -> Array:
	for _method in battle.get_method_list():
		if str(_method.get("name", "")) == "UseSkill" \
				and (_method.get("args", []) as Array).size() >= 3:
			return battle.call("UseSkill", skillId, targetUid, cell)
	if cell.x >= 0:
		return []
	return battle.call("UseSkill", skillId, targetUid)


func DamageUids(events: Array) -> Dictionary:
	var _result: Dictionary = {}
	for _raw in events:
		var _event: Dictionary = _raw
		if str(_event.get("type", "")) != "damage" or bool(_event.get("counter", false)):
			continue
		_result[str(_event.get("targetUid", ""))] = true
	return _result


func TestAiSystem() -> void:
	print("-- 最新 AI 系统（BT）接线")
	var _fake := FakeAI.new()
	var _party: Array = [Unit("b1", "blue", {"speed": 10, "maxHp": 300}, ["1"], 0)]
	var _enemies: Array = [Unit("r1", "red", {"speed": 30, "maxHp": 300}, ["1", "6"], 0)]
	_enemies[0]["ai"] = "fakeTree"
	var _battle: GridBattle = GRID_SCRIPT.new()
	_battle.Setup(_party, _enemies, Content(), 21)
	_battle.SetAiService(_fake)
	_battle.Occupied.clear()
	var _blue: Dictionary = _battle.ByUid["b1"]
	_blue["pos"] = Vector2i(5, 4)
	_battle.Occupy(_blue)
	var _red: Dictionary = _battle.ByUid["r1"]
	_red["pos"] = Vector2i(6, 4)
	_battle.Occupy(_red)
	var _plan: Dictionary = _battle.AiPlan(_red)
	Check(str(_plan.get("action", "")) == "skill" and str(_plan.get("skillId", "")) == "6", "树选的技能被战斗采用（skill 6）")
	Check(str(_plan.get("targetUid", "")) == "b1", "树选的目标被战斗采用（b1）")
	Check(_fake.calls == 1, "choose_action 被调用一次")

	var _ai: Variant = Kernel.GetService("ai")
	Check(_ai != null and _ai.has_method("ChooseAction"), "Kernel 提供 ai 服务")
	var _trees: Array = _ai.ListTrees() if _ai != null else []
	var _meta: MetaService = Kernel.GetService("meta")
	var _cases := [
		["enemyMelee", "白泽"],
		["enemyRanged", "麒麟"],
		["bossControlBt", "妖姬"],
		["bossAggressive", "无面剑主"],
	]
	for _entry in _cases:
		var _treeId := str(_entry[0])
		var _enemy: Dictionary = _meta.BuildEnemy(str(_entry[1]), 1)
		_enemy["ai"] = _treeId
		var _treeBattle: GridBattle = GRID_SCRIPT.new()
		_treeBattle.Setup([Unit("heroX", "blue", {"maxHp": 400}, ["1"], 0)], [_enemy], Content(), 22)
		_treeBattle.SetAiService(_ai)
		_treeBattle.Occupied.clear()
		var _hero: Dictionary = _treeBattle.ByUid["heroX"]
		_hero["pos"] = Vector2i(5, 4)
		_treeBattle.Occupy(_hero)
		var _foe: Dictionary = _treeBattle.ByUid[str(_enemy.get("uid", ""))]
		_foe["pos"] = Vector2i(6, 4)
		_treeBattle.Occupy(_foe)
		var _treePlan: Dictionary = _treeBattle.AiPlan(_foe)
		Check(str(_treePlan.get("action", "")) == "skill" and not str(_treePlan.get("skillId", "")).is_empty(),
			"%s 树能出招（%s）" % [_treeId, str(_treePlan.get("skillId", ""))])
	Check(_trees.has("enemyMelee") and _trees.has("bossControlBt"), "AI 树清单包含 content/ai 的图")

	var _lineupParty: Array = _meta.BuildParty()
	var _lineupEnemies: Array = []
	for _enemyId in ["白泽", "妖蛮", "麒麟", "无面剑主", "妖姬", "无面剑主"]:
		_lineupEnemies.append(_meta.BuildEnemy(str(_enemyId), 0))
	var _lineup: GridBattle = GRID_SCRIPT.new()
	_lineup.Setup(_lineupParty, _lineupEnemies, Content(), 20261031)
	_lineup.SetAiService(_ai)
	_lineup.Start()
	var _steps := 0
	while not _lineup.IsFinished() and _steps < 4000:
		_steps += 1
		RunAiTurn(_lineup)
	Check(_lineup.IsFinished(), "树 AI 驱动的真实阵容能打完（%d 步）" % _steps)


func TestRealLineup() -> void:
	print("-- 真实阵容（含首领占地）")
	var _meta: MetaService = Kernel.GetService("meta")
	var _party: Array = _meta.BuildParty()
	var _enemies: Array = []
	for _enemyId in ["白泽", "妖蛮", "麒麟", "无面剑主", "妖姬", "无面剑主"]:
		_enemies.append(_meta.BuildEnemy(str(_enemyId), 0))
	var _battle: GridBattle = GRID_SCRIPT.new()
	_battle.Setup(_party, _enemies, Content(), 20261030)
	var _placed := 0
	var _missized := 0
	var _overlap := 0
	var _seen := {}
	for _unit in _battle.Units:
		var _size := _battle.UnitSize(_unit)
		var _cells := _battle.UnitCells(_unit)
		if _cells.size() == _size.x * _size.y:
			_placed += 1
		else:
			_missized += 1
		for _raw in _cells:
			if _seen.has(_raw):
				_overlap += 1
			_seen[_raw] = true
	Check(_placed == _party.size() + _enemies.size(), "9 人都按自身尺寸落位（%d）" % _placed)
	Check(_missized == 0, "每人占地格数 = 宽×深")
	Check(_overlap == 0, "真实阵容占地不重叠")
	_battle.Start()
	var _steps := 0
	while not _battle.IsFinished() and _steps < 4000:
		_steps += 1
		RunAiTurn(_battle)
	Check(_battle.IsFinished(), "真实阵容能打完（%d 步）" % _steps)


func TestAutoBattle() -> void:
	var _party: Array = [
		Unit("b1", "blue", {"speed": 18, "atk": 22, "maxHp": 300}, ["2", "1"], 4),
		Unit("b2", "blue", {"speed": 22, "atk": 20, "maxHp": 240}, ["3", "1"], 4),
		Unit("b3", "blue", {"speed": 15, "atk": 27, "maxHp": 220, "mp": 60, "maxMp": 60}, ["5", "1"], 4),
	]
	var _enemies: Array = [
		Unit("r1", "red", {"speed": 15, "atk": 13, "maxHp": 170}, ["6", "1"], 4),
		Unit("r2", "red", {"speed": 15, "atk": 13, "maxHp": 170}, ["6", "1"], 4),
		Unit("r3", "red", {"speed": 13, "atk": 17, "maxHp": 230}, ["1"], 4),
	]
	var _battle: GridBattle = GRID_SCRIPT.new()
	_battle.Setup(_party, _enemies, Content(), 20261029)
	_battle.Start()
	var _steps := 0
	while not _battle.IsFinished() and _steps < 3000:
		_steps += 1
		RunAiTurn(_battle)
	Check(_battle.IsFinished(), "自动战斗在 3000 步内结束（实际 %d）" % _steps)
	var _result: Dictionary = _battle.GetResult()
	Check(str(_result.get("winner", "none")) in ["blue", "red", "draw"], "胜者合法: " + str(_result.get("winner", "")))
	Check(int(_result.get("rounds", 0)) >= 1, "回合数 >= 1（实际 %d）" % int(_result.get("rounds", 0)))
	Check((_result.get("log", []) as Array).size() > 10, "战报有内容")
	var _dead := 0
	for _unit in _battle.Units:
		if float(_unit.get("hp", 0.0)) <= 0.0:
			_dead += 1
	Check(_dead >= 3, "至少 3 人倒下（实际 %d）" % _dead)


func RunAiTurn(battle: GridBattle) -> void:
	var _unit: Dictionary = battle.CurrentUnit()
	if _unit.is_empty():
		return
	var _plan: Dictionary = battle.AiPlan(_unit)
	match str(_plan.get("action", "wait")):
		"moveThenSkill":
			battle.MoveCurrent(_plan.get("cell", Vector2i(-1, -1)))
			battle.UseSkill(str(_plan.get("skillId", "")), str(_plan.get("targetUid", "")),
				_plan.get("targetCell", Vector2i(-1, -1)))
		"skill":
			battle.UseSkill(str(_plan.get("skillId", "")), str(_plan.get("targetUid", "")),
				_plan.get("targetCell", Vector2i(-1, -1)))
		"move":
			battle.MoveCurrent(_plan.get("cell", Vector2i(-1, -1)))
		_:
			pass
	battle.EndTurn()


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)


func Finish() -> void:
	print("")
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
