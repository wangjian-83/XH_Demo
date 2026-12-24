class_name GridBattle
extends RefCounted

## 方格战旗内核：12 x 8 格，速度行动序，移动 + 技能 + 反击，敌方由内置 AI 行动。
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
	# 兜底普攻的数值和标签.
	"gridRange": 1,
	"power": 1.0,
	"flat": 0.0,
	"cooldown": 0,
	"tags": [],
	"effects": [{"type": "damage", "ratio": 1.0, "flat": 0}],
}

# 伤害与治疗公式脚本.
const FORMULA := preload("res://Assets/Scripts/Battle/core/BattleFormula.gd")
# 状态服务脚本.
const STATUS := preload("res://Assets/Scripts/Battle/core/BattleStatusService.gd")
# 战斗道具规则脚本.
const ITEM_RULES := preload("res://Assets/Scripts/Battle/BattleItemRules.gd")
# 移动模型脚本.
const LOCOMOTION_MODEL := preload("res://Assets/Scripts/Locomotion/LocomotionModel.gd")
# 地面介质脚本.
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
## 双方还在互相接近，或者回合里发生了任何位移，都算有进展，战斗继续。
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
# 棋战道具：阵营共享池。蓝方 = 玩家背包里可战斗用的消耗品快照，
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
	# 逐项清空上一场留下的状态.
	ByUid.clear()
	Occupied.clear()
	movedSet.clear()
	actedSet.clear()
	cooldownTable.clear()
	damageDealt.clear()
	healingDone.clear()
	# 清空上一场的移动模型.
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
	# 蓝方队伍逐个入场.
	for _raw in party:
		AddUnit(_raw, BattleModelDefine.SIDE_BLUE)
	# 红方敌人逐个入场.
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
	# content 里的全部道具定义表.
	var _defs: Variant = content.get("items", {})
	if _defs is Dictionary:
		# 遍历每一条道具定义.
		for _key in (_defs as Dictionary).keys():
			# 当前道具的原始行.
			var _row: Dictionary = (_defs as Dictionary).get(_key, {}) as Dictionary
			if not ITEM_RULES.IsBattleItem(_row):
				continue
			# 拷贝一份并写入解析好的 battleUse.
			var _normalized: Dictionary = _row.duplicate(true)
			_normalized["battleUse"] = ITEM_RULES.ConfigOf(_row)
			# 优先用 tag 作为道具键.
			var _tag := ConstDefine.IdText(str(_row.get("tag", "")))
			if _tag.is_empty():
				_tag = ConstDefine.IdText(str(_row.get("name", "")))
			if not _tag.is_empty():
				itemDefs[_tag] = _normalized
			# 数字 id 也收一个键：面板参数名 / AI 树里两种写法都认。
			var _numeric := ConstDefine.IdText(_row.get("id", ""))
			if not _numeric.is_empty() and not itemDefs.has(_numeric):
				itemDefs[_numeric] = _normalized
	# 蓝方道具池原始数据.
	var _bluePool: Variant = content.get("battleItems", {})
	# 规整后的蓝方道具池.
	var _pool: Dictionary = {}
	if _bluePool is Dictionary:
		# 逐个道具名转成规范键并夹紧数量.
		for _key in (_bluePool as Dictionary).keys():
			_pool[ConstDefine.IdText(str(_key))] = maxi(0, int((_bluePool as Dictionary).get(_key, 0)))
	sideItems[BattleModelDefine.SIDE_BLUE] = _pool
	# 红方道具池从敌人自带数据合并.
	var _redPool: Dictionary = {}
	# 遍历每个敌人条目.
	for _raw in enemies:
		if not (_raw is Dictionary):
			continue
		# 敌人自带的 battleItems 字段.
		var _carried: Variant = (_raw as Dictionary).get("battleItems", {})
		if not (_carried is Dictionary):
			continue
		# 逐个写入红方道具池.
		for _key in (_carried as Dictionary).keys():
			# 道具名规范化.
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
	# 遍历传入的道具定义表.
	for _key in itemDefs.keys():
		# 取当前道具定义行.
		var _row: Dictionary = itemDefs.get(_key, {}) as Dictionary
		if not ITEM_RULES.IsBattleItem(_row):
			continue
		# 复制一份准备写入 battleUse.
		var _normalized: Dictionary = _row.duplicate(true)
		_normalized["battleUse"] = ITEM_RULES.ConfigOf(_row)
		# 优先用 tag 建索引.
		var _tag := ConstDefine.IdText(str(_row.get("tag", "")))
		if _tag.is_empty():
			_tag = ConstDefine.IdText(str(_row.get("name", "")))
		if not _tag.is_empty():
			itemDefs[_tag] = _normalized
		# 数字 id 也补一个键.
		var _numeric := ConstDefine.IdText(_row.get("id", ""))
		if not _numeric.is_empty() and not itemDefs.has(_numeric):
			itemDefs[_numeric] = _normalized
	# 重建该阵营的道具池.
	var _restored: Dictionary = {}
	# 逐个恢复道具数量.
	for _key in pool.keys():
		_restored[ConstDefine.IdText(str(_key))] = maxi(0, int(pool[_key]))
	sideItems[side] = _restored
	return true


# 按 id 取道具定义 .
func ItemDef(itemId: String) -> Dictionary:
	# 规范化道具键.
	var _key := ConstDefine.IdText(itemId)
	# 查道具定义原行.
	var _raw: Variant = itemDefs.get(_key, {})
	return (_raw as Dictionary).duplicate(true) if _raw is Dictionary else {}


## 物品合法目标格：药品只亮自身/友方单位；武器暗器和符文亮释放距离内的格子。
func ItemTargetCells(unit: Dictionary, itemId: String) -> Dictionary:
	# 结果表, 键是可点的格子.
	var _result: Dictionary = {}
	if unit.is_empty() or not Alive(unit):
		return _result
	# 取道具定义副本.
	var _item := ItemDef(itemId)
	if _item.is_empty():
		return _result
	# 取战斗使用配置.
	var _use: Dictionary = _item.get("battleUse", {}) as Dictionary
	if _use.is_empty():
		return _result
	# 目标模式, 缺省为友方.
	var _mode := str(_use.get("target", "ally")).to_lower()
	if _mode != "self" and _mode != "enemy" and _mode != "ally":
		_mode = "ally"
	if str(_use.get("action", "consumable")) not in ["throwWeapon", "rune"]:
		# 药品类只亮单位所在格.
		var _candidates: Array = []
		if _mode == "self":
			_candidates = [unit]
		elif _mode == "enemy":
			_candidates = LivingSide(Opposite(str(unit.get("side", ""))))
		else:
			_candidates = LivingSide(str(unit.get("side", "")))
		# 逐个候选单位取占地格.
		for _raw in _candidates:
			if _raw is Dictionary:
				# 把单位每个占地格标成可选.
				for _cell in UnitCells(_raw as Dictionary):
					_result[_cell] = true
		return _result
	# 投掷武器和灵符按射程铺菱形.
	var _reach := maxi(0, int(_use.get("range", 1)))
	# 以自身每个占地格为圆心展开.
	for _rawAnchor in UnitCells(unit):
		# 当前展开的中心格.
		var _anchor: Vector2i = _rawAnchor
		# 横向偏移.
		for _dx in range(-_reach, _reach + 1):
			# 该横偏移下允许的纵向跨度.
			var _span := _reach - absi(_dx)
			# 纵向偏移.
			for _dy in range(-_span, _span + 1):
				# 候选目标格.
				var _cell := _anchor + Vector2i(_dx, _dy)
				if InBounds(_cell):
					_result[_cell] = true
	return _result


## 本场战斗已消耗的道具（def_id → 次数）；battle_service 战后按这个数扣玩家背包。
func ItemsUsed() -> Dictionary:
	return itemsUsed.duplicate(true)


# 开战并进入首回合 .
func Start() -> Array:
	# 开局事件列表.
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


# 角色掌握的该技能最高等级 .
func SkillLevelFor(unit: Dictionary, skillId: String) -> int:
	# 规范化技能 id .
	var _wanted := ConstDefine.IdText(skillId)
	# 最高等级：以技能自身等级为基线 .
	var _best := maxi(1, int(SkillById(_wanted).get("level", 1)))
	# 单位技能列表 .
	var _raw: Variant = unit.get("skills", [])
	if _raw is Array:
		for _entry in (_raw as Array):
			if not (_entry is Dictionary):
				continue
			if ConstDefine.IdText((_entry as Dictionary).get("id", "")) == _wanted:
				_best = maxi(_best, int((_entry as Dictionary).get("level", 1)))
	return maxi(1, _best)


# 角色释放该技能时按掌握的最高等级放大后的技能定义 .
func SkillForCast(unit: Dictionary, skillId: String) -> Dictionary:
	# 技能定义 .
	var _skill: Dictionary = SkillById(skillId)
	if _skill.is_empty():
		return {}
	return FORMULA.ScaleSkill(_skill, SkillLevelFor(unit, skillId), combatRules)


# 格子上的活单位 .
func UnitAt(cell: Vector2i) -> Dictionary:
	# 格子上占用的单位 uid.
	var _uid := str(Occupied.get(cell, ""))
	if _uid.is_empty():
		return {}
	# 按 uid 找单位.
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
	# 单位占地格列表.
	var _result: Array = []
	if unit.is_empty():
		return _result
	# 单位锚点, 左上格.
	var _anchor: Vector2i = unit.get("pos", Vector2i(-1, -1))
	if _anchor.x < 0:
		return _result
	return BlockCells(_anchor, UnitSize(unit))


# 锚点加尺寸展开的格子 .
func BlockCells(anchor: Vector2i, size: Vector2i) -> Array:
	# 锚点展开后的格子.
	var _result: Array = []
	# 横向逐格.
	for _dx in range(maxi(1, size.x)):
		# 纵向逐格.
		for _dy in range(maxi(1, size.y)):
			# 当前格.
			var _cell := anchor + Vector2i(_dx, _dy)
			if InBounds(_cell):
				_result.append(_cell)
	return _result


