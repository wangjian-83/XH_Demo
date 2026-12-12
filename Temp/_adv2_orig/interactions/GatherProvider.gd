extends "res://Assets/Scripts/Adventure/interactions/InteractionProvider.gd"

## 采集 provider：树 / 矿洞 / 资源点 / 石头 / 假山 / 山脉 / 石阵。
## 产出只有一条来源：数据编辑器（草药整表几率池 / 伐木资源表 / 「资源」表 kind/resource/variant）。
## 地图文档不再携带产出配置；读条成功后才删物件、发奖、广播 RESOURCE_GATHERED。

const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const GATHER_SECONDS := 1.2


func Matches(obj: Dictionary) -> bool:
	var _type := str(obj.get("type", ""))
	if _type == "resource" or _type == "mine" or _type == "rock" or _type == "mountain":
		return true
	if _type != "prop":
		return false
	var _variant := str(obj.get("variant", ""))
	return MODEL_DEFINE.TREE_PROPS.has(_variant) \
		or MODEL_DEFINE.ROCK_FOOTPRINT_PROPS.has(_variant)


func Interact(service, obj: Dictionary, _heroCell: Vector2i) -> bool:
	var _sourceKey := SourceKey(obj)
	var _rewards: Array = RowRewards(service, _sourceKey, obj)
	if _rewards.is_empty():
		service.notify("「%s」采不了。" % str(obj.get("name", "物件")))
		return false
	var _verb := "采石" if _sourceKey == "stone" else \
		("拾取" if str(obj.get("resource", "")) == "gold" else "采集")
	return service.BeginTimed(GATHER_SECONDS, _verb + "中", func() -> Variant:
		if not service.RemoveObject(obj):
			return {"success": false, "text": "已经没了"}
		var _lines: Array = service.GrantRewards(_rewards)
		service.notify("%s「%s」：%s" % [
			_verb, str(obj.get("name", "物件")), "、".join(_lines)])
		var _events = service._events()
		if _events != null:
			_events.Dispatch(Topics.RESOURCE_GATHERED, {
				"object_id": str(obj.get("id", "")),
				"type": str(obj.get("type", "")),
				"resource": str(obj.get("resource", "")),
				"source": _sourceKey,
				"rewards": _rewards,
				"lines": _lines,
			})
		return {"success": true, "text": "获得 " + "、".join(_lines)},
		func() -> void:
			service.notify("采集被打断。"))


func SourceKey(obj: Dictionary) -> String:
	var _type := str(obj.get("type", ""))
	if _type == "rock" or _type == "mountain":
		return "stone"
	if _type == "mine":
		return "mine"
	if _type == "prop":
		var _variant := str(obj.get("variant", ""))
		if MODEL_DEFINE.TREE_PROPS.has(_variant):
			return "tree"
		if MODEL_DEFINE.ROCK_FOOTPRINT_PROPS.has(_variant):
			return "stone"
		return ""
	if _type == "resource":
		var _resource := str(obj.get("resource", ""))
		if _resource == "herb":
			return "herb"
		return "tree" if _resource == "sawmill" else "mine"
	return ""


## 采集产出的唯一解析口：全部来自数据编辑器。
## 草药/伐木走整表几率池；矿洞/石头/资源点走「资源」表（interaction_service 按 kind 匹配）。
func RowRewards(service, sourceKey: String, obj: Dictionary = {}) -> Array:
	if sourceKey.is_empty():
		return []
	if sourceKey == "herb":
		# 草药是 WOW 式几率池：整表产出逐条按各自几率判定，不再是「只读第一行配置」。
		return service.GatherPool("herb")
	if sourceKey == "tree":
		# 伐木同一机制：整池产出逐条按几率判定。
		return service.GatherPool("wood")
	return service.RewardsFor(obj)
