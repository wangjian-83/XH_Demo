extends Node

# NPC 对话与事件宿主, 接收 NPC 对话请求, 打开对话视图, 按选项或继续推进, 最后执行事件触发

# 对话配置目录, 存放各 NPC 的对话 JSON 文件
const DIALOGUE_DIR := "res://Assets/Config/data/dialogues/"

# 当前受控角色的编号, 用于把心法奖励记到主控英雄名下
var ControlledId := ""


# 装配对话宿主, 订阅 NPC 对话请求事件
func Setup() -> void:
	Kernel.Events.Subscribe(Topics.NPC_TALK_REQUESTED, OnNpcTalk, 0, false, self)


# 处理 NPC 对话请求, 读取对话配置并打开对话视图或直接执行事件
func OnNpcTalk(payload: Variant) -> void:
	if not (payload is Dictionary) or not UIMgr.IsLive():
		return
	# 请求负载转成字典使用
	var _data: Dictionary = payload
	ControlledId = str(_data.get("controlledId", "")).strip_edges()
	if ControlledId.is_empty():
		ControlledId = ControlledIdFromWorld()
	# 取请求里指定的对话编号
	var _dialogueId := str(_data.get("dialogue", ""))
	if _dialogueId.is_empty():
		UIMgr.Instance.Toast("这个 NPC 还没有配置对话或功能")
		return
	# 读取对话配置。
	var _doc := DialogueDoc(_dialogueId)
	if _doc.is_empty():
		UIMgr.Instance.Toast("对话文件缺失：" + _dialogueId)
		return
	# 取直接触发的事件编号
	var _direct := str(_data.get("directTrigger", ""))
	if not _direct.is_empty():
		RunTrigger(_doc, _direct)
		return
	# 取对话的起始节点
	var _node := DialogueNode(_doc, str(_doc.get("StartNodeId", "")))
	if _node.is_empty():
		UIMgr.Instance.Toast("对话没有起始节点：" + _dialogueId)
		return
	# 取请求里带的说话人名字
	var _speaker := str(_data.get("name", ""))
	# 解析 NPC 立绘路径
	var _portrait := NpcPortrait(_data, _node)
	# 打开对话弹窗并拿到视图实例
	var _view = UIMgr.Instance.OpenPopup(&"dialogue", DialogueArgs(_node, _speaker, _portrait))
	if _view == null:
		return
	# 通知对话已开始并连接视图的选项/继续/关闭回调
	Kernel.Events.Dispatch(Topics.DIALOGUE_STARTED, {"object": _data.get("object", {})})
	_view.connect(&"OptionSelected", func(_index: int, option: Dictionary) -> void:
		Follow(_view, _doc, option, _speaker, _portrait))
	_view.connect(&"Continued", func() -> void:
		Follow(_view, _doc, {}, _speaker, _portrait))
	_view.connect(&"Closed", func(_view, _result: Dictionary) -> void:
		Kernel.Events.Dispatch(Topics.DIALOGUE_ENDED, {"object": _data.get("object", {})}))


# 对话推进, 执行选项触发的事件或渲染下一个对话节点
func Follow(view, doc: Dictionary, option: Dictionary, speaker: String, portrait: String) -> void:
	if view == null or not is_instance_valid(view):
		return
	# 选项上挂的事件触发编号
	var _triggerRaw: Variant = option.get("TriggerEventId", null)
	# 事件编号为空时统一成空串
	var _triggerId := str(_triggerRaw) if _triggerRaw != null else ""
	if not _triggerId.is_empty():
		view.Close()
		RunTrigger(doc, _triggerId)
		return
	# 选项指向的下一个节点编号
	var _nextRaw: Variant = option.get("NextNodeId", null)
	# 下一个节点编号统一成字符串
	var _nextId := str(_nextRaw) if _nextRaw != null else ""
	# 读取下一个对话节点
	var _nextNode := DialogueNode(doc, _nextId)
	if _nextNode.is_empty():
		view.Close()
		return
	# 取下一个节点的说话人名字
	var _nextSpeaker := str(_nextNode.get("SpeakerName", ""))
	if _nextSpeaker.is_empty():
		_nextSpeaker = speaker
	view.call("Render", _nextSpeaker, str(_nextNode.get("Text", "")),
		DialogueOptions(_nextNode), "left", NodePortrait(_nextNode, portrait))


