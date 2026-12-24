extends RefCounted

# 左值解析：条件里“拿什么去比”。只按 id 认左值，不认识算子；
# 每个左值返回 {ok, value}——ok=false 表示这个值在当前上下文里不存在，
# 上层比较一律判不成立（距离缺席，时钟缺席都不当 0 用）。

# 左值表：id → 需要哪种键（空 = 不需要）。界面按这张表生成“左值”下拉。
const NEEDS_KEY := {
	"bb": "bbKey",
	"item": "item",
	"quest": "quest",
	"status": "status",
	"targetStatus": "status",
	"skill": "skill",
}


# 按 id 读取左值 .
static func Read(left: String, key: String, actor: Dictionary, ctx: Dictionary) -> Dictionary:
	# 去掉键名首尾空白, 后续各分支复用
	var _theKey := key.strip_edges()
	match left:
		"bb":
			# 黑板左值, 键为空或黑板没有该键时返回不存在
			var _board := AILogic.BlackboardOf(ctx)
			if _theKey.is_empty() or not _board.has(_theKey):
				return {"ok": false, "value": null}
			return {"ok": true, "value": _board[_theKey]}
		"stateTime":
			return {"ok": true, "value": AILogic.Num(ctx.get("stateTime", 0.0), 0.0)}
		"enemyCount":
			return {"ok": true, "value": AILogic.LivingEnemies(ctx).size()}
		# 回合数与血量比例直接读值, 友方最低血则遍历存活友方
		"round":
			return {"ok": true, "value": int(AILogic.Num(ctx.get("round", 1), 1.0))}
		"hpRatio":
			return {"ok": true, "value": AILogic.HpRatio(actor)}
		"allyMinHp":
			# 友方最低血比例初值为满血 1.0
			var _best := 1.0
			# 遍历存活友方, 取最低血量比例
			for _unit in AILogic.LivingAllies(actor, ctx):
				_best = minf(_best, AILogic.HpRatio(_unit))
			return {"ok": true, "value": _best}
		"mpRatio":
			return {"ok": true, "value": AILogic.MpRatio(ctx)}
		"gold":
			return {"ok": true, "value": AILogic.Num(ctx.get("gold", 0), 0.0)}
		"hour":
			# 取小时值, NAN 视为不存在
			var _hour := AILogic.CtxHour(ctx)
			return {"ok": not is_nan(_hour), "value": _hour}
		"dayRoll":
			# 取当天固定随机数, 缺失或非数字视为不存在, 免得缺席时被当成 0 误满足小于
			var _roll: Variant = ctx.get("dayRoll", null)
			if _roll is int or _roll is float:
				return {"ok": true, "value": float(_roll)}
			return {"ok": false, "value": null}
		"statusCount":
			return {"ok": true, "value": int(AILogic.Num(ctx.get("statusCount", 0), 0.0))}
		"item":
			# 取道具数量表, 不是字典或键为空时返回不存在
			var _items: Variant = ctx.get("items", null)
			if _theKey.is_empty() or not (_items is Dictionary):
				return {"ok": false, "value": null}
			return {"ok": true, "value": int(AILogic.Num((_items as Dictionary).get(_theKey, 0), 0.0))}
		"quest":
			# 取任务状态表, 不是字典或没有该任务时返回不存在
			var _quests: Variant = ctx.get("quests", null)
			if _theKey.is_empty() or not (_quests is Dictionary) or not (_quests as Dictionary).has(_theKey):
				return {"ok": false, "value": null}
			return {"ok": true, "value": int(AILogic.Num((_quests as Dictionary)[_theKey], -1.0))}
		# 名单型左值交给 ListHas, 未匹配的 left 返回不存在
		"status":
			return ListHas(ctx, "statusIds", _theKey)
		"targetStatus":
			return ListHas(ctx, "targetStatusIds", _theKey)
		"skill":
			return ListHas(ctx, "readySkills", _theKey)
	return {"ok": false, "value": null}


# 名单型左值（自身状态 / 目标状态 / 技能）：ok 就表示“名单里有这个”，
# 这样「存在」直接看 ok，不会把“名单存在但里面没有它”错判成成立。
static func ListHas(ctx: Dictionary, field: String, key: String) -> Dictionary:
	if key.is_empty():
		return {"ok": false, "value": null}
	# 取 ctx 中的名单字段, 不是数组返回不成立
	var _raw: Variant = ctx.get(field, [])
	if not (_raw is Array):
		return {"ok": false, "value": false}
	# 名单命中与否同时作为 ok 和 value 返回
	var _hit := (_raw as Array).has(key)
	return {"ok": _hit, "value": _hit}


# 相等比较：两边都是数字就按数字比，否则按文本比（黑板的文本变量，状态名都走这条）。
static func Same(a: Variant, b: Variant) -> bool:
	if IsNum(a) and IsNum(b):
		return is_equal_approx(float(a), float(b))
	if IsNum(a) and str(b).is_valid_float():
		return is_equal_approx(float(a), str(b).to_float())
	if IsNum(b) and str(a).is_valid_float():
		return is_equal_approx(float(b), str(a).to_float())
	return str(a) == str(b)


# 判断是否数字 .
static func IsNum(value: Variant) -> bool:
	return value is int or value is float
