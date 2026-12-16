extends "res://Assets/Scripts/Craft/RecipeExecutor.gd"

# 产出落点：直接写进养成（心法实例 / 法宝 / 技能 / 天赋 / 角色）。
# 配方产物必须是完整形态物品，grant 决定落到哪；不往背包里加物品。


func Settle(data, recipe: Dictionary, _context: Dictionary = {}) -> Dictionary:
	# 配方产物条目 .
	var _outputs := CRAFT_RULES.OutputEntries(recipe)
	if _outputs.is_empty():
		return {"ok": false, "error": "outputEmpty", "message": "这张配方没有配产物"}
	if not MetaMgr.IsLive():
		return {"ok": false, "error": "metaUnavailable", "message": "养成模块没装载"}
	# 配方自带词条池 .
	var _recipePool: Array = recipe.get("affixPool", []) if recipe.get("affixPool") is Array else []
	# 产出文本行 .
	var _lines: Array = []
	# 逐项产物发放 .
	for _entry in _outputs:
		# 产物物品 id .
		var _itemId := str(_entry.get("id", ""))
		# 产物数量 .
		var _qty := maxi(1, int(_entry.get("qty", 1)))
		# 按数量逐件发放 .
		for _i in range(_qty):
			# 发放结果 .
			var _result: Dictionary = MetaMgr.Instance.GrantFinalItem(_itemId, _recipePool)
			if not bool(_result.get("ok", false)):
				return _result
			# 发放产物信息 .
			var _produced: Dictionary = _result.get("result", {})
			_lines.append("%s" % str(_produced.get("name", _itemId)))
	return {"ok": true, "outputs": _outputs, "lines": _lines,
		"message": "制作完成：%s" % " / ".join(_lines)}
