extends "res://Assets/Scripts/Craft/RecipeExecutor.gd"

# 产出落点：放进背包（四门产成品）。
# 完整形态装备产出一件独特背包物品：占一格，不堆叠，制作成功时把词条抽定写进这件物品；
# 之后穿戴只绑定这份词条结果，不再重抽。配方自带的词条池（affixPool）优先于物品定义。


func Settle(data, recipe: Dictionary, context: Dictionary = {}) -> Dictionary:
	# 自动生成装备：配方只给 名称基/品级/槽位/装备类型/词条池，不配物品数据。
	if str(recipe.get("outputMode", "")) == "generated":
		return SettleGenerated(data, recipe, context)
	# 配方产物条目 .
	var _outputs := CRAFT_RULES.OutputEntries(recipe)
	# 配方自带词条池 .
	var _recipePool: Array = recipe.get("affixPool", []) if recipe.get("affixPool") is Array else []
	# 独特装备每件占一格：先把总格数核够再加，避免"加了一件后第二件失败"只退料不退件。
	var _equipmentNeeded := 0
	# 统计需要的独特装备格数 .
	for _entry in _outputs:
		# 产物定义 .
		var _needDef: Dictionary = data.Item(str(_entry.get("id", "")))
		if CRAFT_RULES.IsFinalEquipment(_needDef):
			_equipmentNeeded += maxi(1, int(_entry.get("qty", 1)))
	if _equipmentNeeded > 0 and data.has_method("FreeBagSlotCount") \
			and int(data.FreeBagSlotCount()) < _equipmentNeeded:
		return {"ok": false, "error": "bagFull", "message": "背包放不下装备"}
	# 两阶段：先全部构建（纯计算，不碰背包），全部成功后才入包；
	# 入包中途失败按 uid 撤回已入包的件——否则 run() 失败整单退料会变成"已得件 + 退回材料"。
	var _prepared: Dictionary = {}
	# 逐项产物入包 .
	for _i in range(_outputs.size()):
		# 产物条目 .
		var _entry: Dictionary = _outputs[_i]
		# 产物物品 id .
		var _itemId := str(_entry.get("id", ""))
		# 产物定义 .
		var _def: Dictionary = data.Item(_itemId)
		if not (CRAFT_RULES.IsFinalEquipment(_def) and MetaMgr.IsLive()):
			continue
		# 预构建的装备实例 .
		var _instances: Array = []
		# 按数量逐件构建 .
		for _j in range(maxi(1, int(_entry.get("qty", 1)))):
			# 构建结果 .
			var _built: Dictionary = MetaMgr.Instance.BuildEquipmentItem(_itemId, _recipePool)
			if not bool(_built.get("ok", false)):
				return _built
			_instances.append(_built.get("instance", {}))
		_prepared[_i] = _instances
	# 已入包实例 uid 列表 .
	var _addedUids: Array = []
	# 已入包普通物品增量记录（用于后续失败时精确回滚） .
	var _addedNormalEntries: Array = []
	# 新获得物品 uid 列表 .
	var _newUids: Array = []
	# 产出文本行 .
	var _lines: Array = []
	# 逐项产物入包 .
	for _i in range(_outputs.size()):
		# 产物条目 .
		var _entry: Dictionary = _outputs[_i]
		# 产物物品 id .
		var _itemId := str(_entry.get("id", ""))
		# 产物数量 .
		var _qty := int(_entry.get("qty", 0))
		# 产物定义 .
		var _def: Dictionary = data.Item(_itemId)
		# 产物显示名 .
		var _display := str(_def.get("name", _itemId))
		if _prepared.has(_i):
			# 逐个加入预构建实例 .
			for _instance in (_prepared[_i] as Array):
				# TODO: 中期升级为意图事务 CraftAsync（服务端单事务扣料并发货）。
				# 入包结果 .
				var _added: Dictionary = await data.AddInstanceItemAsync(_instance, -1, data.NextRequestId("craftInst"))
				if not bool(_added.get("ok", false)):
					# 回滚已入包实例与普通物品 .
					for _uid in _addedUids:
						await data.RemoveUidAsync(str(_uid), 1, data.NextRequestId("craftRollback"))
					for _ne in _addedNormalEntries:
						var _neDict := _ne as Dictionary
						await data.RemoveUidAsync(str(_neDict.get("uid", "")), int(_neDict.get("qty", 0)), data.NextRequestId("craftRollback"))
					return {"ok": false, "error": str(_added.get("error", "bagFull")),
						"message": "背包放不下装备"}
				# 入包后的堆叠 uid .
				var _uid := str((_added.get("stack", {}) as Dictionary).get("uid", ""))
				if not _uid.is_empty():
					_addedUids.append(_uid)
					_newUids.append(_uid)
			_lines.append("%s ×%d" % [_display, _qty])
		else:
			# 普通物品发放结果（必须检查 ok，满包+满溢出栏时回滚并退料，防止吞材料） .
			var _granted: Variant = await data.AddItemAsync(_itemId, _qty, -1, data.NextRequestId("craftGrant"))
			if not (_granted is Dictionary) or not bool((_granted as Dictionary).get("ok", false)):
				for _uid in _addedUids:
					await data.RemoveUidAsync(str(_uid), 1, data.NextRequestId("craftRollback"))
				for _ne in _addedNormalEntries:
					var _neDict := _ne as Dictionary
					await data.RemoveUidAsync(str(_neDict.get("uid", "")), int(_neDict.get("qty", 0)), data.NextRequestId("craftRollback"))
				var _err := str((_granted as Dictionary).get("error", "grantFailed")) if _granted is Dictionary else "grantFailed"
				return {"ok": false, "error": _err, "message": "背包及溢出栏已满"}
			var _gDict: Dictionary = _granted
			for _aeRaw in (_gDict.get("added", []) as Array):
				if _aeRaw is Dictionary:
					_addedNormalEntries.append((_aeRaw as Dictionary).duplicate())
			# 收集新堆叠 uid .
			for _rawStack in (_gDict.get("stacks", []) as Array):
				if _rawStack is Dictionary:
					# 堆叠 uid .
					var _stackUid := str((_rawStack as Dictionary).get("uid", ""))
					if not _stackUid.is_empty():
						_newUids.append(_stackUid)
			_lines.append("%s ×%d" % [_display, _qty])
	# 制作完成提示 .
	var _text := "制作完成：%s" % (" / ".join(_lines) if not _lines.is_empty() else "无产出")
	return {"ok": true, "outputs": _outputs, "lines": _lines, "newUids": _newUids, "message": _text}