# 执行对话里的事件触发器, 按类型分发奖励/战斗/传送/面板/任务等
func RunTrigger(doc: Dictionary, triggerId: String) -> void:
	# 对话配置里的事件触发器表。
	var _triggers: Variant = doc.get("EditorTriggers", {})
	if not (_triggers is Dictionary):
		return
	# 按编号取事件配置
	var _raw: Variant = (_triggers as Dictionary).get(triggerId, {})
	if not (_raw is Dictionary):
		Toast("事件不存在：" + triggerId)
		return
	# 事件配置转成字典使用
	var _trigger: Dictionary = _raw
	match str(_trigger.get("Type", "")).strip_edges().to_lower():
		"reward":
			RunReward(_trigger)
		"battle":
			RunBattle(_trigger)
		"teleport":
			# 传送目标格横坐标, 至少为 1
			var _x := maxi(1, int(_trigger.get("X", 1)))
			# 传送目标格纵坐标, 至少为 1
			var _y := maxi(1, int(_trigger.get("Y", 1)))
			Kernel.Events.Dispatch(Topics.TELEPORT_REQUESTED, {"cell": Vector2i(_x - 1, _y - 1)})
		"panel":
			RunPanel(_trigger)
		"imprison":
			Toast("禁锢触发（执行器未接）")
		"quest":
			# 任务事件里的任务编号
			var _questId := str(_trigger.get("QuestId", "")).strip_edges()
			if _questId.is_empty():
				Toast("任务触发没有配置任务编号")
				return
			# 任务掉落倍率, 最少为 1
			var _lootBonus := maxf(float(_trigger.get("LootBonus", 2.0)), 1.0)
			# 接取任务并拿到结果
			var _result: Dictionary = QuestMgr.AcceptQuest(_questId, _lootBonus)
			Toast(str(_result.get("message", "任务接取失败")))
		"request":
			RunRequest(doc, _trigger)
		_:
			Toast("事件类型未接：" + str(_trigger.get("Type", "")))


# 执行任务交付事件, 校验任务与需求物品并发放奖励
func RunRequest(doc: Dictionary, trigger: Dictionary) -> void:
	# 交付事件里的任务编号
	var _questId := str(trigger.get("QuestId", "")).strip_edges()
	if _questId.is_empty():
		Toast("交付触发没有配置任务编号")
		return
	if not QuestMgr.CanTurnIn(_questId):
		Toast("任务目标还没完成")
		return
	# 交付需要扣除的物品列表
	var _required: Array = []
	# 事件里手写配置的需求物品
	var _rawRequired: Variant = trigger.get("ReqItems", [])
	if _rawRequired is Array:
		# 逐项筛选事件里配置的需求物品
		for _raw in _rawRequired:
			if _raw is Dictionary:
				_required.append(_raw)
	if _required.is_empty():
		# 事件没配物品时改用任务自身的收集需求
		for _raw in QuestMgr.CollectRequirements(_questId):
			if _raw is Dictionary:
				_required.append(_raw)
	# 先检查玩家背包是否带齐需求物品
	for _raw in _required:
		# 单条需求物品记录
		var _row: Dictionary = _raw
		# 需求物品编号
		var _itemId := str(_row.get("Id", _row.get("id", "")))
		# 需求物品数量
		var _qty := int(_row.get("Value", _row.get("count", 1)))
		if _itemId.is_empty() or _qty <= 0:
			continue
		if not DataMgr.IsLive() or DataMgr.Instance.CountItem(_itemId) < _qty:
			# 物品不足分支, 空值或 null 都视为未配置
			var _poorRaw: Variant = trigger.get("PoorNodeId", null)
			ShowRequestNode(doc, str(_poorRaw) if _poorRaw != null else "")
			return
	# 校验通过后正式扣除需求物品
	for _raw in _required:
		# 单条待扣除物品记录
		var _row: Dictionary = _raw
		# 待扣除物品编号
		var _itemId := str(_row.get("Id", _row.get("id", "")))
		# 待扣除物品数量
		var _qty := int(_row.get("Value", _row.get("count", 1)))
		if not _itemId.is_empty() and _qty > 0:
			DataMgr.Instance.TakeItem(_itemId, _qty)
			QuestMgr.AdvanceCollect(_questId, _itemId, _qty)
	# 领取任务奖励列表
	var _rewards: Array = await QuestMgr.ClaimRewards(_questId)
	if not _rewards.is_empty():
		Toast("交付完成：" + " / ".join(_rewards))
	else:
		Toast("物资已交付")
	# 交付完成分支, DoneNodeId 空或 null 时回退到 NextNodeId
	var _doneRaw: Variant = trigger.get("DoneNodeId", null)
	var _doneId := str(_doneRaw) if _doneRaw != null else ""
	if _doneId.strip_edges().is_empty():
		var _nextRaw: Variant = trigger.get("NextNodeId", null)
		_doneId = str(_nextRaw) if _nextRaw != null else ""
	ShowRequestNode(doc, _doneId)


