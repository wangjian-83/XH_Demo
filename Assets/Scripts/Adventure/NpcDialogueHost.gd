extends Node

# NPC 对话 / 事件宿主（2026-11-23 重建）,, NPC_TALK_REQUESTED → 打开对话视图 → 选项/继续推进 → 执行事件触发 .

# 常量: dialogue方向 .
const DIALOGUE_DIR := "res://Assets/Config/data/dialogues/"

# controlled编号 .
var ControlledId := ""


# 装配 .
func Setup() -> void:
	Kernel.Events.Subscribe(Topics.NPC_TALK_REQUESTED, OnNpcTalk, 0, false, self)


# 当NPCtalk .
func OnNpcTalk(payload: Variant) -> void:
	if not (payload is Dictionary) or not UIMgr.IsLive():
		return
	var _data: Dictionary = payload
	ControlledId = str(_data.get("controlledId", "")).strip_edges()
	if ControlledId.is_empty():
		ControlledId = ControlledIdFromWorld()
	var _dialogueId := str(_data.get("dialogue", ""))
	if _dialogueId.is_empty():
		UIMgr.Instance.Toast("这个 NPC 还没有配置对话或功能")
		return
	var _doc := DialogueDoc(_dialogueId)
	if _doc.is_empty():
		UIMgr.Instance.Toast("对话文件缺失：" + _dialogueId)
		return
	var _direct := str(_data.get("directTrigger", ""))
	if not _direct.is_empty():
		RunTrigger(_doc, _direct)
		return
	var _node := DialogueNode(_doc, str(_doc.get("StartNodeId", "")))
	if _node.is_empty():
		UIMgr.Instance.Toast("对话没有起始节点：" + _dialogueId)
		return
	var _speaker := str(_data.get("name", ""))
	var _portrait := NpcPortrait(_data, _node)
	var _view = UIMgr.Instance.OpenPopup(&"dialogue", DialogueArgs(_node, _speaker, _portrait))
	if _view == null:
		return
	Kernel.Events.Dispatch(Topics.DIALOGUE_STARTED, {"object": _data.get("object", {})})
	_view.connect(&"OptionSelected", func(_index: int, option: Dictionary) -> void:
		Follow(_view, _doc, option, _speaker, _portrait))
	_view.connect(&"Continued", func() -> void:
		Follow(_view, _doc, {}, _speaker, _portrait))
	_view.connect(&"Closed", func(_view, _result: Dictionary) -> void:
		Kernel.Events.Dispatch(Topics.DIALOGUE_ENDED, {"object": _data.get("object", {})}))


# follow .
func Follow(view, doc: Dictionary, option: Dictionary, speaker: String, portrait: String) -> void:
	if view == null or not is_instance_valid(view):
		return
	var _triggerRaw: Variant = option.get("TriggerEventId", null)
	var _triggerId := str(_triggerRaw) if _triggerRaw != null else ""
	if not _triggerId.is_empty():
		view.Close()
		RunTrigger(doc, _triggerId)
		return
	var _nextRaw: Variant = option.get("NextNodeId", null)
	var _nextId := str(_nextRaw) if _nextRaw != null else ""
	var _nextNode := DialogueNode(doc, _nextId)
	if _nextNode.is_empty():
		view.Close()
		return
	var _nextSpeaker := str(_nextNode.get("SpeakerName", ""))
	if _nextSpeaker.is_empty():
		_nextSpeaker = speaker
	view.call("Render", _nextSpeaker, str(_nextNode.get("Text", "")),
		DialogueOptions(_nextNode), "left", NodePortrait(_nextNode, portrait))


