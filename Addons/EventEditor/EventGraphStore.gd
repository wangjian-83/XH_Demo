@tool
extends RefCounted

## 事件图数据存储 / 校验。
## 不继承 EditorPlugin，也不使用编辑器专属 API，因此可以在 headless 测试里直接实例化。
## 数据格式沿用主项目 mdgzfqcl-gd 的对话 JSON，并附加 EditorPos / EditorTriggers。

const TRIGGER_TYPES := ["battle", "reward", "teleport", "imprison", "quest", "panel", "root"]
const ROOT_TYPE := "root"
const IMPRISON_MODES := ["time", "turn"]

const CONSTRAINT_TYPES := ["level", "character", "item", "skill", "talent", "manual"]
const CONSTRAINT_NUMERIC := ["level"]
const CONSTRAINT_LABELS := {
	"level": "等级",
	"character": "角色",
	"item": "物品（必须有）",
	"skill": "技能",
	"talent": "天赋",
	"manual": "心法",
}
const CONSTRAINT_TABLES := {
	"character": "heroes",
	"item": "items",
	"skill": "skills",
	"talent": "talents",
	"manual": "heartMethods",
}

const REWARD_TYPES := ["gold", "item", "character", "talent", "manual", "talentPoint", "skill", "manualPoint", "spirit"]
const REWARD_NUMERIC := ["gold", "talentPoint", "manualPoint", "spirit"]
const REWARD_LABELS := {
	"gold": "金币",
	"item": "物品",
	"character": "角色",
	"talent": "天赋",
	"talentPoint": "天赋点",
	"manual": "心法",
	"manualPoint": "心法点",
	"skill": "技能",
	"spirit": "灵气",
}
const REWARD_TABLES := {
	"item": "items",
	"character": "heroes",
	"skill": "skills",
	"talent": "talents",
	"manual": "heartMethods",
}

const GRAPH_KEYS := ["Tag", "StartNodeId", "Nodes", "EditorTriggers"]
const NODE_KEYS := ["Id", "SpeakerName", "Text", "PortraitPath", "UIType", "NextNodeId", "Options", "EditorPos"]
const OPTION_KEYS := ["Text", "NextNodeId", "TriggerEventId"]
const TRIGGER_KEYS := ["Id", "Type", "Name", "Gold", "Items", "Rewards", "Constraints", "Enemies", "Level", "Require", "MaxRounds", "X", "Y", "Mode", "Time", "Turns", "QuestId", "PanelId", "PanelArgs", "NextNodeId", "NextTriggerId", "EditorPos"]
## 战斗结局匹配口径（统一 outcome 三值）：Require 空 = 不要求。
const BATTLE_REQUIRES := ["victory", "defeat", "timeout"]

const DEFAULT_NODE_POS := [120, 120]
const DEFAULT_TRIGGER_POS := [420, 120]


# ------------------------------------------------------------------ 构造

func NewDialogue(tag: String) -> Dictionary:
	var _cleanTag := tag.strip_edges()
	var _node := NewDialogueNode("n1", DEFAULT_NODE_POS, _cleanTag, "")
	var _root := NewTrigger("root", ROOT_TYPE, "初始", [120, 40])
	_root["NextNodeId"] = "n1"
	return {
		"Tag": _cleanTag,
		"StartNodeId": "n1",
		"Nodes": {"n1": _node},
		"EditorTriggers": {"root": _root},
	}


func NewDialogueNode(id: String, pos: Array = [], speaker: String = "", text: String = "") -> Dictionary:
	var _position := pos if not pos.is_empty() else DEFAULT_NODE_POS
	return {
		"Id": id,
		"SpeakerName": speaker,
		"Text": text,
		"PortraitPath": null,
		"UIType": 0,
		"NextNodeId": null,
		"Options": [],
		"EditorPos": NormalizePos(_position, DEFAULT_NODE_POS),
	}


