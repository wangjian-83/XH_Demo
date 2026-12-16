class_name GridBattle
extends RefCounted

## 方格战旗内核：12 x 8 格、速度行动序、移动 + 技能 + 反击，敌方由内置 AI 行动。
## 伤害 / 治疗 / 状态复用 BattleFormula 与 BattleStatusService；不依赖场景。

# 战斗事件有更新 .
signal Changed(events: Array)

## 移动只走四方向：移动范围是曼哈顿半径的菱形，与技能选择范围同一套距离。
const DIRS := [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
]
# 兜底普攻定义 .
const FALLBACK_ATTACK := {
	"id": 1,
	"name": "普通攻击",
	"category": "basic",
	"targetSide": "enemy",
	"shape": "point",
	"gridRange": 1,
	"power": 1.0,
	"flat": 0.0,
	"cooldown": 0,
	"tags": [],
	"effects": [{"type": "damage", "ratio": 1.0, "flat": 0}],
}

const FORMULA := preload("res://Assets/Scripts/Battle/core/BattleFormula.gd")
const STATUS := preload("res://Assets/Scripts/Battle/core/BattleStatusService.gd")
const ITEM_RULES := preload("res://Assets/Scripts/Battle/BattleItemRules.gd")
const LOCOMOTION_MODEL := preload("res://Assets/Scripts/Locomotion/LocomotionModel.gd")
const MEDIUM_GROUND := preload("res://Assets/Scripts/Locomotion/MediumGround.gd")

# 全部单位 .
var Units: Array = []
# uid 到单位 .
var ByUid: Dictionary = {}
# 格子到 uid .
var Occupied: Dictionary = {}
# 当前回合数 .
var Round := 1
## 本场回合上限：0 = 不限（靠战斗分出胜负收场）。来源只有两个——
## 规则表 combatRules.json 的 max_rounds（setup 时读），或请求按场覆盖（setmaxRounds，
## 事件战斗"打满 N 回合"用）。不设任何写死的默认值。
var maxRounds := 0
## 上一回合开始时的全场进度签名（每只存活单位的 uid/血量/位置）。
## 整整一回合签名不变 = 没人掉血也没人挪窝（纯死局）才判平收场；
## 双方还在互相接近、或者回合里发生了任何位移，都算有进展，战斗继续。
## 这不是固定回合数——回合上限只认规则表 / 请求（maxRounds）。
var roundSignature := ""
# 行动序 uid 表 .
var Order: Array = []
# 当前行动序下标 .
var OrderIndex := 0
# 当前行动单位 uid .
var CurrentUid := ""
# 胜方 .
var Winner := "none"

# 是否已结束 .
var finished := false
# 战斗结果 .
var battleResult: Dictionary = {}
# 战报 .
var battleLog: Array = []
# 技能表 .
var skillBook: Dictionary = {}
# 状态表 .
var statusBook: Dictionary = {}
# 状态序号 .
var statusSeq := 0
# 战斗规则 .
var combatRules: Dictionary = {}
# 随机数发生器 .
var rng := RandomNumberGenerator.new()
# 已移动单位 .
var movedSet: Dictionary = {}
# 已行动单位 .
var actedSet: Dictionary = {}
# 冷却表 .
var cooldownTable: Dictionary = {}
# AI 服务 .
var aiService: Variant = null
# 棋战道具（2026-11-14 定案）：阵营共享池。蓝方 = 玩家背包里可战斗使用的消耗品快照，
# 红方 = 敌人 raw 自带 battleItems（默认空）。_item_defs 只收带 battleUse 的行（tag 与数字 id 双键）。
var itemDefs: Dictionary = {}
# 阵营道具池 .
var sideItems: Dictionary = {}
# 已用道具计数 .
var itemsUsed: Dictionary = {}
## 战功统计：uid -> 造成的实际伤害 / 实际治疗。结算经验分配按这两项看出力。
var damageDealt: Dictionary = {}
# 战功治疗 .
var healingDone: Dictionary = {}
## 本次出手累计的真实伤害：附魔吸血类触发按它结算。
var actionDamage := 0
## uid -> 解析好的移动模型；通行/代价问介质，档位数值来自这里。
var locomotionModels: Dictionary = {}
# 地面介质实例 .
var groundMedium = null


# 注入 AI 服务 .
func SetAiService(service: Variant) -> void:
	aiService = service


# 装配队伍, 敌人与内容表 .
func Setup(party: Array, enemies: Array, content: Dictionary, rngSeed: int = 0) -> void:
	skillBook = content.get("skills", {}) as Dictionary
	statusBook = content.get("statuses", {}) as Dictionary
	combatRules = content.get("combatRules", {}) as Dictionary
	SetupItems(content, enemies)
	rng.seed = rngSeed
	Units.clear()
	ByUid.clear()
	Occupied.clear()
	movedSet.clear()
	actedSet.clear()
	cooldownTable.clear()
	damageDealt.clear()
	healingDone.clear()
	locomotionModels.clear()
	groundMedium = null
	battleLog.clear()
	finished = false
	battleResult = {}
	Winner = "none"
	Round = 1
	# 回合上限只认规则表：不写 max_rounds = 不限，绝不写死默认值。
	maxRounds = maxi(0, int(combatRules.get("maxRounds", 0)))
	roundSignature = ""
	for _raw in party:
		AddUnit(_raw, BattleModelDefine.SIDE_BLUE)
	for _raw in enemies:
		AddUnit(_raw, BattleModelDefine.SIDE_RED)
	PlaceUnits()


## 按场覆盖回合上限（事件战斗的"打满 N 回合 = 超时"）：0 = 不限。
## 要在 start() 之前调（battle_service 在 setup 后立刻灌）。
func SetMaxRounds(value: int) -> void:
	maxRounds = maxi(0, value)


## 道具池初始化：_item_defs 只收带 battleUse 的行（没有 battleUse 的道具棋战不可用）；
## 蓝方池 = content.battleItems（battle_service 用玩家背包灌），红方池 = 敌人 raw 的 battleItems 合并。
func SetupItems(content: Dictionary, enemies: Array) -> void:
	itemDefs.clear()
	sideItems.clear()
	itemsUsed.clear()
	var _defs: Variant = content.get("items", {})
	if _defs is Dictionary:
		for _key in (_defs as Dictionary).keys():
			var _row: Dictionary = (_defs as Dictionary).get(_key, {}) as Dictionary
			if not ITEM_RULES.IsBattleItem(_row):
				continue
			var _normalized: Dictionary = _row.duplicate(true)
			_normalized["battleUse"] = ITEM_RULES.ConfigOf(_row)
			var _tag := ConstDefine.IdText(str(_row.get("tag", "")))
			if _tag.is_empty():
				_tag = ConstDefine.IdText(str(_row.get("name", "")))
			if not _tag.is_empty():
				itemDefs[_tag] = _normalized
			# 数字 id 也收一个键：面板参数名 / AI 树里两种写法都认。
			var _numeric := ConstDefine.IdText(_row.get("id", ""))
			if not _numeric.is_empty() and not itemDefs.has(_numeric):
				itemDefs[_numeric] = _normalized
	var _bluePool: Variant = content.get("battleItems", {})
	var _pool: Dictionary = {}
	if _bluePool is Dictionary:
		for _key in (_bluePool as Dictionary).keys():
			_pool[ConstDefine.IdText(str(_key))] = maxi(0, int((_bluePool as Dictionary).get(_key, 0)))
	sideItems[BattleModelDefine.SIDE_BLUE] = _pool
	var _redPool: Dictionary = {}
	for _raw in enemies:
		if not (_raw is Dictionary):
			continue
		var _carried: Variant = (_raw as Dictionary).get("battleItems", {})
		if not (_carried is Dictionary):
			continue
		for _key in (_carried as Dictionary).keys():
			var _itemKey := ConstDefine.IdText(str(_key))
			_redPool[_itemKey] = maxi(0, int((_carried as Dictionary).get(_key, 0)))
			if not itemDefs.has(_itemKey):
				# 敌人自带道具没在 content.items 里：凭 raw 行补一条定义，否则永远用不了。
				_redPool.erase(_itemKey)
	sideItems[BattleModelDefine.SIDE_RED] = _redPool


## 某阵营的道具池快照（def_id → 数量）；ctx.items / get_state 都从这里取。
func BattleItemsOf(side: String) -> Dictionary:
	return (sideItems.get(side, {}) as Dictionary).duplicate(true)


# 池空时恢复道具定义与数量 .
func RestoreEmptyBattleItems(side: String, itemDefs: Dictionary, pool: Dictionary) -> bool:
	if not (sideItems.get(side, {}) as Dictionary).is_empty() or not itemsUsed.is_empty():
		return false
	for _key in itemDefs.keys():
		var _row: Dictionary = itemDefs.get(_key, {}) as Dictionary
		if not ITEM_RULES.IsBattleItem(_row):
			continue
		var _normalized: Dictionary = _row.duplicate(true)
		_normalized["battleUse"] = ITEM_RULES.ConfigOf(_row)
		var _tag := ConstDefine.IdText(str(_row.get("tag", "")))
		if _tag.is_empty():
			_tag = ConstDefine.IdText(str(_row.get("name", "")))
		if not _tag.is_empty():
			itemDefs[_tag] = _normalized
		var _numeric := ConstDefine.IdText(_row.get("id", ""))
		if not _numeric.is_empty() and not itemDefs.has(_numeric):
			itemDefs[_numeric] = _normalized
	var _restored: Dictionary = {}
	for _key in pool.keys():
		_restored[ConstDefine.IdText(str(_key))] = maxi(0, int(pool[_key]))
	sideItems[side] = _restored
	return true


# 按 id 取道具定义 .
func ItemDef(itemId: String) -> Dictionary:
	var _key := ConstDefine.IdText(itemId)
	var _raw: Variant = itemDefs.get(_key, {})
	return (_raw as Dictionary).duplicate(true) if _raw is Dictionary else {}


## 物品合法目标格：药品只亮自身/友方单位；武器暗器和符文亮释放距离内的格子。
func ItemTargetCells(unit: Dictionary, itemId: String) -> Dictionary:
	var _result: Dictionary = {}
	if unit.is_empty() or not Alive(unit):
		return _result
	var _item := ItemDef(itemId)
	if _item.is_empty():
		return _result
	var _use: Dictionary = _item.get("battleUse", {}) as Dictionary
	if _use.is_empty():
		return _result
	var _mode := str(_use.get("target", "ally")).to_lower()
	if _mode != "self" and _mode != "enemy" and _mode != "ally":
		_mode = "ally"
	if str(_use.get("action", "consumable")) not in ["throwWeapon", "rune"]:
		var _candidates: Array = []
		if _mode == "self":
			_candidates = [unit]
		elif _mode == "enemy":
			_candidates = LivingSide(Opposite(str(unit.get("side", ""))))
		else:
			_candidates = LivingSide(str(unit.get("side", "")))
		for _raw in _candidates:
			if _raw is Dictionary:
				for _cell in UnitCells(_raw as Dictionary):
					_result[_cell] = true
		return _result
	var _reach := maxi(0, int(_use.get("range", 1)))
	for _rawAnchor in UnitCells(unit):
		var _anchor: Vector2i = _rawAnchor
		for _dx in range(-_reach, _reach + 1):
			var _span := _reach - absi(_dx)
			for _dy in range(-_span, _span + 1):
				var _cell := _anchor + Vector2i(_dx, _dy)
				if InBounds(_cell):
					_result[_cell] = true
	return _result


## 本场战斗已消耗的道具（def_id → 次数）；battle_service 战后按这个数扣玩家背包。
func ItemsUsed() -> Dictionary:
	return itemsUsed.duplicate(true)