# runtrigger .
func RunTrigger(doc: Dictionary, triggerId: String) -> void:
	var _triggers: Variant = doc.get("EditorTriggers", {})
	if not (_triggers is Dictionary):
		return
	var _raw: Variant = (_triggers as Dictionary).get(triggerId, {})
	if not (_raw is Dictionary):
		Toast("事件不存在：" + triggerId)
		return
	var _trigger: Dictionary = _raw
	match str(_trigger.get("Type", "")).strip_edges().to_lower():
		"reward":
			RunReward(_trigger)
		"battle":
			RunBattle(_trigger)
		"teleport":
			var _x := maxi(1, int(_trigger.get("X", 1)))
			var _y := maxi(1, int(_trigger.get("Y", 1)))
			Kernel.Events.Dispatch(Topics.TELEPORT_REQUESTED, {"cell": Vector2i(_x - 1, _y - 1)})
		"panel":
			RunPanel(_trigger)
		"imprison":
			Toast("禁锢触发（执行器未接）")
		"quest":
			var _questId := str(_trigger.get("QuestId", "")).strip_edges()
			if _questId.is_empty():
				Toast("任务触发没有配置任务编号")
				return
			var _lootBonus := maxf(float(_trigger.get("LootBonus", 2.0)), 1.0)
			var _result: Dictionary = QuestMgr.AcceptQuest(_questId, _lootBonus)
			Toast(str(_result.get("message", "任务接取失败")))
		"request":
			RunRequest(doc, _trigger)
		_:
			Toast("事件类型未接：" + str(_trigger.get("Type", "")))


# runrequest .
func RunRequest(doc: Dictionary, trigger: Dictionary) -> void:
	var _questId := str(trigger.get("QuestId", "")).strip_edges()
	if _questId.is_empty():
		Toast("交付触发没有配置任务编号")
		return
	if not QuestMgr.CanTurnIn(_questId):
		Toast("任务目标还没完成")
		return
	var _required: Array = []
	var _rawRequired: Variant = trigger.get("ReqItems", [])
	if _rawRequired is Array:
		for _raw in _rawRequired:
			if _raw is Dictionary:
				_required.append(_raw)
	if _required.is_empty():
		for _raw in QuestMgr.CollectRequirements(_questId):
			if _raw is Dictionary:
				_required.append(_raw)
	for _raw in _required:
		var _row: Dictionary = _raw
		var _itemId := str(_row.get("Id", _row.get("id", "")))
		var _qty := int(_row.get("Value", _row.get("count", 1)))
		if _itemId.is_empty() or _qty <= 0:
			continue
		if not DataMgr.IsLive() or DataMgr.Instance.CountItem(_itemId) < _qty:
			ShowRequestNode(doc, str(trigger.get("PoorNodeId", "")))
			return
	for _raw in _required:
		var _row: Dictionary = _raw
		var _itemId := str(_row.get("Id", _row.get("id", "")))
		var _qty := int(_row.get("Value", _row.get("count", 1)))
		if not _itemId.is_empty() and _qty > 0:
			DataMgr.Instance.TakeItem(_itemId, _qty)
			QuestMgr.AdvanceCollect(_questId, _itemId, _qty)
	var _rewards := QuestMgr.ClaimRewards(_questId)
	if not _rewards.is_empty():
		Toast("交付完成：" + "、".join(_rewards))
	else:
		Toast("物资已交付")
	ShowRequestNode(doc, str(trigger.get("DoneNodeId", trigger.get("NextNodeId", ""))))


# showrequestnode .
func ShowRequestNode(doc: Dictionary, nodeId: String) -> void:
	var _node := DialogueNode(doc, nodeId)
	if _node.is_empty():
		return
	var _speaker := str(_node.get("SpeakerName", ""))
	var _view = UIMgr.Instance.OpenPopup(&"dialogue", DialogueArgs(_node, _speaker, NodePortrait(_node, "")))
	if _view == null:
		return
	Kernel.Events.Dispatch(Topics.DIALOGUE_STARTED, {"object": {}})
	_view.connect(&"OptionSelected", func(_index: int, option: Dictionary) -> void:
		Follow(_view, doc, option, _speaker, ""))
	_view.connect(&"Continued", func() -> void:
		Follow(_view, doc, {}, _speaker, ""))