func NewTrigger(id: String, type: String, displayName: String = "", pos: Array = []) -> Dictionary:
	var _triggerType := type.strip_edges().to_lower()
	var _position := pos if not pos.is_empty() else DEFAULT_TRIGGER_POS
	var _trigger := {
		"Id": id,
		"Type": _triggerType,
		"Name": displayName if not displayName.strip_edges().is_empty() else TriggerTypeName(_triggerType),
		"NextNodeId": null,
		"NextTriggerId": null,
		"EditorPos": NormalizePos(_position, DEFAULT_TRIGGER_POS),
	}
	match _triggerType:
		"battle":
			_trigger["Gold"] = 0
			_trigger["Items"] = []
			_trigger["Enemies"] = ["白泽"]
			_trigger["Level"] = 1
		"reward":
			_trigger["Rewards"] = [{"Type": "gold", "Value": 50}]
		"teleport":
			_trigger["X"] = 1
			_trigger["Y"] = 1
		"imprison":
			_trigger["Mode"] = "time"
			_trigger["Time"] = 10
			_trigger["Turns"] = 1
		"quest":
			_trigger["QuestId"] = ""
		"panel":
			_trigger["PanelId"] = ""
			_trigger["PanelArgs"] = {}
		"constraint":
			_trigger["Constraints"] = [{"Type": "level", "Value": 1}]
		"root":
			_trigger["Constraints"] = []
	return _trigger


static func TriggerTypeName(type: String) -> String:
	match type.strip_edges().to_lower():
		"battle":
			return "战斗"
		"reward":
			return "奖励"
		"teleport":
			return "传送"
		"imprison":
			return "禁锢"
		"quest":
			return "任务"
		"panel":
			return "打开功能面板"
		"root", "constraint":
			return "初始"
	return "事件"


func NextId(graph: Dictionary, prefix: String) -> String:
	var _used := {}
	for _rawKey in AsDict(graph.get("Nodes", {})).keys():
		_used[str(_rawKey)] = true
	for _rawKey in AsDict(graph.get("EditorTriggers", {})).keys():
		_used[str(_rawKey)] = true
	var _index := 1
	while _used.has("%s%d" % [prefix, _index]):
		_index += 1
	return "%s%d" % [prefix, _index]


# ------------------------------------------------------------------ 读写

func LoadFile(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("事件图文件不存在：" + path)
		return {}
	var _text := FileAccess.get_file_as_string(path)
	if _text.strip_edges().is_empty():
		push_error("事件图文件为空：" + path)
		return {}
	var _parser := JSON.new()
	if _parser.parse(_text) != OK:
		push_error("事件图数据第 %d 行解析错误：%s" % [_parser.get_error_line(), _parser.get_error_message()])
		return {}
	if not (_parser.data is Dictionary):
		push_error("事件图数据根节点必须是对象：" + path)
		return {}
	return NormalizeGraph(_parser.data)


func SaveFile(path: String, graph: Dictionary) -> bool:
	var _normalized := NormalizeGraph(graph)
	var _dirPath := path.get_base_dir()
	if not _dirPath.is_empty():
		var _error := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dirPath))
		if _error != OK and _error != ERR_ALREADY_EXISTS:
			push_error("无法创建事件图目录：" + _dirPath)
			return false
	var _file := FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		push_error("无法写入事件图：" + path)
		return false
	_file.store_string(GraphToText(_normalized))
	_file.close()
	return true


func GraphToText(graph: Dictionary) -> String:
	return JSON.stringify(NormalizeGraph(graph), "  ", false) + "\n"


func TextToGraph(text: String) -> Dictionary:
	var _parsed: Variant = JSON.parse_string(text)
	if not (_parsed is Dictionary):
		return {}
	return NormalizeGraph(_parsed)


# ------------------------------------------------------------------ 归一化（统一字段顺序）

func NormalizeGraph(raw: Variant) -> Dictionary:
	var _source := AsDict(raw)
	var _graph := {}
	_graph["Tag"] = str(_source.get("Tag", "")).strip_edges()
	_graph["StartNodeId"] = str(_source.get("StartNodeId", "")).strip_edges()
	var _nodes := {}
	var _rawNodes: Variant = _source.get("Nodes", {})
	if _rawNodes is Dictionary:
		var _nodeMap: Dictionary = _rawNodes
		for _rawKey in _nodeMap.keys():
			var _key := str(_rawKey)
			_nodes[_key] = NormalizeNode(_key, _nodeMap[_rawKey])
	_graph["Nodes"] = _nodes
	var _triggers := {}
	var _rawTriggers: Variant = _source.get("EditorTriggers", {})
	if _rawTriggers is Dictionary:
		var _triggerMap: Dictionary = _rawTriggers
		for _rawKey in _triggerMap.keys():
			var _key := str(_rawKey)
			_triggers[_key] = NormalizeTrigger(_key, _triggerMap[_rawKey])
	var _hasRoot := false
	for _rawKey in _triggers.keys():
		if str(AsDict(_triggers[_rawKey]).get("Type", "")) == ROOT_TYPE:
			_hasRoot = true
			break
	if not _hasRoot:
		var _root := NewTrigger("root", ROOT_TYPE, "初始", [120, 40])
		var _startId := str(_graph.get("StartNodeId", ""))
		if _nodes.has(_startId):
			_root["NextNodeId"] = _startId
		_triggers["root"] = _root
	var _rootKeys: Array = []
	for _rawKey in _triggers.keys():
		if str(AsDict(_triggers[_rawKey]).get("Type", "")) == ROOT_TYPE:
			_rootKeys.append(str(_rawKey))
	if _rootKeys.size() > 1:
		# 只保留一个初始节点；多余的旧约束节点回退成 constraint，交给校验提示删除。
		var _keepRoot: String = "root" if _rootKeys.has("root") else str(_rootKeys[0])
		for _rawKey in _rootKeys:
			if _rawKey != _keepRoot:
				AsDict(_triggers[_rawKey])["Type"] = "constraint"
	_graph["EditorTriggers"] = _triggers
	AppendExtras(_graph, _source, GRAPH_KEYS)
	return _graph


