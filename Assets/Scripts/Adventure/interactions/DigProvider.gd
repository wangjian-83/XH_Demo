extends "res://Assets/Scripts/Adventure/interactions/InteractionProvider.gd"

# 空地挖掘提供器, 认领没有物件且地形可挖的格子 .

# 冒险模型定义, 用于判断地形类型 .
const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
# 采集节点仓库, 复用它的产出求值器 .
const GATHER_NODE_STORE := preload("res://Assets/Scripts/Adventure/GatherNodeStore.gd")

# 挖掘读条时长, 单位秒 .
const DIG_SECONDS := 1.2

# 挖掘产出用的随机数生成器 .
var rng := RandomNumberGenerator.new()


# 初始化随机数种子 .
func _init() -> void:
	rng.randomize()


# 任意可走地面都能挖, 水和山不可挖, 其余地形照常读条, 空格也只是没产出 .
func AllowedTerrain(terrain: int) -> bool:
	return terrain >= 0 and terrain != MODEL_DEFINE.WATER and terrain != MODEL_DEFINE.ROCK


# 认领地面格子, 要求有服务, 没有物件且地形可挖 .
func MatchesGround(cell: Vector2i, service) -> bool:
	if service == null:
		return false
	# 取物件存储, 用来判断格子有没有物件 .
	var _store = service.Store()
	if _store != null and _store.Has(cell):
		return false
	return AllowedTerrain(int(service.TerrainAt(cell)))


# 执行地面挖掘, 先读条再结算掉落 .
func InteractGround(service, cell: Vector2i, _heroCell: Vector2i) -> bool:
	# 取挖掘账本 .
	var _ledger = service.DigLedger()
	if _ledger == null:
		service.Notify("这里不能挖。")
		return false
	return service.BeginTimed(DIG_SECONDS, "挖掘中", func() -> Variant:
		# 让账本结算这一格的挖掘 .
		var _result: Dictionary = _ledger.Dig(cell)
		# 是否真的挖出了结果 .
		var _done := bool(_result.get("done", false))
		# 旧格式的掉落编号 .
		var _loot := str(_result.get("loot", ""))
		# 旧格式的掉落数量 .
		var _lootCount := int(_result.get("lootCount", 0))
		# 奖励展示文本 .
		var _lootText := ""
		if _done:
			# 取新格式的产出配置 .
			var _outputs: Variant = _result.get("outputs", [])
			if _outputs is Array and not (_outputs as Array).is_empty():
				# 任务掉落几率修正回调, 默认无效 .
				var _resolver := Callable()
				if DataMgr.IsLive() and DataMgr.Instance.has_method("TaskLootChance"):
					_resolver = Callable(DataMgr.Instance, "TaskLootChance")
				# 按产出配置求值出实际奖励 .
				var _rewards: Array = GATHER_NODE_STORE.EvaluateOutputs(_outputs,
					str(_result.get("outputMode", "fixed")), rng, _resolver)
				_lootText = " / ".join(service.GrantRewards(_rewards))
			elif not _loot.is_empty() and _lootCount > 0:
				# 按旧格式发放掉落 .
				var _prizes: Array = service.GrantLoot(_loot, _lootCount)
				_lootText = service.LootText(_prizes)
		# 取结果文本, 没写时给默认提示 .
		var _text := str(_result.get("text", "什么也没有"))
		if not _lootText.is_empty():
			_text = "挖掘：%s" % _lootText
		service.Notify(_text)
		# 取事件通道, 用来广播挖地事件 .
		var _events = service.Events()
		# 广播挖地事件, 带上格子和展示文本 .
		if _events != null:
			_events.Dispatch(Topics.GROUND_DUG, {
				"cell": cell,
				"type": str(_result.get("type", "")),
				"done": _done,
				"lines": [] if _lootText.is_empty() else [_lootText],
			})
		# 返回成功结果和提示文本 .
		return {"success": true, "text": _text},
		func() -> void:
			service.Notify("挖掘被打断。"))