# run面板 .
func RunPanel(trigger: Dictionary) -> void:
	var _panelId := str(trigger.get("PanelId", "")).strip_edges()
	if _panelId.is_empty():
		Toast("事件没有配置面板编号")
		return
	var _rawArgs: Variant = trigger.get("PanelArgs", {})
	var _args: Dictionary = _rawArgs if _rawArgs is Dictionary else {}
	Kernel.Events.Dispatch(Topics.PANEL_OPEN_REQUESTED, {"panel": _panelId, "args": _args})


# runreward .
func RunReward(trigger: Dictionary) -> void:
	var _parts: Array = []
	if DataMgr.IsLive():
		for _raw in (trigger.get("Rewards", []) as Array):
			if not (_raw is Dictionary):
				continue
			var _row: Dictionary = _raw
			var _kind := str(_row.get("Type", "")).strip_edges().to_lower()
			var _value := int(_row.get("Value", 0))
			var _needsValue := _kind in ["gold", "item", "talentPoint", "manualPoint", "spirit"]
			if _needsValue and _value <= 0:
				continue
			match _kind:
				"gold":
					DataMgr.Instance.AddCurrency("gold", _value)
					_parts.append("金币 %d" % _value)
				"item":
					var _itemId := str(_row.get("Id", ""))
					if not _itemId.is_empty():
						DataMgr.Instance.AddItem(_itemId, _value)
						_parts.append("%s ×%d" % [ItemName(_itemId), _value])
				"skill":
					var _skillId := str(_row.get("Id", ""))
					if MetaMgr.IsLive():
						var _result: Dictionary = MetaMgr.Instance.LearnSkill(_skillId)
						if bool(_result.get("ok", false)):
							_parts.append("技能 %s" % str(_result.get("name", _skillId)))
						else:
							_parts.append("技能未发放：%s" % str(_result.get("message", _skillId)))
					else:
						_parts.append("技能未发放：养成模块未装载")
				"manual":
					var _heartId := str(_row.get("Id", "")).strip_edges()
					if _heartId.is_empty():
						continue
					if MetaMgr.IsLive():
						var _leaderId := LeaderHeroId()
						var _heartResult: Dictionary = MetaMgr.Instance.LearnHeartMethod(_leaderId, _heartId)
						if bool(_heartResult.get("ok", false)):
							_parts.append("心法 %s（%s）" % [str(_heartResult.get("name", _heartId)), _leaderId])
						else:
							_parts.append("心法未传授：%s" % str(_heartResult.get("message", _heartId)))
					else:
						_parts.append("心法未传授：养成模块未装载")
				"talentPoint", "manualPoint", "spirit":
					DataMgr.Instance.AddCurrency(_kind, _value)
					_parts.append("%s %d" % [_kind, _value])
				_:
					_parts.append("%s 未接" % _kind)
	Toast("奖励：" + ("、".join(_parts) if not _parts.is_empty() else "空"))


# run战斗 .
func RunBattle(trigger: Dictionary) -> void:
	var _enemies: Array = trigger.get("Enemies", [])
	if _enemies.is_empty():
		Toast("战斗触发：没有敌人")
		return
	Kernel.Events.Dispatch(Topics.BATTLE_REQUESTED, {
		"title": str(trigger.get("Name", "事件战斗")),
		"enemies": _enemies,
		"level": maxi(1, int(trigger.get("Level", 1))),
		"loot": "battleCommon",
		"lootCount": 1,
		"seed": Time.get_ticks_usec(),
		"source": "dialogue",
		"controlledId": ControlledId,
	})