# 自动生成产物：装备的品级一律按合成盒投入品质动态摇档（非装备生成物没有品级概念）；
# 每件都按品级抽词条，拼名称，取基础属性，作为独特实例进背包。
func SettleGenerated(data, recipe: Dictionary, context: Dictionary = {}) -> Dictionary:
	if not MetaMgr.IsLive():
		return {"ok": false, "error": "metaUnavailable", "message": "养成模块没装载"}
	# 本次投入物列表 .
	var _picks: Array = context.get("synthPicks", []) if context.get("synthPicks") is Array else []
	# 自动生成产物分类 .
	var _category := str(recipe.get("genCategory", "equipment"))
	# 自动生成装备规格 .
	var _spec := {
		"name": str(recipe.get("genName", "")),
		"quality": CRAFT_RULES.OutputQuality(recipe, _picks) if _category == "equipment" else 1,
		"category": _category,
		"tag": str(recipe.get("genTag", "")),
		"slot": str(recipe.get("genSlot", "armor")),
		"icon": str(recipe.get("genIcon", "crossed-swords")),
		"affixPool": recipe.get("genAffixPool", []) if recipe.get("genAffixPool", []) is Array else [],
	}
	# 一张配方只出一个产物（这里恒 1 件）；数量多件只属于固定物品产物。
	var _built: Dictionary = MetaMgr.Instance.BuildGeneratedEquipment(_spec)
	if not bool(_built.get("ok", false)):
		return _built
	# 生成的装备实例 .
	var _instance: Dictionary = _built.get("instance", {})
	# 入包结果 .
	var _added: Dictionary = data.AddInstanceItem(_instance)
	if not bool(_added.get("ok", false)):
		return {"ok": false, "error": str(_added.get("error", "bagFull")), "message": "背包放不下装备"}
	# 入包后的堆叠 uid .
	var _uid := str((_added.get("stack", {}) as Dictionary).get("uid", ""))
	return {"ok": true, "lines": [str(_instance.get("name", ""))],
		"newUids": [_uid] if not _uid.is_empty() else [],
		"message": "制作完成：%s" % str(_instance.get("name", ""))}