func NormalizeNode(key: String, raw: Variant) -> Dictionary:
	var _source := AsDict(raw)
	var _node := {}
	var _rawId: Variant = _source.get("Id", key)
	_node["Id"] = "" if _rawId == null else str(_rawId).strip_edges()
	_node["SpeakerName"] = str(_source.get("SpeakerName", ""))
	_node["Text"] = str(_source.get("Text", ""))
	var _portrait: Variant = _source.get("PortraitPath", null)
	if _portrait == null:
		_node["PortraitPath"] = null
	else:
		var _portraitText := str(_portrait).strip_edges()
		_node["PortraitPath"] = null if _portraitText.is_empty() else _portraitText
	_node["UIType"] = ToInt(_source.get("UIType", 0), 0)
	_node["NextNodeId"] = NullableId(_source.get("NextNodeId", null))
	var _options: Array = []
	for _entry in AsArray(_source.get("Options", [])):
		_options.append(NormalizeOption(_entry))
	_node["Options"] = _options
	_node["EditorPos"] = NormalizePos(_source.get("EditorPos", null), DEFAULT_NODE_POS)
	AppendExtras(_node, _source, NODE_KEYS)
	return _node


func NormalizeOption(raw: Variant) -> Dictionary:
	var _source := AsDict(raw)
	var _option := {
		"Text": str(_source.get("Text", "")),
		"NextNodeId": NullableId(_source.get("NextNodeId", null)),
		"TriggerEventId": NullableId(_source.get("TriggerEventId", null)),
	}
	AppendExtras(_option, _source, OPTION_KEYS)
	return _option


func NormalizeTrigger(key: String, raw: Variant) -> Dictionary:
	var _source := AsDict(raw)
	var _trigger := {}
	var _rawId: Variant = _source.get("Id", key)
	_trigger["Id"] = "" if _rawId == null else str(_rawId).strip_edges()
	var _triggerType := TypeOf(_source.get("Type", ""))
	if _triggerType == "constraint":
		# 旧数据：约束节点并入初始节点。
		_triggerType = ROOT_TYPE
	_trigger["Type"] = _triggerType
	_trigger["Name"] = str(_source.get("Name", ""))
	match _triggerType:
		"battle":
			_trigger["Gold"] = ToInt(_source.get("Gold", 0), 0)
			_trigger["Items"] = NormalizeItems(_source.get("Items", []))
			_trigger["Enemies"] = NormalizeEnemies(_source.get("Enemies", []))
			_trigger["Level"] = ToInt(_source.get("Level", 1), 1)
			# 统一结局契约：Require 声明要哪种结局（victory/defeat/timeout，空 = 不要求），
			# MaxRounds = 本场回合上限（0 = 不限；打满按超时收场）。
			var _require := str(_source.get("Require", "")).strip_edges().to_lower()
			_trigger["Require"] = _require if _require in BATTLE_REQUIRES else ""
			_trigger["MaxRounds"] = maxi(0, ToInt(_source.get("MaxRounds", 0), 0))
		"reward":
			_trigger["Rewards"] = NormalizeRewards(_source)
		"teleport":
			_trigger["X"] = ToInt(_source.get("X", 1), 1)
			_trigger["Y"] = ToInt(_source.get("Y", 1), 1)
		"imprison":
			var _mode := str(_source.get("Mode", "time")).strip_edges().to_lower()
			_trigger["Mode"] = _mode if IMPRISON_MODES.has(_mode) else "time"
			_trigger["Time"] = ToInt(_source.get("Time", 10), 10)
			_trigger["Turns"] = ToInt(_source.get("Turns", 1), 1)
		"quest":
			_trigger["QuestId"] = str(_source.get("QuestId", "")).strip_edges()
		"panel":
			_trigger["PanelId"] = str(_source.get("PanelId", "")).strip_edges()
			var _panelArgs: Variant = _source.get("PanelArgs", {})
			_trigger["PanelArgs"] = (_panelArgs as Dictionary).duplicate(true) if _panelArgs is Dictionary else {}
		"constraint":
			_trigger["Constraints"] = NormalizeConstraints(_source)
		"root":
			_trigger["Constraints"] = NormalizeConstraints(_source)
		_:
			for _field in ["Gold", "Items", "Enemies", "Level", "X", "Y", "Mode", "Time", "Turns"]:
				if _source.has(_field):
					_trigger[_field] = _source[_field]
	_trigger["NextNodeId"] = NullableId(_source.get("NextNodeId", null))
	_trigger["NextTriggerId"] = NullableId(_source.get("NextTriggerId", null))
	_trigger["EditorPos"] = NormalizePos(_source.get("EditorPos", null), DEFAULT_TRIGGER_POS)
	AppendExtras(_trigger, _source, TRIGGER_KEYS)
	return _trigger