# 打开交付结果对话节点, 并接好后续选项与继续的回调
func ShowRequestNode(doc: Dictionary, nodeId: String) -> void:
	# 读取指定的结果对话节点
	var _node := DialogueNode(doc, nodeId)
	if _node.is_empty():
		return
	# 结果节点的说话人名字
	var _speaker := str(_node.get("SpeakerName", ""))
	# 打开结果对话弹窗
	var _view = UIMgr.Instance.OpenPopup(&"dialogue", DialogueArgs(_node, _speaker, NodePortrait(_node, "")))
	if _view == null:
		return
	Kernel.Events.Dispatch(Topics.DIALOGUE_STARTED, {"object": {}})
	_view.connect(&"OptionSelected", func(_index: int, option: Dictionary) -> void:
		Follow(_view, doc, option, _speaker, ""))
	_view.connect(&"Continued", func() -> void:
		Follow(_view, doc, {}, _speaker, ""))


# 执行面板事件, 向界面层派发打开面板的请求
func RunPanel(trigger: Dictionary) -> void:
	# 事件里指定的面板编号
	var _panelId := str(trigger.get("PanelId", "")).strip_edges()
	if _panelId.is_empty():
		Toast("事件没有配置面板编号")
		return
	# 打开面板时附带的参数
	var _rawArgs: Variant = trigger.get("PanelArgs", {})
	# 面板参数统一成字典
	var _args: Dictionary = _rawArgs if _rawArgs is Dictionary else {}
	Kernel.Events.Dispatch(Topics.PANEL_OPEN_REQUESTED, {"panel": _panelId, "args": _args})


