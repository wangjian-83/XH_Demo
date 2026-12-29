extends RefCounted

# 生产执行器父类：校验 → 扣材料 → 结算产出。子类只覆盖 Settle()（产出落点）。
# 耗时由调用方（制作面板）负责，执行本身是即时的。

const CRAFT_RULES := preload("res://Assets/Scripts/Craft/CraftRules.gd")


# verdict：消息模式下的判定结果 {success, chance}；给了就不再自己掷点（读条结束由 CraftService 判定并广播）。
# TODO: 中期升级为意图事务 CraftAsync，把扣料→判定→发货收口到权威单事务。
func Run(data, recipe: Dictionary, capabilities: Array = [], context: Dictionary = {},
		verdict: Dictionary = {}) -> Dictionary:
	# 合成门：空格由玩家填（context.synthPicks），成功率按这些空格里的物品品质算。
	var _picks: Array = context.get("synthPicks", []) if context.get("synthPicks") is Array else []
	# 配方校验结果 .
	var _check := CRAFT_RULES.Check(data, recipe, capabilities, _picks)
	if not bool(_check.get("ok", false)):
		# 合成盒投放时物品已提前收走（preRemoved）：校验没过要把投入物原样退回，不能吞料。
		if bool(context.get("preRemoved", false)) and CRAFT_RULES.IsComponentRecipe(recipe):
			# 生成退回用的消耗记录 .
			var _held: Variant = PicksAsConsumed(_picks)
			if _held != null:
				await CollectBack(data, _held)
		return _check
	# 本次成功率 .
	var _chance := float(verdict.get("chance", SuccessChance(data, recipe, _picks)))
	# 合成盒面板在投放时就把物品收进盒子了（preRemoved），这里不再重复扣料。
	var _preRemoved := bool(context.get("preRemoved", false)) and CRAFT_RULES.IsComponentRecipe(recipe)
	# 本次扣料记录 .
	var _consumed: Variant = PicksAsConsumed(_picks) if _preRemoved else await Consume(data, recipe, _picks)
	if _consumed == null:
		return {"ok": false, "error": "materialShort", "message": "材料不足"}
	# 本次是否成功 .
	var _success: bool = bool(verdict["success"]) if verdict.has("success") else Roll(_chance)
	if not _success:
		if IsSynthCube(recipe):
			# 失败损失件数 .
			var _lost := await ApplyFailPenalty(data, recipe, _consumed)
			return {"ok": false, "error": "craftFailed", "message": "合成失败", "lost": _lost}
		await Refund(data, recipe, _consumed, float(recipe.get("refundRatio", 1.0)))
		return {"ok": false, "error": "craftFailed", "message": "制作失败"}
	# 产出结算结果 .
	var _result: Dictionary = await Settle(data, recipe, context)
	if bool(_result.get("ok", false)):
		return _result
	# 落点配置/背包问题不是玩家的锅：合成盒配方全额退回，不套失败惩罚。
	await Refund(data, recipe, _consumed, 1.0 if IsSynthCube(recipe) else float(recipe.get("refundRatio", 1.0)))
	return _result


# 扣料钩子：普通配方扣物品；附魔子类改成扣货币。失败返回 null。
func Consume(data, recipe: Dictionary, picks: Array = []) -> Variant:
	return await ConsumeMaterials(data, recipe, picks)


# 失败回退钩子 .
func Refund(data, recipe: Dictionary, consumed: Array, ratio: float) -> void:
	await RefundMaterials(data, recipe, consumed, ratio)


# 合成门走“空格积分 vs 阈值”的动态成功率；其余门仍旧固定 successChance。
func SuccessChance(data, recipe: Dictionary, picks: Array = []) -> float:
	if str(recipe.get("door", "")) == "synth":
		return CRAFT_RULES.SynthSuccessChance(data, recipe, picks)
	return clampf(float(recipe.get("successChance", 1.0)), 0.0, 1.0)


