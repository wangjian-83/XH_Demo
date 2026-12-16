extends "res://Assets/Scripts/Adventure/interactions/InteractionProvider.gd"

# NPC 对话提供器, 只负责把点到了谁和开哪段对话抛出去 .


# 认领 NPC 物件 .
func Matches(obj: Dictionary) -> bool:
	return str(obj.get("type", "")) == "npc"


# 执行对话, 检查 NPC 表并派发对话请求事件 .
func Interact(service, obj: Dictionary, _heroCell: Vector2i) -> bool:
	# 取 NPC 编号 .
	var _npcId := str(obj.get("variant", ""))
	# 从 NPC 表取这一行 .
	var _row: Dictionary = service.NpcRow(_npcId)
	if _row.is_empty():
		service.Notify("「%s」没在 NPC 表里，聊不了" % str(obj.get("name", "路人")))
		return true
	# 取事件通道 .
	var _events = service.Events()
	if _events == null:
		service.Notify("「%s」没有事件通道" % str(_row.get("name", "路人")))
		return true
	# 取物件上覆盖的对话编号 .
	var _dialogue := str(obj.get("dialogue", ""))
	if _dialogue.is_empty():
		_dialogue = str(_row.get("dialogue", ""))
	# 直接打开, NPC 行配了 directTrigger 就不走对话, 直接执行该事件, 例如打开商店 .
	var _directTrigger := str(_row.get("directTrigger", ""))
	# 取 NPC 的 AI 测试编号 .
	var _ai: String = service.NpcAIId(obj)
	# 取 NPC 的任务测试编号 .
	var _quest: String = service.NpcQuestId(obj)
	# 取显示名, 优先用表里的名字 .
	var _displayName := str(_row.get("name", obj.get("name", "")))
	if not _ai.is_empty() or not _quest.is_empty():
		# 硬编码测试标签列表 .
		var _tags: Array = []
		# 有 AI 或任务编号时弹出硬编码测试标签提示 .
		if not _ai.is_empty():
			_tags.append("AI " + _ai)
		if not _quest.is_empty():
			_tags.append("任务 " + _quest)
		service.Notify("［硬编码测试］%s：%s" % [_displayName, " · ".join(_tags)])
	# 派发 NPC 对话请求事件, 带上对话, AI 和任务等字段 .
	_events.Dispatch(Topics.NPC_TALK_REQUESTED, {
		"npcId": _npcId,
		"dialogue": _dialogue,
		"directTrigger": _directTrigger,
		# 事件带上 AI 编号和任务编号 .
		"ai": _ai,
		"quest": _quest,
		"name": _displayName,
		"portrait": str(_row.get("portrait", "")),
		"object": obj,
	})
	return true