# 执行奖励事件, 按类型发放金币/物品/技能/心法/点数并提示结果
func RunReward(trigger: Dictionary) -> void:
	# 奖励结果文本片段列表
	var _parts: Array = []
	if DataMgr.IsLive():
		# 逐条处理事件配置的奖励项
		for _raw in (trigger.get("Rewards", []) as Array):
			if not (_raw is Dictionary):
				continue
			# 单条奖励配置记录
			var _row: Dictionary = _raw
			# 奖励类型名称: 原样优先匹配驼峰写法, 全小写写法兜底
			var _kindRaw := str(_row.get("Type", "")).strip_edges()
			var _kind := _kindRaw if _kindRaw in ["talentPoint", "manualPoint", "spirit"] else _kindRaw.to_lower()
			# 奖励数值
			var _value := int(_row.get("Value", 0))
			# 这些奖励类型必须配置正数数值
			var _needsValue := _kind in ["gold", "item", "talentPoint", "manualPoint", "spirit"]
			if _needsValue and _value <= 0:
				continue
			match _kind:
				"gold":
					DataMgr.Instance.AddCurrency("gold", _value)
					_parts.append("金币 %d" % _value)
				"item":
					# 奖励物品编号
					var _itemId := str(_row.get("Id", ""))
					if not _itemId.is_empty():
						DataMgr.Instance.AddItem(_itemId, _value)
						_parts.append("%s ×%d" % [ItemName(_itemId), _value])
				"skill":
					# 奖励技能编号
					var _skillId := str(_row.get("Id", ""))
					if MetaMgr.IsLive():
						# 学习技能并拿到结果
						var _result: Dictionary = MetaMgr.Instance.LearnSkill(_skillId)
						if bool(_result.get("ok", false)):
							_parts.append("技能 %s" % str(_result.get("name", _skillId)))
						else:
							_parts.append("技能未发放：%s" % str(_result.get("message", _skillId)))
					else:
						_parts.append("技能未发放：养成模块未装载")
				"manual":
					# 奖励心法编号
					var _heartId := str(_row.get("Id", "")).strip_edges()
					if _heartId.is_empty():
						continue
					if MetaMgr.IsLive():
						# 取传授心法的队长角色编号
						var _leaderId := LeaderHeroId()
						# 传授心法并拿到结果
						var _heartResult: Dictionary = MetaMgr.Instance.LearnHeartMethod(_leaderId, _heartId)
						if bool(_heartResult.get("ok", false)):
							_parts.append("心法 %s（%s）" % [str(_heartResult.get("name", _heartId)), _leaderId])
						else:
							_parts.append("心法未传授：%s" % str(_heartResult.get("message", _heartId)))
					else:
						_parts.append("心法未传授：养成模块未装载")
				# 天赋点/心法点/灵力奖励直接加到对应货币
				"talentPoint", "manualPoint", "spirit":
					DataMgr.Instance.AddCurrency(_kind, _value)
					_parts.append("%s %d" % [_kind, _value])
				_:
					_parts.append("%s 未接" % _kind)
	Toast("奖励：" + (" / ".join(_parts) if not _parts.is_empty() else "空"))


# 执行战斗事件, 向战斗模块派发带敌人与等级的战斗请求
func RunBattle(trigger: Dictionary) -> void:
	# 战斗事件的敌人配置列表
	var _enemies: Array = trigger.get("Enemies", [])
	if _enemies.is_empty():
		Toast("战斗触发：没有敌人")
		return
	# 派发战斗请求, 带上标题/敌人/等级/掉落与随机种子
	Kernel.Events.Dispatch(Topics.BATTLE_REQUESTED, {
		"title": str(trigger.get("Name", "事件战斗")),
		"enemies": _enemies,
		# 战斗等级/掉落/种子和受控角色编号
		"level": maxi(1, int(trigger.get("Level", 1))),
		"loot": "battleCommon",
		"lootCount": 1,
		"seed": Time.get_ticks_usec(),
		"source": "dialogue",
		"controlledId": ControlledId,
	})


# 取对话里的队长角色编号, 优先当前主控英雄, 缺省取队伍队长, NPC 传授的心法只记到该角色名下
func LeaderHeroId() -> String:
	if not MetaMgr.IsLive():
		return ""
	if not ControlledId.is_empty() and bool(MetaMgr.Instance.OwnsHero(ControlledId)):
		return ControlledId
	return str(MetaMgr.Instance.CaptainId())


# 从当前世界场景读取主控角色编号
func ControlledIdFromWorld() -> String:
	# 取当前世界场景根节点
	var _world := get_tree().current_scene
	if _world == null:
		return ""
	# 主控编号归世界队伍件管理, 这里只调用组合根的公开入口读取, 不反射私有字段
	if _world.has_method("ControlledIdNow"):
		return str(_world.call("ControlledIdNow"))
	return ""


# 弹出界面轻提示, 界面模块未就绪时直接忽略
func Toast(text: String) -> void:
	if UIMgr.IsLive():
		UIMgr.Instance.Toast(text)


