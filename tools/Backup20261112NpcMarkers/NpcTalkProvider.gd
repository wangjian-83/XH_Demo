extends "res://Assets/Scripts/Adventure/interactions/InteractionProvider.gd"

## NPC 对话 provider：只负责把"点到了谁、开哪段对话"抛出去。
## 对话树推进/奖励/传送/战斗由 main_controller 的事件逻辑接，provider 不碰。

## 临时测试：AI/任务编辑器未接，按 NPC id 写死的 AI/任务字段；数据里有值不覆盖。
const TEST_TALK_BINDINGS := {
	"npcXingjiao": {"ai": "npcDaily", "quest": "1"},
	"npcDaoren": {"ai": "npcDaily"},
}


func Matches(obj: Dictionary) -> bool:
	return str(obj.get("type", "")) == "npc"


func Interact(service, obj: Dictionary, _heroCell: Vector2i) -> bool:
	var _npcId := str(obj.get("variant", ""))
	var _row: Dictionary = service.NpcRow(_npcId)
	if _row.is_empty():
		service.notify("「%s」没在 NPC 表里，聊不了" % str(obj.get("name", "路人")))
		return true
	var _events = service.Events()
	if _events == null:
		service.notify("「%s」没有事件通道" % str(_row.get("name", "路人")))
		return true
	var _dialogue := str(obj.get("dialogue", ""))
	if _dialogue.is_empty():
		_dialogue = str(_row.get("dialogue", ""))
	var _bindings: Dictionary = TEST_TALK_BINDINGS.get(_npcId, {})
	var _ai := str(obj.get("ai", ""))
	if _ai.is_empty():
		_ai = str(_row.get("ai", ""))
	if _ai.is_empty():
		_ai = str(_bindings.get("ai", ""))
	var _quest := str(obj.get("quest", ""))
	if _quest.is_empty():
		_quest = str(_row.get("quest", ""))
	if _quest.is_empty():
		_quest = str(_bindings.get("quest", ""))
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
		"ai": _ai,
		"quest": _quest,
		"name": _displayName,
		"portrait": str(_row.get("portrait", "")),
		"object": obj,
	})
	return true