# 开战并进入首回合 .
func Start() -> Array:
	var _events: Array = []
	Round = 0
	OrderIndex = 0
	CurrentUid = ""
	BeginRound(_events)
	Emit(_events)
	return _events


# 是否已结束 .
func IsFinished() -> bool:
	return finished


# 取战斗结果 .
func GetResult() -> Dictionary:
	return battleResult.duplicate(true)


# 当前行动单位 .
func CurrentUnit() -> Dictionary:
	return ByUid.get(CurrentUid, {}) as Dictionary


# 按 id 取技能 .
func SkillById(skillId: String) -> Dictionary:
	return skillBook.get(ConstDefine.IdText(skillId), {}) as Dictionary


# 格子上的活单位 .
func UnitAt(cell: Vector2i) -> Dictionary:
	var _uid := str(Occupied.get(cell, ""))
	if _uid.is_empty():
		return {}
	var _unit: Dictionary = ByUid.get(_uid, {})
	return _unit if Alive(_unit) else {}


## 占地宽×深（格）。数据里是 size_w / size_h，缺省 1×1。
func UnitSize(unit: Dictionary) -> Vector2i:
	if unit.is_empty():
		return Vector2i(1, 1)
	return Vector2i(
		clampi(int(unit.get("sizeW", 1)), 1, BattleModelDefine.COLS),
		clampi(int(unit.get("sizeH", 1)), 1, BattleModelDefine.ROWS))


## 单位当前占的全部格子；死亡或未上场返回空。锚点是左上格 pos。
func UnitCells(unit: Dictionary) -> Array:
	var _result: Array = []
	if unit.is_empty():
		return _result
	var _anchor: Vector2i = unit.get("pos", Vector2i(-1, -1))
	if _anchor.x < 0:
		return _result
	return BlockCells(_anchor, UnitSize(unit))


# 锚点加尺寸展开的格子 .
func BlockCells(anchor: Vector2i, size: Vector2i) -> Array:
	var _result: Array = []
	for _dx in range(maxi(1, size.x)):
		for _dy in range(maxi(1, size.y)):
			var _cell := anchor + Vector2i(_dx, _dy)
			if InBounds(_cell):
				_result.append(_cell)
	return _result


# 对外状态快照 .
func GetState() -> Dictionary:
	var _list: Array = []
	for _unit in Units:
		var _pos: Vector2i = _unit.get("pos", Vector2i(-1, -1))
		_list.append({
			"uid": str(_unit.get("uid", "")),
			"worldMemberId": str(_unit.get("worldMemberId", "")),
			"heroId": str(_unit.get("heroId", "")),
			"name": str(_unit.get("name", "")),
			"side": str(_unit.get("side", "")),
			"pos": _pos,
			"size": UnitSize(_unit),
			"cells": UnitCells(_unit),
			"facing": int(_unit.get("facing", 1)),
			"hp": float(_unit.get("hp", 0.0)),
			"maxHp": float(_unit.get("maxHp", 1.0)),
			"mp": float(_unit.get("mp", 0.0)),
			"maxMp": float(_unit.get("maxMp", 0.0)),
			"rp": float(_unit.get("rp", 0.0)),
			"maxRp": float(_unit.get("maxRp", 0.0)),
			"level": int(_unit.get("level", 1)),
			"sprite": str(_unit.get("sprite", "")),
			"icon": str(_unit.get("icon", "skull-mask")),
			"isBoss": bool(_unit.get("isBoss", false)),
			"statuses": (_unit.get("statuses", {}) as Dictionary).duplicate(true),
			"move": int(_unit.get("move", 0)),
			"hasMoved": bool(movedSet.get(str(_unit.get("uid", "")), false)),
			"hasActed": bool(actedSet.get(str(_unit.get("uid", "")), false)),
			"skills": (_unit.get("skills", []) as Array).duplicate(true),
			"damageDealt": int(damageDealt.get(str(_unit.get("uid", "")), 0)),
			"healingDone": int(healingDone.get(str(_unit.get("uid", "")), 0)),
		})
	return {
		"units": _list,
		"round": Round,
		# 阵营道具池快照：界面 / AI / 结算都用这一份（useItem 消费后数量递减）。
		"battleItems": {
			"blue": BattleItemsOf(BattleModelDefine.SIDE_BLUE),
			"red": BattleItemsOf(BattleModelDefine.SIDE_RED),
		},
		"currentUid": CurrentUid,
		"order": Order.duplicate(),
		"orderIndex": OrderIndex,
		"finished": finished,
		"winner": Winner,
	}


# ------------------------------------------------------------------ 查询

# 可移动格 .
func ReachableCells(unit: Dictionary) -> Array:
	var _result: Array = []
	if unit.is_empty() or not Alive(unit):
		return _result
	if not CanUnitMove(unit):
		return _result
	if bool(movedSet.get(str(unit.get("uid", "")), false)):
		return _result
	if STATUS.HasAny(unit, BattleModelDefine.BASIC_LOCK_IDS):
		return _result
	var _parents := Bfs(unit)
	var _start: Vector2i = unit.get("pos", Vector2i(-1, -1))
	for _cell in _parents.keys():
		if _cell != _start:
			_result.append(_cell)
	return _result


# 到目标格的路径 .
func PathTo(unit: Dictionary, cell: Vector2i) -> Array:
	if unit.is_empty() or not Alive(unit):
		return []
	if not CanUnitMove(unit):
		return []
	if bool(movedSet.get(str(unit.get("uid", "")), false)):
		return []
	if STATUS.HasAny(unit, BattleModelDefine.BASIC_LOCK_IDS):
		return []
	var _parents := Bfs(unit)
	if not _parents.has(cell):
		return []
	var _path: Array = [cell]
	var _cursor: Vector2i = cell
	while true:
		var _parent: Vector2i = _parents.get(_cursor, Vector2i(-1, -1))
		if _parent.x < 0:
			break
		_path.push_front(_parent)
		if _parent == unit.get("pos", Vector2i(-1, -1)):
			break
		_cursor = _parent
	return _path


# 落点归到可站立锚点 .
func ResolveMoveAnchor(unit: Dictionary, cell: Vector2i) -> Vector2i:
	var _reach := ReachableCells(unit)
	if _reach.has(cell):
		return cell
	var _size := UnitSize(unit)
	for _raw in _reach:
		var _anchor: Vector2i = _raw
		if cell.x >= _anchor.x and cell.x < _anchor.x + _size.x \
				and cell.y >= _anchor.y and cell.y < _anchor.y + _size.y:
			return _anchor
	return Vector2i(-1, -1)


# 按 uid 取单位 .
func UnitByUid(uid: String) -> Dictionary:
	return ByUid.get(uid, {}) as Dictionary


# 是否已行动 .
func HasActed(unit: Dictionary) -> bool:
	return bool(actedSet.get(str(unit.get("uid", "")), false))


# 是否已移动 .
func HasMoved(unit: Dictionary) -> bool:
	return bool(movedSet.get(str(unit.get("uid", "")), false))


# 技能剩余冷却 .
func CooldownLeft(unit: Dictionary, skillId: String) -> int:
	skillId = ConstDefine.IdText(skillId)
	var _table: Dictionary = cooldownTable.get(str(unit.get("uid", "")), {})
	return int(_table.get(skillId, 0))


# 技能是否可用 .
func CanUseSkill(unit: Dictionary, skillId: String) -> bool:
	skillId = ConstDefine.IdText(skillId)
	var _skill: Dictionary = skillBook.get(skillId, {})
	if _skill.is_empty() or unit.is_empty() or not Alive(unit):
		return false
	if not HasSkill(unit, skillId):
		return false
	if CooldownLeft(unit, skillId) > 0:
		return false
	if STATUS.BlocksSkill(unit, _skill):
		return false
	return CanPay(unit, _skill)


# 单位是否拥有技能 .
func HasSkill(unit: Dictionary, skillId: String) -> bool:
	var _raw: Variant = unit.get("skills", [])
	if not (_raw is Array):
		return false
	for _entry in _raw:
		if _entry is Dictionary and ConstDefine.IdText((_entry as Dictionary).get("id", "")) == skillId:
			return true
	return false


# 状态显示名 .
func StatusName(statusId: String) -> String:
	return StatusText(statusId)


# 取下一个状态序号 .
func NextStatusSeq() -> int:
	statusSeq += 1
	return statusSeq


# 取状态定义 .
func StatusDef(statusId: String) -> Dictionary:
	return STATUS.StatusDef(statusBook, statusId)


# 当前可用技能列表 .
func UsableSkills(unit: Dictionary) -> Array:
	var _result: Array = []
	if unit.is_empty() or not Alive(unit):
		return _result
	var _uid := str(unit.get("uid", ""))
	var _cooldowns: Dictionary = cooldownTable.get(_uid, {})
	var _rawSkills: Variant = unit.get("skills", [])
	if not (_rawSkills is Array):
		return _result
	for _entry in _rawSkills:
		if not (_entry is Dictionary):
			continue
		var _skillId := ConstDefine.IdText((_entry as Dictionary).get("id", ""))
		var _skill: Dictionary = skillBook.get(_skillId, {})
		if _skill.is_empty():
			continue
		if int(_cooldowns.get(_skillId, 0)) > 0:
			continue
		if STATUS.BlocksSkill(unit, _skill):
			continue
		if not CanPay(unit, _skill):
			continue
		_result.append(_skill)
	return _result


# 技能射程 .
func SkillRange(skill: Dictionary) -> int:
	var _explicit := int(skill.get("gridRange", 0))
	if _explicit > 0:
		return _explicit
	var _category := str(skill.get("category", ""))
	var _tags: Variant = skill.get("tags", [])
	var _hasTags := _tags is Array and not (_tags as Array).is_empty()
	var _isAttack := _tags is Array and (_tags as Array).has("attack")
	if not _hasTags:
		_isAttack = _category == "basic" or _category == "physical"
	if _isAttack and (_category == "basic" or _category == "physical"):
		return 1
	return 3


# 射程内合法目标 .
func TargetsFor(caster: Dictionary, skill: Dictionary) -> Array:
	return TargetsInReach(caster, skill)


## 射程内的合法单位；all / random 不受射程限制。from_anchor 给 AI 试探落点用。
func TargetsInReach(caster: Dictionary, skill: Dictionary, fromAnchor: Vector2i = Vector2i(-1, -1)) -> Array:
	var _result: Array = []
	if caster.is_empty() or not Alive(caster):
		return _result
	var _side := str(skill.get("targetSide", "enemy"))
	var _shape := str(skill.get("shape", "point"))
	var _reach := SkillRange(skill)
	var _anchorCells := CasterCells(caster, fromAnchor)
	for _unit in Units:
		if not Alive(_unit):
			continue
		if not SideMatches(caster, _unit, _side):
			continue
		if _shape == "all" or _shape == "random":
			_result.append(_unit)
			continue
		var _best := 999
		for _rawTarget in UnitCells(_unit):
			var _targetCell: Vector2i = _rawTarget
			for _rawAnchor in _anchorCells:
				var _anchor: Vector2i = _rawAnchor
				_best = mini(_best, SkillDistance(_anchor, _targetCell))
		if _best <= _reach:
			_result.append(_unit)
	return _result


# ------------------------------------------------------------------ 形状

## fqcl TargetShapes 的偏移规则：[-r, r]^2 包络内按形状判定式过滤。
func ShapeOffsets(shape: String, radius: int) -> Array:
	var _result: Array = []
	var _r := maxi(0, radius)
	if shape == "point" or shape.is_empty():
		_result.append(Vector2i.ZERO)
		return _result
	for _dy in range(-_r, _r + 1):
		for _dx in range(-_r, _r + 1):
			var _inside := false
			match shape:
				"row":
					_inside = _dy == 0
				"column":
					_inside = _dx == 0
				"cross":
					_inside = _dx == 0 or _dy == 0
				"diagCross":
					_inside = absi(_dx) == absi(_dy)
				"diamond":
					_inside = absi(_dx) + absi(_dy) <= _r
				"circle":
					_inside = _dx * _dx + _dy * _dy <= _r * _r
				"rect":
					_inside = true
			if _inside:
				_result.append(Vector2i(_dx, _dy))
	return _result