# 按物品编号取物品名, 查不到时原样返回编号
func ItemName(itemId: String) -> String:
	if DataMgr.IsLive():
		# 读取物品定义表
		var _def: Dictionary = DataMgr.Instance.Item(itemId)
		if not _def.is_empty():
			return str(_def.get("name", itemId))
	return itemId


# 组装对话视图参数, 包含说话人/正文/选项和立绘路径
func DialogueArgs(node: Dictionary, speaker: String, portrait: String) -> Dictionary:
	# 组装对话视图需要的参数字典
	var _args := {
		"speaker": str(node.get("SpeakerName", speaker)) if not node.is_empty() else speaker,
		"text": str(node.get("Text", "")) if not node.is_empty() else "（对话节点缺失）",
		"options": DialogueOptions(node),
	}
	if not portrait.is_empty():
		_args["portraitPath"] = portrait
	return _args


# 把对话节点的选项整理成界面层使用的数组
func DialogueOptions(node: Dictionary) -> Array:
	# 整理后的选项数组
	var _options: Array = []
	if node.is_empty():
		return _options
	# 节点里配置的原始选项列表
	var _rawOptions: Variant = node.get("Options", [])
	if _rawOptions is Array:
		# 逐条筛选有效的选项配置
		for _raw in _rawOptions:
			if _raw is Dictionary:
				# 单条选项配置记录
				var _option: Dictionary = _raw
				# 选项指向的下一个节点编号
				var _nextRaw: Variant = _option.get("NextNodeId", null)
				# 选项触发的事件编号
				var _triggerRaw: Variant = _option.get("TriggerEventId", null)
				_options.append({
					"text": str(_option.get("Text", "")),
					"NextNodeId": str(_nextRaw) if _nextRaw != null else "",
					"TriggerEventId": str(_triggerRaw) if _triggerRaw != null else "",
				})
	return _options


# 取对话节点立绘路径, 节点没配时用传入的备用路径
func NodePortrait(node: Dictionary, fallback: String) -> String:
	# 节点上配置的立绘路径
	var _raw: Variant = node.get("PortraitPath", null)
	# 立绘路径转成字符串
	var _path := str(_raw) if _raw is String else ""
	if _path.is_empty():
		_path = fallback
	if _path.begins_with("art/"):
		_path = AssetGateway.BundledPath(_path)
	return _path if _path.begins_with("res://") else ""


# 按对话编号读取对话配置，文件不存在或格式不对就返回空字典。
func DialogueDoc(dialogueId: String) -> Dictionary:
	if dialogueId.is_empty():
		return {}
	# 拼出对话配置文件路径
	var _path := DIALOGUE_DIR + dialogueId + ".json"
	if not FileAccess.file_exists(_path):
		return {}
	# 解析对话文件内容
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
	return _parsed if _parsed is Dictionary else {}


# 从对话配置里按编号取节点字典，找不到返回空字典。
func DialogueNode(doc: Dictionary, nodeId: String) -> Dictionary:
	if doc.is_empty() or nodeId.is_empty():
		return {}
	# 配置里的节点表。
	var _nodes: Variant = doc.get("Nodes", {})
	if not (_nodes is Dictionary):
		return {}
	# 按编号取出节点配置
	var _raw: Variant = (_nodes as Dictionary).get(nodeId, {})
	return _raw if _raw is Dictionary else {}


# 优先取对话节点里的立绘路径, 没有就用 NPC 数据行的立绘路径
func NpcPortrait(data: Dictionary, node: Dictionary) -> String:
	# 解析出的立绘路径
	var _path := ""
	# 节点上配置的立绘路径
	var _nodePortrait: Variant = node.get("PortraitPath", null)
	if _nodePortrait is String and not (_nodePortrait as String).is_empty():
		_path = _nodePortrait
	elif data.get("portrait", "") is String:
		_path = str(data.get("portrait", ""))
	if _path.begins_with("art/"):
		_path = AssetGateway.BundledPath(_path)
	return _path if _path.begins_with("res://") else ""