extends "res://Assets/Scripts/Adventure/interactions/InteractionProvider.gd"

# 空地挖掘 provider,认领"没有物件,地形可挖"的格子 .

# 常量: 模型定义 .
const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
# 常量: gathernode仓库 .
const GATHER_NODE_STORE := preload("res://Assets/Scripts/Adventure/GatherNodeStore.gd")

# 常量: 挖掘seconds .
const DIG_SECONDS := 1.2

# rng .
var rng := RandomNumberGenerator.new()


# init .
func _init() -> void:
	rng.randomize()


# 任意可走地面都能挖,水/山不可挖，其余地形照常读条（空格也只是没产出） .
func AllowedTerrain(terrain: int) -> bool:
	return terrain >= 0 and terrain != MODEL_DEFINE.WATER and terrain != MODEL_DEFINE.ROCK


# matches地面 .
func MatchesGround(cell: Vector2i, service) -> bool:
	if service == null:
		return false
	var _store = service.Store()
	if _store != null and _store.Has(cell):
		return false
	return AllowedTerrain(int(service.TerrainAt(cell)))


# interact地面 .
func InteractGround(service, cell: Vector2i, _heroCell: Vector2i) -> bool:
	var _ledger = service.DigLedger()
	if _ledger == null:
		service.Notify("这里不能挖。")
		return false
	return service.BeginTimed(DIG_SECONDS, "挖掘中", func() -> Variant:
		var _result: Dictionary = _ledger.Dig(cell)
		var _done := bool(_result.get("done", false))
		var _loot := str(_result.get("loot", ""))
		var _lootCount := int(_result.get("lootCount", 0))
		var _lootText := ""
		if _done:
			var _outputs: Variant = _result.get("outputs", [])
			if _outputs is Array and not (_outputs as Array).is_empty():
				var _resolver := Callable()
				if DataMgr.IsLive() and DataMgr.Instance.has_method("TaskLootChance"):
					_resolver = Callable(DataMgr.Instance, "TaskLootChance")
				var _rewards: Array = GATHER_NODE_STORE.EvaluateOutputs(_outputs,
					str(_result.get("outputMode", "fixed")), rng, _resolver)
				_lootText = "、".join(service.GrantRewards(_rewards))
			elif not _loot.is_empty() and _lootCount > 0:
				var _prizes: Array = service.GrantLoot(_loot, _lootCount)
				_lootText = service.LootText(_prizes)
		var _text := str(_result.get("text", "什么也没有"))
		if not _lootText.is_empty():
			_text = "挖掘：%s" % _lootText
		service.Notify(_text)
		var _events = service.Events()
		if _events != null:
			_events.Dispatch(Topics.GROUND_DUG, {
				"cell": cell,
				"type": str(_result.get("type", "")),
				"done": _done,
				"lines": [] if _lootText.is_empty() else [_lootText],
			})
		return {"success": true, "text": _text},
		func() -> void:
			service.Notify("挖掘被打断。"))