func NormalizeItems(raw: Variant) -> Array:
	var _items: Array = []
	for _entry in AsArray(raw):
		_items.append(NormalizeItem(_entry))
	return _items


func NormalizeEnemies(raw: Variant) -> Array:
	var _enemies: Array = []
	for _entry in AsArray(raw):
		var _enemyText := str(_entry).strip_edges()
		if not _enemyText.is_empty():
			_enemies.append(_enemyText)
	return _enemies


func NormalizeRewards(source: Dictionary) -> Array:
	var _rows: Array = []
	var _raw: Variant = source.get("Rewards", [])
	if _raw is Array and not (_raw as Array).is_empty():
		for _entry in _raw:
			var _row := NormalizeRewardRow(_entry)
			if not _row.is_empty():
				_rows.append(_row)
		return _rows
	# 旧数据迁移：Gold / Items 转成奖励条目。
	var _gold := ToInt(source.get("Gold", 0), 0)
	if _gold > 0:
		_rows.append({"Type": "gold", "Value": _gold})
	for _entry in AsArray(source.get("Items", [])):
		var _item := NormalizeItem(_entry)
		var _itemId := str(_item.get("id", "")).strip_edges()
		if not _itemId.is_empty():
			_rows.append({"Type": "item", "Id": _itemId, "Value": ToInt(_item.get("qty", 1), 1)})
	return _rows


func NormalizeRewardRow(raw: Variant) -> Dictionary:
	var _source := AsDict(raw)
	var _typeText := TypeOf(_source.get("Type", ""))
	if not REWARD_TYPES.has(_typeText):
		return {"Type": _typeText}
	var _row := {"Type": _typeText}
	if REWARD_NUMERIC.has(_typeText):
		_row["Value"] = ToInt(_source.get("Value", 0), 0)
	elif _typeText == "item":
		_row["Id"] = NullableId(_source.get("Id", null))
		_row["Value"] = ToInt(_source.get("Value", 1), 1)
	else:
		_row["Id"] = NullableId(_source.get("Id", null))
	return _row


func NormalizeConstraints(source: Dictionary) -> Array:
	var _rows: Array = []
	for _entry in AsArray(source.get("Constraints", [])):
		var _row := NormalizeConstraintRow(_entry)
		if not _row.is_empty():
			_rows.append(_row)
	return _rows


func NormalizeConstraintRow(raw: Variant) -> Dictionary:
	var _source := AsDict(raw)
	var _typeText := TypeOf(_source.get("Type", ""))
	if not CONSTRAINT_TYPES.has(_typeText):
		return {"Type": _typeText}
	var _row := {"Type": _typeText}
	if CONSTRAINT_NUMERIC.has(_typeText):
		_row["Value"] = ToInt(_source.get("Value", 0), 0)
	else:
		_row["Id"] = NullableId(_source.get("Id", null))
	return _row


