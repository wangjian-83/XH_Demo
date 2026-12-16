extends "res://Assets/Scripts/Adventure/interactions/InteractionProvider.gd"

# 采集提供器, 处理树, 矿洞, 资源点, 石头, 假山, 山脉和石阵 .

# 冒险模型定义, 用于判断可采集的树和石头道具 .
const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
# 采集读条时长, 单位秒 .
const GATHER_SECONDS := 1.2


# 认领资源, 矿洞, 石头, 山脉和可采集道具 .
func Matches(obj: Dictionary) -> bool:
	# 取物件类型 .
	var _type := str(obj.get("type", ""))
	if _type == "resource" or _type == "mine" or _type == "rock" or _type == "mountain":
		return true
	if _type != "prop":
		return false
	# 取道具变体名 .
	var _variant := str(obj.get("variant", ""))
	return MODEL_DEFINE.TREE_PROPS.has(_variant) \
		or MODEL_DEFINE.ROCK_FOOTPRINT_PROPS.has(_variant)


# 执行采集, 算出产出后读条发奖励 .
func Interact(service, obj: Dictionary, _heroCell: Vector2i) -> bool:
	# 算出这个物件的采集来源键 .
	var _sourceKey := SourceKey(obj)
	# 按来源键取采集产出 .
	var _rewards: Array = RowRewards(service, _sourceKey, obj)
	if _rewards.is_empty():
		service.Notify("「%s」采不了。" % str(obj.get("name", "物件")))
		return false
	# 按来源决定读条动词, 石头用采石, 金子用拾取, 其余用采集 .
	var _verb := "采石" if _sourceKey == "stone" else \
		("拾取" if str(obj.get("resource", "")) == "gold" else "采集")
	return service.BeginTimed(GATHER_SECONDS, _verb + "中", func() -> Variant:
		if not service.RemoveObject(obj):
			return {"success": false, "text": "已经没了"}
		# 发放奖励并拿到展示文本 .
		var _lines: Array = service.GrantRewards(_rewards)
		service.Notify("%s「%s」：%s" % [
			_verb, str(obj.get("name", "物件")), " / ".join(_lines)])
		# 取事件通道, 用来广播采集事件 .
		var _events = service.Events()
		if _events != null:
			# 广播采集完成事件, 带上奖励和展示文本 .
			_events.Dispatch(Topics.RESOURCE_GATHERED, {
				"objectId": str(obj.get("id", "")),
				"type": str(obj.get("type", "")),
				"resource": str(obj.get("resource", "")),
				"source": _sourceKey,
				"rewards": _rewards,
				"lines": _lines,
			})
		# 返回成功结果和获得文本 .
		return {"success": true, "text": "获得 " + " / ".join(_lines)},
		func() -> void:
			service.Notify("采集被打断。"))


# 把物件归到采集来源键, 决定读条动词和产出池 .
func SourceKey(obj: Dictionary) -> String:
	# 取物件类型 .
	var _type := str(obj.get("type", ""))
	if _type == "rock" or _type == "mountain":
		return "stone"
	if _type == "mine":
		return "mine"
	if _type == "prop":
		# 取道具变体名 .
		var _variant := str(obj.get("variant", ""))
		if MODEL_DEFINE.TREE_PROPS.has(_variant):
			return "tree"
		if MODEL_DEFINE.ROCK_FOOTPRINT_PROPS.has(_variant):
			return "stone"
		return ""
	if _type == "resource":
		# 取资源点上的资源类型 .
		var _resource := str(obj.get("resource", ""))
		if _resource == "herb":
			return "herb"
		return "tree" if _resource == "sawmill" else "mine"
	return ""


# 采集产出的唯一解析入口, 所有产出都来自数据编辑器 .
func RowRewards(service, sourceKey: String, obj: Dictionary = {}) -> Array:
	if sourceKey.is_empty():
		return []
	if sourceKey == "herb":
		# 草药是整个表的几率池, 逐条按各自几率判定, 不再只读第一行配置 .
		return service.GatherPool("herb")
	if sourceKey == "tree":
		# 伐木用同一机制, 整池产出逐条按各自几率判定 .
		return service.GatherPool("wood")
	return service.RewardsFor(obj)
