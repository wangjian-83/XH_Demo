class_name BattleViewLogic
extends RefCounted

# 战斗视图纯计算: 技能文案, 行动条顺序, 棋子血条与状态布局 .
# 只做算术与字符串拼装, 不建节点不读全局 .


const ALLY_NAME_COLOR := Color("9fe0b0")
const ENEMY_NAME_COLOR := Color("ff8178")
const ALLY_ACCENT_COLOR := Color("6cc38d")
const ENEMY_ACCENT_COLOR := Color("d86a5c")

# 战斗内部仍使用 blue / red 区分阵营。
static func SideNameColor(side: String) -> Color:
	return ALLY_NAME_COLOR if side == "blue" else ENEMY_NAME_COLOR

static func SideAccentColor(side: String) -> Color:
	return ALLY_ACCENT_COLOR if side == "blue" else ENEMY_ACCENT_COLOR


# 技能形状中文名 .
static func ShapeName(shape: String) -> String:
	match shape:
		"point":
			return "单体"
		"row":
			return "横排"
		"column":
			return "竖列"
		# 十字, 斜十字, 菱形与圆形 .
		"cross":
			return "十字"
		"diagCross":
			return "斜十字"
		"diamond":
			return "菱形"
		"circle":
			return "圆形"
		# 方形, 连锁与全体 .
		"rect":
			return "方形"
		"chain":
			return "连锁"
		"all":
			return "全体"
		# 随机与未知形状兜底 .
		"random":
			return "随机"
		_:
			return shape


# 形状名加作用半径 .
static func ShapeTextWithAoe(shape: String, aoe: int) -> String:
	# 形状中文名 .
	var _text := ShapeName(shape)
	if aoe > 0:
		_text += "(%d格)" % aoe
	return _text


# 技能伤害一句话 .
static func SkillDamageText(skill: Dictionary) -> String:
	# 技能效果列表 .
	var _effects: Variant = skill.get("effects", [])
	if _effects is Array:
		# 取第一条能识别的效果 .
		for _raw in _effects:
			if not (_raw is Dictionary):
				continue
			# 单条效果 .
			var _effect: Dictionary = _raw
			# 效果类型: 原样优先匹配驼峰写法, 全小写写法兜底 .
			var _kindRaw := str(_effect.get("type", "")).strip_edges()
			var _kind := _kindRaw if _kindRaw in ["trueDamage"] else _kindRaw.to_lower()
			# 倍率, 缺省用技能威力 .
			var _ratio := float(_effect.get("ratio", skill.get("power", 1.0)))
			# 固定加值 .
			var _flat := roundi(float(_effect.get("flat", 0)))
			match _kind:
				"damage":
					return "%.2f×攻+%d" % [_ratio, _flat]
				"trueDamage", "truedamage":
					return "真伤%.2f×攻+%d" % [_ratio, _flat]
				"heal":
					return "治疗%.2f×攻+%d" % [_ratio, _flat]
	return "无直接伤害"


# 技能消耗与冷却文字 .
static func SkillCostText(costs: Variant, cooldown: int) -> String:
	# 收集消耗文本片段 .
	var _parts: Array = []
	if costs is Array:
		# 逐项消耗 .
		for _raw in costs:
			if not (_raw is Dictionary):
				continue
			# 资源名 .
			var _resource := str((_raw as Dictionary).get("resource", ""))
			# 消耗数量 .
			var _amount := int((_raw as Dictionary).get("amount", 0))
			if _amount <= 0:
				continue
			# 资源名转中文 .
			match _resource:
				"mp":
					_parts.append("MP%d" % _amount)
				"hp":
					_parts.append("生命%d" % _amount)
				"rp":
					_parts.append("怒气%d" % _amount)
				_:
					_parts.append("%s%d" % [_resource, _amount])
	# 冷却回合 .
	if cooldown > 0:
		_parts.append("冷却%d" % cooldown)
	return "无消耗" if _parts.is_empty() else "/".join(_parts)


# 格子数组转查表字典 .
static func CellsToDict(cells: Array) -> Dictionary:
	# 结果查表字典 .
	var _result: Dictionary = {}
	# 逐格写入 .
	for _cell in cells:
		_result[_cell] = true
	return _result


# 行动条条目, 跳过空或死亡单位 .
static func TurnBarEntries(state: Dictionary) -> Array:
	# uid 到单位的索引 .
	var _byUid: Dictionary = {}
	# 建索引 .
	for _unit in state.get("units", []):
		_byUid[str(_unit.get("uid", ""))] = _unit
	# 当前行动单位 uid .
	var _current := str(state.get("currentUid", ""))
	# 行动条条目 .
	var _entries: Array = []
	# 按行动顺序展开 .
	for _rawUid in state.get("order", []):
		# 单位 uid .
		var _uid := str(_rawUid)
		# 取单位数据 .
		var _unit: Dictionary = _byUid.get(_uid, {})
		if _unit.is_empty() or float(_unit.get("hp", 0.0)) <= 0.0:
			continue
		# 写入行动条条目 .
		_entries.append({
			"uid": _uid,
			"name": str(_unit.get("name", "")),
			"side": str(_unit.get("side", "")),
			"isCurrent": _uid == _current,
			"hasActed": bool(_unit.get("hasActed", false)),
		})
	return _entries


# 状态方块描述文字 .
static func BuffDetailText(statusNameText: String, desc: String, stacks: int, duration: int) -> String:
	# 第一行是名称加描述 .
	var _detail := "%s：%s" % [statusNameText, desc]
	if stacks > 1:
		_detail += "\n层数 ×%d" % stacks
	if duration > 0:
		_detail += "\n剩余 %d 回合" % duration
	return _detail