# 对话的队长：优先当前主控角色，缺省取队伍队长；NPC 传授的心法只记到该角色名下 .
func LeaderHeroId() -> String:
	if not MetaMgr.IsLive():
		return ""
	if not ControlledId.is_empty() and bool(MetaMgr.Instance.OwnsHero(ControlledId)):
		return ControlledId
	return str(MetaMgr.Instance.CaptainId())


# controlled编号从世界 .
func ControlledIdFromWorld() -> String:
	var _world := get_tree().current_scene
	if _world == null:
		return ""
	# 主控 id 归世界队伍件（第 5 步）：只读组合根的公开入口，不再反射私有字段。
	if _world.has_method("ControlledIdNow"):
		return str(_world.call("ControlledIdNow"))
	return ""


# toast .
func Toast(text: String) -> void:
	if UIMgr.IsLive():
		UIMgr.Instance.Toast(text)


# item名字 .
func ItemName(itemId: String) -> String:
	if DataMgr.IsLive():
		var _def: Dictionary = DataMgr.Instance.Item(itemId)
		if not _def.is_empty():
			return str(_def.get("name", itemId))
	return itemId


# dialogueargs .
func DialogueArgs(node: Dictionary, speaker: String, portrait: String) -> Dictionary:
	var _args := {
		"speaker": str(node.get("SpeakerName", speaker)) if not node.is_empty() else speaker,
		"text": str(node.get("Text", "")) if not node.is_empty() else "（对话节点缺失）",
		"options": DialogueOptions(node),
	}
	if not portrait.is_empty():
		_args["portraitPath"] = portrait
	return _args


# dialogue选项 .
func DialogueOptions(node: Dictionary) -> Array:
	var _options: Array = []
	if node.is_empty():
		return _options
	var _rawOptions: Variant = node.get("Options", [])
	if _rawOptions is Array:
		for _raw in _rawOptions:
			if _raw is Dictionary:
				var _option: Dictionary = _raw
				var _nextRaw: Variant = _option.get("NextNodeId", null)
				var _triggerRaw: Variant = _option.get("TriggerEventId", null)
				_options.append({
					"text": str(_option.get("Text", "")),
					"NextNodeId": str(_nextRaw) if _nextRaw != null else "",
					"TriggerEventId": str(_triggerRaw) if _triggerRaw != null else "",
				})
	return _options


# node立绘 .
func NodePortrait(node: Dictionary, fallback: String) -> String:
	var _raw: Variant = node.get("PortraitPath", null)
	var _path := str(_raw) if _raw is String else ""
	if _path.is_empty():
		_path = fallback
	if _path.begins_with("art/"):
		_path = AssetGateway.BundledPath(_path)
	return _path if _path.begins_with("res://") else ""


# dialoguedoc .
func DialogueDoc(dialogueId: String) -> Dictionary:
	if dialogueId.is_empty():
		return {}
	var _path := DIALOGUE_DIR + dialogueId + ".json"
	if not FileAccess.file_exists(_path):
		return {}
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
	return _parsed if _parsed is Dictionary else {}


# dialoguenode .
func DialogueNode(doc: Dictionary, nodeId: String) -> Dictionary:
	if doc.is_empty() or nodeId.is_empty():
		return {}
	var _nodes: Variant = doc.get("Nodes", {})
	if not (_nodes is Dictionary):
		return {}
	var _raw: Variant = (_nodes as Dictionary).get(nodeId, {})
	return _raw if _raw is Dictionary else {}


# 立绘取对话节点里的 PortraitPath，没有就回 NPC 行的 portrait .
func NpcPortrait(data: Dictionary, node: Dictionary) -> String:
	var _path := ""
	var _nodePortrait: Variant = node.get("PortraitPath", null)
	if _nodePortrait is String and not (_nodePortrait as String).is_empty():
		_path = _nodePortrait
	elif data.get("portrait", "") is String:
		_path = str(data.get("portrait", ""))
	if _path.begins_with("art/"):
		_path = AssetGateway.BundledPath(_path)
	return _path if _path.begins_with("res://") else ""