# 对外状态快照 .
func GetState() -> Dictionary:
	# 对外单位列表.
	var _list: Array = []
	# 每个单位生成一份快照.
	for _unit in Units:
		# 单位锚点坐标.
		var _pos: Vector2i = _unit.get("pos", Vector2i(-1, -1))
		_list.append({
			"uid": str(_unit.get("uid", "")),
			"worldMemberId": str(_unit.get("worldMemberId", "")),
			"heroId": str(_unit.get("heroId", "")),
			"name": str(_unit.get("name", "")),
			"side": str(_unit.get("side", "")),
			"pos": _pos,
			# 占地尺寸和占格列表.
			"size": UnitSize(_unit),
			"cells": UnitCells(_unit),
			"facing": int(_unit.get("facing", 1)),
			"hp": float(_unit.get("hp", 0.0)),
			"maxHp": float(_unit.get("maxHp", 1.0)),
			"mp": float(_unit.get("mp", 0.0)),
			"maxMp": float(_unit.get("maxMp", 0.0)),
			"rp": float(_unit.get("rp", 0.0)),
			# 资源与等级展示字段.
			"maxRp": float(_unit.get("maxRp", 0.0)),
			"level": int(_unit.get("level", 1)),
			"sprite": str(_unit.get("sprite", "")),
			"icon": str(_unit.get("icon", "skull-mask")),
			"isBoss": bool(_unit.get("isBoss", false)),
			"statuses": (_unit.get("statuses", {}) as Dictionary).duplicate(true),
			"move": int(_unit.get("move", 0)),
			"hasMoved": bool(movedSet.get(str(_unit.get("uid", "")), false)),
			# 行动标记与技能列表.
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
		# 行动序和结算相关字段.
		"order": Order.duplicate(),
		"orderIndex": OrderIndex,
		"finished": finished,
		"winner": Winner,
	}


# ------------------------------------------------------------------ 查询

# 可移动格 .
func ReachableCells(unit: Dictionary) -> Array:
	# 可移动到的格子.
	var _result: Array = []
	if unit.is_empty() or not Alive(unit):
		return _result
	if not CanUnitMove(unit):
		return _result
	if bool(movedSet.get(str(unit.get("uid", "")), false)):
		return _result
	if STATUS.HasAny(unit, BattleModelDefine.BASIC_LOCK_IDS):
		return _result
	# 广搜出可达格和来源格.
	var _parents := Bfs(unit)
	# 单位当前站位.
	var _start: Vector2i = unit.get("pos", Vector2i(-1, -1))
	# 可达格去掉起始格本身.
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
	# 广搜来源表.
	var _parents := Bfs(unit)
	if not _parents.has(cell):
		return []
	# 从终点往回拼路径.
	var _path: Array = [cell]
	# 回溯游标.
	var _cursor: Vector2i = cell
	while true:
		# 当前格的上一格.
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
	# 可落脚的锚点集合.
	var _reach := ReachableCells(unit)
	if _reach.has(cell):
		return cell
	# 单位占地尺寸.
	var _size := UnitSize(unit)
	# 落点在某个锚点占地范围内就用该锚点.
	for _raw in _reach:
		# 遍历到的锚点.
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
	# 该单位的冷却表.
	var _table: Dictionary = cooldownTable.get(str(unit.get("uid", "")), {})
	return int(_table.get(skillId, 0))


# 技能是否可用 .
func CanUseSkill(unit: Dictionary, skillId: String) -> bool:
	skillId = ConstDefine.IdText(skillId)
	# 技能定义.
	var _skill: Dictionary = skillBook.get(skillId, {})
	if _skill.is_empty() or unit.is_empty() or not Alive(unit):
		return false
	if not HasSkill(unit, skillId):
		return false
	# 冷却中不能使用.
	if CooldownLeft(unit, skillId) > 0:
		return false
	if STATUS.BlocksSkill(unit, _skill):
		return false
	return CanPay(unit, _skill)


# 单位是否拥有技能 .
func HasSkill(unit: Dictionary, skillId: String) -> bool:
	# 单位技能列表.
	var _raw: Variant = unit.get("skills", [])
	if not (_raw is Array):
		return false
	# 逐个比对技能 id.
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
	# 可用技能列表.
	var _result: Array = []
	if unit.is_empty() or not Alive(unit):
		return _result
	# 施法单位 uid.
	var _uid := str(unit.get("uid", ""))
	# 该单位的冷却表.
	var _cooldowns: Dictionary = cooldownTable.get(_uid, {})
	# 单位自带的技能条目.
	var _rawSkills: Variant = unit.get("skills", [])
	if not (_rawSkills is Array):
		return _result
	# 逐个技能检查是否可用.
	for _entry in _rawSkills:
		if not (_entry is Dictionary):
			continue
		# 规范化技能 id.
		var _skillId := ConstDefine.IdText((_entry as Dictionary).get("id", ""))
		# 技能定义.
		var _skill: Dictionary = skillBook.get(_skillId, {})
		if _skill.is_empty():
			continue
		if int(_cooldowns.get(_skillId, 0)) > 0:
			continue
		# 被沉默等状态封住就跳过.
		if STATUS.BlocksSkill(unit, _skill):
			continue
		if not CanPay(unit, _skill):
			continue
		_result.append(_skill)
	return _result


# 技能射程 .
func SkillRange(skill: Dictionary) -> int:
	# 数据里显式写的射程优先.
	var _explicit := int(skill.get("gridRange", 0))
	if _explicit > 0:
		return _explicit
	# 技能类别.
	var _category := str(skill.get("category", ""))
	# 技能标签.
	var _tags: Variant = skill.get("tags", [])
	# 是否声明了标签.
	var _hasTags := _tags is Array and not (_tags as Array).is_empty()
	# 是否带 attack 标签.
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
	# 射程内的合法单位.
	var _result: Array = []
	if caster.is_empty() or not Alive(caster):
		return _result
	# 目标阵营.
	var _side := str(skill.get("targetSide", "enemy"))
	# 技能形状.
	var _shape := str(skill.get("shape", "point"))
	# 技能射程.
	var _reach := SkillRange(skill)
	# 施法者起算的占地格.
	var _anchorCells := CasterCells(caster, fromAnchor)
	# 逐个候选单位判断.
	for _unit in Units:
		if not Alive(_unit):
			continue
		if not SideMatches(caster, _unit, _side):
			continue
		if _shape == "all" or _shape == "random":
			_result.append(_unit)
			continue
		# 到目标最近的距离.
		var _best := 999
		# 目标每个占地格.
		for _rawTarget in UnitCells(_unit):
			# 目标格.
			var _targetCell: Vector2i = _rawTarget
			# 施法者每个占地格.
			for _rawAnchor in _anchorCells:
				# 施法者格.
				var _anchor: Vector2i = _rawAnchor
				_best = mini(_best, SkillDistance(_anchor, _targetCell))
		if _best <= _reach:
			_result.append(_unit)
	return _result


# ------------------------------------------------------------------ 形状

## fqcl TargetShapes 的偏移规则：[-r, r]^2 包络内按形状判定式过滤。
func ShapeOffsets(shape: String, radius: int) -> Array:
	# 形状偏移列表.
	var _result: Array = []
	# 规范化半径.
	var _r := maxi(0, radius)
	if shape == "point" or shape.is_empty():
		_result.append(Vector2i.ZERO)
		return _result
	# 纵向偏移.
	for _dy in range(-_r, _r + 1):
		# 横向偏移.
		for _dx in range(-_r, _r + 1):
			# 当前偏移是否在形状内.
			var _inside := false
			match shape:
				"row":
					_inside = _dy == 0
				"column":
					_inside = _dx == 0
				# 十字和斜十字判定.
				"cross":
					_inside = _dx == 0 or _dy == 0
				"diagCross":
					_inside = absi(_dx) == absi(_dy)
				"diamond":
					_inside = absi(_dx) + absi(_dy) <= _r
				# 圆形和矩形判定.
				"circle":
					_inside = _dx * _dx + _dy * _dy <= _r * _r
				"rect":
					_inside = true
			if _inside:
				_result.append(Vector2i(_dx, _dy))
	return _result


## 形状覆盖的绝对格子；越界裁掉。
func ShapeCells(origin: Vector2i, shape: String, radius: int) -> Array:
	# 形状覆盖的格子.
	var _result: Array = []
	# 偏移转绝对格并裁掉越界.
	for _offset in ShapeOffsets(shape, radius):
		# 绝对格坐标.
		var _cell: Vector2i = origin + _offset
		if InBounds(_cell):
			_result.append(_cell)
	return _result


## 形状覆盖到的合法单位；基点单位置顶。
func UnitsInShape(caster: Dictionary, skill: Dictionary, origin: Vector2i) -> Array:
	# 形状覆盖的格子集合.
	var _cells := ShapeCells(origin, str(skill.get("shape", "point")), int(skill.get("aoeRadius", 0)))
	if _cells.is_empty():
		return []
	# 目标阵营.
	var _side := str(skill.get("targetSide", "enemy"))
	# 命中单位列表.
	var _hits: Array = []
	# 逐个存活单位检查占地是否相交.
	for _unit in Units:
		if not Alive(_unit) or not SideMatches(caster, _unit, _side):
			continue
		# 单位每个占地格.
		for _rawCell in UnitCells(_unit):
			if _cells.has(_rawCell):
				_hits.append(_unit)
				break
	# 基点上的单位要置顶.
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
	# 没点格子时按目标单位找最近可达格.
	var _target: Dictionary = ByUid.get(targetUid, {}) as Dictionary
	if _target.is_empty() or not Alive(_target):
		return Vector2i(-1, -1)
	return NearestReachableCell(caster, skill, _target)


## 目标占地中离施法者最近，且在射程内的格子；大体积单位的锚点可能够不着。
func NearestReachableCell(caster: Dictionary, skill: Dictionary, target: Dictionary) -> Vector2i:
	# 技能射程.
	var _reach := SkillRange(skill)
	# 施法者当前占地格.
	var _anchorCells := CasterCells(caster, Vector2i(-1, -1))
	# 最近且在射程内的格子.
	var _bestCell := Vector2i(-1, -1)
	# 当前最近距离.
	var _best := 999
	# 目标每个占地格.
	for _rawCell in UnitCells(target):
		# 目标格.
		var _cell: Vector2i = _rawCell
		# 施法者每个占地格.
		for _rawAnchor in _anchorCells:
			# 施法者格.
			var _anchor: Vector2i = _rawAnchor
			# 菱形距离.
			var _dist := SkillDistance(_anchor, _cell)
			if _dist < _best:
				_best = _dist
				_bestCell = _cell
	return _bestCell if _best <= _reach else Vector2i(-1, -1)


# 格子是否在射程内 .
func CellInReach(caster: Dictionary, skill: Dictionary, cell: Vector2i, fromAnchor: Vector2i = Vector2i(-1, -1)) -> bool:
	if not InBounds(cell):
		return false
	# 技能射程.
	var _reach := SkillRange(skill)
	# 任一占地格够得着就算在射程内.
	for _rawAnchor in CasterCells(caster, fromAnchor):
		# 施法者格.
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
	# 失败时返回的空计划.
	var _empty := {"originCell": Vector2i(-1, -1), "targets": [], "factors": []}
	# 先定首击基点.
	var _origin := ResolveOriginCell(caster, skill, targetUid, targetCell)
	if _origin.x < 0:
		return _empty
	# 首击单位必须在基点格上.
	var _first: Dictionary = UnitAt(_origin)
	# 目标阵营.
	var _side := str(skill.get("targetSide", "enemy"))
	if _first.is_empty() or not SideMatches(caster, _first, _side):
		return _empty
	# 最多命中数.
	var _maxHits := maxi(1, int(skill.get("maxTargets", 1)))
	# 每跳的跳跃半径.
	var _radius := maxi(0, int(skill.get("aoeRadius", 0)))
	# 每跳的伤害衰减系数.
	var _decay := clampf(float(skill.get("chainDecay", 1.0)), 0.0, 1.0)
	# 已选中的目标链.
	var _targets: Array = [_first]
	# 对应的伤害系数.
	var _factors: Array = [1.0]
	# 已命中 uid 记录.
	var _used: Dictionary = {str(_first.get("uid", "")): true}
	# 累计衰减系数.
	var _factor := 1.0
	while _targets.size() < _maxHits:
		# 上一跳的单位.
		var _current: Dictionary = _targets[_targets.size() - 1]
		# 下一跳候选.
		var _candidates: Array = []
		# 在上一跳的菱形邻域里找候选.
		for _unit in Units:
			# 候选单位 uid.
			var _uid := str(_unit.get("uid", ""))
			if _used.has(_uid) or not Alive(_unit) or not SideMatches(caster, _unit, _side):
				continue
			if DiamondDistance(_current, _unit) <= _radius:
				_candidates.append(_unit)
		if _candidates.is_empty():
			break
		_factor *= _decay
		# 随机挑一个下一跳目标.
		var _next: Dictionary = _candidates[rng.randi_range(0, _candidates.size() - 1)]
		_targets.append(_next)
		_used[str(_next.get("uid", ""))] = true
		_factors.append(_factor)
	return {"originCell": _origin, "targets": _targets, "factors": _factors}


# 两单位菱形距离 .
func DiamondDistance(a: Dictionary, b: Dictionary) -> int:
	# 最近的一对格距离.
	var _best := 999
	# a 的每个占地格.
	for _rawA in UnitCells(a):
		# a 的格子.
		var _cellA: Vector2i = _rawA
		# b 的每个占地格.
		for _rawB in UnitCells(b):
			# b 的格子.
			var _cellB: Vector2i = _rawB
			_best = mini(_best, absi(_cellA.x - _cellB.x) + absi(_cellA.y - _cellB.y))
	return _best


## 候选施法方案：cell 是基点（all / random 为 -1），uid 是基点上的单位。
func CastOptions(caster: Dictionary, skill: Dictionary, fromAnchor: Vector2i = Vector2i(-1, -1)) -> Array:
	# 候选施法方案.
	var _options: Array = []
	# 技能形状.
	var _shape := str(skill.get("shape", "point"))
	# 射程内的目标池.
	var _pool := TargetsInReach(caster, skill, fromAnchor)
	if _pool.is_empty():
		return _options
	if _shape == "all" or _shape == "random":
		_options.append({"cell": Vector2i(-1, -1), "uid": "", "hits": _pool})
		return _options
	if _shape == "point" or _shape == "chain":
		# 单体和链式按目标出方案.
		for _target in _pool:
			_options.append({
				"cell": Vector2i(-1, -1),
				"uid": str(_target.get("uid", "")),
				"hits": [_target],
			})
		return _options
	# 大体积目标身上的每一格都能当中心，逐格评估覆盖收益。
	for _target in _pool:
		# 范围技能逐格当中心试探.
		for _rawCell in UnitCells(_target):
			# 候选中心格.
			var _cell: Vector2i = _rawCell
			if not CellInReach(caster, skill, _cell, fromAnchor):
				continue
			# 该中心能命中的单位.
			var _hits := UnitsInShape(caster, skill, _cell)
			if _hits.is_empty():
				continue
			_options.append({"cell": _cell, "uid": str(_target.get("uid", "")), "hits": _hits})
	return _options


# 目标是否合法 .
func IsValidTarget(skillId: String, targetUid: String) -> bool:
	skillId = ConstDefine.IdText(skillId)
	# 当前行动单位.
	var _unit := CurrentUnit()
	if _unit.is_empty():
		return false
	# 技能定义.
	var _skill: Dictionary = skillBook.get(skillId, {})
	if _skill.is_empty():
		return false
	# 目标在合法列表里才通过.
	for _target in TargetsFor(_unit, _skill):
		if str(_target.get("uid", "")) == targetUid:
			return true
	return false


# ------------------------------------------------------------------ 行动

# 当前单位移动 .
func MoveCurrent(cell: Vector2i) -> Array:
	# 移动事件列表.
	var _events: Array = []
	# 当前行动单位.
	var _unit := CurrentUnit()
	if finished or _unit.is_empty() or not Alive(_unit):
		return _events
	# 单位 uid.
	var _uid := str(_unit.get("uid", ""))
	if bool(movedSet.get(_uid, false)):
		return _events
	# 落点归到可站立锚点.
	var _anchor := ResolveMoveAnchor(_unit, cell)
	if _anchor.x < 0:
		return _events
	# 起点到落点的路径.
	var _path := PathTo(_unit, _anchor)
	if _path.size() < 2:
		return _events
	# 移动前站位.
	var _fromCell: Vector2i = _unit.get("pos", Vector2i(-1, -1))
	Release(_unit)
	_unit["pos"] = _anchor
	Occupy(_unit)
	# 按斜向投影算朝向.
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
	# 可释放的格子.
	var _cells: Array = []
	if caster.is_empty() or not Alive(caster):
		return _cells
	# 技能形状.
	var _shape := str(skill.get("shape", "point"))
	if _shape == "all" or _shape == "random":
		return _cells
	# 技能射程.
	var _reach := SkillRange(skill)
	# 施法者自身占地格.
	var _own := UnitCells(caster)
	# 以每个占地格为圆心铺菱形.
	for _rawAnchor in _own:
		# 圆心格.
		var _anchor: Vector2i = _rawAnchor
		# 横向偏移.
		for _dx in range(-_reach, _reach + 1):
			# 纵向跨度.
			var _span := _reach - absi(_dx)
			# 纵向偏移.
			for _dy in range(-_span, _span + 1):
				# 候选格.
				var _cell: Vector2i = _anchor + Vector2i(_dx, _dy)
				if not InBounds(_cell) or _cells.has(_cell):
					continue
				_cells.append(_cell)
	return _cells


## target_cell 是形状技能的施法基点；point/链式不传时按 targetUid 的单位所在格。
func UseSkill(skillId: String, targetUid: String = "", targetCell: Vector2i = Vector2i(-1, -1)) -> Array:
	# 技能事件列表.
	var _events: Array = []
	skillId = ConstDefine.IdText(skillId)
	# 当前行动单位.
	var _unit := CurrentUnit()
	if finished or _unit.is_empty() or not Alive(_unit):
		return _events
	# 单位 uid.
	var _uid := str(_unit.get("uid", ""))
	if bool(actedSet.get(_uid, false)):
		return _events
	# 技能定义, 按角色掌握的最高等级放大 .
	var _skill: Dictionary = SkillForCast(_unit, skillId)
	if _skill.is_empty():
		return _events
	if not UsableSkills(_unit).any(func(_s: Dictionary) -> bool: return ConstDefine.IdText(_s.get("id", "")) == ConstDefine.IdText(skillId)):
		return _events
	actionDamage = 0
	# 技能形状.
	var _shape := str(_skill.get("shape", "point"))
	# 本次命中的目标.
	var _targets: Array = []
	# 每个目标的伤害系数.
	var _factors: Array = []
	# 施法基点, 缺省为自身站位.
	var _originCell: Vector2i = _unit.get("pos", Vector2i(-1, -1))
	if _shape == "all":
		_targets = TargetsFor(_unit, _skill)
		_factors = Ones(_targets.size())
	elif _shape == "random":
		# 随机技能从目标池抽一个.
		var _pool := TargetsFor(_unit, _skill)
		if _pool.is_empty():
			return _events
		_targets = [_pool[rng.randi_range(0, _pool.size() - 1)]]
		_factors = [1.0]
	elif _shape == "chain":
		# 链式技能算整条目标链.
		var _chain := PlanChain(_unit, _skill, targetUid, targetCell)
		_targets = _chain.get("targets", [])
		_factors = _chain.get("factors", [])
		_originCell = _chain.get("originCell", _originCell)
	else:
		# 其余形状技能先定基点.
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
	# 命中目标 uid 列表.
	var _targetUids: Array = []
	# 逐个取 uid.
	for _target in _targets:
		_targetUids.append(str(_target.get("uid", "")))
	_events.append({
		"type": "skill",
		"uid": _uid,
		"skillId": skillId,
		# 技能事件带上形状和基点信息.
		"skillName": str(_skill.get("name", skillId)),
		"targetUids": _targetUids,
		"shape": _shape,
		"aoeRadius": int(_skill.get("aoeRadius", 0)),
		"originCell": _originCell,
	})
	# 战报用的目标名字.
	var _targetNames: Array = []
	# 逐个取名字.
	for _target in _targets:
		_targetNames.append(str(_target.get("name", "")))
	# 无目标时写无目标.
	var _targetText := " / ".join(_targetNames) if not _targetNames.is_empty() else "无目标"
	LogLine(_events, "【%s】施展「%s」→ %s" % [
		str(_unit.get("name", "")), str(_skill.get("name", skillId)), _targetText])
	# 逐个目标结算技能效果.
	for _i in range(_targets.size()):
		ApplySkillEffects(_unit, _targets[_i], _skill, _events, float(_factors[_i]))
	# 技能类别.
	var _category := str(_skill.get("category", ""))
	# 技能标签.
	var _tags: Variant = _skill.get("tags", [])
	# 是否攻击类技能.
	var _isAttack := _tags is Array and (_tags as Array).has("attack")
	if not (_tags is Array) or (_tags as Array).is_empty():
		_isAttack = _category == "basic" or _category == "physical"
	if _isAttack and not _targets.is_empty() and not finished:
		# 攻击类技能触发攻击附魔.
		for _enchantTarget in _targets:
			if finished:
				break
			ApplyEnchantTriggers(_unit, "attack", _enchantTarget, _events)
	if _isAttack and SkillRange(_skill) <= 1 and _targets.size() == 1 and not finished:
		MaybeCounter(_unit, _targets[0], _events)
	actedSet[_uid] = true
	# 技能冷却回合.
	var _cooldown := int(_skill.get("cooldown", 0))
	if _cooldown > 0:
		# 该单位的冷却表.
		var _table: Dictionary = cooldownTable.get(_uid, {})
		_table[skillId] = _cooldown + 1
		cooldownTable[_uid] = _table
	Emit(_events)
	return _events


# 结束当前行动 .
func EndTurn() -> Array:
	# 结束行动的事件列表.
	var _events: Array = []
	if finished or CurrentUid.is_empty():
		return _events
	actedSet[CurrentUid] = true
	OrderIndex += 1
	Advance(_events)
	Emit(_events)
	return _events


# ------------------------------------------------------------------ 道具结算

## 使用棋战道具。当前行动单位消耗本阵营道具池里的一件。
## 数据在 items.json 消耗品行 battleUse：target = self / ally / enemy；效果 heal / mp / status。
## 成功返回事件数组（扣池 + 记消耗 + 算行动）；失败返回空数组（不扣池，不耗行动，自然回落待命）。
func UseItem(itemId: String, targetUid: String = "", targetCell: Vector2i = Vector2i(-1, -1)) -> Array:
	# 道具事件列表.
	var _events: Array = []
	# 当前行动单位.
	var _unit := CurrentUnit()
	if finished or _unit.is_empty() or not Alive(_unit):
		return _events
	# 单位 uid.
	var _uid := str(_unit.get("uid", ""))
	if bool(actedSet.get(_uid, false)):
		return _events
	# 解析道具和目标.
	var _plan := ResolveItemUse(_unit, itemId, targetUid, targetCell)
	if _plan.is_empty():
		return _events
	# 道具定义.
	var _itemDef: Dictionary = _plan.get("def", {}) as Dictionary
	# 战斗使用配置.
	var _use: Dictionary = _plan.get("use", {}) as Dictionary
	# 主目标.
	var _target: Dictionary = _plan.get("target", {}) as Dictionary
	# 全部受影响目标.
	var _targets: Array = _plan.get("targets", [_target])
	# 道具规范键.
	var _key := str(_plan.get("key", ""))
	# 使用方阵营.
	var _side := str(_unit.get("side", ""))
	# 该阵营道具池.
	var _pool: Dictionary = sideItems.get(_side, {}) as Dictionary
	_pool[_key] = maxi(0, int(_pool.get(_key, 0)) - 1)
	sideItems[_side] = _pool
	itemsUsed[_key] = int(itemsUsed.get(_key, 0)) + 1
	_events.append({
		"type": "item",
		"uid": _uid,
		"itemId": _key,
		"itemName": str(_itemDef.get("name", _key)),
		# 道具事件和战报.
		"targetUid": str(_target.get("uid", "")),
	})
	LogLine(_events, "【%s】使用「%s」→ %s" % [
		str(_unit.get("name", "")), str(_itemDef.get("name", _key)),
		str(_target.get("name", ""))])
	ApplyItemEffects(_unit, _target, _itemDef, _use, _events, _targets)
	actedSet[_uid] = true
	Emit(_events)
	return _events


## 道具使用解析：道具存在（有 battleUse），池里还有，目标合法三关。
## target 模式：self = 只认本人（写别人直接失败）；ally = 本阵营活单位；enemy = 对面活单位。
## 指定目标非法（死亡 / 写错边）时按模式自动兜底选人，兜底也选不出才算失败。
func ResolveItemUse(unit: Dictionary, itemId: String, targetUid: String,
		targetCell: Vector2i = Vector2i(-1, -1)) -> Dictionary:
	# 规范化道具键.
	var _key := ConstDefine.IdText(itemId)
	if _key.is_empty() or not itemDefs.has(_key):
		return {}
	# 取道具定义.
	var _itemDef: Dictionary = itemDefs.get(_key, {}) as Dictionary
	# 取战斗使用配置.
	var _use: Dictionary = _itemDef.get("battleUse", {}) as Dictionary
	if _use.is_empty():
		return {}
	# 使用方阵营.
	var _side := str(unit.get("side", ""))
	# 该阵营道具池.
	var _pool: Dictionary = sideItems.get(_side, {}) as Dictionary
	if int(_pool.get(_key, 0)) <= 0:
		return {}
	# 目标模式.
	var _mode := str(_use.get("target", "ally")).to_lower().strip_edges()
	# 指定的目标 uid.
	var _wanted := ConstDefine.IdText(targetUid)
	# 使用方式.
	var _action := str(_use.get("action", "consumable")).to_lower().strip_edges()
	if _action in ["throwweapon", "rune"]:
		# 投掷类和灵符走范围落点.
		var _origin := targetCell
		if _origin.x < 0 and not _wanted.is_empty():
			# 按指定 uid 找目标单位.
			var _wantedUnit: Dictionary = ByUid.get(_wanted, {}) as Dictionary
			if not _wantedUnit.is_empty():
				_origin = _wantedUnit.get("pos", Vector2i(-1, -1))
		if _origin.x < 0:
			# 没给落点就打最近的敌人.
			var _nearest := Nearest(unit, LivingSide(Opposite(_side)))
			if not _nearest.is_empty():
				_origin = _nearest.get("pos", Vector2i(-1, -1))
		if _origin.x < 0 or not ItemTargetCells(unit, _key).has(_origin):
			return {}
		# 临时拼一个形状技能描述.
		var _shapeSkill := {
			"targetSide": _mode,
			"shape": str(_use.get("shape", "point")),
			"aoeRadius": int(_use.get("aoeRadius", 0)),
		}
		# 落点范围内命中的单位.
		var _hits: Array = UnitsInShape(unit, _shapeSkill, _origin)
		if _hits.is_empty():
			return {}
		# 主目标优先取落点上的单位.
		var _primary: Dictionary = UnitAt(_origin)
		if _primary.is_empty() or not _hits.has(_primary):
			_primary = _hits[0]
		return {"def": _itemDef, "use": _use, "target": _primary, "targets": _hits, "key": _key}
	# 药品类的单一目标.
	var _target: Dictionary = {}
	if _mode == "self":
		if not _wanted.is_empty() and _wanted != str(unit.get("uid", "")):
			return {}
		_target = unit
	else:
		# 期望的目标阵营.
		var _expectedSide := Opposite(_side) if _mode == "enemy" else _side
		if not _wanted.is_empty():
			# 指定 uid 的候选单位.
			var _candidate: Dictionary = ByUid.get(_wanted, {}) as Dictionary
			if not _candidate.is_empty() and Alive(_candidate) \
					and str(_candidate.get("side", "")) == _expectedSide:
				_target = _candidate
		if _target.is_empty():
			if _mode == "enemy":
				# 指定目标不合法时按模式兜底选人.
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
	# 受影响的单位列表.
	var _affected: Array = targets if not targets.is_empty() else [target]
	# 使用方式.
	var _action := str(use.get("action", "consumable")).to_lower().strip_edges()
	if _action in ["throwweapon", "rune"]:
		# 伤害倍率.
		var _ratio := float(use.get("damageRatio", 1.0))
		# 逐个受伤目标结算.
		for _rawVictim in _affected:
			# 当前受伤者.
			var _victim: Dictionary = _rawVictim
			if not Alive(_victim):
				continue
			# 本次伤害基数.
			var _damage := 0.0
			if _action == "throwweapon":
				# 投掷武器额外吃道具攻击.
				var _weaponStats: Dictionary = itemDefIn.get("stats", {}) as Dictionary
				_damage = (float(caster.get("atk", 0.0)) + float(_weaponStats.get("atk", 0.0))) * _ratio
			else:
				_damage = float(caster.get("atk", 0.0)) * _ratio + float(use.get("damageFlat", 0.0))
			# 扣血并记战功.
			var _dealt := ApplyDamage(_victim, int(round(maxf(1.0, _damage))), str(caster.get("uid", "")), events)
			events.append({
				"type": "damage", "sourceUid": str(caster.get("uid", "")), "targetUid": str(_victim.get("uid", "")),
				"amount": _dealt, "crit": false, "blocked": false, "missed": false, "counter": false,
			})
			LogLine(events, "%s 对 %s 发动投掷或灵符攻击，造成 %d 伤害" % [
				str(caster.get("name", "")), str(_victim.get("name", "")), int(round(maxf(1.0, _damage)))])
	# 回复生命值.
	var _heal := int(use.get("heal", 0))
	if _heal > 0:
		# 逐个目标回血.
		for _rawVictim in _affected:
			# 当前回血者.
			var _victim: Dictionary = _rawVictim
			if not Alive(_victim):
				continue
			# 生命上限.
			var _maxHp := float(_victim.get("maxHp", 1.0))
			# 回血前生命.
			var _before := float(_victim.get("hp", 0.0))
			# 回血后生命, 不超过上限.
			var _after := minf(_maxHp, _before + float(_heal))
			_victim["hp"] = _after
			# 实际回复量.
			var _amount := int(round(_after - _before))
			events.append({
				"type": "heal", "sourceUid": str(caster.get("uid", "")), "targetUid": str(_victim.get("uid", "")),
				"amount": _amount,
			})
			LogLine(events, "%s 为 %s 回复 %d 生命" % [
				str(caster.get("name", "")), str(_victim.get("name", "")), _amount])
	# 回复法力值.
	var _mp := int(use.get("mp", 0))
	if _mp > 0:
		# 逐个目标回蓝.
		for _rawVictim in _affected:
			# 当前受益者.
			var _victim: Dictionary = _rawVictim
			if not Alive(_victim) or float(_victim.get("maxMp", 0.0)) <= 0.0:
				continue
			# 回蓝前法力.
			var _beforeMp := float(_victim.get("mp", 0.0))
			_victim["mp"] = minf(float(_victim.get("maxMp", 0.0)), _beforeMp + float(_mp))
			# 实际回复量.
			var _gained := int(round(float(_victim.get("mp", 0.0)) - _beforeMp))
			events.append({
				"type": "resource", "targetUid": str(_victim.get("uid", "")),
				"resource": "mp", "amount": _gained,
			})
			LogLine(events, "%s 为 %s 回复 %d 法力" % [
				str(caster.get("name", "")), str(_victim.get("name", "")), _gained])
	# 可附带的状态 id.
	var _statusId := str(use.get("status", "")).strip_edges()
	if not _statusId.is_empty() and statusBook.has(_statusId):
		# 逐个目标附加状态.
		for _rawVictim in _affected:
			# 当前目标.
			var _victim: Dictionary = _rawVictim
			if not Alive(_victim):
				continue
			# 按持续回合和层数挂状态.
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
	# 出招方阵营.
	var _side := str(unit.get("side", ""))
	# 该阵营道具池.
	var _pool: Dictionary = sideItems.get(_side, {}) as Dictionary
	# 叶子给的指定目标.
	var _targetUid := ConstDefine.IdText(str(picked.get("targetUid", "")))
	# 叶子指定的道具名.
	var _wanted := ConstDefine.IdText(str(picked.get("item", picked.get("itemId", ""))))
	if not _wanted.is_empty():
		# 指定了道具就只试这一件.
		var _plan := ResolveItemUse(unit, _wanted, _targetUid)
		if _plan.is_empty():
			return {}
		# 解析出的目标.
		var _chosen: Dictionary = _plan.get("target", {}) as Dictionary
		return {"action": "useItem", "itemId": _wanted, "targetUid": str(_chosen.get("uid", ""))}
	# 没指定就按池序找第一件能用的.
	for _key in _pool.keys():
		# 当前候选道具键.
		var _itemKey := ConstDefine.IdText(str(_key))
		if int(_pool.get(_itemKey, 0)) <= 0 or not itemDefs.has(_itemKey):
			continue
		# 试解析该道具.
		var _plan := ResolveItemUse(unit, _itemKey, _targetUid)
		if _plan.is_empty():
			continue
		# 解析出的目标.
		var _chosen: Dictionary = _plan.get("target", {}) as Dictionary
		return {"action": "useItem", "itemId": _itemKey, "targetUid": str(_chosen.get("uid", ""))}
	return {}


# ------------------------------------------------------------------ AI

## AI 系统（Assets/Config/ai 的行为树）：单位带 ai 树且这招当前够得着，就按树出招。
## 够不着时交回下面的旧走位/出手逻辑，避免树选了远处目标就卡住。
func TreeAiPlan(unit: Dictionary, foes: Array) -> Dictionary:
	if aiService == null or not aiService.has_method("ChooseAction"):
		return {}
	# 单位绑定的行为树 id；没配或树读不到时用 aiSettings 配置的战斗兜底树
	var _configuredAi := str(unit.get("ai", "")).strip_edges()
	var _treeId := _configuredAi
	if not _treeId.is_empty() and aiService.has_method("LoadTree") \
			and (aiService.LoadTree(_treeId) as Dictionary).is_empty():
		_treeId = ""
	if _treeId.is_empty() and aiService.has_method("BattleFallbackAi"):
		_treeId = str(aiService.BattleFallbackAi()).strip_edges()
	if _treeId.is_empty():
		return {}
	# 走兜底树时给单位副本换上树 id，不改原单位数据
	var _actor: Dictionary = unit
	if _configuredAi != _treeId:
		_actor = unit.duplicate()
		_actor["ai"] = _treeId
	# 己方存活单位.
	var _allies := LivingSide(str(unit.get("side", "")))
	# 自身状态表.
	var _statuses: Dictionary = unit.get("statuses", {})
	# 冷却完毕的技能 id 列表.
	var _readySkills: Array = []
	# 自身冷却表.
	var _cooldowns: Dictionary = cooldownTable.get(str(unit.get("uid", "")), {})
	# 逐个技能筛掉冷却中的.
	for _entry in unit.get("skills", []):
		if _entry is Dictionary:
			# 技能 id.
			var _readyId := ConstDefine.IdText((_entry as Dictionary).get("id", ""))
			if not _readyId.is_empty() and int(_cooldowns.get(_readyId, 0)) <= 0:
				_readySkills.append(_readyId)
	# 把战场上下文交给行为树选招.
	var _action: Variant = aiService.ChooseAction(_actor, {
		"enemies": foes,
		"allies": _allies,
		"round": Round,
		"mp": float(unit.get("mp", 0.0)),
		"maxMp": float(unit.get("maxMp", 0.0)),
		"statusCount": _statuses.size(),
		# 自身和敌方的状态与特征.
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
	# 行为树给的动作.
	var _picked: Dictionary = _action
	# 动作名.
	var _intentRaw := str(_picked.get("action", "")).strip_edges()
	# 动作名转小写比较.
	var _intent := _intentRaw.to_lower()
	if _intentRaw == "defend" or _intent == "defend":
		unit["defending"] = true
		return {"action": "wait"}
	if _intentRaw == "retreat" or _intent == "retreat":
		# 拉开和敌人距离的格子.
		var _retreatCell := RetreatCell(unit, foes)
		return {"action": "move", "cell": _retreatCell} if _retreatCell.x >= 0 else {"action": "wait"}
	if _intentRaw == "useItem" or _intent == "useitem":
		# 真实道具计划：解析出来就交给执行层（tactics_view 或测试）调 useItem，解析不出来就待命。
		var _itemPlan := ItemAiPlan(unit, _picked)
		return _itemPlan if not _itemPlan.is_empty() else {"action": "wait"}
	# 行为树选中的技能 id.
	var _skillId := ConstDefine.IdText(_picked.get("skillId", ""))
	if _skillId.is_empty():
		return {}
	# 在可用技能里找这个技能.
	var _chosen: Dictionary = {}
	# 逐个比对技能 id.
	for _entry in UsableSkills(unit):
		if ConstDefine.IdText((_entry as Dictionary).get("id", "")) == _skillId:
			_chosen = _entry
			break
	if _chosen.is_empty():
		return {}
	if str(_chosen.get("shape", "point")) in ["all", "random"]:
		return {"action": "skill", "skillId": _skillId, "targetUid": ""}
	# 行为树选的目标 uid.
	var _targetUid := str(_picked.get("targetUid", "")).strip_edges()
	# 目标单位.
	var _target: Dictionary = ByUid.get(_targetUid, {})
	if _target.is_empty() or not Alive(_target):
		return {}
	# 目标得在当前合法目标里.
	for _candidate in TargetsFor(unit, _chosen):
		if str(_candidate.get("uid", "")) == _targetUid:
			return {"action": "skill", "skillId": _skillId, "targetUid": _targetUid}
	return {}


# AI 计划入口 .
func AiPlan(unit: Dictionary) -> Dictionary:
	if unit.is_empty() or not Alive(unit):
		return {"action": "wait"}
	# 对面存活单位.
	var _foes := LivingSide(Opposite(str(unit.get("side", ""))))
	if _foes.is_empty():
		return {"action": "wait"}
	# 先让行为树出招.
	var _treePlan := TreeAiPlan(unit, _foes)
	if not _treePlan.is_empty():
		return _treePlan
	# 当前可用技能.
	var _skills := UsableSkills(unit)
	# 残血时优先找治疗技能.
	for _skill in _skills:
		if not SkillHasHeal(_skill):
			continue
		if float(unit.get("hp", 0.0)) / maxf(1.0, float(unit.get("maxHp", 1.0))) > 0.6:
			continue
		# 最优治疗方案.
		var _healBest: Dictionary = {}
		# 治疗收益.
		var _healScore := -INF
		# 逐个施法方案评分.
		for _option in CastOptions(unit, _skill):
			# 治疗收益只算己方.
			var _score := HealScore(unit, _option.get("hits", []))
			if _score > _healScore:
				_healScore = _score
				_healBest = _option
		if _healBest.is_empty():
			continue
		# 找到治疗就返回治疗计划.
		return {
			"action": "skill",
			"skillId": str(_skill.get("tag", _skill.get("id", ""))),
			"targetUid": str(_healBest.get("uid", "")),
			"targetCell": _healBest.get("cell", Vector2i(-1, -1)),
		}
	# 原地就能打的最优技能.
	var _here := BestSkillPlan(unit, _skills)
	if not _here.is_empty():
		return _here
	# 可移动到的格子.
	var _reach := ReachableCells(unit)
	# 先走位再出招的最优方案.
	var _bestMove: Dictionary = {}
	# 最优得分.
	var _bestScore := -INF
	# 同分时取的残血比例.
	var _bestWeak := INF
	# 逐个落点试探.
	for _cell in _reach:
		# 逐个技能试探.
		for _skill in _skills:
			if not SkillHasDamage(_skill):
				continue
			# 落点下每个施法方案.
			for _option in CastOptions(unit, _skill, _cell):
				# 命中列表.
				var _hits: Array = _option.get("hits", [])
				# 扣掉走位代价后的收益.
				var _score := DamageScore(unit, _skill, _hits) \
					- float(Distance(unit.get("pos", Vector2i(-1, -1)), _cell)) * 0.5
				# 命中目标里最残的血量比例.
				var _weak := WeakestHpRatio(_hits)
				if _score < _bestScore - 0.01:
					continue
				if absf(_score - _bestScore) <= 0.01 and _weak >= _bestWeak:
					continue
				_bestScore = _score
				_bestWeak = _weak
				_bestMove = {
					# 记下走位加技能方案.
					"action": "moveThenSkill",
					"cell": _cell,
					"skillId": str(_skill.get("tag", _skill.get("id", ""))),
					"targetUid": str(_option.get("uid", "")),
					"targetCell": _option.get("cell", Vector2i(-1, -1)),
				}
	if not _bestMove.is_empty():
		return _bestMove
	# 最近的敌人.
	var _nearest := Nearest(unit, _foes)
	if _nearest.is_empty():
		return {"action": "wait"}
	# 默认原地不动.
	var _approach := unit.get("pos", Vector2i(-1, -1))
	# 到敌人的最近距离.
	var _approachDistance := 999
	# 找离敌人最近的落点.
	for _cell in _reach:
		# 落点到敌人的距离.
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
	# 新回合清掉防御姿态.
	for _unit in Units:
		if _unit is Dictionary:
			(_unit as Dictionary)["defending"] = false
	# 到点即超时（0 = 不限）：回合数记在撞线前那一回合，结算显示"回合 N"不是 N+1。
	if maxRounds > 0 and Round > maxRounds:
		Round = maxRounds
		Finish(TimeoutWinner(), "timeout", events)
		return
	# 死局兜底（无上限时的终止保险）：整回合"没掉血且没人动"才算死局判平。
	# 开局互相接近，走位回合都不算死局——第一版只看血量，把"还没接触"误判成超时，已修。
	var _signature := ProgressSignature()
	if Round > 1 and _signature == roundSignature:
		Finish("draw", "stalemate", events)
		return
	roundSignature = _signature
	# 广播回合开始并重排行动序.
	events.append({"type": "round", "round": Round})
	LogLine(events, "— 第 %d 回合 —" % Round)
	movedSet.clear()
	actedSet.clear()
	Order.clear()
	# 存活单位进行动序.
	for _unit in Units:
		if Alive(_unit):
			Order.append(str(_unit.get("uid", "")))
	Order.sort_custom(CompareSpeed)
	OrderIndex = 0
	Advance(events)


# 行动序按速度排序 .
func CompareSpeed(a: Variant, b: Variant) -> bool:
	# a 对应单位.
	var _ua: Dictionary = ByUid.get(str(a), {})
	# b 对应单位.
	var _ub: Dictionary = ByUid.get(str(b), {})
	# a 的受状态影响速度.
	var _sa := EffectiveSpeed(_ua)
	# b 的受状态影响速度.
	var _sb := EffectiveSpeed(_ub)
	if is_equal_approx(_sa, _sb):
		return str(a) < str(b)
	return _sa > _sb


# 推进到下一个可行动单位 .
func Advance(events: Array) -> void:
	# 防死循环计数.
	var _guard := 0
	while not finished:
		_guard += 1
		if _guard > 400:
			Finish("draw", "turnGuard", events)
			return
		if OrderIndex >= Order.size():
			BeginRound(events)
			return
		# 当前行动序上的 uid.
		var _uid := str(Order[OrderIndex])
		# 对应单位.
		var _unit: Dictionary = ByUid.get(_uid, {})
		if _unit.is_empty() or not Alive(_unit):
			OrderIndex += 1
			continue
		CurrentUid = _uid
		TickTurnStart(_unit, events)
		if finished:
			return
		# 回合开始结算可能打死这个单位.
		if not Alive(_unit):
			OrderIndex += 1
			continue
		if STATUS.BlocksAction(_unit):
			STATUS.ConsumeActionLocks(_unit)
			events.append({"type": "skip", "uid": _uid, "name": str(_unit.get("name", ""))})
			LogLine(events, "%s 被控制，跳过行动" % str(_unit.get("name", "")))
			OrderIndex += 1
			# 被控制就跳过本回合.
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
	# 单位 uid.
	var _uid := str(unit.get("uid", ""))
	# 自身冷却表.
	var _cooldowns: Dictionary = cooldownTable.get(_uid, {})
	# 每个技能冷却减一.
	for _key in _cooldowns.keys():
		_cooldowns[_key] = maxi(0, int(_cooldowns[_key]) - 1)
	cooldownTable[_uid] = _cooldowns
	# 状态回合结算.
	var _ticks: Array = STATUS.TickRound(unit, statusBook)
	# 逐个状态结算结果.
	for _entry in _ticks:
		# 持续伤害量.
		var _damage := int(_entry.get("damage", 0))
		if _damage > 0 and Alive(unit):
			# 扣血, 来源为空.
			var _actual := ApplyDamage(unit, _damage, "", events)
			events.append({
				"type": "damage",
				"sourceUid": "",
				"targetUid": _uid,
				"amount": _actual,
				"crit": false,
				"blocked": false,
				"missed": false,
				# 持续伤害事件不带来源和反击标记.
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
	# 技能效果列表.
	var _effects: Variant = skill.get("effects", [])
	if not (_effects is Array):
		return
	# 逐个效果结算.
	for _raw in _effects:
		if not (_raw is Dictionary):
			continue
		if not Alive(target) or finished:
			return
		# 当前效果.
		var _effect: Dictionary = _raw
		if not STATUS.CanReceiveEffect(target, _effect, statusBook):
			continue
		# 效果类型: 原样优先匹配驼峰写法, 全小写写法兜底.
		var _effectTypeRaw := str(_effect.get("type", "")).strip_edges()
		var _effectType := _effectTypeRaw if _effectTypeRaw in ["trueDamage", "drainResource", "restoreResource", "modifyAttribute"] else _effectTypeRaw.to_lower()
		match _effectType:
			"damage", "trueDamage", "truedamage":
				# 按效果拼一次命中技能.
				var _hitSkill := HitSkill(skill, _effect, _effectType != "damage", factor)
				# 走公式算伤害.
				var _result: Dictionary = FORMULA.Damage(caster, target, _hitSkill, rng, caster.get("skillMods", []), combatRules)
				if bool(_result.get("missed", false)):
					events.append({
						"type": "damage", "sourceUid": str(caster.get("uid", "")), "targetUid": str(target.get("uid", "")),
						"amount": 0, "crit": false, "blocked": false, "missed": true,
						"dodged": bool(_result.get("dodged", false)), "counter": false,
					})
					# 闪避时战报前缀.
					var _missTag := "" if logPrefix.is_empty() else "【%s】" % logPrefix
					LogLine(events, "%s%s 闪避了 %s 的「%s」" % [
						_missTag, str(target.get("name", "")), str(caster.get("name", "")),
						str(skill.get("name", ""))])
					continue
				# 扣血并记战功.
				var _amount := ApplyDamage(target, int(_result.get("amount", 0)), str(caster.get("uid", "")), events)
				events.append({
					"type": "damage", "sourceUid": str(caster.get("uid", "")), "targetUid": str(target.get("uid", "")),
					"amount": _amount, "crit": bool(_result.get("crit", false)), "blocked": bool(_result.get("blocked", false)),
					"missed": false, "counter": false,
				})
				# 战报后缀.
				var _suffix := ""
				if bool(_result.get("crit", false)):
					_suffix += " 暴击"
				if bool(_result.get("blocked", false)):
					_suffix += " 格挡"
				# 战报前缀.
				var _tag := "" if logPrefix.is_empty() else "【%s】" % logPrefix
				LogLine(events, "%s%s 使用「%s」攻击 %s，造成 %d 伤害%s" % [
					_tag, str(caster.get("name", "")), str(skill.get("name", "")),
					str(target.get("name", "")), _amount, _suffix])
				if hitTriggers and not finished and _amount > 0 and Alive(target):
					ApplyEnchantTriggers(target, "hit", caster, events)
			"heal":
				# 走公式算治疗量.
				var _healed: Dictionary = FORMULA.Heal(caster, target, skill, rng, caster.get("skillMods", []), combatRules)
				# 生命上限.
				var _maxHp := float(target.get("maxHp", 1.0))
				# 治疗前生命.
				var _before := float(target.get("hp", 0.0))
				# 治疗后生命.
				var _after := minf(_maxHp, _before + float(_healed.get("amount", 0)))
				target["hp"] = _after
				# 实际回复量.
				var _amount := int(round(_after - _before))
				if _amount > 0:
					# 施法者 uid.
					var _sourceUid := str(caster.get("uid", ""))
					healingDone[_sourceUid] = int(healingDone.get(_sourceUid, 0)) + _amount
				events.append({
					"type": "heal", "sourceUid": str(caster.get("uid", "")), "targetUid": str(target.get("uid", "")),
					"amount": _amount,
				})
				# 治疗战报前缀.
				var _healTag := "" if logPrefix.is_empty() else "【%s】" % logPrefix
				LogLine(events, "%s%s 使用「%s」为 %s 回复 %d 生命" % [
					_healTag, str(caster.get("name", "")), str(skill.get("name", "")),
					str(target.get("name", "")), _amount])
			"status", "applyStatus", "applystatus":
				# 要附加的状态 id.
				var _statusId := str(_effect.get("status", ""))
				if _statusId.is_empty():
					continue
				# 命中概率.
				var _chance := FORMULA.StatusChance(caster, target, _statusId, float(_effect.get("chance", 0.0)), combatRules)
				if rng.randf() < _chance:
					# 按持续回合和层数挂状态.
					var _applied: Dictionary = STATUS.Apply(
						target, _statusId, statusBook,
						int(_effect.get("duration", 1)), int(_effect.get("stacks", 1)),
						{"seq": NextStatusSeq()})
					# 实际层数.
					var _stacks := int(_applied.get("stacks", 0))
					# 实际持续回合.
					var _duration := int(_applied.get("duration", 0))
					events.append({
						"type": "status", "targetUid": str(target.get("uid", "")), "status": _statusId,
						"applied": true, "stacks": _stacks, "duration": _duration,
					})
					# 状态战报前缀.
					var _statusTag := "" if logPrefix.is_empty() else "【%s】" % logPrefix
					# 状态效果摘要.
					var _detail := StatusDetail(_statusId, _duration, _stacks)
					LogLine(events, "%s%s 使用「%s」使 %s 获得「%s」%s" % [
						_statusTag, str(caster.get("name", "")), str(skill.get("name", "")),
						str(target.get("name", "")), StatusText(_statusId),
						("（%s）" % _detail) if not _detail.is_empty() else ""])
				# 概率没过就是被抵抗.
				else:
					events.append({
						"type": "status", "targetUid": str(target.get("uid", "")), "status": _statusId,
						"applied": false,
					})
					# 抵抗战报前缀.
					var _resistTag := "" if logPrefix.is_empty() else "【%s】" % logPrefix
					LogLine(events, "%s%s 的「%s」被 %s 抵抗（%s）" % [
						_resistTag, str(caster.get("name", "")), str(skill.get("name", "")),
						str(target.get("name", "")), StatusText(_statusId)])
			_:
				pass


## 附魔触发：按触发时机（攻击 / 受击）释放附魔附加的技能；技能自己决定伤害/吸血/治疗/状态。
func ApplyEnchantTriggers(owner: Dictionary, when: String, foe: Dictionary, events: Array) -> void:
	# 附魔触发配置.
	var _triggers: Variant = owner.get("triggers", [])
	if not (_triggers is Array) or (_triggers as Array).is_empty():
		return
	# 逐个触发项.
	for _raw in (_triggers as Array):
		if finished:
			return
		if not (_raw is Dictionary):
			continue
		# 当前触发项.
		var _trigger: Dictionary = _raw
		if str(_trigger.get("when", "")) != when:
			continue
		# 该时机挂的技能列表.
		var _skillRows: Variant = _trigger.get("skills", [])
		if not (_skillRows is Array):
			continue
		# 记录事件起点, 受击时要补标记.
		var _start := events.size()
		# 逐个技能掷概率.
		for _rawSkill in (_skillRows as Array):
			if finished:
				return
			if not (_rawSkill is Dictionary):
				continue
			# 当前技能行.
			var _skillRow: Dictionary = _rawSkill
			# 触发概率.
			var _skillChance := clampf(float(_skillRow.get("chance", 0.3)), 0.0, 1.0)
			if _skillChance <= 0.0 or rng.randf() >= _skillChance:
				continue
			# 技能定义.
			var _skill: Dictionary = skillBook.get(ConstDefine.IdText(_skillRow.get("skillId", "")), {})
			if _skill.is_empty():
				continue
			# 触发技能等级只认附魔（词条）行，缺省或小于 1 按 1 .
			var _triggerLevel := maxi(1, int(_skillRow["level"])) if _skillRow.has("level") else 1
			_skill = FORMULA.ScaleSkill(_skill, _triggerLevel, combatRules)
			# 默认对当前对手释放.
			var _target := foe
			# 技能目标阵营.
			var _side := str(_skill.get("targetSide", _skill.get("target", "enemy")))
			if _side == "self" or _side == "ally":
				_target = owner
			# 记录附魔事件起点.
			var _effectStart := events.size()
			events.append({
				"type": "enchant",
				"uid": str(owner.get("uid", "")),
				"targetUid": str(_target.get("uid", "")),
				"skillId": str(_skill.get("id", "")),
				"skillName": str(_skill.get("name", "")),
				"when": when,
			})
			# 战报里的时机文字.
			var _whenText := "攻击触发" if when == "attack" else "受击触发"
			LogLine(events, "%s 的附魔（%s）触发「%s」→ %s" % [
				str(owner.get("name", "")), _whenText, str(_skill.get("name", "")),
				str(_target.get("name", ""))])
			ApplySkillEffects(owner, _target, _skill, events, 1.0, false, "附魔")
			# 给本次附魔产生的事件打标记.
			for _index in range(_effectStart + 1, events.size()):
				if events[_index] is Dictionary:
					(events[_index] as Dictionary)["enchant"] = true
		if when == "hit":
			# 受击触发同时算作反击事件.
			for _index in range(_start, events.size()):
				if events[_index] is Dictionary:
					(events[_index] as Dictionary)["counter"] = true


# 按效果生成命中技能 .
func HitSkill(skill: Dictionary, effect: Dictionary, trueDamage: bool, factor: float = 1.0) -> Dictionary:
	# 拷贝技能用于这次命中.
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
	# 反击概率.
	var _chance := float(combatRules.get("counterChance", 0.7))
	if rng.randf() >= _chance:
		return
	# 取反击技能.
	var _counterSkill := CounterSkillFor(defender)
	# 默认反击原攻击者.
	var _target := attacker
	# 反击技能的目标阵营.
	var _side := str(_counterSkill.get("targetSide", _counterSkill.get("target", "enemy")))
	if _side == "self" or _side == "ally":
		_target = defender
	LogLine(events, "%s 反击，使用「%s」→ %s" % [
		str(defender.get("name", "")), str(_counterSkill.get("name", "")),
		str(_target.get("name", ""))])
	# 记录反击事件起点.
	var _start := events.size()
	ApplySkillEffects(defender, _target, _counterSkill, events, 1.0, false, "反击")
	# 给反击事件打上反击标记.
	for _index in range(_start, events.size()):
		if events[_index] is Dictionary:
			(events[_index] as Dictionary)["counter"] = true


# 取反击技能：角色配置了反击技能就用它，否则退回普攻 .
func CounterSkillFor(unit: Dictionary) -> Dictionary:
	# 配置的反击技能 id.
	var _skillId := ConstDefine.IdText(unit.get("counterSkillId", ""))
	if not _skillId.is_empty():
		# 技能定义, 按角色掌握的最高等级放大 .
		var _skill: Dictionary = SkillForCast(unit, _skillId)
		if not _skill.is_empty():
			return _skill
	return BasicAttackFor(unit)


# 取普攻定义 .
func BasicAttackFor(unit: Dictionary) -> Dictionary:
	# 单位技能列表.
	var _rawSkills: Variant = unit.get("skills", [])
	if _rawSkills is Array:
		# 找第一个普攻技能.
		for _entry in _rawSkills:
			if not (_entry is Dictionary):
				continue
			# 技能 id.
			var _skillId := str((_entry as Dictionary).get("id", ""))
			# 技能定义.
			var _skill: Dictionary = skillBook.get(_skillId, {})
			if not _skill.is_empty() and str(_skill.get("category", "")) == "basic":
				return SkillForCast(unit, _skillId)
	return FALLBACK_ATTACK


# 资源是否够付 .
func CanPay(unit: Dictionary, skill: Dictionary) -> bool:
	# 技能消耗列表.
	var _costs: Variant = skill.get("costs", [])
	if not (_costs is Array):
		return true
	# 逐项检查资源够不够.
	for _raw in _costs:
		if not (_raw is Dictionary):
			continue
		# 资源名.
		var _resource := str((_raw as Dictionary).get("resource", ""))
		# 需求数量.
		var _amount := int((_raw as Dictionary).get("amount", 0))
		if _amount <= 0:
			continue
		# 当前可用数量.
		var _current := 0.0
		match _resource:
			"mp":
				_current = float(unit.get("mp", 0.0))
			"hp":
				_current = float(unit.get("hp", 0.0)) - 1.0
			# 其余资源按同名属性读取.
			"rp":
				_current = float(unit.get("rp", 0.0))
			_:
				_current = float(unit.get(_resource, 0.0))
		if _current < float(_amount):
			return false
	return true


# 扣技能消耗 .
func PayCosts(unit: Dictionary, skill: Dictionary, events: Array) -> void:
	# 技能消耗列表.
	var _costs: Variant = skill.get("costs", [])
	if not (_costs is Array):
		return
	# 逐项扣资源.
	for _raw in _costs:
		if not (_raw is Dictionary):
			continue
		# 资源名.
		var _resource := str((_raw as Dictionary).get("resource", ""))
		# 扣除数量.
		var _amount := int((_raw as Dictionary).get("amount", 0))
		if _amount <= 0:
			continue
		# 当前数量.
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
	# 拷贝一份单位数据.
	var _unit: Dictionary = (raw as Dictionary).duplicate(true)
	_unit["side"] = fallbackSide
	# 单位 uid.
	var _uid := str(_unit.get("uid", ""))
	if _uid.is_empty():
		_uid = "%s_%d" % [fallbackSide, Units.size()]
	_unit["uid"] = _uid
	locomotionModels[_uid] = LOCOMOTION_MODEL.FromUnit(_unit)
	_unit["maxHp"] = maxf(1.0, float(_unit.get("maxHp", 1.0)))
	_unit["hp"] = clampf(float(_unit.get("hp", _unit.get("maxHp", 1.0))), 0.0, float(_unit["maxHp"]))
	_unit["maxMp"] = maxf(0.0, float(_unit.get("maxMp", 0.0)))
	# 血蓝资源都夹在上下限内.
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
	_unit["facing"] = -1 if fallbackSide == BattleModelDefine.SIDE_BLUE else 1
	_unit["pos"] = Vector2i(-1, -1)
	Units.append(_unit)
	ByUid[_uid] = _unit
	# 初始冷却表.
	var _cooldowns: Dictionary = {}
	# 单位自带的冷却数据.
	var _rawCooldowns: Variant = _unit.get("cooldowns", {})
	if _rawCooldowns is Dictionary:
		_cooldowns = (_rawCooldowns as Dictionary).duplicate(true)
	cooldownTable[_uid] = _cooldowns


# 双方布阵 .
func PlaceUnits() -> void:
	# 蓝方单位.
	var _blues: Array = []
	# 红方单位.
	var _reds: Array = []
	# 按阵营分堆.
	for _unit in Units:
		if str(_unit.get("side", "")) == BattleModelDefine.SIDE_BLUE:
			_blues.append(_unit)
		else:
			_reds.append(_unit)
	# 屏幕横向由格子坐标 x - y 决定，玩家从右侧向内布阵。
	PlaceSide(_blues, BattleModelDefine.COLS - 2, -1)
	PlaceSide(_reds, 1, 1)


# 一侧布阵 .
func PlaceSide(group: Array, baseX: int, step: int) -> void:
	# 本组人数.
	var _count := group.size()
	# 逐个安排站位.
	for _i in range(_count):
		# 当前单位.
		var _unit: Dictionary = group[_i]
		# 单位占地尺寸.
		var _size := UnitSize(_unit)
		@warning_ignore("integer_division")
		# 让整组纵向居中.
		var _preferredRow := int(BattleModelDefine.ROWS / 2) - int(_size.y / 2.0) - int((_count - 1) / 2.0) + _i
		# 先按偏好行找空位.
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
	# 单位占地尺寸.
	var _size := UnitSize(unit)
	# 单位 uid.
	var _uid := str(unit.get("uid", ""))
	# 从边缘向内一排排试.
	for _distance in range(BattleModelDefine.COLS):
		# 候选列.
		var _x := edgeX + step * _distance
		# 从右侧布阵时，edgeX 表示占地块的最右列。
		if step < 0:
			_x -= _size.x - 1
		if _x < 0 or _x + _size.x > BattleModelDefine.COLS:
			continue
		# 行按离偏好行的远近排序.
		for _row in RowOrder(preferredRow, _size.y):
			# 候选锚点.
			var _anchor := Vector2i(_x, int(_row))
			if CanPlace(_anchor, _size, _uid):
				return _anchor
	return Vector2i(-1, -1)


# 全盘找空位 .
func FindPlaceAny(unit: Dictionary) -> Vector2i:
	# 单位占地尺寸.
	var _size := UnitSize(unit)
	# 单位 uid.
	var _uid := str(unit.get("uid", ""))
	# 逐行扫描.
	for _y in range(BattleModelDefine.ROWS - _size.y + 1):
		# 逐列扫描.
		for _x in range(BattleModelDefine.COLS - _size.x + 1):
			# 候选锚点.
			var _anchor := Vector2i(_x, _y)
			if CanPlace(_anchor, _size, _uid):
				return _anchor
	return Vector2i(-1, -1)


# 行优先顺序 .
func RowOrder(preferred: int, height: int) -> Array:
	# 行号列表.
	var _rows: Array = []
	# 允许的最大起始行.
	var _maxStart := maxi(0, BattleModelDefine.ROWS - height)
	# 收集全部合法起始行.
	for _y in range(_maxStart + 1):
		_rows.append(_y)
	# 夹紧后的目标行.
	var _target := clampi(preferred, 0, _maxStart)
	_rows.sort_custom(func(_a: Variant, _b: Variant) -> bool:
		return absi(int(_a) - _target) < absi(int(_b) - _target)
	)
	return _rows


# 锚点能否放 .
func CanPlace(anchor: Vector2i, size: Vector2i, uid: String) -> bool:
	# 横向逐格.
	for _dx in range(size.x):
		# 纵向逐格.
		for _dy in range(size.y):
			# 当前格.
			var _cell := anchor + Vector2i(_dx, _dy)
			if not InBounds(_cell):
				return false
			if not Occupied.has(_cell):
				continue
			# 格子上原占用的 uid.
			var _otherUid := str(Occupied[_cell])
			if _otherUid == uid:
				continue
			if Alive(ByUid.get(_otherUid, {}) as Dictionary):
				return false
	return true


# 占用格子 .
func Occupy(unit: Dictionary) -> void:
	# 单位 uid.
	var _uid := str(unit.get("uid", ""))
	# 每个占地格记上占用.
	for _cell in UnitCells(unit):
		Occupied[_cell] = _uid


# 释放格子 .
func Release(unit: Dictionary) -> void:
	# 单位 uid.
	var _uid := str(unit.get("uid", ""))
	# 只清自己占用过的格子.
	for _cell in UnitCells(unit):
		if str(Occupied.get(_cell, "")) == _uid:
			Occupied.erase(_cell)


## 单位当前介质的通行查询。战斗只接了地面；水/空/地下没接，active 不是 ground 就不能动。
func MediumFor(unit: Dictionary):
	if LOCOMOTION_MODEL.ActiveMode(ModelFor(unit)) != "ground":
		return null
	if groundMedium == null:
		groundMedium = MEDIUM_GROUND.new()
		# 单位占位还是由 _can_place 管，介质只管地形边界；现在代价都是一格。
		groundMedium.BindSource(
			func(_cell: Vector2i) -> bool: return InBounds(_cell),
			func(_from: Vector2i, _to: Vector2i) -> float: return 1.0)
	return groundMedium


# 取单位移动模型 .
func ModelFor(unit: Dictionary) -> Dictionary:
	# 单位 uid.
	var _uid := str(unit.get("uid", ""))
	if not locomotionModels.has(_uid):
		locomotionModels[_uid] = LOCOMOTION_MODEL.FromUnit(unit)
	return locomotionModels[_uid]


# 单位能否移动 .
func CanUnitMove(unit: Dictionary) -> bool:
	# 当前介质实例.
	var _medium = MediumFor(unit)
	return _medium != null and _medium.Ready()


# 移动范围广搜 .
func Bfs(unit: Dictionary) -> Dictionary:
	# 格子到来源格的映射.
	var _parents: Dictionary = {}
	# 起点站位.
	var _start: Vector2i = unit.get("pos", Vector2i(-1, -1))
	if not InBounds(_start):
		return _parents
	# 最多能走的步数.
	var _maxSteps := int(unit.get("move", 3))
	# 单位占地尺寸.
	var _size := UnitSize(unit)
	# 单位 uid.
	var _uid := str(unit.get("uid", ""))
	# 当前介质实例.
	var _medium = MediumFor(unit)
	_parents[_start] = Vector2i(-1, -1)
	# 广度优先队列.
	var _frontier: Array = [_start]
	# 每格已走步数.
	var _depth: Dictionary = {_start: 0}
	while not _frontier.is_empty():
		# 取出当前格.
		var _cell: Vector2i = _frontier.pop_front()
		# 已走步数.
		var _steps := int(_depth.get(_cell, 0))
		if _steps >= _maxSteps:
			continue
		# 只走四方向.
		for _dir in DIRS:
			# 下一格.
			var _next: Vector2i = _cell + _dir
			if _parents.has(_next) or not InBounds(_next):
				continue
			if not CanPlace(_next, _size, _uid):
				continue
			# 介质不允许也不能走.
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
	# 非负伤害.
	var _damage := maxi(0, amount)
	if _damage > 0 and bool(target.get("defending", false)):
		# 防御：当回合受到的第一次伤害减半（防御姿态在出手时挂上）。
		_damage = int(ceil(float(_damage) * 0.5))
		target["defending"] = false
	if _damage <= 0:
		return 0
	target["hp"] = maxf(0.0, float(target.get("hp", 0.0)) - float(_damage))
	if not sourceUid.is_empty() and sourceUid != str(target.get("uid", "")):
		# 记战功, 自己打自己不算.
		damageDealt[sourceUid] = int(damageDealt.get(sourceUid, 0)) + _damage
		if sourceUid == CurrentUid:
			actionDamage += _damage
	if float(target.get("hp", 0.0)) <= 0.0:
		OnDeath(target, events)
		if not sourceUid.is_empty() and sourceUid != str(target.get("uid", "")):
			# 死亡时反伤给来源.
			var _thorns := FORMULA.Reflect(target, _damage)
			if _thorns > 0:
				# 伤害来源单位.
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
	# 蓝方存活数.
	var _blue := CountAlive(BattleModelDefine.SIDE_BLUE)
	# 红方存活数.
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
		# 结算结果带上胜方回合数和战报.
		"winner": Winner,
		"rounds": maxi(1, Round),
		"reason": reason,
		"log": battleLog.duplicate(),
	}
	events.append({"type": "end", "winner": Winner, "rounds": int(battleResult["rounds"])})
	LogLine(events, "战斗结束：%s" % ("蓝方胜利" if Winner == BattleModelDefine.SIDE_BLUE else ("红方胜利" if Winner == BattleModelDefine.SIDE_RED else "平局")))


# 超时按血量判胜方 .
func TimeoutWinner() -> String:
	# 蓝方血量比例.
	var _blue := SideHpRatio(BattleModelDefine.SIDE_BLUE)
	# 红方血量比例.
	var _red := SideHpRatio(BattleModelDefine.SIDE_RED)
	if is_equal_approx(_blue, _red):
		return "draw"
	return BattleModelDefine.SIDE_BLUE if _blue > _red else BattleModelDefine.SIDE_RED


# 阵营血量比例 .
func SideHpRatio(side: String) -> float:
	# 当前总血量.
	var _current := 0.0
	# 总血量上限.
	var _maximum := 0.0
	# 只统计该阵营.
	for _unit in Units:
		if str(_unit.get("side", "")) != side:
			continue
		_current += maxf(0.0, float(_unit.get("hp", 0.0)))
		_maximum += maxf(1.0, float(_unit.get("maxHp", 1.0)))
	return 0.0 if _maximum <= 0.0 else _current / _maximum


## 全场进度签名（死局兜底用）：存活单位的 uid，血量，坐标拼成串；
## 一整回合完全不变 = 没掉血也没挪窝 = 无进展。
func ProgressSignature() -> String:
	# 签名片段.
	var _parts := PackedStringArray()
	# 只记存活单位.
	for _unit in Units:
		if not Alive(_unit):
			continue
		# 单位坐标.
		var _pos: Vector2i = _unit.get("pos", Vector2i(-1, -1))
		_parts.append("%s:%.1f:%d:%d" % [
			str(_unit.get("uid", "")), float(_unit.get("hp", 0.0)), _pos.x, _pos.y])
	_parts.sort()
	return "|".join(_parts)


# 阵营存活数 .
func CountAlive(side: String) -> int:
	# 存活计数.
	var _count := 0
	# 逐个统计.
	for _unit in Units:
		if str(_unit.get("side", "")) == side and Alive(_unit):
			_count += 1
	return _count


# 阵营活单位 .
func LivingSide(side: String) -> Array:
	# 该阵营活单位.
	var _result: Array = []
	# 逐个筛选.
	for _unit in Units:
		if str(_unit.get("side", "")) == side and Alive(_unit):
			_result.append(_unit)
	return _result


## AI ctx 用：对面还活着的单位里有没有首领（is_boss）。
func SideHasBoss(foes: Array) -> bool:
	# 逐个敌人查首领标记.
	for _foe in foes:
		if _foe is Dictionary and bool((_foe as Dictionary).get("isBoss", false)):
			return true
	return false


## 对面所有存活单位身上的状态 ID 并集（target_has_status 读它）。
func RetreatCell(unit: Dictionary, foes: Array) -> Vector2i:
	# 最近的敌人.
	var _nearest := Nearest(unit, foes)
	if _nearest.is_empty():
		return Vector2i(-1, -1)
	# 离敌人最远的落脚点.
	var _best := Vector2i(-1, -1)
	# 当前最远距离.
	var _bestDist := -INF
	# 在可达格里挑最远的.
	for _cell in ReachableCells(unit):
		# 落点到敌人的距离.
		var _dist := float(DistanceFromAnchor(unit, _cell, _nearest))
		if _dist > _bestDist:
			_bestDist = _dist
			_best = _cell
	return _best


# 对面状态并集 .
func SideStatusIds(foes: Array) -> Array:
	# 状态 id 并集.
	var _out: Array = []
	# 逐个存活敌人取状态.
	for _foe in foes:
		if not (_foe is Dictionary) or not Alive(_foe):
			continue
		# 敌人状态表.
		var _statuses: Dictionary = (_foe as Dictionary).get("statuses", {})
		# 逐个状态 id 去重加入.
		for _key in _statuses.keys():
			# 状态 id 文本.
			var _text := str(_key)
			if not _out.has(_text):
				_out.append(_text)
	return _out


## 对面有没有某类技能：ranged = 非治疗的远程技能；heal = 治疗技能。
func SideHasSkillKind(foes: Array, kind: String) -> bool:
	# 逐个敌人看技能.
	for _foe in foes:
		if not (_foe is Dictionary) or not Alive(_foe):
			continue
		# 逐个技能条目.
		for _entry in (_foe as Dictionary).get("skills", []):
			if not (_entry is Dictionary):
				continue
			# 技能 id.
			var _skillId := ConstDefine.IdText((_entry as Dictionary).get("id", ""))
			# 技能定义.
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
	# a 的占地格.
	var _cellsA := UnitCells(a)
	# b 的占地格.
	var _cellsB := UnitCells(b)
	if _cellsA.is_empty() or _cellsB.is_empty():
		return 999
	# 最近距离.
	var _best := 999
	# a 的每个格.
	for _rawA in _cellsA:
		# a 的格.
		var _cellA: Vector2i = _rawA
		# b 的每个格.
		for _rawB in _cellsB:
			# b 的格.
			var _cellB: Vector2i = _rawB
			_best = mini(_best, Distance(_cellA, _cellB))
	return _best


## 假设单位站在 anchor 时，它的占地到目标占地最近的距离（AI 试探落点用）。
func DistanceFromAnchor(unit: Dictionary, anchor: Vector2i, other: Dictionary) -> int:
	# 试探单位的占地尺寸.
	var _size := UnitSize(unit)
	# 对方占地格.
	var _cells := UnitCells(other)
	if _cells.is_empty():
		return 999
	# 最近距离.
	var _best := 999
	# 横向逐格.
	for _dx in range(_size.x):
		# 纵向逐格.
		for _dy in range(_size.y):
			# 试探站位下的格子.
			var _cell := anchor + Vector2i(_dx, _dy)
			# 对方每个格.
			for _raw in _cells:
				# 对方格.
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
		# 友方和全体判定.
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
	# 技能效果列表.
	var _effects: Variant = skill.get("effects", [])
	if not (_effects is Array):
		return false
	# 逐个找伤害类效果.
	for _raw in _effects:
		if not (_raw is Dictionary):
			continue
		# 效果类型: 原样优先匹配驼峰写法, 全小写写法兜底.
		var _typeRaw := str((_raw as Dictionary).get("type", "")).strip_edges()
		var _type := _typeRaw if _typeRaw in ["trueDamage"] else _typeRaw.to_lower()
		if _type in ["damage", "trueDamage", "truedamage"]:
			return true
	return false


# 技能是否有治疗 .
func SkillHasHeal(skill: Dictionary) -> bool:
	# 技能效果列表.
	var _effects: Variant = skill.get("effects", [])
	if not (_effects is Array):
		return false
	# 逐个找治疗类效果.
	for _raw in _effects:
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")).to_lower() == "heal":
			return true
	return false


## 估算伤害收益；打到己方算负收益，全体技能会把误伤算进去。
func DamageScore(caster: Dictionary, skill: Dictionary, targets: Array) -> float:
	# 收益总分.
	var _score := 0.0
	# 施法者阵营.
	var _casterSide := str(caster.get("side", ""))
	# 逐个命中目标估收益.
	for _target in targets:
		# 粗略估算单次伤害.
		var _estimate := float(caster.get("atk", 10.0)) * float(skill.get("power", 1.0)) + float(skill.get("flat", 0.0))
		# 是否打到自己人.
		var _friendly := str(_target.get("side", "")) == _casterSide
		if _friendly:
			_score -= _estimate
			if float(_target.get("hp", 0.0)) <= _estimate:
				_score -= 500.0
		# 打到敌人算正收益, 能打死再加成.
		else:
			_score += _estimate
			if float(_target.get("hp", 0.0)) <= _estimate:
				_score += 500.0
	return _score


# 最佳就地技能 .
func BestSkillPlan(unit: Dictionary, skills: Array) -> Dictionary:
	# 最优方案.
	var _best: Dictionary = {}
	# 最优得分.
	var _bestScore := -INF
	# 同分时取的残血比例.
	var _bestWeak := INF
	# 逐个伤害技能评分.
	for _skill in skills:
		if not SkillHasDamage(_skill):
			continue
		# 每个施法方案评分.
		for _option in CastOptions(unit, _skill):
			# 命中列表.
			var _hits: Array = _option.get("hits", [])
			# 伤害收益.
			var _score := DamageScore(unit, _skill, _hits)
			# 命中目标里最残的血量比例.
			var _weak := WeakestHpRatio(_hits)
			if _score < _bestScore - 0.01:
				continue
			# 同分时优先打残血，保持集火，避免在满血单位之间平摊伤害。
			if absf(_score - _bestScore) <= 0.01 and _weak >= _bestWeak:
				continue
			_bestScore = _score
			_bestWeak = _weak
			_best = {
				# 记下就地施法方案.
				"action": "skill",
				"skillId": str(_skill.get("tag", _skill.get("id", ""))),
				"targetUid": str(_option.get("uid", "")),
				"targetCell": _option.get("cell", Vector2i(-1, -1)),
			}
	return _best


# 目标中最残血比例 .
func WeakestHpRatio(targets: Array) -> float:
	# 最低血量比例.
	var _result := INF
	# 逐个目标算比例取最小.
	for _target in targets:
		# 当前目标血量比例.
		var _ratio := float(_target.get("hp", 0.0)) / maxf(1.0, float(_target.get("maxHp", 1.0)))
		_result = minf(_result, _ratio)
	return _result


## 治疗收益只算己方；全体技能治到敌方算负收益。
func HealScore(caster: Dictionary, targets: Array) -> float:
	# 治疗收益总分.
	var _score := 0.0
	# 施法者阵营.
	var _casterSide := str(caster.get("side", ""))
	# 逐个命中目标估收益.
	for _target in targets:
		# 该目标已损失的血量.
		var _missing := maxf(0.0, float(_target.get("maxHp", 1.0)) - float(_target.get("hp", 0.0)))
		_score += _missing if str(_target.get("side", "")) == _casterSide else -_missing
	return _score


# 生成全 1 数组 .
func Ones(count: int) -> Array:
	# 全 1 系数数组.
	var _result: Array = []
	_result.resize(maxi(0, count))
	_result.fill(1.0)
	return _result


# 最低血单位 .
func LowestHp(group: Array) -> Dictionary:
	# 血量最低的单位.
	var _result: Dictionary = {}
	# 当前最低血量.
	var _lowest := INF
	# 逐个比较血量.
	for _unit in group:
		# 当前单位血量.
		var _hp := float(_unit.get("hp", 0.0))
		if _hp < _lowest:
			_lowest = _hp
			_result = _unit
	return _result


# 最近单位 .
func Nearest(unit: Dictionary, group: Array) -> Dictionary:
	# 最近的单位.
	var _result: Dictionary = {}
	# 当前最近距离.
	var _best := 999
	# 逐个算占地距离.
	for _other in group:
		# 两单位距离.
		var _d := UnitDistance(unit, _other)
		if _d < _best:
			_best = _d
			_result = _other
	return _result


# 状态显示名 .
func StatusText(statusId: String) -> String:
	# 状态定义.
	var _def: Dictionary = STATUS.StatusDef(statusBook, statusId)
	return str(_def.get("name", statusId))


# 状态效果摘要：描述 + 速度/持续伤害 + 回合/层数，战报里让效果可读 .
func StatusDetail(statusId: String, duration: int, stacks: int) -> String:
	# 状态定义.
	var _def: Dictionary = STATUS.StatusDef(statusBook, statusId)
	# 摘要片段.
	var _parts: Array = []
	# 状态描述文字.
	var _desc := str(_def.get("desc", "")).strip_edges()
	if not _desc.is_empty():
		_parts.append(_desc)
	# 减速比例.
	var _speedDown := float(_def.get("speedDown", 0.0))
	if _speedDown > 0.0:
		_parts.append("速度 -%d%%" % int(round(_speedDown * 100.0)))
	# 每回合掉血比例.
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