# 状态方块第二行, 层数优先再剩余回合 .
static func BuffCountText(stacks: int, duration: int) -> String:
	if stacks > 1:
		return "×%d" % stacks
	if duration > 0:
		return "%d 回合" % duration
	return ""


# 面板状态行 .
static func StatusLineText(parts: Array) -> String:
	return "状态：" + ("无" if parts.is_empty() else "  ".join(parts))


# 棋子描边颜色 .
static func OutlineColor(mode: String) -> Color:
	if mode == "red":
		return Color(1.0, 0.22, 0.18, 1.0)
	if mode == "gold":
		return Color("e8c77a")
	return Color(1, 1, 1, 1)


# 棋子立绘与血条布局数值 .
static func TokenLayout(footprint: Vector2i, tokenSize: Vector2, artBase: float,
		outlineScale: float, auraScale: float) -> Dictionary:
	# 立绘缩放随占地格数放大, 限制在 1 到 3 倍 .
	var _artScale := artBase * clampf(float(footprint.x + footprint.y) * 0.5, 1.0, 3.0)
	# 血条宽至少随放大立绘同步 .
	var _barWidth := maxf(tokenSize.x - 16.0, 54.0 * _artScale)
	# 立绘左上位置 .
	var _spritePos := Vector2(6, 18)
	# 立绘绘制区域 .
	var _spriteSize := Vector2(tokenSize.x - 12, 72)
	# 立绘中心轴心 .
	var _artPivot := _spriteSize * 0.5
	# 描边位置贴合缩放后的立绘 .
	var _outlinePos := _spritePos + Vector2(0, _spriteSize.y * 0.5 * (1.0 - _artScale))
	return {
		"artScale": _artScale,
		"barWidth": _barWidth,
		# 色条与立绘摆放 .
		"bandPos": Vector2((tokenSize.x - _barWidth) * 0.5, tokenSize.y - 8),
		"bandSize": Vector2(_barWidth, 3),
		"spritePos": _spritePos,
		"spriteSize": _spriteSize,
		"spriteScale": Vector2(_artScale, _artScale),
		"spritePivot": Vector2(_spriteSize.x * 0.5, _spriteSize.y),
		# 轴心, 描边, 光环缩放与名字位置 .
		"artPivot": _artPivot,
		"outlinePos": _outlinePos,
		"outlineScale": Vector2(_artScale, _artScale) * outlineScale,
		"auraScale": Vector2(_artScale, _artScale) * auraScale,
		"namePos": Vector2(-10, 90.0 - 72.0 * _artScale - 32.0),
		"nameSize": Vector2(tokenSize.x + 20, 20),
		# 血条底与填充位置 .
		"hpBackPos": Vector2((tokenSize.x - _barWidth) * 0.5, tokenSize.y - 18),
		"hpBackSize": Vector2(_barWidth, 8),
		"hpFillPos": Vector2(1, 1),
		"hpFillSize": Vector2(_barWidth - 2.0, 6),
	}


# 血条比例 .
static func HpRatio(unit: Dictionary) -> float:
	# 最大生命, 至少为 1 .
	var _maxHp := maxf(1.0, float(unit.get("maxHp", 1.0)))
	# 当前生命夹在 0 到最大值之间 .
	var _hp := clampf(float(unit.get("hp", 0.0)), 0.0, _maxHp)
	return _hp / _maxHp


# 血条填充块尺寸 .
static func HpFillSize(barWidth: float, ratio: float) -> Vector2:
	return Vector2((barWidth - 2.0) * ratio, 6)


# 状态视觉汇总, 底色取最新, 动效按位叠加 .
static func ResolveStatusVisuals(entries: Array, bodyModes: Dictionary, fxBits: Dictionary) -> Dictionary:
	# 底色档位 .
	var _bodyMode := 0
	# 底色染色 .
	var _bodyTint := Color.WHITE
	# 最新状态的序号 .
	var _bestSeq := -1
	# 动效位掩码 .
	var _fxMask := 0
	# 逐个状态条目汇总 .
	for _entry in entries:
		# 当前条目 .
		var _row: Dictionary = _entry
		# 身体底色名 .
		var _visualBody := str(_row.get("visualBody", ""))
		if not _visualBody.is_empty() and bodyModes.has(_visualBody):
			# 施加序号, 越大越新 .
			var _seq := int(_row.get("seq", 0))
			if _seq > _bestSeq:
				_bestSeq = _seq
				_bodyMode = int(bodyModes[_visualBody])
				_bodyTint = Color.from_string(str(_row.get("visualTint", "")), Color.WHITE)
		# 动效名列表 .
		var _fxList: Variant = _row.get("visualFx", [])
		if _fxList is Array:
			# 逐个动效按位或进掩码 .
			for _rawFx in _fxList:
				_fxMask |= int(fxBits.get(str(_rawFx), 0))
	return {"bodyMode": _bodyMode, "bodyTint": _bodyTint, "fxMask": _fxMask}


# 每个棋子自己的动画相位 .
static func StatusPhase(uid: String) -> float:
	return float(absi(hash(uid)) % 97) * 0.43


# 存活人数 .
static func AliveCount(units: Array, side: String) -> int:
	# 存活计数 .
	var _alive := 0
	# 同阵营且生命大于 0 才算 .
	for _unit in units:
		if str(_unit.get("side", "")) == side and float(_unit.get("hp", 0.0)) > 0.0:
			_alive += 1
	return _alive


# 占地框用可移动绿还是行动金 .
static func IsMoveFrame(phase: String, side: String, hasMoved: bool) -> bool:
	return phase == "move" and side == "blue" and not hasMoved