func NormalizeItem(raw: Variant) -> Dictionary:
	var _item := {}
	if raw is Dictionary:
		var _source: Dictionary = raw
		_item["id"] = str(_source.get("id", ""))
		_item["qty"] = ToInt(_source.get("qty", 1), 1)
		AppendExtras(_item, _source, ["id", "qty"])
	elif raw is String:
		_item["id"] = raw
		_item["qty"] = 1
	else:
		_item["id"] = ""
		_item["qty"] = 1
	return _item


func AppendExtras(target: Dictionary, source: Dictionary, known: Array) -> void:
	for _key in source.keys():
		var _keyText := str(_key)
		if known.has(_keyText) or target.has(_keyText):
			continue
		target[_key] = source[_key]


# ------------------------------------------------------------------ 校验

func Validate(graph: Dictionary) -> Array:
	var _errors: Array = []
	if graph.is_empty():
		_errors.append("图数据为空")
		return _errors
	var _tag := str(graph.get("Tag", "")).strip_edges()
	if _tag.is_empty():
		_errors.append("标签不能为空")
	var _nodes := AsDict(graph.get("Nodes", {}))
	var _triggers := AsDict(graph.get("EditorTriggers", {}))
	var _rootId := ""
	var _rootCount := 0
	for _rawKey in _triggers.keys():
		if TypeOf(AsDict(_triggers[_rawKey]).get("Type", "")) == ROOT_TYPE:
			_rootCount += 1
			_rootId = str(_rawKey)
	if _rootCount == 0:
		_errors.append("缺少初始节点")
	elif _rootCount > 1:
		_errors.append("初始节点只能有一个")
	if not _rootId.is_empty():
		var _rootTrigger := AsDict(_triggers[_rootId])
		if IdOrEmpty(_rootTrigger.get("NextNodeId", null)).is_empty() \
				and IdOrEmpty(_rootTrigger.get("NextTriggerId", null)).is_empty():
			_errors.append("初始节点未衔接任何节点，事件无法执行")
	if _nodes.is_empty():
		_errors.append("至少需要一个对话节点")
	var _start := str(graph.get("StartNodeId", "")).strip_edges()
	if _start.is_empty():
		_errors.append("起始对话节点不能为空")
	elif not _nodes.has(_start):
		_errors.append("起始节点指向不存在的对话节点：" + _start)

	var _seenNodeIds := {}
	for _rawKey in _nodes.keys():
		var _key := str(_rawKey)
		var _node := AsDict(_nodes[_rawKey])
		var _nodeId := str(_node.get("Id", "")).strip_edges()
		if _nodeId.is_empty():
			_errors.append("对话节点 %s 的编号不能为空" % _key)
		elif _nodeId != _key:
			_errors.append("对话节点键名 %s 与编号 %s 不一致" % [_key, _nodeId])
		if not _nodeId.is_empty():
			if _seenNodeIds.has(_nodeId):
				_errors.append("对话节点编号重复：" + _nodeId)
			_seenNodeIds[_nodeId] = true
		var _optionsValue: Variant = _node.get("Options", [])
		if not (_optionsValue is Array):
			_errors.append("对话节点 %s 的选项必须是数组" % _key)
		var _options := AsArray(_optionsValue)
		for _index in range(_options.size()):
			var _option := AsDict(_options[_index])
			if str(_option.get("Text", "")).strip_edges().is_empty():
				_errors.append("对话节点 %s 的第 %d 个选项缺少文字" % [_key, _index + 1])
			var _optionNext := IdOrEmpty(_option.get("NextNodeId", null))
			if not _optionNext.is_empty() and not _nodes.has(_optionNext):
				_errors.append("对话节点 %s 的第 %d 个选项衔接对话指向不存在的对话节点：%s" % [_key, _index + 1, _optionNext])
			var _optionTrigger := IdOrEmpty(_option.get("TriggerEventId", null))
			if not _optionTrigger.is_empty() and not _triggers.has(_optionTrigger):
				_errors.append("对话节点 %s 的第 %d 个选项衔接动作指向不存在的事件：%s" % [_key, _index + 1, _optionTrigger])
			if not _rootId.is_empty() and _optionTrigger == _rootId:
				_errors.append("对话节点 %s 的第 %d 个选项不能指向初始节点" % [_key, _index + 1])
		var _nodeNext := IdOrEmpty(_node.get("NextNodeId", null))
		if not _nodeNext.is_empty() and not _nodes.has(_nodeNext):
			_errors.append("对话节点 %s 的继续对话指向不存在的对话节点：%s" % [_key, _nodeNext])

	var _seenTriggerIds := {}
	for _rawKey in _triggers.keys():
		var _key := str(_rawKey)
		var _trigger := AsDict(_triggers[_rawKey])
		var _triggerId := str(_trigger.get("Id", "")).strip_edges()
		if _triggerId.is_empty():
			_errors.append("动作节点 %s 的编号不能为空" % _key)
		elif _triggerId != _key:
			_errors.append("动作节点键名 %s 与编号 %s 不一致" % [_key, _triggerId])
		if not _triggerId.is_empty():
			if _seenTriggerIds.has(_triggerId):
				_errors.append("动作节点编号重复：" + _triggerId)
			_seenTriggerIds[_triggerId] = true
		var _typeText := TypeOf(_trigger.get("Type", ""))
		if not TRIGGER_TYPES.has(_typeText):
			_errors.append("动作节点 %s 的类型非法：%s（应为 战斗 / 奖励 / 传送 / 禁锢 / 任务 / 打开功能面板 / 初始）" % [_key, _typeText])
		if _typeText == "battle" or _typeText == "reward":
			var _gold := ToInt(_trigger.get("Gold", 0), 0)
			if _gold < 0:
				_errors.append("动作节点 %s 的金币不能为负" % _key)
			var _items := AsArray(_trigger.get("Items", []))
			for _index in range(_items.size()):
				var _item := AsDict(_items[_index])
				if str(_item.get("id", "")).strip_edges().is_empty():
					_errors.append("动作节点 %s 的第 %d 个物品缺少编号" % [_key, _index + 1])
				if ToInt(_item.get("qty", 0), 0) <= 0:
					_errors.append("动作节点 %s 的第 %d 个物品数量必须大于 0" % [_key, _index + 1])
		if _typeText == "battle":
			var _enemyCount := 0
			for _entry in AsArray(_trigger.get("Enemies", [])):
				if not str(_entry).strip_edges().is_empty():
					_enemyCount += 1
			if _enemyCount == 0:
				_errors.append("战斗触发 %s 没有敌人" % _key)
			if ToInt(_trigger.get("Level", 0), 0) < 1:
				_errors.append("战斗触发 %s 的等级必须 >= 1" % _key)
		elif _typeText == "reward":
			var _rewards := AsArray(_trigger.get("Rewards", []))
			if _rewards.is_empty():
				_errors.append("奖励触发 %s 至少需要一条奖励" % _key)
			for _index in range(_rewards.size()):
				var _reward := AsDict(_rewards[_index])
				var _rewardType := TypeOf(_reward.get("Type", ""))
				if not REWARD_TYPES.has(_rewardType):
					_errors.append("奖励触发 %s 的第 %d 条类型非法：%s" % [_key, _index + 1, _rewardType])
				elif REWARD_NUMERIC.has(_rewardType):
					if ToInt(_reward.get("Value", 0), 0) < 1:
						_errors.append("奖励触发 %s 的第 %d 条数值必须 >= 1" % [_key, _index + 1])
				elif _rewardType == "item":
					if IdOrEmpty(_reward.get("Id", null)).is_empty():
						_errors.append("奖励触发 %s 的第 %d 条缺少物品编号" % [_key, _index + 1])
					if ToInt(_reward.get("Value", 0), 0) < 1:
						_errors.append("奖励触发 %s 的第 %d 条数量必须 >= 1" % [_key, _index + 1])
				elif IdOrEmpty(_reward.get("Id", null)).is_empty():
					_errors.append("奖励触发 %s 的第 %d 条缺少目标编号" % [_key, _index + 1])
		elif _typeText == "teleport":
			if ToInt(_trigger.get("X", 1), 1) < 1:
				_errors.append("传送事件 %s 的横坐标必须 >= 1" % _key)
			if ToInt(_trigger.get("Y", 1), 1) < 1:
				_errors.append("传送事件 %s 的纵坐标必须 >= 1" % _key)
		elif _typeText == "panel":
			if str(_trigger.get("PanelId", "")).strip_edges().is_empty():
				_errors.append("打开功能面板节点 %s 缺少面板编号" % _key)
			var _panelArgs: Variant = _trigger.get("PanelArgs", {})
			if not (_panelArgs is Dictionary):
				_errors.append("打开功能面板节点 %s 的参数必须是对象" % _key)
		elif _typeText == "imprison":
			var _mode := str(_trigger.get("Mode", "time")).strip_edges().to_lower()
			if not IMPRISON_MODES.has(_mode):
				_errors.append("禁锢事件 %s 的模式非法：%s（应为 按时间 或 按回合）" % [_key, _mode])
			elif _mode == "time":
				if ToInt(_trigger.get("Time", 0), 0) < 1:
					_errors.append("禁锢事件 %s 的时间必须 >= 1 秒" % _key)
			elif ToInt(_trigger.get("Turns", 0), 0) < 1:
				_errors.append("禁锢事件 %s 的回合数必须 >= 1" % _key)
		elif _typeText == "quest":
			if str(_trigger.get("QuestId", "")).strip_edges().is_empty():
				_errors.append("任务触发 %s 缺少任务编号" % _key)
		elif _typeText == "root":
			var _constraints := AsArray(_trigger.get("Constraints", []))
			for _index in range(_constraints.size()):
				var _constraint := AsDict(_constraints[_index])
				var _constraintType := TypeOf(_constraint.get("Type", ""))
				if not CONSTRAINT_TYPES.has(_constraintType):
					_errors.append("初始节点 %s 的第 %d 条类型非法：%s" % [_key, _index + 1, _constraintType])
				elif CONSTRAINT_NUMERIC.has(_constraintType):
					if ToInt(_constraint.get("Value", 0), 0) < 1:
						_errors.append("初始节点 %s 的第 %d 条数值必须 >= 1" % [_key, _index + 1])
				elif IdOrEmpty(_constraint.get("Id", null)).is_empty():
					_errors.append("初始节点 %s 的第 %d 条缺少目标编号" % [_key, _index + 1])
		var _nextNode := IdOrEmpty(_trigger.get("NextNodeId", null))
		if not _nextNode.is_empty() and not _nodes.has(_nextNode):
			_errors.append("动作节点 %s 的衔接对话指向不存在的对话节点：%s" % [_key, _nextNode])
		var _nextTrigger := IdOrEmpty(_trigger.get("NextTriggerId", null))
		if not _nextTrigger.is_empty() and not _triggers.has(_nextTrigger):
			_errors.append("动作节点 %s 的衔接动作指向不存在的动作节点：%s" % [_key, _nextTrigger])
		if not _rootId.is_empty() and _nextTrigger == _rootId:
			_errors.append("动作节点 %s 的衔接动作不能指向初始节点" % _key)
		if not _nextNode.is_empty() and not _nextTrigger.is_empty():
			_errors.append("动作节点 %s 同时指定了衔接对话和衔接动作" % _key)

	if not _rootId.is_empty():
		var _reach := CollectReachable(_rootId, _nodes, _triggers)
		var _reachNodes: Dictionary = _reach.get("nodes", {})
		var _reachTriggers: Dictionary = _reach.get("triggers", {})
		for _rawKey in _nodes.keys():
			if not _reachNodes.has(str(_rawKey)):
				_errors.append("对话节点 %s 从初始节点不可达（孤立节点）" % str(_rawKey))
		for _rawKey in _triggers.keys():
			if not _reachTriggers.has(str(_rawKey)):
				_errors.append("动作节点 %s 从初始节点不可达（孤立节点）" % str(_rawKey))
		if not HasEndPath(_reachNodes, _nodes, _reachTriggers, _triggers):
			_errors.append("事件图没有可到达的结束路径")
	return _errors