## 形状覆盖的绝对格子；越界裁掉。
func ShapeCells(origin: Vector2i, shape: String, radius: int) -> Array:
	var _result: Array = []
	for _offset in ShapeOffsets(shape, radius):
		var _cell: Vector2i = origin + _offset
		if InBounds(_cell):
			_result.append(_cell)
	return _result


## 形状覆盖到的合法单位；基点单位置顶。
func UnitsInShape(caster: Dictionary, skill: Dictionary, origin: Vector2i) -> Array:
	var _cells := ShapeCells(origin, str(skill.get("shape", "point")), int(skill.get("aoeRadius", 0)))
	if _cells.is_empty():
		return []
	var _side := str(skill.get("targetSide", "enemy"))
	var _hits: Array = []
	for _unit in Units:
		if not Alive(_unit) or not SideMatches(caster, _unit, _side):
			continue
		for _rawCell in UnitCells(_unit):
			if _cells.has(_rawCell):
				_hits.append(_unit)
				break
	var _front: Dictionary = UnitAt(origin)
	if not _front.is_empty() and _hits.has(_front):
		_hits.erase(_front)
		_hits.push_front(_front)
	return _hits


## 施法基点：点选的格子只要在射程内就成立（可以是空地，技能按自己的形状结算）；
## 没点格子时才按 targetUid 取目标单位最近的可达格。
func ResolveOriginCell(caster: Dictionary, skill: Dictionary, targetUid: String, targetCell: Vector2i) -> Vector2i:
	if targetCell.x >= 0:
		if not CellInReach(caster, skill, targetCell):
			return Vector2i(-1, -1)
		return targetCell
	var _target: Dictionary = ByUid.get(targetUid, {}) as Dictionary
	if _target.is_empty() or not Alive(_target):
		return Vector2i(-1, -1)
	return NearestReachableCell(caster, skill, _target)


## 目标占地中离施法者最近、且在射程内的格子；大体积单位的锚点可能够不着。
func NearestReachableCell(caster: Dictionary, skill: Dictionary, target: Dictionary) -> Vector2i:
	var _reach := SkillRange(skill)
	var _anchorCells := CasterCells(caster, Vector2i(-1, -1))
	var _bestCell := Vector2i(-1, -1)
	var _best := 999
	for _rawCell in UnitCells(target):
		var _cell: Vector2i = _rawCell
		for _rawAnchor in _anchorCells:
			var _anchor: Vector2i = _rawAnchor
			var _dist := SkillDistance(_anchor, _cell)
			if _dist < _best:
				_best = _dist
				_bestCell = _cell
	return _bestCell if _best <= _reach else Vector2i(-1, -1)


# 格子是否在射程内 .
func CellInReach(caster: Dictionary, skill: Dictionary, cell: Vector2i, fromAnchor: Vector2i = Vector2i(-1, -1)) -> bool:
	if not InBounds(cell):
		return false
	var _reach := SkillRange(skill)
	for _rawAnchor in CasterCells(caster, fromAnchor):
		var _anchor: Vector2i = _rawAnchor
		if SkillDistance(_anchor, cell) <= _reach:
			return true
	return false


# 施法者占地格 .
func CasterCells(caster: Dictionary, fromAnchor: Vector2i) -> Array:
	if fromAnchor.x >= 0:
		return BlockCells(fromAnchor, UnitSize(caster))
	return UnitCells(caster)


## 连锁计划：首击必须站在基点格，之后每跳在上一跳的菱形邻域内随机取未命中者。
func PlanChain(caster: Dictionary, skill: Dictionary, targetUid: String, targetCell: Vector2i) -> Dictionary:
	var _empty := {"originCell": Vector2i(-1, -1), "targets": [], "factors": []}
	var _origin := ResolveOriginCell(caster, skill, targetUid, targetCell)
	if _origin.x < 0:
		return _empty
	var _first: Dictionary = UnitAt(_origin)
	var _side := str(skill.get("targetSide", "enemy"))
	if _first.is_empty() or not SideMatches(caster, _first, _side):
		return _empty
	var _maxHits := maxi(1, int(skill.get("maxTargets", 1)))
	var _radius := maxi(0, int(skill.get("aoeRadius", 0)))
	var _decay := clampf(float(skill.get("chainDecay", 1.0)), 0.0, 1.0)
	var _targets: Array = [_first]
	var _factors: Array = [1.0]
	var _used: Dictionary = {str(_first.get("uid", "")): true}
	var _factor := 1.0
	while _targets.size() < _maxHits:
		var _current: Dictionary = _targets[_targets.size() - 1]
		var _candidates: Array = []
		for _unit in Units:
			var _uid := str(_unit.get("uid", ""))
			if _used.has(_uid) or not Alive(_unit) or not SideMatches(caster, _unit, _side):
				continue
			if DiamondDistance(_current, _unit) <= _radius:
				_candidates.append(_unit)
		if _candidates.is_empty():
			break
		_factor *= _decay
		var _next: Dictionary = _candidates[rng.randi_range(0, _candidates.size() - 1)]
		_targets.append(_next)
		_used[str(_next.get("uid", ""))] = true
		_factors.append(_factor)
	return {"originCell": _origin, "targets": _targets, "factors": _factors}


# 两单位菱形距离 .
func DiamondDistance(a: Dictionary, b: Dictionary) -> int:
	var _best := 999
	for _rawA in UnitCells(a):
		var _cellA: Vector2i = _rawA
		for _rawB in UnitCells(b):
			var _cellB: Vector2i = _rawB
			_best = mini(_best, absi(_cellA.x - _cellB.x) + absi(_cellA.y - _cellB.y))
	return _best


## 候选施法方案：cell 是基点（all / random 为 -1），uid 是基点上的单位。
func CastOptions(caster: Dictionary, skill: Dictionary, fromAnchor: Vector2i = Vector2i(-1, -1)) -> Array:
	var _options: Array = []
	var _shape := str(skill.get("shape", "point"))
	var _pool := TargetsInReach(caster, skill, fromAnchor)
	if _pool.is_empty():
		return _options
	if _shape == "all" or _shape == "random":
		_options.append({"cell": Vector2i(-1, -1), "uid": "", "hits": _pool})
		return _options
	if _shape == "point" or _shape == "chain":
		for _target in _pool:
			_options.append({
				"cell": Vector2i(-1, -1),
				"uid": str(_target.get("uid", "")),
				"hits": [_target],
			})
		return _options
	# 大体积目标身上的每一格都能当中心，逐格评估覆盖收益。
	for _target in _pool:
		for _rawCell in UnitCells(_target):
			var _cell: Vector2i = _rawCell
			if not CellInReach(caster, skill, _cell, fromAnchor):
				continue
			var _hits := UnitsInShape(caster, skill, _cell)
			if _hits.is_empty():
				continue
			_options.append({"cell": _cell, "uid": str(_target.get("uid", "")), "hits": _hits})
	return _options


# 目标是否合法 .
func IsValidTarget(skillId: String, targetUid: String) -> bool:
	skillId = ConstDefine.IdText(skillId)
	var _unit := CurrentUnit()
	if _unit.is_empty():
		return false
	var _skill: Dictionary = skillBook.get(skillId, {})
	if _skill.is_empty():
		return false
	for _target in TargetsFor(_unit, _skill):
		if str(_target.get("uid", "")) == targetUid:
			return true
	return false


# ------------------------------------------------------------------ 行动

# 当前单位移动 .
func MoveCurrent(cell: Vector2i) -> Array:
	var _events: Array = []
	var _unit := CurrentUnit()
	if finished or _unit.is_empty() or not Alive(_unit):
		return _events
	var _uid := str(_unit.get("uid", ""))
	if bool(movedSet.get(_uid, false)):
		return _events
	var _anchor := ResolveMoveAnchor(_unit, cell)
	if _anchor.x < 0:
		return _events
	var _path := PathTo(_unit, _anchor)
	if _path.size() < 2:
		return _events
	var _fromCell: Vector2i = _unit.get("pos", Vector2i(-1, -1))
	Release(_unit)
	_unit["pos"] = _anchor
	Occupy(_unit)
	var _screenDx := (_anchor.x - _fromCell.x) - (_anchor.y - _fromCell.y)
	if _screenDx != 0:
		_unit["facing"] = 1 if _screenDx > 0 else -1
	movedSet[_uid] = true
	_events.append({"type": "move", "uid": _uid, "from": _fromCell, "to": _anchor, "path": _path})
	LogLine(_events, "%s 移动到 (%d,%d)" % [str(_unit.get("name", "")), _anchor.x + 1, _anchor.y + 1])
	Emit(_events)
	return _events


## 技能的可释放范围：以自身占地为基点的曼哈顿菱形（与技能射程同一套距离），
## 裁掉越界格；自身占的格保留，点它就能原地释放。all / random 不需要选点，返回空数组。
func SkillRangeCells(caster: Dictionary, skill: Dictionary) -> Array:
	var _cells: Array = []
	if caster.is_empty() or not Alive(caster):
		return _cells
	var _shape := str(skill.get("shape", "point"))
	if _shape == "all" or _shape == "random":
		return _cells
	var _reach := SkillRange(skill)
	var _own := UnitCells(caster)
	for _rawAnchor in _own:
		var _anchor: Vector2i = _rawAnchor
		for _dx in range(-_reach, _reach + 1):
			var _span := _reach - absi(_dx)
			for _dy in range(-_span, _span + 1):
				var _cell: Vector2i = _anchor + Vector2i(_dx, _dy)
				if not InBounds(_cell) or _cells.has(_cell):
					continue
				_cells.append(_cell)
	return _cells


