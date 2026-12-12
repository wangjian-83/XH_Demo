extends "res://Assets/Scripts/Craft/RecipeExecutor.gd"

# 产出落点：放进背包（四门产成品）。
# 完整形态装备产出一件独特背包物品：占一格、不堆叠，制作成功时把词条抽定写进这件物品；
# 之后穿戴只绑定这份词条结果，不再重抽。配方自带的词条池（affix_pool）优先于物品定义。


func Settle(data, recipe: Dictionary, context: Dictionary = {}) -> Dictionary:
	# 自动生成装备：配方只给 名称基/品级/槽位/装备类型/词条池，不配物品数据。
	if str(recipe.get("outputMode", "")) == "generated":
		return SettleGenerated(data, recipe, context)
	var _outputs := CRAFT_RULES.OutputEntries(recipe)
	var _recipePool: Array = recipe.get("affixPool", []) if recipe.get("affixPool") is Array else []
	# 独特装备每件占一格：先把总格数核够再加，避免"加了一件后第二件失败"只退料不退件。
	var _equipmentNeeded := 0
	for _entry in _outputs:
		var _needDef: Dictionary = data.Item(str(_entry.get("id", "")))
		if CRAFT_RULES.IsFinalEquipment(_needDef):
			_equipmentNeeded += maxi(1, int(_entry.get("qty", 1)))
	if _equipmentNeeded > 0 and data.has_method("FreeBagSlotCount") \
			and int(data.FreeBagSlotCount()) < _equipmentNeeded:
		return {"ok": false, "error": "bagFull", "message": "背包放不下装备"}
	# 两阶段：先全部构建（纯计算、不碰背包），全部成功后才入包；
	# 入包中途失败按 uid 撤回已入包的件——否则 run() 失败整单退料会变成"已得件 + 退回材料"。
	var _prepared: Dictionary = {}
	for _i in range(_outputs.size()):
		var _entry: Dictionary = _outputs[_i]
		var _itemId := str(_entry.get("id", ""))
		var _def: Dictionary = data.Item(_itemId)
		if not (CRAFT_RULES.IsFinalEquipment(_def) and MetaMgr.IsLive()):
			continue
		var _instances: Array = []
		for _j in range(maxi(1, int(_entry.get("qty", 1)))):
			var _built: Dictionary = MetaMgr.Instance.BuildEquipmentItem(_itemId, _recipePool)
			if not bool(_built.get("ok", false)):
				return _built
			_instances.append(_built.get("instance", {}))
		_prepared[_i] = _instances
	var _addedUids: Array = []
	var _newUids: Array = []
	var _lines: Array = []
	for _i in range(_outputs.size()):
		var _entry: Dictionary = _outputs[_i]
		var _itemId := str(_entry.get("id", ""))
		var _qty := int(_entry.get("qty", 0))
		var _def: Dictionary = data.Item(_itemId)
		var _display := str(_def.get("name", _itemId))
		if _prepared.has(_i):
			for _instance in (_prepared[_i] as Array):
				var _added: Dictionary = data.AddInstanceItem(_instance)
				if not bool(_added.get("ok", false)):
					for _uid in _addedUids:
						data.RemoveUid(str(_uid), 1)
					return {"ok": false, "error": str(_added.get("error", "bagFull")),
						"message": "背包放不下装备"}
				var _uid := str((_added.get("stack", {}) as Dictionary).get("uid", ""))
				if not _uid.is_empty():
					_addedUids.append(_uid)
					_newUids.append(_uid)
			_lines.append("%s ×%d" % [_display, _qty])
		else:
			var _granted: Variant = data.AddItem(_itemId, _qty)
			if _granted is Dictionary:
				for _rawStack in ((_granted as Dictionary).get("stacks", []) as Array):
					if _rawStack is Dictionary:
						var _stackUid := str((_rawStack as Dictionary).get("uid", ""))
						if not _stackUid.is_empty():
							_newUids.append(_stackUid)
			_lines.append("%s ×%d" % [_display, _qty])
	var _text := "制作完成：%s" % ("、".join(_lines) if not _lines.is_empty() else "无产出")
	return {"ok": true, "outputs": _outputs, "lines": _lines, "newUids": _newUids, "message": _text}


# 自动生成产物：装备的品级一律按合成盒投入品质动态摇档（非装备生成物没有品级概念）；
# 每件都按品级抽词条、拼名称、取基础属性，作为独特实例进背包。
func SettleGenerated(data, recipe: Dictionary, context: Dictionary = {}) -> Dictionary:
	if not MetaMgr.IsLive():
		return {"ok": false, "error": "metaUnavailable", "message": "养成模块没装载"}
	var _picks: Array = context.get("synthPicks", []) if context.get("synthPicks") is Array else []
	var _category := str(recipe.get("genCategory", "equipment"))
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
	var _instance: Dictionary = _built.get("instance", {})
	var _added: Dictionary = data.AddInstanceItem(_instance)
	if not bool(_added.get("ok", false)):
		return {"ok": false, "error": str(_added.get("error", "bagFull")), "message": "背包放不下装备"}
	var _uid := str((_added.get("stack", {}) as Dictionary).get("uid", ""))
	return {"ok": true, "lines": [str(_instance.get("name", ""))],
		"newUids": [_uid] if not _uid.is_empty() else [],
		"message": "制作完成：%s" % str(_instance.get("name", ""))}