func CollectReachable(rootTrigger: String, nodes: Dictionary, triggers: Dictionary) -> Dictionary:
	var _reachNodes := {}
	var _reachTriggers := {}
	var _stackNodes: Array = []
	CollectTrigger(rootTrigger, _reachTriggers, nodes, triggers, _stackNodes)
	while not _stackNodes.is_empty():
		var _nodeId := str(_stackNodes.pop_back())
		if _reachNodes.has(_nodeId) or not nodes.has(_nodeId):
			continue
		_reachNodes[_nodeId] = true
		var _node := AsDict(nodes[_nodeId])
		var _nodeNext := IdOrEmpty(_node.get("NextNodeId", null))
		if nodes.has(_nodeNext):
			_stackNodes.append(_nodeNext)
		for _entry in AsArray(_node.get("Options", [])):
			var _option := AsDict(_entry)
			var _optionNext := IdOrEmpty(_option.get("NextNodeId", null))
			if nodes.has(_optionNext):
				_stackNodes.append(_optionNext)
			var _optionTrigger := IdOrEmpty(_option.get("TriggerEventId", null))
			if triggers.has(_optionTrigger):
				CollectTrigger(_optionTrigger, _reachTriggers, nodes, triggers, _stackNodes)
	return {"nodes": _reachNodes, "triggers": _reachTriggers}