## target_cell 是形状技能的施法基点；point/链式不传时按 targetUid 的单位所在格。
func UseSkill(skillId: String, targetUid: String = "", targetCell: Vector2i = Vector2i(-1, -1)) -> Array:
	var _events: Array = []
	skillId = ConstDefine.IdText(skillId)
	var _unit := CurrentUnit()
	if finished or _unit.is_empty() or not Alive(_unit):
		return _events
	var _uid := str(_unit.get("uid", ""))
	if bool(actedSet.get(_uid, false)):
		return _events
	var _skill: Dictionary = skillBook.get(skillId, {})
	if _skill.is_empty():
		return _events
	if not UsableSkills(_unit).any(func(_s: Dictionary) -> bool: return ConstDefine.IdText(_s.get("id", "")) == ConstDefine.IdText(skillId)):
		return _events
	actionDamage = 0
	var _shape := str(_skill.get("shape", "point"))
	var _targets: Array = []
	var _factors: Array = []
	var _originCell: Vector2i = _unit.get("pos", Vector2i(-1, -1))
	if _shape == "all":
		_targets = TargetsFor(_unit, _skill)
		_factors = Ones(_targets.size())
	elif _shape == "random":
		var _pool := TargetsFor(_unit, _skill)
		if _pool.is_empty():
			return _events
		_targets = [_pool[rng.randi_range(0, _pool.size() - 1)]]
		_factors = [1.0]
	elif _shape == "chain":
		var _chain := PlanChain(_unit, _skill, targetUid, targetCell)
		_targets = _chain.get("targets", [])
		_factors = _chain.get("factors", [])
		_originCell = _chain.get("originCell", _originCell)
	else:
		var _origin := ResolveOriginCell(_unit, _skill, targetUid, targetCell)
		if _origin.x < 0:
			return _events
		_originCell = _origin
		_targets = UnitsInShape(_unit, _skill, _origin)
		_factors = Ones(_targets.size())
	# 点选了具体格子时，哪怕图形里没人也算一次真实释放（空放），照常扣费和消耗行动。
	if _targets.is_empty() and targetCell.x < 0:
		return _events
	PayCosts(_unit, _skill, _events)
	var _targetUids: Array = []
	for _target in _targets:
		_targetUids.append(str(_target.get("uid", "")))
	_events.append({
		"type": "skill",
		"uid": _uid,
		"skillId": skillId,
		"skillName": str(_skill.get("name", skillId)),
		"targetUids": _targetUids,
		"shape": _shape,
		"aoeRadius": int(_skill.get("aoeRadius", 0)),
		"originCell": _originCell,
	})
	var _targetNames: Array = []
	for _target in _targets:
		_targetNames.append(str(_target.get("name", "")))
	var _targetText := "、".join(_targetNames) if not _targetNames.is_empty() else "无目标"
	LogLine(_events, "【%s】施展「%s」→ %s" % [
		str(_unit.get("name", "")), str(_skill.get("name", skillId)), _targetText])
	for _i in range(_targets.size()):
		ApplySkillEffects(_unit, _targets[_i], _skill, _events, float(_factors[_i]))
	var _category := str(_skill.get("category", ""))
	var _tags: Variant = _skill.get("tags", [])
	var _isAttack := _tags is Array and (_tags as Array).has("attack")
	if not (_tags is Array) or (_tags as Array).is_empty():
		_isAttack = _category == "basic" or _category == "physical"
	if _isAttack and not _targets.is_empty() and not finished:
		for _enchantTarget in _targets:
			if finished:
				break
			ApplyEnchantTriggers(_unit, "attack", _enchantTarget, _events)
	if _isAttack and SkillRange(_skill) <= 1 and _targets.size() == 1 and not finished:
		MaybeCounter(_unit, _targets[0], _events)
	actedSet[_uid] = true
	var _cooldown := int(_skill.get("cooldown", 0))
	if _cooldown > 0:
		var _table: Dictionary = cooldownTable.get(_uid, {})
		_table[skillId] = _cooldown + 1
		cooldownTable[_uid] = _table
	Emit(_events)
	return _events


# 结束当前行动 .
func EndTurn() -> Array:
	var _events: Array = []
	if finished or CurrentUid.is_empty():
		return _events
	actedSet[CurrentUid] = true
	OrderIndex += 1
	Advance(_events)
	Emit(_events)
	return _events


# ------------------------------------------------------------------ 道具结算

## 使用棋战道具（2026-11-14 定案）：当前行动单位消耗本阵营道具池里的一件。
## 数据在 items.json 消耗品行 battleUse：target = self / ally / enemy；效果 heal / mp / status。
## 成功返回事件数组（扣池 + 记消耗 + 算行动）；失败返回空数组（不扣池、不耗行动，自然回落待命）。
func UseItem(itemId: String, targetUid: String = "", targetCell: Vector2i = Vector2i(-1, -1)) -> Array:
	var _events: Array = []
	var _unit := CurrentUnit()
	if finished or _unit.is_empty() or not Alive(_unit):
		return _events
	var _uid := str(_unit.get("uid", ""))
	if bool(actedSet.get(_uid, false)):
		return _events
	var _plan := ResolveItemUse(_unit, itemId, targetUid, targetCell)
	if _plan.is_empty():
		return _events
	var _itemDef: Dictionary = _plan.get("def", {}) as Dictionary
	var _use: Dictionary = _plan.get("use", {}) as Dictionary
	var _target: Dictionary = _plan.get("target", {}) as Dictionary
	var _targets: Array = _plan.get("targets", [_target])
	var _key := str(_plan.get("key", ""))
	var _side := str(_unit.get("side", ""))
	var _pool: Dictionary = sideItems.get(_side, {}) as Dictionary
	_pool[_key] = maxi(0, int(_pool.get(_key, 0)) - 1)
	sideItems[_side] = _pool
	itemsUsed[_key] = int(itemsUsed.get(_key, 0)) + 1
	_events.append({
		"type": "item",
		"uid": _uid,
		"itemId": _key,
		"itemName": str(_itemDef.get("name", _key)),
		"targetUid": str(_target.get("uid", "")),
	})
	LogLine(_events, "【%s】使用「%s」→ %s" % [
		str(_unit.get("name", "")), str(_itemDef.get("name", _key)),
		str(_target.get("name", ""))])
	ApplyItemEffects(_unit, _target, _itemDef, _use, _events, _targets)
	actedSet[_uid] = true
	Emit(_events)
	return _events


## 道具使用解析：道具存在（有 battleUse）、池里还有、目标合法三关。
## target 模式：self = 只认本人（写别人直接失败）；ally = 本阵营活单位；enemy = 对面活单位。
## 指定目标非法（死亡 / 写错边）时按模式自动兜底选人，兜底也选不出才算失败。
func ResolveItemUse(unit: Dictionary, itemId: String, targetUid: String,
		targetCell: Vector2i = Vector2i(-1, -1)) -> Dictionary:
	var _key := ConstDefine.IdText(itemId)
	if _key.is_empty() or not itemDefs.has(_key):
		return {}
	var _itemDef: Dictionary = itemDefs.get(_key, {}) as Dictionary
	var _use: Dictionary = _itemDef.get("battleUse", {}) as Dictionary
	if _use.is_empty():
		return {}
	var _side := str(unit.get("side", ""))
	var _pool: Dictionary = sideItems.get(_side, {}) as Dictionary
	if int(_pool.get(_key, 0)) <= 0:
		return {}
	var _mode := str(_use.get("target", "ally")).to_lower().strip_edges()
	var _wanted := ConstDefine.IdText(targetUid)
	var _action := str(_use.get("action", "consumable")).to_lower().strip_edges()
	if _action in ["throwweapon", "rune"]:
		var _origin := targetCell
		if _origin.x < 0 and not _wanted.is_empty():
			var _wantedUnit: Dictionary = ByUid.get(_wanted, {}) as Dictionary
			if not _wantedUnit.is_empty():
				_origin = _wantedUnit.get("pos", Vector2i(-1, -1))
		if _origin.x < 0:
			var _nearest := Nearest(unit, LivingSide(Opposite(_side)))
			if not _nearest.is_empty():
				_origin = _nearest.get("pos", Vector2i(-1, -1))
		if _origin.x < 0 or not ItemTargetCells(unit, _key).has(_origin):
			return {}
		var _shapeSkill := {
			"targetSide": _mode,
			"shape": str(_use.get("shape", "point")),
			"aoeRadius": int(_use.get("aoeRadius", 0)),
		}
		var _hits: Array = UnitsInShape(unit, _shapeSkill, _origin)
		if _hits.is_empty():
			return {}
		var _primary: Dictionary = UnitAt(_origin)
		if _primary.is_empty() or not _hits.has(_primary):
			_primary = _hits[0]
		return {"def": _itemDef, "use": _use, "target": _primary, "targets": _hits, "key": _key}
	var _target: Dictionary = {}
	if _mode == "self":
		if not _wanted.is_empty() and _wanted != str(unit.get("uid", "")):
			return {}
		_target = unit
	else:
		var _expectedSide := Opposite(_side) if _mode == "enemy" else _side
		if not _wanted.is_empty():
			var _candidate: Dictionary = ByUid.get(_wanted, {}) as Dictionary
			if not _candidate.is_empty() and Alive(_candidate) \
					and str(_candidate.get("side", "")) == _expectedSide:
				_target = _candidate
		if _target.is_empty():
			if _mode == "enemy":
				_target = Nearest(unit, LivingSide(_expectedSide))
			else:
				_target = LowestHp(LivingSide(_expectedSide))
	if _target.is_empty():
		return {}
	return {"def": _itemDef, "use": _use, "target": _target, "targets": [_target], "key": _key}


## 道具效果结算：药品回复，武器/符文按形状伤害；状态可附加到范围内目标。
func ApplyItemEffects(caster: Dictionary, target: Dictionary, itemDefIn: Dictionary,
		use: Dictionary, events: Array, targets: Array = []) -> void:
	if not Alive(target) or finished:
		return
	var _affected: Array = targets if not targets.is_empty() else [target]
	var _action := str(use.get("action", "consumable")).to_lower().strip_edges()
	if _action in ["throwweapon", "rune"]:
		var _ratio := float(use.get("damageRatio", 1.0))
		for _rawVictim in _affected:
			var _victim: Dictionary = _rawVictim
			if not Alive(_victim):
				continue
			var _damage := 0.0
			if _action == "throwweapon":
				var _weaponStats: Dictionary = itemDefIn.get("stats", {}) as Dictionary
				_damage = (float(caster.get("atk", 0.0)) + float(_weaponStats.get("atk", 0.0))) * _ratio
			else:
				_damage = float(caster.get("atk", 0.0)) * _ratio + float(use.get("damageFlat", 0.0))
			var _dealt := ApplyDamage(_victim, int(round(maxf(1.0, _damage))), str(caster.get("uid", "")), events)
			events.append({
				"type": "damage", "sourceUid": str(caster.get("uid", "")), "targetUid": str(_victim.get("uid", "")),
				"amount": _dealt, "crit": false, "blocked": false, "missed": false, "counter": false,
			})
			LogLine(events, "%s 对 %s 发动投掷或灵符攻击，造成 %d 伤害" % [
				str(caster.get("name", "")), str(_victim.get("name", "")), int(round(maxf(1.0, _damage)))])
	var _heal := int(use.get("heal", 0))
	if _heal > 0:
		for _rawVictim in _affected:
			var _victim: Dictionary = _rawVictim
			if not Alive(_victim):
				continue
			var _maxHp := float(_victim.get("maxHp", 1.0))
			var _before := float(_victim.get("hp", 0.0))
			var _after := minf(_maxHp, _before + float(_heal))
			_victim["hp"] = _after
			var _amount := int(round(_after - _before))
			events.append({
				"type": "heal", "sourceUid": str(caster.get("uid", "")), "targetUid": str(_victim.get("uid", "")),
				"amount": _amount,
			})
			LogLine(events, "%s 为 %s 回复 %d 生命" % [
				str(caster.get("name", "")), str(_victim.get("name", "")), _amount])
	var _mp := int(use.get("mp", 0))
	if _mp > 0:
		for _rawVictim in _affected:
			var _victim: Dictionary = _rawVictim
			if not Alive(_victim) or float(_victim.get("maxMp", 0.0)) <= 0.0:
				continue
			var _beforeMp := float(_victim.get("mp", 0.0))
			_victim["mp"] = minf(float(_victim.get("maxMp", 0.0)), _beforeMp + float(_mp))
			var _gained := int(round(float(_victim.get("mp", 0.0)) - _beforeMp))
			events.append({
				"type": "resource", "targetUid": str(_victim.get("uid", "")),
				"resource": "mp", "amount": _gained,
			})
			LogLine(events, "%s 为 %s 回复 %d 法力" % [
				str(caster.get("name", "")), str(_victim.get("name", "")), _gained])
	var _statusId := str(use.get("status", "")).strip_edges()
	if not _statusId.is_empty() and statusBook.has(_statusId):
		for _rawVictim in _affected:
			var _victim: Dictionary = _rawVictim
			if not Alive(_victim):
				continue
			var _applied: Dictionary = STATUS.Apply(
				_victim, _statusId, statusBook,
				int(use.get("statusRounds", 1)), int(use.get("statusStacks", 1)),
				{"seq": NextStatusSeq()})
			events.append({
				"type": "status", "targetUid": str(_victim.get("uid", "")), "status": _statusId,
				"applied": true, "stacks": int(_applied.get("stacks", 0)), "duration": int(_applied.get("duration", 0)),
			})
			LogLine(events, "%s 获得「%s」" % [str(_victim.get("name", "")), StatusText(_statusId)])


