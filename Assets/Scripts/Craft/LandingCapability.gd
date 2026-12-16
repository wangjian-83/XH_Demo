extends "res://Assets/Scripts/Craft/RecipeExecutor.gd"

# 产出落点：开启本场能力（炉子等），只在当前世界场景内有效。


func Settle(_data, recipe: Dictionary, _context: Dictionary = {}) -> Dictionary:
	# 要开启的本场能力 id .
	var _capability := str(recipe.get("capability", "")).strip_edges()
	if _capability.is_empty():
		return {"ok": false, "error": "capabilityMissing", "message": "这张配方没有配本场能力"}
	if not AdventureMgr.IsLive():
		return {"ok": false, "error": "worldMissing", "message": "只有在世界里才能开启本场能力"}
	if not AdventureMgr.Instance.AddCraftCapability(_capability):
		return {"ok": false, "error": "capabilityFailed", "message": "本场能力开启失败"}
	return {"ok": true, "capability": _capability,
		"message": "已开启本场能力：%s" % str(CRAFT_RULES.WORKBENCH_NAMES.get(_capability, _capability))}