func CollectTrigger(triggerId: String, reachTriggers: Dictionary, nodes: Dictionary, triggers: Dictionary, stackNodes: Array) -> void:
	var _queue: Array = [triggerId]
	while not _queue.is_empty():
		var _current := str(_queue.pop_back())
		if reachTriggers.has(_current) or not triggers.has(_current):
			continue
		reachTriggers[_current] = true
		var _trigger := AsDict(triggers[_current])
		var _nextNode := IdOrEmpty(_trigger.get("NextNodeId", null))
		if nodes.has(_nextNode):
			stackNodes.append(_nextNode)
		var _nextTrigger := IdOrEmpty(_trigger.get("NextTriggerId", null))
		if triggers.has(_nextTrigger):
			_queue.append(_nextTrigger)


func HasEndPath(reachNodes: Dictionary, nodes: Dictionary, reachTriggers: Dictionary, triggers: Dictionary) -> bool:
	for _rawKey in reachTriggers.keys():
		var _trigger := AsDict(triggers[_rawKey])
		if IdOrEmpty(_trigger.get("NextNodeId", null)).is_empty() \
				and IdOrEmpty(_trigger.get("NextTriggerId", null)).is_empty():
			return true
	for _rawKey in reachNodes.keys():
		var _node := AsDict(nodes[_rawKey])
		var _options := AsArray(_node.get("Options", []))
		if _options.is_empty():
			if IdOrEmpty(_node.get("NextNodeId", null)).is_empty():
				return true
			continue
		for _entry in _options:
			var _option := AsDict(_entry)
			if IdOrEmpty(_option.get("NextNodeId", null)).is_empty() \
					and IdOrEmpty(_option.get("TriggerEventId", null)).is_empty():
				return true
	return false