## AI 出「使用道具」的真实计划：叶子用 item（面板参数名）或 item_id 指定道具；
## 指定了但用不了（没定义 / 池空 / 目标也兜底不出）→ 空字典，外层落待命，绝不偷换别的道具。
## 叶子没指定道具 → 按池序挑第一件解析得通的（items.json 行序，数据驱动）。
func ItemAiPlan(unit: Dictionary, picked: Dictionary) -> Dictionary:
	var _side := str(unit.get("side", ""))
	var _pool: Dictionary = sideItems.get(_side, {}) as Dictionary
	var _targetUid := ConstDefine.IdText(str(picked.get("targetUid", "")))
	var _wanted := ConstDefine.IdText(str(picked.get("item", picked.get("itemId", ""))))
	if not _wanted.is_empty():
		var _plan := ResolveItemUse(unit, _wanted, _targetUid)
		if _plan.is_empty():
			return {}
		var _chosen: Dictionary = _plan.get("target", {}) as Dictionary
		return {"action": "useItem", "itemId": _wanted, "targetUid": str(_chosen.get("uid", ""))}
	for _key in _pool.keys():
		var _itemKey := ConstDefine.IdText(str(_key))
		if int(_pool.get(_itemKey, 0)) <= 0 or not itemDefs.has(_itemKey):
			continue
		var _plan := ResolveItemUse(unit, _itemKey, _targetUid)
		if _plan.is_empty():
			continue
		var _chosen: Dictionary = _plan.get("target", {}) as Dictionary
		return {"action": "useItem", "itemId": _itemKey, "targetUid": str(_chosen.get("uid", ""))}
	return {}


# ------------------------------------------------------------------ AI

## AI 系统（Assets/Config/ai 的行为树）：单位带 ai 树且这招当前够得着，就按树出招。
## 够不着时交回下面的旧走位/出手逻辑，避免树选了远处目标就卡住。
func TreeAiPlan(unit: Dictionary, foes: Array) -> Dictionary:
	if aiService == null or not aiService.has_method("ChooseAction"):
		return {}
	var _treeId := str(unit.get("ai", "")).strip_edges()
	if _treeId.is_empty():
		return {}
	var _allies := LivingSide(str(unit.get("side", "")))
	var _statuses: Dictionary = unit.get("statuses", {})
	var _readySkills: Array = []
	var _cooldowns: Dictionary = cooldownTable.get(str(unit.get("uid", "")), {})
	for _entry in unit.get("skills", []):
		if _entry is Dictionary:
			var _readyId := ConstDefine.IdText((_entry as Dictionary).get("id", ""))
			if not _readyId.is_empty() and int(_cooldowns.get(_readyId, 0)) <= 0:
				_readySkills.append(_readyId)
	var _action: Variant = aiService.ChooseAction(unit, {
		"enemies": foes,
		"allies": _allies,
		"round": Round,
		"mp": float(unit.get("mp", 0.0)),
		"maxMp": float(unit.get("maxMp", 0.0)),
		"statusCount": _statuses.size(),
		"statusIds": _statuses.keys(),
		"targetStatusIds": SideStatusIds(foes),
		"readySkills": _readySkills,
		"enemyBoss": SideHasBoss(foes),
		"enemyRanged": SideHasSkillKind(foes, "ranged"),
		"enemyHealer": SideHasSkillKind(foes, "heal"),
		"dialogue": false,
		# 阵营道具池（def_id → 数量）：树里 has_item 条件读这里，useItem 消费同一份。
		"items": BattleItemsOf(str(unit.get("side", ""))),
	})
	if not (_action is Dictionary):
		return {}
	var _picked: Dictionary = _action
	var _intentRaw := str(_picked.get("action", "")).strip_edges()
	var _intent := _intentRaw.to_lower()
	if _intentRaw == "defend" or _intent == "defend":
		unit["defending"] = true
		return {"action": "wait"}
	if _intentRaw == "retreat" or _intent == "retreat":
		var _retreatCell := RetreatCell(unit, foes)
		return {"action": "move", "cell": _retreatCell} if _retreatCell.x >= 0 else {"action": "wait"}
	if _intentRaw == "useItem" or _intent == "useitem":
		# 真实道具计划：解析得出就交给执行层（tactics_view / 探针）调 useItem；解析不出落待命。
		var _itemPlan := ItemAiPlan(unit, _picked)
		return _itemPlan if not _itemPlan.is_empty() else {"action": "wait"}
	var _skillId := ConstDefine.IdText(_picked.get("skillId", ""))
	if _skillId.is_empty():
		return {}
	var _chosen: Dictionary = {}
	for _entry in UsableSkills(unit):
		if ConstDefine.IdText((_entry as Dictionary).get("id", "")) == _skillId:
			_chosen = _entry
			break
	if _chosen.is_empty():
		return {}
	if str(_chosen.get("shape", "point")) in ["all", "random"]:
		return {"action": "skill", "skillId": _skillId, "targetUid": ""}
	var _targetUid := str(_picked.get("targetUid", "")).strip_edges()
	var _target: Dictionary = ByUid.get(_targetUid, {})
	if _target.is_empty() or not Alive(_target):
		return {}
	for _candidate in TargetsFor(unit, _chosen):
		if str(_candidate.get("uid", "")) == _targetUid:
			return {"action": "skill", "skillId": _skillId, "targetUid": _targetUid}
	return {}


# AI 计划入口 .
func AiPlan(unit: Dictionary) -> Dictionary:
	if unit.is_empty() or not Alive(unit):
		return {"action": "wait"}
	var _foes := LivingSide(Opposite(str(unit.get("side", ""))))
	if _foes.is_empty():
		return {"action": "wait"}
	var _treePlan := TreeAiPlan(unit, _foes)
	if not _treePlan.is_empty():
		return _treePlan
	var _skills := UsableSkills(unit)
	for _skill in _skills:
		if not SkillHasHeal(_skill):
			continue
		if float(unit.get("hp", 0.0)) / maxf(1.0, float(unit.get("maxHp", 1.0))) > 0.6:
			continue
		var _healBest: Dictionary = {}
		var _healScore := -INF
		for _option in CastOptions(unit, _skill):
			var _score := HealScore(unit, _option.get("hits", []))
			if _score > _healScore:
				_healScore = _score
				_healBest = _option
		if _healBest.is_empty():
			continue
		return {
			"action": "skill",
			"skillId": str(_skill.get("tag", _skill.get("id", ""))),
			"targetUid": str(_healBest.get("uid", "")),
			"targetCell": _healBest.get("cell", Vector2i(-1, -1)),
		}
	var _here := BestSkillPlan(unit, _skills)
	if not _here.is_empty():
		return _here
	var _reach := ReachableCells(unit)
	var _bestMove: Dictionary = {}
	var _bestScore := -INF
	var _bestWeak := INF
	for _cell in _reach:
		for _skill in _skills:
			if not SkillHasDamage(_skill):
				continue
			for _option in CastOptions(unit, _skill, _cell):
				var _hits: Array = _option.get("hits", [])
				var _score := DamageScore(unit, _skill, _hits) \
					- float(Distance(unit.get("pos", Vector2i(-1, -1)), _cell)) * 0.5
				var _weak := WeakestHpRatio(_hits)
				if _score < _bestScore - 0.01:
					continue
				if absf(_score - _bestScore) <= 0.01 and _weak >= _bestWeak:
					continue
				_bestScore = _score
				_bestWeak = _weak
				_bestMove = {
					"action": "moveThenSkill",
					"cell": _cell,
					"skillId": str(_skill.get("tag", _skill.get("id", ""))),
					"targetUid": str(_option.get("uid", "")),
					"targetCell": _option.get("cell", Vector2i(-1, -1)),
				}
	if not _bestMove.is_empty():
		return _bestMove
	var _nearest := Nearest(unit, _foes)
	if _nearest.is_empty():
		return {"action": "wait"}
	var _approach := unit.get("pos", Vector2i(-1, -1))
	var _approachDistance := 999
	for _cell in _reach:
		var _d := DistanceFromAnchor(unit, _cell, _nearest)
		if _d < _approachDistance:
			_approachDistance = _d
			_approach = _cell
	if _approach != unit.get("pos", Vector2i(-1, -1)):
		return {"action": "move", "cell": _approach}
	return {"action": "wait"}


# ------------------------------------------------------------------ 回合流

# 开新回合并排行动序 .
func BeginRound(events: Array) -> void:
	Round += 1
	for _unit in Units:
		if _unit is Dictionary:
			(_unit as Dictionary)["defending"] = false
	# 到点即超时（0 = 不限）：回合数记在撞线前那一回合，结算显示"回合 N"不是 N+1。
	if maxRounds > 0 and Round > maxRounds:
		Round = maxRounds
		Finish(TimeoutWinner(), "timeout", events)
		return
	# 死局兜底（无上限时的终止保险）：整回合"没掉血且没人动"才算死局判平。
	# 开局互相接近、走位回合都不算死局——第一版只看血量，把"还没接触"误判成超时，已修。
	var _signature := ProgressSignature()
	if Round > 1 and _signature == roundSignature:
		Finish("draw", "stalemate", events)
		return
	roundSignature = _signature
	events.append({"type": "round", "round": Round})
	LogLine(events, "— 第 %d 回合 —" % Round)
	movedSet.clear()
	actedSet.clear()
	Order.clear()
	for _unit in Units:
		if Alive(_unit):
			Order.append(str(_unit.get("uid", "")))
	Order.sort_custom(CompareSpeed)
	OrderIndex = 0
	Advance(events)


# 行动序按速度排序 .
func CompareSpeed(a: Variant, b: Variant) -> bool:
	var _ua: Dictionary = ByUid.get(str(a), {})
	var _ub: Dictionary = ByUid.get(str(b), {})
	var _sa := EffectiveSpeed(_ua)
	var _sb := EffectiveSpeed(_ub)
	if is_equal_approx(_sa, _sb):
		return str(a) < str(b)
	return _sa > _sb


# 推进到下一个可行动单位 .
func Advance(events: Array) -> void:
	var _guard := 0
	while not finished:
		_guard += 1
		if _guard > 400:
			Finish("draw", "turnGuard", events)
			return
		if OrderIndex >= Order.size():
			BeginRound(events)
			return
		var _uid := str(Order[OrderIndex])
		var _unit: Dictionary = ByUid.get(_uid, {})
		if _unit.is_empty() or not Alive(_unit):
			OrderIndex += 1
			continue
		CurrentUid = _uid
		TickTurnStart(_unit, events)
		if finished:
			return
		if not Alive(_unit):
			OrderIndex += 1
			continue
		if STATUS.BlocksAction(_unit):
			STATUS.ConsumeActionLocks(_unit)
			events.append({"type": "skip", "uid": _uid, "name": str(_unit.get("name", ""))})
			LogLine(events, "%s 被控制，跳过行动" % str(_unit.get("name", "")))
			OrderIndex += 1
			continue
		events.append({
			"type": "turn",
			"uid": _uid,
			"name": str(_unit.get("name", "")),
			"side": str(_unit.get("side", "")),
		})
		LogLine(events, "【%s】行动" % str(_unit.get("name", "")))
		return


