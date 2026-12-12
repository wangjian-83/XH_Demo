extends "res://Assets/Scripts/Adventure/interactions/InteractionProvider.gd"

## NPC 对话 provider：只负责把"点到了谁、开哪段对话"抛出去。
## 对话树推进/奖励/传送/战斗的宿主已随 Main 中控删除（2026-11-22）；重接宿主前这条消息发出去没人接，provider 不碰。
## AI / 任务绑定解析归 interaction_service（npc_ai_id / npc_quest_id），这里不存第二份写死表。


func Matches(obj: Dictionary) -> bool:
	return str(obj.get("type", "")) == "npc"


func Interact(service, obj: Dictionary, _heroCell: Vector2i) -> bool:
	var _npcId := str(obj.get("variant", ""))
	var _row: Dictionary = service.NpcRow(_npcId)
	if _row.is_empty():
		service.notify("「%s」没在 NPC 表里，聊不了" % str(obj.get("name", "路人")))
		return true
	var _events = service._events()
	if _events == null:
		service.notify("「%s」没有事件通道" % str(_row.get("name", "路人")))
		return true
	var _dialogue := str(obj.get("dialogue", ""))
	if _dialogue.is_empty():
		_dialogue = str(_row.get("dialogue", ""))
	# 直接打开：NPC 行配了 direct_trigger 就不走对话，直接执行该事件（例：打开商店）。
	var _directTrigger := str(_row.get("directTrigger", ""))
	var _ai: String = service.NpcAiId(obj)
	var _quest: String = service.NpcQuestId(obj)
	var _displayName := str(_row.get("name", obj.get("name", "")))
	if not _ai.is_empty() or not _quest.is_empty():
		var _tags: Array = []
		if not _ai.is_empty():
			_tags.append("AI " + _ai)
		if not _quest.is_empty():
			_tags.append("任务 " + _quest)
		service.notify("［硬编码测试］%s：%s" % [_displayName, " · ".join(_tags)])
	_events.Dispatch(Topics.NPC_TALK_REQUESTED, {
		"npcId": _npcId,
		"dialogue": _dialogue,
		"directTrigger": _directTrigger,
		"ai": _ai,
		"quest": _quest,
		"name": _displayName,
		"portrait": str(_row.get("portrait", "")),
		"object": obj,
	})
	return true