# ------------------------------------------------------------------ 小工具

func TypeOf(value: Variant) -> String:
	var _text := str(value).strip_edges()
	var _lowered := _text.to_lower()
	for _candidate in [REWARD_TYPES, CONSTRAINT_TYPES, TRIGGER_TYPES, IMPRISON_MODES, BATTLE_REQUIRES]:
		if _candidate.has(_text):
			return _text
		if _candidate.has(_lowered):
			return _lowered
	return _text


func AsDict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


func AsArray(value: Variant) -> Array:
	return value if value is Array else []


func IdOrEmpty(value: Variant) -> String:
	if value == null:
		return ""
	return str(value).strip_edges()


func NullableId(value: Variant) -> Variant:
	if value == null:
		return null
	if value is String and (value as String).strip_edges().is_empty():
		return null
	var _text := str(value).strip_edges()
	return null if _text.is_empty() else _text


func ToInt(value: Variant, fallback: int = 0) -> int:
	if value is int:
		return value
	if value is float:
		return int(round(value))
	if value is bool:
		return 1 if value else 0
	if value is String:
		var _text := (value as String).strip_edges()
		if _text.is_valid_int():
			return _text.to_int()
		if _text.is_valid_float():
			return int(round(_text.to_float()))
	return fallback


func NormalizePos(value: Variant, fallback: Array) -> Array:
	var _defaultX := int(fallback[0]) if fallback.size() >= 2 else 0
	var _defaultY := int(fallback[1]) if fallback.size() >= 2 else 0
	var _result: Array = [_defaultX, _defaultY]
	if value is Array:
		var _pair: Array = value
		if _pair.size() >= 2:
			_result = [NumberOr(_pair[0], _defaultX), NumberOr(_pair[1], _defaultY)]
	elif value is Vector2:
		var _point: Vector2 = value
		_result = [int(round(_point.x)), int(round(_point.y))]
	elif value is Dictionary:
		var _pointMap: Dictionary = value
		_result = [NumberOr(_pointMap.get("x", _defaultX), _defaultX), NumberOr(_pointMap.get("y", _defaultY), _defaultY)]
	return _result


func NumberOr(value: Variant, fallback: int) -> Variant:
	if value is int:
		return value
	if value is float:
		if is_equal_approx(value, round(value)):
			return int(round(value))
		return value
	if value is String:
		var _text := (value as String).strip_edges()
		if _text.is_valid_int():
			return _text.to_int()
		if _text.is_valid_float():
			return _text.to_float()
	return fallback