# 回合开始结算冷却与持续伤害 .
func TickTurnStart(unit: Dictionary, events: Array) -> void:
	var _uid := str(unit.get("uid", ""))
	var _cooldowns: Dictionary = cooldownTable.get(_uid, {})
	for _key in _cooldowns.keys():
		_cooldowns[_key] = maxi(0, int(_cooldowns[_key]) - 1)
	cooldownTable[_uid] = _cooldowns
	var _ticks: Array = STATUS.TickRound(unit, statusBook)
	for _entry in _ticks:
		var _damage := int(_entry.get("damage", 0))
		if _damage > 0 and Alive(unit):
			var _actual := ApplyDamage(unit, _damage, "", events)
			events.append({
				"type": "damage",
				"sourceUid": "",
				"targetUid": _uid,
				"amount": _actual,
				"crit": false,
				"blocked": false,
				"missed": false,
				"counter": false,
				"statusTick": true,
			})
			LogLine(events, "%s 受到「%s」%d 伤害" % [
				str(unit.get("name", "")), str(_entry.get("name", _entry.get("status", ""))), _actual])
		if bool(_entry.get("expired", false)):
			events.append({"type": "status", "targetUid": _uid, "status": str(_entry.get("status", "")), "expired": true})
		if finished:
			return


# ------------------------------------------------------------------ 技能结算

# 结算技能效果 .
func ApplySkillEffects(caster: Dictionary, target: Dictionary, skill: Dictionary, events: Array,
		factor := 1.0, hitTriggers := true, logPrefix := "") -> void:
	if not Alive(target) or finished:
		return
	var _effects: Variant = skill.get("effects", [])
	if not (_effects is Array):
		return
	for _raw in _effects:
		if not (_raw is Dictionary):
			continue
		if not Alive(target) or finished:
			return
		var _effect: Dictionary = _raw
		if not STATUS.CanReceiveEffect(target, _effect, statusBook):
			continue
		var _effectType := str(_effect.get("type", "")).to_lower()
		match _effectType:
			"damage", "trueDamage", "truedamage":
				var _hitSkill := HitSkill(skill, _effect, _effectType != "damage", factor)
				var _result: Dictionary = FORMULA.Damage(caster, target, _hitSkill, rng, caster.get("skillMods", []), combatRules)
				if bool(_result.get("missed", false)):
					events.append({
						"type": "damage", "sourceUid": str(caster.get("uid", "")), "targetUid": str(target.get("uid", "")),
						"amount": 0, "crit": false, "blocked": false, "missed": true,
						"dodged": bool(_result.get("dodged", false)), "counter": false,
					})
					var _missTag := "" if logPrefix.is_empty() else "【%s】" % logPrefix
					LogLine(events, "%s%s 闪避了 %s 的「%s」" % [
						_missTag, str(target.get("name", "")), str(caster.get("name", "")),
						str(skill.get("name", ""))])
					continue
				var _amount := ApplyDamage(target, int(_result.get("amount", 0)), str(caster.get("uid", "")), events)
				events.append({
					"type": "damage", "sourceUid": str(caster.get("uid", "")), "targetUid": str(target.get("uid", "")),
					"amount": _amount, "crit": bool(_result.get("crit", false)), "blocked": bool(_result.get("blocked", false)),
					"missed": false, "counter": false,
				})
				var _suffix := ""
				if bool(_result.get("crit", false)):
					_suffix += " 暴击"
				if bool(_result.get("blocked", false)):
					_suffix += " 格挡"
				var _tag := "" if logPrefix.is_empty() else "【%s】" % logPrefix
				LogLine(events, "%s%s 使用「%s」攻击 %s，造成 %d 伤害%s" % [
					_tag, str(caster.get("name", "")), str(skill.get("name", "")),
					str(target.get("name", "")), _amount, _suffix])
				if hitTriggers and not finished and _amount > 0 and Alive(target):
					ApplyEnchantTriggers(target, "hit", caster, events)
			"heal":
				var _healed: Dictionary = FORMULA.Heal(caster, target, skill, rng, caster.get("skillMods", []), combatRules)
				var _maxHp := float(target.get("maxHp", 1.0))
				var _before := float(target.get("hp", 0.0))
				var _after := minf(_maxHp, _before + float(_healed.get("amount", 0)))
				target["hp"] = _after
				var _amount := int(round(_after - _before))
				if _amount > 0:
					var _sourceUid := str(caster.get("uid", ""))
					healingDone[_sourceUid] = int(healingDone.get(_sourceUid, 0)) + _amount
				events.append({
					"type": "heal", "sourceUid": str(caster.get("uid", "")), "targetUid": str(target.get("uid", "")),
					"amount": _amount,
				})
				var _healTag := "" if logPrefix.is_empty() else "【%s】" % logPrefix
				LogLine(events, "%s%s 使用「%s」为 %s 回复 %d 生命" % [
					_healTag, str(caster.get("name", "")), str(skill.get("name", "")),
					str(target.get("name", "")), _amount])
			"status", "applyStatus", "applystatus":
				var _statusId := str(_effect.get("status", ""))
				if _statusId.is_empty():
					continue
				var _chance := FORMULA.StatusChance(caster, target, _statusId, float(_effect.get("chance", 0.0)), combatRules)
				if rng.randf() < _chance:
					var _applied: Dictionary = STATUS.Apply(
						target, _statusId, statusBook,
						int(_effect.get("duration", 1)), int(_effect.get("stacks", 1)),
						{"seq": NextStatusSeq()})
					var _stacks := int(_applied.get("stacks", 0))
					var _duration := int(_applied.get("duration", 0))
					events.append({
						"type": "status", "targetUid": str(target.get("uid", "")), "status": _statusId,
						"applied": true, "stacks": _stacks, "duration": _duration,
					})
					var _statusTag := "" if logPrefix.is_empty() else "【%s】" % logPrefix
					var _detail := StatusDetail(_statusId, _duration, _stacks)
					LogLine(events, "%s%s 使用「%s」使 %s 获得「%s」%s" % [
						_statusTag, str(caster.get("name", "")), str(skill.get("name", "")),
						str(target.get("name", "")), StatusText(_statusId),
						("（%s）" % _detail) if not _detail.is_empty() else ""])
				else:
					events.append({
						"type": "status", "targetUid": str(target.get("uid", "")), "status": _statusId,
						"applied": false,
					})
					var _resistTag := "" if logPrefix.is_empty() else "【%s】" % logPrefix
					LogLine(events, "%s%s 的「%s」被 %s 抵抗（%s）" % [
						_resistTag, str(caster.get("name", "")), str(skill.get("name", "")),
						str(target.get("name", "")), StatusText(_statusId)])
			_:
				pass


## 附魔触发：按触发时机（攻击 / 受击）释放附魔附加的技能；技能自己决定伤害/吸血/治疗/状态。
func ApplyEnchantTriggers(owner: Dictionary, when: String, foe: Dictionary, events: Array) -> void:
	var _triggers: Variant = owner.get("triggers", [])
	if not (_triggers is Array) or (_triggers as Array).is_empty():
		return
	for _raw in (_triggers as Array):
		if finished:
			return
		if not (_raw is Dictionary):
			continue
		var _trigger: Dictionary = _raw
		if str(_trigger.get("when", "")) != when:
			continue
		var _skillRows: Variant = _trigger.get("skills", [])
		if not (_skillRows is Array):
			continue
		var _start := events.size()
		for _rawSkill in (_skillRows as Array):
			if finished:
				return
			if not (_rawSkill is Dictionary):
				continue
			var _skillRow: Dictionary = _rawSkill
			var _skillChance := clampf(float(_skillRow.get("chance", 0.3)), 0.0, 1.0)
			if _skillChance <= 0.0 or rng.randf() >= _skillChance:
				continue
			var _skill: Dictionary = skillBook.get(ConstDefine.IdText(_skillRow.get("skillId", "")), {})
			if _skill.is_empty():
				continue
			var _target := foe
			var _side := str(_skill.get("targetSide", _skill.get("target", "enemy")))
			if _side == "self" or _side == "ally":
				_target = owner
			var _effectStart := events.size()
			events.append({
				"type": "enchant",
				"uid": str(owner.get("uid", "")),
				"targetUid": str(_target.get("uid", "")),
				"skillId": str(_skill.get("id", "")),
				"skillName": str(_skill.get("name", "")),
				"when": when,
			})
			var _whenText := "攻击触发" if when == "attack" else "受击触发"
			LogLine(events, "%s 的附魔（%s）触发「%s」→ %s" % [
				str(owner.get("name", "")), _whenText, str(_skill.get("name", "")),
				str(_target.get("name", ""))])
			ApplySkillEffects(owner, _target, _skill, events, 1.0, false, "附魔")
			for _index in range(_effectStart + 1, events.size()):
				if events[_index] is Dictionary:
					(events[_index] as Dictionary)["enchant"] = true
		if when == "hit":
			for _index in range(_start, events.size()):
				if events[_index] is Dictionary:
					(events[_index] as Dictionary)["counter"] = true


# 按效果生成命中技能 .
func HitSkill(skill: Dictionary, effect: Dictionary, trueDamage: bool, factor: float = 1.0) -> Dictionary:
	var _hit := skill.duplicate(true)
	_hit["power"] = float(effect.get("ratio", skill.get("power", 1.0))) * factor
	_hit["flat"] = float(effect.get("flat", 0.0))
	_hit["trueDamage"] = trueDamage
	return _hit


# 概率反击：释放防御方配置的反击技能；留空则用普攻。
# 反击只能作用原攻击者或防御方自身，不能波及第三方（技能形状在反击时不展开）。
func MaybeCounter(attacker: Dictionary, defender: Dictionary, events: Array) -> void:
	if not Alive(attacker) or not Alive(defender):
		return
	if STATUS.BlocksAction(defender):
		return
	if UnitDistance(attacker, defender) > 1:
		return
	var _chance := float(combatRules.get("counterChance", 0.7))
	if rng.randf() >= _chance:
		return
	var _counterSkill := CounterSkillFor(defender)
	var _target := attacker
	var _side := str(_counterSkill.get("targetSide", _counterSkill.get("target", "enemy")))
	if _side == "self" or _side == "ally":
		_target = defender
	LogLine(events, "%s 反击，使用「%s」→ %s" % [
		str(defender.get("name", "")), str(_counterSkill.get("name", "")),
		str(_target.get("name", ""))])
	var _start := events.size()
	ApplySkillEffects(defender, _target, _counterSkill, events, 1.0, false, "反击")
	for _index in range(_start, events.size()):
		if events[_index] is Dictionary:
			(events[_index] as Dictionary)["counter"] = true


# 取反击技能：角色配置了反击技能就用它，否则退回普攻 .
func CounterSkillFor(unit: Dictionary) -> Dictionary:
	var _skillId := ConstDefine.IdText(unit.get("counterSkillId", ""))
	if not _skillId.is_empty():
		var _skill: Dictionary = skillBook.get(_skillId, {})
		if not _skill.is_empty():
			return _skill
	return BasicAttackFor(unit)


# 取普攻定义 .
func BasicAttackFor(unit: Dictionary) -> Dictionary:
	var _rawSkills: Variant = unit.get("skills", [])
	if _rawSkills is Array:
		for _entry in _rawSkills:
			if not (_entry is Dictionary):
				continue
			var _skillId := str((_entry as Dictionary).get("id", ""))
			var _skill: Dictionary = skillBook.get(_skillId, {})
			if not _skill.is_empty() and str(_skill.get("category", "")) == "basic":
				return _skill
	return FALLBACK_ATTACK


# 资源是否够付 .
func CanPay(unit: Dictionary, skill: Dictionary) -> bool:
	var _costs: Variant = skill.get("costs", [])
	if not (_costs is Array):
		return true
	for _raw in _costs:
		if not (_raw is Dictionary):
			continue
		var _resource := str((_raw as Dictionary).get("resource", ""))
		var _amount := int((_raw as Dictionary).get("amount", 0))
		if _amount <= 0:
			continue
		var _current := 0.0
		match _resource:
			"mp":
				_current = float(unit.get("mp", 0.0))
			"hp":
				_current = float(unit.get("hp", 0.0)) - 1.0
			"rp":
				_current = float(unit.get("rp", 0.0))
			_:
				_current = float(unit.get(_resource, 0.0))
		if _current < float(_amount):
			return false
	return true