# 按概率掷成功 .
func Roll(chance: float) -> bool:
	if chance >= 1.0:
		return true
	if chance <= 0.0:
		return false
	return randf() <= chance


# 返回实际扣掉的材料，失败时按这份记录退还；失败返回 null。
# 类型空格按玩家填的 uid 精确扣；独特物品会把整份实例快照记进 consumed，失败时原样退回。
func ConsumeMaterials(data, recipe: Dictionary, picks: Array = []) -> Variant:
	if CRAFT_RULES.IsComponentRecipe(recipe):
		return await ConsumeSlotPicks(data, recipe, picks)
	# 已扣材料记录 .
	var _consumed: Array = []
	# 逐项扣配方材料 .
	for _entry in CRAFT_RULES.MaterialEntries(recipe):
		# 材料物品 id .
		var _itemId := str(_entry.get("id", ""))
		# 材料数量 .
		var _qty := int(_entry.get("qty", 0))
		if not data.TakeItem(_itemId, _qty):
			# 回滚已扣材料 .
			for _done in _consumed:
				await data.AddItemAsync(str(_done.get("id", "")), int(_done.get("qty", 0)), -1, data.NextRequestId("craftRollback"))
			return null
		_consumed.append({"id": _itemId, "qty": _qty})
	return _consumed


# 合成盒投放的精确扣料：背包格子按 uid 扣（同一堆叠可放多件，扣多件）；
# 未穿戴的装备实例从养成库里吞掉。
func ConsumeSlotPicks(data, _recipe: Dictionary, picks: Array) -> Variant:
	if picks.is_empty():
		return null
	# 已扣投入记录 .
	var _consumed: Array = []
	# 逐个处理投放物 .
	for _rawPick in picks:
		# 当前投放物字典 .
		var _pick: Dictionary = _rawPick if _rawPick is Dictionary else {}
		# 投放物 uid .
		var _uid := str(_pick.get("uid", ""))
		if _uid.is_empty():
			await CollectBack(data, _consumed)
			return null
		if str(_pick.get("kind", "stack")) == "instance":
			if not MetaMgr.IsLive():
				await CollectBack(data, _consumed)
				return null
			# 装备实例 .
			var _instance: Dictionary = MetaMgr.Instance.EquipmentInstance(_uid)
			if _instance.is_empty() or not str(MetaMgr.Instance.EquipmentOwner(_uid)).is_empty():
				await CollectBack(data, _consumed)
				return null
			# 装备实例快照 .
			var _snapshot: Dictionary = _instance.duplicate(true)
			if not MetaMgr.Instance.ConsumeEquipmentInstance(_uid):
				await CollectBack(data, _consumed)
				return null
			_consumed.append({"id": str(_snapshot.get("defId", "")), "qty": 1, "instance": _snapshot})
			continue
		# 背包堆叠 .
		var _stack: Dictionary = data.StackByUid(_uid)
		if _stack.is_empty():
			await CollectBack(data, _consumed)
			return null
		# 扣料记录条目 .
		var _entry := {"id": str(_stack.get("defId", "")), "qty": 1}
		if _stack.get("equip") is Dictionary and not (_stack.get("equip") as Dictionary).is_empty():
			_entry["equip"] = (_stack.get("equip") as Dictionary).duplicate(true)
		var _removeRes: Dictionary = await data.RemoveUidAsync(str(_uid), 1, data.NextRequestId("craftConsume"))
		if not bool(_removeRes.get("ok", false)):
			await CollectBack(data, _consumed)
			return null
		_consumed.append(_entry)
	return _consumed


# 是否为合成盒配方 .
func IsSynthCube(recipe: Dictionary) -> bool:
	return str(recipe.get("door", "")) == "synth" and CRAFT_RULES.IsComponentRecipe(recipe)


