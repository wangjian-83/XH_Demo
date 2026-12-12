class_name BattleViewLogic
extends RefCounted

# 战斗视图纯计算: 技能文案, 行动条顺序, 棋子血条与状态布局 .
# 只做算术与字符串拼装, 不建节点不读全局 .


# 技能形状中文名 .
static func ShapeName(shape: String) -> String:
	match shape:
		"point":
			return "单体"
		"row":
			return "横排"
		"column":
			return "竖列"
		"cross":
			return "十字"
		"diagCross":
			return "斜十字"
		"diamond":
			return "菱形"
		"circle":
			return "圆形"
		"rect":
			return "方形"
		"chain":
			return "连锁"
		"all":
			return "全体"
		"random":
			return "随机"
		_:
			return shape


# 形状名加作用半径 .
static func ShapeTextWithAoe(shape: String, aoe: int) -> String:
	var _text := ShapeName(shape)
	if aoe > 0:
		_text += "(%d格)" % aoe
	return _text


# 技能伤害一句话 .
static func SkillDamageText(skill: Dictionary) -> String:
	var _effects: Variant = skill.get("effects", [])
	if _effects is Array:
		for _raw in _effects:
			if not (_raw is Dictionary):
				continue
			var _effect: Dictionary = _raw
			var _kind := str(_effect.get("type", "")).to_lower()
			var _ratio := float(_effect.get("ratio", skill.get("power", 1.0)))
			var _flat := int(_effect.get("flat", 0))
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
	var _parts: Array = []
	if costs is Array:
		for _raw in costs:
			if not (_raw is Dictionary):
				continue
			var _resource := str((_raw as Dictionary).get("resource", ""))
			var _amount := int((_raw as Dictionary).get("amount", 0))
			if _amount <= 0:
				continue
			match _resource:
				"mp":
					_parts.append("MP%d" % _amount)
				"hp":
					_parts.append("生命%d" % _amount)
				"rp":
					_parts.append("怒气%d" % _amount)
				_:
					_parts.append("%s%d" % [_resource, _amount])
	if cooldown > 0:
		_parts.append("冷却%d" % cooldown)
	return "无消耗" if _parts.is_empty() else "/".join(_parts)


# 格子数组转查表字典 .
static func CellsToDict(cells: Array) -> Dictionary:
	var _result: Dictionary = {}
	for _cell in cells:
		_result[_cell] = true
	return _result


# 行动条条目, 跳过空或死亡单位 .
static func TurnBarEntries(state: Dictionary) -> Array:
	var _byUid: Dictionary = {}
	for _unit in state.get("units", []):
		_byUid[str(_unit.get("uid", ""))] = _unit
	var _current := str(state.get("CurrentUid", ""))
	var _entries: Array = []
	for _rawUid in state.get("order", []):
		var _uid := str(_rawUid)
		var _unit: Dictionary = _byUid.get(_uid, {})
		if _unit.is_empty() or float(_unit.get("hp", 0.0)) <= 0.0:
			continue
		_entries.append({
			"uid": _uid,
			"name": str(_unit.get("name", "")),
			"side": str(_unit.get("side", "")),
			"is_current": _uid == _current,
			"HasActed": bool(_unit.get("HasActed", false)),
		})
	return _entries


# 状态方块描述文字 .
static func BuffDetailText(statusNameText: String, desc: String, stacks: int, duration: int) -> String:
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
	var _artScale := artBase * clampf(float(footprint.x + footprint.y) * 0.5, 1.0, 3.0)
	var _barWidth := maxf(tokenSize.x - 16.0, 54.0 * _artScale)
	var _spritePos := Vector2(6, 18)
	var _spriteSize := Vector2(tokenSize.x - 12, 72)
	var _artPivot := _spriteSize * 0.5
	var _outlinePos := _spritePos + Vector2(0, _spriteSize.y * 0.5 * (1.0 - _artScale))
	return {
		"ARTSCALE": _artScale,
		"barWidth": _barWidth,
		"bandPos": Vector2((tokenSize.x - _barWidth) * 0.5, tokenSize.y - 8),
		"bandSize": Vector2(_barWidth, 3),
		"spritePos": _spritePos,
		"spriteSize": _spriteSize,
		"spriteScale": Vector2(_artScale, _artScale),
		"spritePivot": Vector2(_spriteSize.x * 0.5, _spriteSize.y),
		"artPivot": _artPivot,
		"outlinePos": _outlinePos,
		"OUTLINESCALE": Vector2(_artScale, _artScale) * outlineScale,
		"AURASCALE": Vector2(_artScale, _artScale) * auraScale,
		"namePos": Vector2(-10, 90.0 - 72.0 * _artScale - 32.0),
		"nameSize": Vector2(tokenSize.x + 20, 20),
		"hpBackPos": Vector2((tokenSize.x - _barWidth) * 0.5, tokenSize.y - 18),
		"hpBackSize": Vector2(_barWidth, 8),
		"hpFillPos": Vector2(1, 1),
		"HpFillSize": Vector2(_barWidth - 2.0, 6),
	}


# 血条比例 .
static func HpRatio(unit: Dictionary) -> float:
	var _maxHp := maxf(1.0, float(unit.get("maxHp", 1.0)))
	var _hp := clampf(float(unit.get("hp", 0.0)), 0.0, _maxHp)
	return _hp / _maxHp


# 血条填充块尺寸 .
static func HpFillSize(barWidth: float, ratio: float) -> Vector2:
	return Vector2((barWidth - 2.0) * ratio, 6)


# 状态视觉汇总, 底色取最新, 动效按位叠加 .
static func ResolveStatusVisuals(entries: Array, bodyModes: Dictionary, fxBits: Dictionary) -> Dictionary:
	var _bodyMode := 0
	var _bodyTint := Color.WHITE
	var _bestSeq := -1
	var _fxMask := 0
	for _entry in entries:
		var _row: Dictionary = _entry
		var _visualBody := str(_row.get("visualBody", ""))
		if not _visualBody.is_empty() and bodyModes.has(_visualBody):
			var _seq := int(_row.get("seq", 0))
			if _seq > _bestSeq:
				_bestSeq = _seq
				_bodyMode = int(bodyModes[_visualBody])
				_bodyTint = Color.from_string(str(_row.get("visualTint", "")), Color.WHITE)
		var _fxList: Variant = _row.get("visualFx", [])
		if _fxList is Array:
			for _rawFx in _fxList:
				_fxMask |= int(fxBits.get(str(_rawFx), 0))
	return {"bodyMode": _bodyMode, "bodyTint": _bodyTint, "fxMask": _fxMask}


# 每个棋子自己的动画相位 .
static func StatusPhase(uid: String) -> float:
	return float(absi(hash(uid)) % 97) * 0.43


# 存活人数 .
static func AliveCount(units: Array, side: String) -> int:
	var _alive := 0
	for _unit in units:
		if str(_unit.get("side", "")) == side and float(_unit.get("hp", 0.0)) > 0.0:
			_alive += 1
	return _alive


# 占地框用可移动绿还是行动金 .
static func IsMoveFrame(phase: String, side: String, hasMoved: bool) -> bool:
	return phase == "move" and side == "blue" and not hasMoved