# 扣技能消耗 .
func PayCosts(unit: Dictionary, skill: Dictionary, events: Array) -> void:
	var _costs: Variant = skill.get("costs", [])
	if not (_costs is Array):
		return
	for _raw in _costs:
		if not (_raw is Dictionary):
			continue
		var _resource := str((_raw as Dictionary).get("resource", ""))
		var _amount := int((_raw as Dictionary).get("amount", 0))
		if _amount <= 0:
			continue
		var _current := float(unit.get(_resource, 0.0))
		unit[_resource] = maxf(0.0, _current - float(_amount))
		events.append({
			"type": "resource", "targetUid": str(unit.get("uid", "")),
			"resource": _resource, "amount": -_amount,
		})


# ------------------------------------------------------------------ 内部

# 添加单位并补默认字段 .
func AddUnit(raw: Variant, fallbackSide: String) -> void:
	if not (raw is Dictionary):
		return
	var _unit: Dictionary = (raw as Dictionary).duplicate(true)
	_unit["side"] = fallbackSide
	var _uid := str(_unit.get("uid", ""))
	if _uid.is_empty():
		_uid = "%s_%d" % [fallbackSide, Units.size()]
	_unit["uid"] = _uid
	locomotionModels[_uid] = LOCOMOTION_MODEL.FromUnit(_unit)
	_unit["maxHp"] = maxf(1.0, float(_unit.get("maxHp", 1.0)))
	_unit["hp"] = clampf(float(_unit.get("hp", _unit.get("maxHp", 1.0))), 0.0, float(_unit["maxHp"]))
	_unit["maxMp"] = maxf(0.0, float(_unit.get("maxMp", 0.0)))
	_unit["mp"] = clampf(float(_unit.get("mp", _unit["maxMp"])), 0.0, float(_unit["maxMp"]))
	_unit["atk"] = float(_unit.get("atk", 10.0))
	_unit["def"] = float(_unit.get("def", 0.0))
	_unit["speed"] = float(_unit.get("speed", 10.0))
	if not (_unit.get("statuses") is Dictionary):
		_unit["statuses"] = {}
	if not (_unit.get("skills") is Array):
		_unit["skills"] = []
	# 移动格数 = 速度 ÷ 5（每 5 点 1 格，速度 20 → 4 格；每 +5 点 +1 格），至少 1 格。
	_unit["move"] = int(_unit.get("move", maxi(1, floori(float(_unit["speed"]) / ConstDefine.BATTLE_SPEED_PER_CELL))))
	_unit["sizeW"] = clampi(int(_unit.get("sizeW", 1)), 1, BattleModelDefine.COLS)
	_unit["sizeH"] = clampi(int(_unit.get("sizeH", 1)), 1, BattleModelDefine.ROWS)
	_unit["facing"] = 1 if fallbackSide == BattleModelDefine.SIDE_BLUE else -1
	_unit["pos"] = Vector2i(-1, -1)
	Units.append(_unit)
	ByUid[_uid] = _unit
	var _cooldowns: Dictionary = {}
	var _rawCooldowns: Variant = _unit.get("cooldowns", {})
	if _rawCooldowns is Dictionary:
		_cooldowns = (_rawCooldowns as Dictionary).duplicate(true)
	cooldownTable[_uid] = _cooldowns


# 双方布阵 .
func PlaceUnits() -> void:
	var _blues: Array = []
	var _reds: Array = []
	for _unit in Units:
		if str(_unit.get("side", "")) == BattleModelDefine.SIDE_BLUE:
			_blues.append(_unit)
		else:
			_reds.append(_unit)
	PlaceSide(_blues, 1, 1)
	PlaceSide(_reds, BattleModelDefine.COLS - 2, -1)


# 一侧布阵 .
func PlaceSide(group: Array, baseX: int, step: int) -> void:
	var _count := group.size()
	for _i in range(_count):
		var _unit: Dictionary = group[_i]
		var _size := UnitSize(_unit)
		@warning_ignore("integer_division")
		var _preferredRow := int(BattleModelDefine.ROWS / 2) - int(_size.y / 2.0) - int((_count - 1) / 2.0) + _i
		var _anchor := FindPlace(_unit, baseX, step, _preferredRow)
		if _anchor.x < 0:
			_anchor = FindPlaceAny(_unit)
		if _anchor.x < 0:
			push_warning("战斗布阵没有空位：%s" % str(_unit.get("uid", "")))
			continue
		_unit["pos"] = _anchor
		Occupy(_unit)


# 从边缘找空位 .
func FindPlace(unit: Dictionary, edgeX: int, step: int, preferredRow: int) -> Vector2i:
	var _size := UnitSize(unit)
	var _uid := str(unit.get("uid", ""))
	for _distance in range(BattleModelDefine.COLS):
		var _x := edgeX + step * _distance
		if _x < 0 or _x + _size.x > BattleModelDefine.COLS:
			continue
		for _row in RowOrder(preferredRow, _size.y):
			var _anchor := Vector2i(_x, int(_row))
			if CanPlace(_anchor, _size, _uid):
				return _anchor
	return Vector2i(-1, -1)


# 全盘找空位 .
func FindPlaceAny(unit: Dictionary) -> Vector2i:
	var _size := UnitSize(unit)
	var _uid := str(unit.get("uid", ""))
	for _y in range(BattleModelDefine.ROWS - _size.y + 1):
		for _x in range(BattleModelDefine.COLS - _size.x + 1):
			var _anchor := Vector2i(_x, _y)
			if CanPlace(_anchor, _size, _uid):
				return _anchor
	return Vector2i(-1, -1)


# 行优先顺序 .
func RowOrder(preferred: int, height: int) -> Array:
	var _rows: Array = []
	var _maxStart := maxi(0, BattleModelDefine.ROWS - height)
	for _y in range(_maxStart + 1):
		_rows.append(_y)
	var _target := clampi(preferred, 0, _maxStart)
	_rows.sort_custom(func(_a: Variant, _b: Variant) -> bool:
		return absi(int(_a) - _target) < absi(int(_b) - _target)
	)
	return _rows


# 锚点能否放 .
func CanPlace(anchor: Vector2i, size: Vector2i, uid: String) -> bool:
	for _dx in range(size.x):
		for _dy in range(size.y):
			var _cell := anchor + Vector2i(_dx, _dy)
			if not InBounds(_cell):
				return false
			if not Occupied.has(_cell):
				continue
			var _otherUid := str(Occupied[_cell])
			if _otherUid == uid:
				continue
			if Alive(ByUid.get(_otherUid, {}) as Dictionary):
				return false
	return true


# 占用格子 .
func Occupy(unit: Dictionary) -> void:
	var _uid := str(unit.get("uid", ""))
	for _cell in UnitCells(unit):
		Occupied[_cell] = _uid


# 释放格子 .
func Release(unit: Dictionary) -> void:
	var _uid := str(unit.get("uid", ""))
	for _cell in UnitCells(unit):
		if str(Occupied.get(_cell, "")) == _uid:
			Occupied.erase(_cell)


## 单位当前介质的通行查询。战斗只接了地面；水/空/地下没接，active 不是 ground 就不能动。
func MediumFor(unit: Dictionary):
	if LOCOMOTION_MODEL.ActiveMode(ModelFor(unit)) != "ground":
		return null
	if groundMedium == null:
		groundMedium = MEDIUM_GROUND.new()
		# 单位占位仍由 _can_place 管，介质只回答地形边界；代价暂时都是一格。
		groundMedium.BindSource(
			func(_cell: Vector2i) -> bool: return InBounds(_cell),
			func(_from: Vector2i, _to: Vector2i) -> float: return 1.0)
	return groundMedium


# 取单位移动模型 .
func ModelFor(unit: Dictionary) -> Dictionary:
	var _uid := str(unit.get("uid", ""))
	if not locomotionModels.has(_uid):
		locomotionModels[_uid] = LOCOMOTION_MODEL.FromUnit(unit)
	return locomotionModels[_uid]


# 单位能否移动 .
func CanUnitMove(unit: Dictionary) -> bool:
	var _medium = MediumFor(unit)
	return _medium != null and _medium.Ready()


# 移动范围广搜 .
func Bfs(unit: Dictionary) -> Dictionary:
	var _parents: Dictionary = {}
	var _start: Vector2i = unit.get("pos", Vector2i(-1, -1))
	if not InBounds(_start):
		return _parents
	var _maxSteps := int(unit.get("move", 3))
	var _size := UnitSize(unit)
	var _uid := str(unit.get("uid", ""))
	var _medium = MediumFor(unit)
	_parents[_start] = Vector2i(-1, -1)
	var _frontier: Array = [_start]
	var _depth: Dictionary = {_start: 0}
	while not _frontier.is_empty():
		var _cell: Vector2i = _frontier.pop_front()
		var _steps := int(_depth.get(_cell, 0))
		if _steps >= _maxSteps:
			continue
		for _dir in DIRS:
			var _next: Vector2i = _cell + _dir
			if _parents.has(_next) or not InBounds(_next):
				continue
			if not CanPlace(_next, _size, _uid):
				continue
			if _medium != null and not _medium.AllowsCell(_next):
				continue
			_parents[_next] = _cell
			_depth[_next] = _steps + 1
			_frontier.append(_next)
	return _parents


# 结算伤害与反伤 .
func ApplyDamage(target: Dictionary, amount: int, sourceUid: String, events: Array) -> int:
	if not Alive(target):
		return 0
	var _damage := maxi(0, amount)
	if _damage > 0 and bool(target.get("defending", false)):
		# 防御：当回合受到的第一次伤害减半（防御姿态在出手时挂上）。
		_damage = int(ceil(float(_damage) * 0.5))
		target["defending"] = false
	if _damage <= 0:
		return 0
	target["hp"] = maxf(0.0, float(target.get("hp", 0.0)) - float(_damage))
	if not sourceUid.is_empty() and sourceUid != str(target.get("uid", "")):
		damageDealt[sourceUid] = int(damageDealt.get(sourceUid, 0)) + _damage
		if sourceUid == CurrentUid:
			actionDamage += _damage
	if float(target.get("hp", 0.0)) <= 0.0:
		OnDeath(target, events)
		if not sourceUid.is_empty() and sourceUid != str(target.get("uid", "")):
			var _thorns := FORMULA.Reflect(target, _damage)
			if _thorns > 0:
				var _source: Dictionary = ByUid.get(sourceUid, {})
				if Alive(_source):
					ApplyDamage(_source, _thorns, "", events)
	return _damage


# 单位死亡处理 .
func OnDeath(unit: Dictionary, events: Array) -> void:
	Release(unit)
	events.append({"type": "death", "uid": str(unit.get("uid", "")), "name": str(unit.get("name", ""))})
	LogLine(events, "%s 倒下了" % str(unit.get("name", "")))
	CheckEnd(events)


# 检查胜负 .
func CheckEnd(events: Array) -> void:
	var _blue := CountAlive(BattleModelDefine.SIDE_BLUE)
	var _red := CountAlive(BattleModelDefine.SIDE_RED)
	if _blue <= 0 and _red <= 0:
		Finish("draw", "mutualDead", events)
	elif _red <= 0:
		Finish(BattleModelDefine.SIDE_BLUE, "redDead", events)
	elif _blue <= 0:
		Finish(BattleModelDefine.SIDE_RED, "blueDead", events)


# 结束战斗 .
func Finish(resultWinner: String, reason: String, events: Array) -> void:
	if finished:
		return
	finished = true
	Winner = resultWinner
	CurrentUid = ""
	battleResult = {
		"winner": Winner,
		"rounds": maxi(1, Round),
		"reason": reason,
		"log": battleLog.duplicate(),
	}
	events.append({"type": "end", "winner": Winner, "rounds": int(battleResult["rounds"])})
	LogLine(events, "战斗结束：%s" % ("蓝方胜利" if Winner == BattleModelDefine.SIDE_BLUE else ("红方胜利" if Winner == BattleModelDefine.SIDE_RED else "平局")))