# 合成失败惩罚：投入物品按 failPenalty 随机删掉，其余原样退回。
func ApplyFailPenalty(data, recipe: Dictionary, consumed: Array) -> int:
	# 投入物总数 .
	var _total := consumed.size()
	# 失败惩罚比例 .
	var _penalty := clampf(float(recipe.get("failPenalty", 0.3)), 0.0, 1.0)
	# 应损失件数 .
	var _lost := 0
	if _total > 0 and _penalty > 0.0:
		_lost = clampi(int(round(float(_total) * _penalty)), 0, _total)
	# 随机顺序下标表 .
	var _order: Array = []
	# 生成下标序列 .
	for _i in range(_total):
		_order.append(_i)
	_order.shuffle()
	# 损失下标集合 .
	var _lostSet: Dictionary = {}
	# 标记损失项 .
	for _i in range(_lost):
		_lostSet[int(_order[_i])] = true
	# 退回未损失项 .
	for _i in range(_total):
		if not _lostSet.has(_i):
			await RestoreConsumed(data, consumed[_i])
	return _lost


# 面板投放模式：投入物已经提前收进合成盒，抠料记录直接由投放清单生成（带实例快照）。
func PicksAsConsumed(picks: Array) -> Variant:
	if picks.is_empty():
		return null
	# 生成的消耗记录 .
	var _consumed: Array = []
	# 逐个处理投放物 .
	for _rawPick in picks:
		# 当前投放物字典 .
		var _pick: Dictionary = _rawPick if _rawPick is Dictionary else {}
		if _pick.is_empty():
			return null
		# 消耗记录条目 .
		var _entry := {"id": str(_pick.get("defId", "")), "qty": 1}
		if _pick.get("equip") is Dictionary and not (_pick.get("equip") as Dictionary).is_empty():
			_entry["equip"] = (_pick.get("equip") as Dictionary).duplicate(true)
		if _pick.get("instance") is Dictionary and not (_pick.get("instance") as Dictionary).is_empty():
			_entry["instance"] = (_pick.get("instance") as Dictionary).duplicate(true)
		_consumed.append(_entry)
	return _consumed


# 把已收走的投入物原样退回 .
func CollectBack(data, consumed: Array) -> void:
	# 逐件退回 .
	for _done in consumed:
		await RestoreConsumed(data, _done)


# 退回一件已消耗物 .
func RestoreConsumed(data, done: Dictionary) -> void:
	if done.has("instance"):
		if MetaMgr.IsLive():
			MetaMgr.Instance.RestoreEquipmentInstance(done.get("instance", {}))
		return
	var _res: Dictionary = {}
	if done.has("equip"):
		_res = await data.AddInstanceItemAsync(done.get("equip", {}), -1, data.NextRequestId("craftRestore"))
	else:
		_res = await data.AddItemAsync(str(done.get("id", "")), int(done.get("qty", 0)), -1, data.NextRequestId("craftRestore"))
	if not bool(_res.get("ok", false)):
		push_warning("合成退回物品失败: %s" % str(_res.get("error", "unknown")))


# 按比例退回材料 .
func RefundMaterials(data, recipe: Dictionary, consumed: Array, ratio: float) -> void:
	if consumed.is_empty():
		return
	# 返还比例 .
	var _refundRatio := clampf(ratio, 0.0, 1.0)
	# 逐项按比例返还 .
	for _done in consumed:
		# 原扣数量 .
		var _qty := int(_done.get("qty", 0))
		# 应退数量 .
		var _refund := int(floor(_qty * _refundRatio + 0.0001))
		if _refund <= 0:
			continue
		if _done.has("instance") or _done.has("equip"):
			# 独特物品只能整件退；退不了就随失败一起消失。
			if _refund >= _qty:
				await RestoreConsumed(data, _done)
			continue
		await data.AddItemAsync(str(_done.get("id", "")), _refund, -1, data.NextRequestId("craftRefund"))


# 产出落点；父类默认没有落点，由子类覆盖。context 给需要额外目标的落点（如附魔选中的装备）。
func Settle(_data, _recipe: Dictionary, _context: Dictionary = {}) -> Dictionary:
	return {"ok": false, "error": "landingMissing", "message": "没有产出落点"}