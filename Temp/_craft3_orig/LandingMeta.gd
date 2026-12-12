extends "res://Assets/Scripts/Craft/RecipeExecutor.gd"

# 产出落点：直接写进养成（心法实例 / 法宝 / 技能 / 天赋 / 角色）。
# 配方产物必须是完整形态物品，grant 决定落到哪；不往背包里加物品。


func Settle(data, recipe: Dictionary, _context: Dictionary = {}) -> Dictionary:
	var _outputs := CRAFT_RULES.OutputEntries(recipe)
	if _outputs.is_empty():
		return {"ok": false, "error": "outputEmpty", "message": "这张配方没有配产物"}
	if not MetaMgr.IsLive():
		return {"ok": false, "error": "metaUnavailable", "message": "养成模块没装载"}
	var _recipePool: Array = recipe.get("affixPool", []) if recipe.get("affixPool") is Array else []
	var _lines: Array = []
	for _entry in _outputs:
		var _itemId := str(_entry.get("id", ""))
		var _qty := maxi(1, int(_entry.get("qty", 1)))
		for _i in range(_qty):
			var _result: Dictionary = MetaMgr.Instance.GrantFinalItem(_itemId, _recipePool)
			if not bool(_result.get("ok", false)):
				return _result
			var _produced: Dictionary = _result.get("result", {})
			_lines.append("%s" % str(_produced.get("name", _itemId)))
	return {"ok": true, "outputs": _outputs, "lines": _lines,
		"message": "制作完成：%s" % "、".join(_lines)}