# 超时按血量判胜方 .
func TimeoutWinner() -> String:
	var _blue := SideHpRatio(BattleModelDefine.SIDE_BLUE)
	var _red := SideHpRatio(BattleModelDefine.SIDE_RED)
	if is_equal_approx(_blue, _red):
		return "draw"
	return BattleModelDefine.SIDE_BLUE if _blue > _red else BattleModelDefine.SIDE_RED


# 阵营血量比例 .
func SideHpRatio(side: String) -> float:
	var _current := 0.0
	var _maximum := 0.0
	for _unit in Units:
		if str(_unit.get("side", "")) != side:
			continue
		_current += maxf(0.0, float(_unit.get("hp", 0.0)))
		_maximum += maxf(1.0, float(_unit.get("maxHp", 1.0)))
	return 0.0 if _maximum <= 0.0 else _current / _maximum


## 全场进度签名（死局兜底用）：存活单位的 uid、血量、坐标拼成串；
## 一整回合完全不变 = 没掉血也没挪窝 = 无进展。
func ProgressSignature() -> String:
	var _parts := PackedStringArray()
	for _unit in Units:
		if not Alive(_unit):
			continue
		var _pos: Vector2i = _unit.get("pos", Vector2i(-1, -1))
		_parts.append("%s:%.1f:%d:%d" % [
			str(_unit.get("uid", "")), float(_unit.get("hp", 0.0)), _pos.x, _pos.y])
	_parts.sort()
	return "|".join(_parts)


# 阵营存活数 .
func CountAlive(side: String) -> int:
	var _count := 0
	for _unit in Units:
		if str(_unit.get("side", "")) == side and Alive(_unit):
			_count += 1
	return _count


# 阵营活单位 .
func LivingSide(side: String) -> Array:
	var _result: Array = []
	for _unit in Units:
		if str(_unit.get("side", "")) == side and Alive(_unit):
			_result.append(_unit)
	return _result


## AI ctx 用：对面还活着的单位里有没有首领（is_boss）。
func SideHasBoss(foes: Array) -> bool:
	for _foe in foes:
		if _foe is Dictionary and bool((_foe as Dictionary).get("isBoss", false)):
			return true
	return false


## 对面所有存活单位身上的状态 ID 并集（target_has_status 读它）。
func RetreatCell(unit: Dictionary, foes: Array) -> Vector2i:
	var _nearest := Nearest(unit, foes)
	if _nearest.is_empty():
		return Vector2i(-1, -1)
	var _best := Vector2i(-1, -1)
	var _bestDist := -INF
	for _cell in ReachableCells(unit):
		var _dist := float(DistanceFromAnchor(unit, _cell, _nearest))
		if _dist > _bestDist:
			_bestDist = _dist
			_best = _cell
	return _best


# 对面状态并集 .
func SideStatusIds(foes: Array) -> Array:
	var _out: Array = []
	for _foe in foes:
		if not (_foe is Dictionary) or not Alive(_foe):
			continue
		var _statuses: Dictionary = (_foe as Dictionary).get("statuses", {})
		for _key in _statuses.keys():
			var _text := str(_key)
			if not _out.has(_text):
				_out.append(_text)
	return _out


## 对面有没有某类技能：ranged = 非治疗的远程技能；heal = 治疗技能。
func SideHasSkillKind(foes: Array, kind: String) -> bool:
	for _foe in foes:
		if not (_foe is Dictionary) or not Alive(_foe):
			continue
		for _entry in (_foe as Dictionary).get("skills", []):
			if not (_entry is Dictionary):
				continue
			var _skillId := ConstDefine.IdText((_entry as Dictionary).get("id", ""))
			var _skill: Dictionary = skillBook.get(_skillId, {})
			if _skill.is_empty():
				continue
			if kind == "heal" and SkillHasHeal(_skill):
				return true
			if kind == "ranged" and not SkillHasHeal(_skill) and SkillRange(_skill) > 1:
				return true
	return false


# 是否存活 .
func Alive(unit: Dictionary) -> bool:
	return not unit.is_empty() and float(unit.get("hp", 0.0)) > 0.0


# 是否界内 .
func InBounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < BattleModelDefine.COLS and cell.y >= 0 and cell.y < BattleModelDefine.ROWS


# 八方向距离 .
func Distance(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## 技能选择范围按菱形（曼哈顿）算；移动/接近仍用八方向距离。
func SkillDistance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


## 两块占地之间最近的一对格子距离；碰到任意一格就算够得着。
func UnitDistance(a: Dictionary, b: Dictionary) -> int:
	var _cellsA := UnitCells(a)
	var _cellsB := UnitCells(b)
	if _cellsA.is_empty() or _cellsB.is_empty():
		return 999
	var _best := 999
	for _rawA in _cellsA:
		var _cellA: Vector2i = _rawA
		for _rawB in _cellsB:
			var _cellB: Vector2i = _rawB
			_best = mini(_best, Distance(_cellA, _cellB))
	return _best


## 假设单位站在 anchor 时，它的占地到目标占地最近的距离（AI 试探落点用）。
func DistanceFromAnchor(unit: Dictionary, anchor: Vector2i, other: Dictionary) -> int:
	var _size := UnitSize(unit)
	var _cells := UnitCells(other)
	if _cells.is_empty():
		return 999
	var _best := 999
	for _dx in range(_size.x):
		for _dy in range(_size.y):
			var _cell := anchor + Vector2i(_dx, _dy)
			for _raw in _cells:
				var _target: Vector2i = _raw
				_best = mini(_best, Distance(_cell, _target))
	return _best


# 敌方阵营 .
func Opposite(side: String) -> String:
	return BattleModelDefine.SIDE_RED if side == BattleModelDefine.SIDE_BLUE else BattleModelDefine.SIDE_BLUE


# 目标阵营匹配 .
func SideMatches(caster: Dictionary, other: Dictionary, side: String) -> bool:
	match side:
		"enemy":
			return str(other.get("side", "")) != str(caster.get("side", ""))
		"ally":
			return str(other.get("side", "")) == str(caster.get("side", ""))
		"self":
			return str(other.get("uid", "")) == str(caster.get("uid", ""))
		"all":
			return true
		_:
			return false


# 受状态影响的速度 .
func EffectiveSpeed(unit: Dictionary) -> float:
	return float(unit.get("speed", 10.0)) * STATUS.SpeedMultiplier(unit, statusBook, combatRules)


# 技能是否有伤害 .
func SkillHasDamage(skill: Dictionary) -> bool:
	var _effects: Variant = skill.get("effects", [])
	if not (_effects is Array):
		return false
	for _raw in _effects:
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")).to_lower() in ["damage", "trueDamage", "truedamage"]:
			return true
	return false


# 技能是否有治疗 .
func SkillHasHeal(skill: Dictionary) -> bool:
	var _effects: Variant = skill.get("effects", [])
	if not (_effects is Array):
		return false
	for _raw in _effects:
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")).to_lower() == "heal":
			return true
	return false


## 估算伤害收益；打到己方算负收益，全体技能会把误伤算进去。
func DamageScore(caster: Dictionary, skill: Dictionary, targets: Array) -> float:
	var _score := 0.0
	var _casterSide := str(caster.get("side", ""))
	for _target in targets:
		var _estimate := float(caster.get("atk", 10.0)) * float(skill.get("power", 1.0)) + float(skill.get("flat", 0.0))
		var _friendly := str(_target.get("side", "")) == _casterSide
		if _friendly:
			_score -= _estimate
			if float(_target.get("hp", 0.0)) <= _estimate:
				_score -= 500.0
		else:
			_score += _estimate
			if float(_target.get("hp", 0.0)) <= _estimate:
				_score += 500.0
	return _score


# 最佳就地技能 .
func BestSkillPlan(unit: Dictionary, skills: Array) -> Dictionary:
	var _best: Dictionary = {}
	var _bestScore := -INF
	var _bestWeak := INF
	for _skill in skills:
		if not SkillHasDamage(_skill):
			continue
		for _option in CastOptions(unit, _skill):
			var _hits: Array = _option.get("hits", [])
			var _score := DamageScore(unit, _skill, _hits)
			var _weak := WeakestHpRatio(_hits)
			if _score < _bestScore - 0.01:
				continue
			# 同分时优先打残血，保持集火，避免在满血单位之间平摊伤害。
			if absf(_score - _bestScore) <= 0.01 and _weak >= _bestWeak:
				continue
			_bestScore = _score
			_bestWeak = _weak
			_best = {
				"action": "skill",
				"skillId": str(_skill.get("tag", _skill.get("id", ""))),
				"targetUid": str(_option.get("uid", "")),
				"targetCell": _option.get("cell", Vector2i(-1, -1)),
			}
	return _best


# 目标中最残血比例 .
func WeakestHpRatio(targets: Array) -> float:
	var _result := INF
	for _target in targets:
		var _ratio := float(_target.get("hp", 0.0)) / maxf(1.0, float(_target.get("maxHp", 1.0)))
		_result = minf(_result, _ratio)
	return _result


## 治疗收益只算己方；全体技能治到敌方算负收益。
func HealScore(caster: Dictionary, targets: Array) -> float:
	var _score := 0.0
	var _casterSide := str(caster.get("side", ""))
	for _target in targets:
		var _missing := maxf(0.0, float(_target.get("maxHp", 1.0)) - float(_target.get("hp", 0.0)))
		_score += _missing if str(_target.get("side", "")) == _casterSide else -_missing
	return _score


# 生成全 1 数组 .
func Ones(count: int) -> Array:
	var _result: Array = []
	_result.resize(maxi(0, count))
	_result.fill(1.0)
	return _result


# 最低血单位 .
func LowestHp(group: Array) -> Dictionary:
	var _result: Dictionary = {}
	var _lowest := INF
	for _unit in group:
		var _hp := float(_unit.get("hp", 0.0))
		if _hp < _lowest:
			_lowest = _hp
			_result = _unit
	return _result


# 最近单位 .
func Nearest(unit: Dictionary, group: Array) -> Dictionary:
	var _result: Dictionary = {}
	var _best := 999
	for _other in group:
		var _d := UnitDistance(unit, _other)
		if _d < _best:
			_best = _d
			_result = _other
	return _result


# 状态显示名 .
func StatusText(statusId: String) -> String:
	var _def: Dictionary = STATUS.StatusDef(statusBook, statusId)
	return str(_def.get("name", statusId))


# 状态效果摘要：描述 + 速度/持续伤害 + 回合/层数，战报里让效果可读 .
func StatusDetail(statusId: String, duration: int, stacks: int) -> String:
	var _def: Dictionary = STATUS.StatusDef(statusBook, statusId)
	var _parts: Array = []
	var _desc := str(_def.get("desc", "")).strip_edges()
	if not _desc.is_empty():
		_parts.append(_desc)
	var _speedDown := float(_def.get("speedDown", 0.0))
	if _speedDown > 0.0:
		_parts.append("速度 -%d%%" % int(round(_speedDown * 100.0)))
	var _tick := float(_def.get("tick", 0.0))
	if _tick > 0.0:
		_parts.append("每回合损失 %d%% 生命" % int(round(_tick * 100.0)))
	if duration > 0:
		_parts.append("%d 回合" % duration)
	if stacks > 1:
		_parts.append("%d 层" % stacks)
	return "，".join(_parts)


# 追加战报行 .
func LogLine(events: Array, text: String) -> void:
	battleLog.append(text)
	if battleLog.size() > 200:
		battleLog.pop_front()
	events.append({"type": "log", "text": text})


# 广播事件 .
func Emit(events: Array) -> void:
	Changed.emit(events)
