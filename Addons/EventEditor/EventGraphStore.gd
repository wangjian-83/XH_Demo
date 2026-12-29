@tool
extends RefCounted

## 事件图数据存储 / 校验.
## 不继承 EditorPlugin, 也不使用编辑器专属 API, 因此可以在 headless 测试里直接实例化.
## 数据格式沿用主项目 mdgzfqcl gd 的对话 JSON, 并附加 EditorPos / EditorTriggers.

const TRIGGER_TYPES := ["battle", "reward", "teleport", "imprison", "quest", "panel", "request", "root"]
# 初始节点的类型标识
const ROOT_TYPE := "root"
# 禁锢模式允许的取值, 按时间或按回合
const IMPRISON_MODES := ["time", "turn"]

# 初始节点约束允许的类型列表
const CONSTRAINT_TYPES := ["level", "character", "item", "skill", "talent", "manual"]
# 采用数值值的约束类型
const CONSTRAINT_NUMERIC := ["level"]
# 约束类型对应的中文显示名
const CONSTRAINT_LABELS := {
	"level": "等级",
	"character": "角色",
	"item": "物品（必须有）",
	"skill": "技能",
	"talent": "天赋",
	"manual": "心法",
}
# 约束类型查询目标数据表时使用的表名
const CONSTRAINT_TABLES := {
	"character": "heroes",
	"item": "items",
	"skill": "skills",
	"talent": "talents",
	"manual": "heartMethods",
}

# 奖励条目允许的类型列表
const REWARD_TYPES := ["gold", "item", "character", "talent", "manual", "talentPoint", "skill", "manualPoint", "spirit"]
# 采用数值值的奖励类型
const REWARD_NUMERIC := ["gold", "talentPoint", "manualPoint", "spirit"]
# 奖励类型对应的中文显示名
const REWARD_LABELS := {
	"gold": "金币",
	"item": "物品",
	"character": "角色",
	"talent": "天赋",
	"talentPoint": "天赋点",
	# 天赋, 心法与技能类奖励标签
	"manual": "心法",
	"manualPoint": "心法点",
	"skill": "技能",
	"spirit": "灵气",
}
# 奖励类型查询目标数据表时使用的表名
const REWARD_TABLES := {
	"item": "items",
	"character": "heroes",
	"skill": "skills",
	"talent": "talents",
	"manual": "heartMethods",
}

# 事件图根对象的标准字段, 其余字段作为扩展保留
const GRAPH_KEYS := ["Tag", "StartNodeId", "Nodes", "EditorTriggers", "EditorRoutes", "EditorAnchors"]
# 连线端点锚点允许落在节点的四条边上
const ANCHOR_SIDES := ["top", "right", "bottom", "left"]
# 对话节点的标准字段
const NODE_KEYS := ["Id", "SpeakerName", "Text", "PortraitPath", "UIType", "NextNodeId", "Options", "EditorPos"]
# 对话选项的标准字段
const OPTION_KEYS := ["Text", "NextNodeId", "TriggerEventId"]
# 动作节点的标准字段
const TRIGGER_KEYS := ["Id", "Type", "Name", "Gold", "Items", "Rewards", "Constraints", "Enemies", "Level", "Require", "MaxRounds", "X", "Y", "Mode", "Time", "Turns", "QuestId", "ReqItems", "PoorNodeId", "DoneNodeId", "PanelId", "PanelArgs", "NextNodeId", "NextTriggerId", "EditorPos"]
## 战斗结局匹配规则, 统一 outcome 三个取值, Require 为空表示不要求.
const BATTLE_REQUIRES := ["victory", "defeat", "timeout"]

# 对话节点未指定坐标时的默认编辑器位置
const DEFAULT_NODE_POS := [120, 120]
# 动作节点未指定坐标时的默认编辑器位置
const DEFAULT_TRIGGER_POS := [420, 120]


# ------------------------------------------------------------------ 构造

func NewDialogue(tag: String) -> Dictionary:
	# 去掉标签两端空白, 保证标识稳定
	var _cleanTag := tag.strip_edges()
	# 默认创建一个起始对话节点
	var _node := NewDialogueNode("n1", DEFAULT_NODE_POS, _cleanTag, "")
	# 创建根动作节点并指向起始对话
	var _root := NewTrigger("root", ROOT_TYPE, "初始", [120, 40])
	_root["NextNodeId"] = "n1"
	return {
		"Tag": _cleanTag,
		"StartNodeId": "n1",
		"Nodes": {"n1": _node},
		"EditorTriggers": {"root": _root},
	}


# 构造一个带默认字段与坐标的对话节点
func NewDialogueNode(id: String, pos: Array = [], speaker: String = "", text: String = "") -> Dictionary:
	# 未传入坐标时回退到默认节点位置
	var _position := pos if not pos.is_empty() else DEFAULT_NODE_POS
	return {
		"Id": id,
		"SpeakerName": speaker,
		"Text": text,
		# 立绘路径默认 null, 界面类型默认 0
		"PortraitPath": null,
		"UIType": 0,
		"NextNodeId": null,
		"Options": [],
		"EditorPos": NormalizePos(_position, DEFAULT_NODE_POS),
	}


# 构造动作节点, 并按类型写入默认字段
func NewTrigger(id: String, type: String, displayName: String = "", pos: Array = []) -> Dictionary:
	# 类型统一去掉空白并转成小写
	var _triggerType := type.strip_edges().to_lower()
	# 未传入坐标时回退到默认动作位置
	var _position := pos if not pos.is_empty() else DEFAULT_TRIGGER_POS
	# 动作节点公共字段
	var _trigger := {
		"Id": id,
		"Type": _triggerType,
		"Name": displayName if not displayName.strip_edges().is_empty() else TriggerTypeName(_triggerType),
		"NextNodeId": null,
		"NextTriggerId": null,
		"EditorPos": NormalizePos(_position, DEFAULT_TRIGGER_POS),
	}
	# 按类型补齐专属默认字段
	match _triggerType:
		"battle":
			_trigger["Gold"] = 0
			_trigger["Items"] = []
			_trigger["Enemies"] = ["白泽"]
			_trigger["Level"] = 1
		"reward":
			_trigger["Rewards"] = [{"Type": "gold", "Value": 50}]
		# 传送与禁锢节点的默认参数
		"teleport":
			_trigger["X"] = 1
			_trigger["Y"] = 1
		"imprison":
			_trigger["Mode"] = "time"
			_trigger["Time"] = 10
			_trigger["Turns"] = 1
		# 任务与功能面板节点的默认字段
		"quest":
			_trigger["QuestId"] = ""
		"request":
			_trigger["QuestId"] = ""
			_trigger["ReqItems"] = []
			_trigger["PoorNodeId"] = null
			_trigger["DoneNodeId"] = null
		"panel":
			_trigger["PanelId"] = ""
			_trigger["PanelArgs"] = {}
		"constraint":
			# 约束与初始节点默认不带约束
			_trigger["Constraints"] = [{"Type": "level", "Value": 1}]
		"root":
			_trigger["Constraints"] = []
	return _trigger


# 返回动作类型对应的中文名称
static func TriggerTypeName(type: String) -> String:
	match type.strip_edges().to_lower():
		"battle":
			return "战斗"
		"reward":
			return "奖励"
		# 传送, 禁锢与任务类名称
		"teleport":
			return "传送"
		"imprison":
			return "禁锢"
		"quest":
			return "任务"
		"request":
			return "交付请求"
		# 功能面板与初始节点的名称
		"panel":
			return "打开功能面板"
		"root", "constraint":
			return "初始"
	return "事件"


# 根据前缀生成图中尚未占用的编号
func NextId(graph: Dictionary, prefix: String) -> String:
	# 先收集对话节点与动作节点已占用的编号
	var _used := {}
	# 记录对话节点编号
	for _rawKey in AsDict(graph.get("Nodes", {})).keys():
		_used[str(_rawKey)] = true
	# 记录动作节点编号
	for _rawKey in AsDict(graph.get("EditorTriggers", {})).keys():
		_used[str(_rawKey)] = true
	# 从 1 开始递增, 找到第一个空位
	var _index := 1
	while _used.has("%s%d" % [prefix, _index]):
		_index += 1
	return "%s%d" % [prefix, _index]


# ------------------------------------------------------------------ 读写

func LoadFile(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("事件图文件不存在：" + path)
		return {}
	# 读取整份文本后交给 JSON 解析
	var _text := FileAccess.get_file_as_string(path)
	if _text.strip_edges().is_empty():
		push_error("事件图文件为空：" + path)
		return {}
	# 使用解析器实例以获取出错行号与说明
	var _parser := JSON.new()
	if _parser.parse(_text) != OK:
		push_error("事件图数据第 %d 行解析错误：%s" % [_parser.get_error_line(), _parser.get_error_message()])
		return {}
	if not (_parser.data is Dictionary):
		push_error("事件图数据根节点必须是对象：" + path)
		return {}
	return NormalizeGraph(_parser.data)


# 规范化后写入文件, 返回是否成功
func SaveFile(path: String, graph: Dictionary) -> bool:
	# 写盘前先规范化字段顺序与默认值
	var _normalized := NormalizeGraph(graph)
	# 目标目录不存在时先递归创建
	var _dirPath := path.get_base_dir()
	if not _dirPath.is_empty():
		# 忽略目录已存在的返回码
		var _error := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dirPath))
		if _error != OK and _error != ERR_ALREADY_EXISTS:
			push_error("无法创建事件图目录：" + _dirPath)
			return false
	# 打开写入句柄, 失败则报告错误
	var _file := FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		push_error("无法写入事件图：" + path)
		return false
	_file.store_string(GraphToText(_normalized))
	_file.close()
	return true


# 输出带缩进与末尾换行的 JSON 文本
func GraphToText(graph: Dictionary) -> String:
	return JSON.stringify(NormalizeGraph(graph), "  ", false) + "\n"


# 解析 JSON 文本并规范化成事件图
func TextToGraph(text: String) -> Dictionary:
	# 解析失败或根不是对象时返回空图
	var _parsed: Variant = JSON.parse_string(text)
	if not (_parsed is Dictionary):
		return {}
	return NormalizeGraph(_parsed)


# ------------------------------------------------------------------ 规范化 (统一字段顺序)

func NormalizeGraph(raw: Variant) -> Dictionary:
	# 根对象不是字典时按空图处理
	var _source := AsDict(raw)
	# 先构造标准根字段, 保持固定输出顺序
	var _graph := {}
	_graph["Tag"] = str(_source.get("Tag", "")).strip_edges()
	_graph["StartNodeId"] = str(_source.get("StartNodeId", "")).strip_edges()
	# 逐条规范化对话节点
	var _nodes := {}
	# 仅当 Nodes 是字典时才遍历
	var _rawNodes: Variant = _source.get("Nodes", {})
	if _rawNodes is Dictionary:
		# 保留原始键作为节点键名
		var _nodeMap: Dictionary = _rawNodes
		# 遍历每个对话节点
		for _rawKey in _nodeMap.keys():
			# 键名统一转成字符串
			var _key := str(_rawKey)
			_nodes[_key] = NormalizeNode(_key, _nodeMap[_rawKey])
	_graph["Nodes"] = _nodes
	# 逐条规范化动作节点
	var _triggers := {}
	# 仅当 EditorTriggers 是字典时才遍历
	var _rawTriggers: Variant = _source.get("EditorTriggers", {})
	if _rawTriggers is Dictionary:
		# 保留原始键作为动作节点键名
		var _triggerMap: Dictionary = _rawTriggers
		# 遍历每个动作节点
		for _rawKey in _triggerMap.keys():
			# 键名统一转成字符串
			var _key := str(_rawKey)
			_triggers[_key] = NormalizeTrigger(_key, _triggerMap[_rawKey])
	# 检查是否已经存在初始节点
	var _hasRoot := false
	# 找到一个类型为 root 的动作节点即可
	for _rawKey in _triggers.keys():
		if str(AsDict(_triggers[_rawKey]).get("Type", "")) == ROOT_TYPE:
			_hasRoot = true
			break
	if not _hasRoot:
		# 缺少初始节点时补建一个并衔接起始对话
		var _root := NewTrigger("root", ROOT_TYPE, "初始", [120, 40])
		# 起始对话存在时才设置衔接
		var _startId := str(_graph.get("StartNodeId", ""))
		if _nodes.has(_startId):
			_root["NextNodeId"] = _startId
		_triggers["root"] = _root
	# 收集所有类型为 root 的节点键名
	var _rootKeys: Array = []
	# 逐个筛选初始节点
	for _rawKey in _triggers.keys():
		if str(AsDict(_triggers[_rawKey]).get("Type", "")) == ROOT_TYPE:
			_rootKeys.append(str(_rawKey))
	if _rootKeys.size() > 1:
		# 只保留一个初始节点; 多余的旧约束节点回退成 constraint, 交给校验提示删除.
		var _keepRoot: String = "root" if _rootKeys.has("root") else str(_rootKeys[0])
		# 保留一个初始节点, 其余降级为约束节点
		for _rawKey in _rootKeys:
			if _rawKey != _keepRoot:
				AsDict(_triggers[_rawKey])["Type"] = "constraint"
	_graph["EditorTriggers"] = _triggers
	# 手工调整过的连线走向, 空表不落盘
	var _routes := NormalizeRoutes(_source.get("EditorRoutes", {}))
	if not _routes.is_empty():
		_graph["EditorRoutes"] = _routes
	# 手工调整过的连线端点锚点, 空表不落盘
	var _anchors := NormalizeAnchors(_source.get("EditorAnchors", {}))
	if not _anchors.is_empty():
		_graph["EditorAnchors"] = _anchors
	AppendExtras(_graph, _source, GRAPH_KEYS)
	return _graph


# 生成连线走向表的稳定键, 两端用节点种类与编号加端口序号
static func EdgeRouteKey(fromKind: String, fromId: String, fromPort: int, toKind: String, toId: String, toPort: int) -> String:
	return "%s:%s:%d>%s:%s:%d" % [fromKind, fromId, fromPort, toKind, toId, toPort]


# 规范化手工连线走向表: 键为连线键, 值为中间折点坐标数组
func NormalizeRoutes(raw: Variant) -> Dictionary:
	# 非字典按空表处理
	var _routes: Dictionary = {}
	if not (raw is Dictionary):
		return _routes
	# 原始走向表
	var _source: Dictionary = raw
	# 键排序保证写盘顺序稳定
	var _keys: Array = _source.keys()
	_keys.sort()
	for _rawKey in _keys:
		# 连线键去掉两端空白
		var _edgeKey := str(_rawKey).strip_edges()
		if _edgeKey.is_empty():
			continue
		# 原始折点数组
		var _rawPoints: Variant = _source[_rawKey]
		if not (_rawPoints is Array):
			continue
		# 规范化后的折点列表
		var _points: Array = []
		for _rawPoint in (_rawPoints as Array):
			if _points.size() >= 128:
				break
			if not (_rawPoint is Array):
				continue
			# 单点坐标对
			var _pair: Array = _rawPoint
			if _pair.size() < 2:
				continue
			_points.append([
				int(round(float(NumberOr(_pair[0], 0)))),
				int(round(float(NumberOr(_pair[1], 0)))),
			])
		if not _points.is_empty():
			_routes[_edgeKey] = _points
	return _routes


# 规范化连线端点锚点表: 键为连线键, 值为 from / to 两侧的 {side, t}
func NormalizeAnchors(raw: Variant) -> Dictionary:
	# 非字典按空表处理
	var _anchors: Dictionary = {}
	if not (raw is Dictionary):
		return _anchors
	# 原始锚点表
	var _source: Dictionary = raw
	# 键排序保证写盘顺序稳定
	var _keys: Array = _source.keys()
	_keys.sort()
	for _rawKey in _keys:
		# 连线键去掉两端空白
		var _edgeKey := str(_rawKey).strip_edges()
		if _edgeKey.is_empty():
			continue
		# 原始两端锚点字典
		var _rawEnds: Variant = _source[_rawKey]
		if not (_rawEnds is Dictionary):
			continue
		# 规范化后的两端锚点
		var _ends: Dictionary = {}
		for _endName in ["from", "to"]:
			# 当前端的原始锚点
			var _rawAnchor: Variant = AsDict(_rawEnds).get(_endName, null)
			if not (_rawAnchor is Dictionary):
				continue
			# 原始锚点字典
			var _rawSpec: Dictionary = _rawAnchor
			var _side := str(_rawSpec.get("side", "")).strip_edges().to_lower()
			if not ANCHOR_SIDES.has(_side):
				continue
			var _t := clampf(float(NumberOr(_rawSpec.get("t", 0.5), 0)), 0.0, 1.0)
			_ends[_endName] = {"side": _side, "t": snappedf(_t, 0.0001)}
		if not _ends.is_empty():
			_anchors[_edgeKey] = _ends
	return _anchors


# 规范化单个对话节点, 保留扩展字段
func NormalizeNode(key: String, raw: Variant) -> Dictionary:
	# 原始数据不是字典时按空节点处理
	var _source := AsDict(raw)
	# 按固定顺序写入标准字段
	var _node := {}
	# 编号为空时回退到键名
	var _rawId: Variant = _source.get("Id", key)
	_node["Id"] = "" if _rawId == null else str(_rawId).strip_edges()
	_node["SpeakerName"] = str(_source.get("SpeakerName", ""))
	_node["Text"] = str(_source.get("Text", ""))
	# 立绘路径为空字符串时统一存成 null
	var _portrait: Variant = _source.get("PortraitPath", null)
	if _portrait == null:
		_node["PortraitPath"] = null
	else:
		# 去掉路径两端空白后再判断
		var _portraitText := str(_portrait).strip_edges()
		_node["PortraitPath"] = null if _portraitText.is_empty() else _portraitText
	_node["UIType"] = ToInt(_source.get("UIType", 0), 0)
	_node["NextNodeId"] = NullableId(_source.get("NextNodeId", null))
	# 逐条规范化选项列表
	var _options: Array = []
	# Options 不是数组时按空列表处理
	for _entry in AsArray(_source.get("Options", [])):
		_options.append(NormalizeOption(_entry))
	_node["Options"] = _options
	_node["EditorPos"] = NormalizePos(_source.get("EditorPos", null), DEFAULT_NODE_POS)
	AppendExtras(_node, _source, NODE_KEYS)
	return _node


# 规范化单个选项, 保留扩展字段
func NormalizeOption(raw: Variant) -> Dictionary:
	# 原始数据不是字典时按空选项处理
	var _source := AsDict(raw)
	# 选项的三个标准字段
	var _option := {
		"Text": str(_source.get("Text", "")),
		"NextNodeId": NullableId(_source.get("NextNodeId", null)),
		"TriggerEventId": NullableId(_source.get("TriggerEventId", null)),
	}
	AppendExtras(_option, _source, OPTION_KEYS)
	return _option


# 规范化单个动作节点, 按类型整理字段
func NormalizeTrigger(key: String, raw: Variant) -> Dictionary:
	# 原始数据不是字典时按空节点处理
	var _source := AsDict(raw)
	# 先准备编号与类型
	var _trigger := {}
	# 编号为空时回退到键名
	var _rawId: Variant = _source.get("Id", key)
	_trigger["Id"] = "" if _rawId == null else str(_rawId).strip_edges()
	# 类型按已知列表统一成标准写法
	var _triggerType := TypeOf(_source.get("Type", ""))
	if _triggerType == "constraint":
		# 旧数据, 约束节点并入初始节点.
		_triggerType = ROOT_TYPE
	_trigger["Type"] = _triggerType
	_trigger["Name"] = str(_source.get("Name", ""))
	match _triggerType:
		"battle":
			_trigger["Gold"] = ToInt(_source.get("Gold", 0), 0)
			_trigger["Items"] = NormalizeItems(_source.get("Items", []))
			_trigger["Enemies"] = NormalizeEnemies(_source.get("Enemies", []))
			_trigger["Level"] = ToInt(_source.get("Level", 1), 1)
			# 统一结局约定 -- Require 声明要哪种结局 (victory/defeat/timeout, 空值表示不要求),
			# MaxRounds 表示本场回合上限 (0 表示不限; 打满按超时收场).
			var _require := str(_source.get("Require", "")).strip_edges().to_lower()
			_trigger["Require"] = _require if _require in BATTLE_REQUIRES else ""
			_trigger["MaxRounds"] = maxi(0, ToInt(_source.get("MaxRounds", 0), 0))
		"reward":
			_trigger["Rewards"] = NormalizeRewards(_source)
		"teleport":
			_trigger["X"] = ToInt(_source.get("X", 1), 1)
			_trigger["Y"] = ToInt(_source.get("Y", 1), 1)
		"imprison":
			# 禁锢模式只接受预定义取值, 否则回退为按时间
			var _mode := str(_source.get("Mode", "time")).strip_edges().to_lower()
			_trigger["Mode"] = _mode if IMPRISON_MODES.has(_mode) else "time"
			_trigger["Time"] = ToInt(_source.get("Time", 10), 10)
			_trigger["Turns"] = ToInt(_source.get("Turns", 1), 1)
		"quest":
			_trigger["QuestId"] = str(_source.get("QuestId", "")).strip_edges()
		"request":
			_trigger["QuestId"] = str(_source.get("QuestId", "")).strip_edges()
			# 需求物品列表统一为 Id / Value 结构
			var _reqItems: Array = []
			for _rawItem in AsArray(_source.get("ReqItems", [])):
				# 当前需求条目
				var _reqRow := AsDict(_rawItem)
				var _reqId := str(_reqRow.get("Id", _reqRow.get("id", ""))).strip_edges()
				if _reqId.is_empty():
					continue
				_reqItems.append({
					"Id": _reqId,
					"Value": maxi(1, ToInt(_reqRow.get("Value", _reqRow.get("count", 1)), 1)),
				})
			_trigger["ReqItems"] = _reqItems
			_trigger["PoorNodeId"] = NullableId(_source.get("PoorNodeId", null))
			_trigger["DoneNodeId"] = NullableId(_source.get("DoneNodeId", null))
		"panel":
			_trigger["PanelId"] = str(_source.get("PanelId", "")).strip_edges()
			# 面板参数必须是字典, 否则清空
			var _panelArgs: Variant = _source.get("PanelArgs", {})
			_trigger["PanelArgs"] = (_panelArgs as Dictionary).duplicate(true) if _panelArgs is Dictionary else {}
		"constraint":
			_trigger["Constraints"] = NormalizeConstraints(_source)
		"root":
			_trigger["Constraints"] = NormalizeConstraints(_source)
		_:
			# 未知类型仅保留这些通用旧字段
			for _field in ["Gold", "Items", "Enemies", "Level", "X", "Y", "Mode", "Time", "Turns"]:
				if _source.has(_field):
					_trigger[_field] = _source[_field]
	_trigger["NextNodeId"] = NullableId(_source.get("NextNodeId", null))
	_trigger["NextTriggerId"] = NullableId(_source.get("NextTriggerId", null))
	_trigger["EditorPos"] = NormalizePos(_source.get("EditorPos", null), DEFAULT_TRIGGER_POS)
	AppendExtras(_trigger, _source, TRIGGER_KEYS)
	return _trigger


# 规范化物品列表, 过滤非数组输入
func NormalizeItems(raw: Variant) -> Array:
	# 存放规范化后的物品条目
	var _items: Array = []
	# 逐条规范化物品
	for _entry in AsArray(raw):
		_items.append(NormalizeItem(_entry))
	return _items


# 规范化敌人名称列表, 去掉空项与空白
func NormalizeEnemies(raw: Variant) -> Array:
	# 存放规范化后的敌人名称
	var _enemies: Array = []
	# 逐条字符串化并清理
	for _entry in AsArray(raw):
		# 去掉名称两端空白, 空项跳过
		var _enemyText := str(_entry).strip_edges()
		if not _enemyText.is_empty():
			_enemies.append(_enemyText)
	return _enemies


# 规范化奖励列表, 兼容旧版金币与物品字段
func NormalizeRewards(source: Dictionary) -> Array:
	# 存放规范化后的奖励行
	var _rows: Array = []
	# 新版数据优先使用 Rewards 数组
	var _raw: Variant = source.get("Rewards", [])
	if _raw is Array and not (_raw as Array).is_empty():
		# 逐条规范化奖励行
		for _entry in _raw:
			# 跳过非法类型产生的空行
			var _row := NormalizeRewardRow(_entry)
			if not _row.is_empty():
				_rows.append(_row)
		return _rows
	# 旧数据迁移, Gold / Items 转成奖励条目.
	var _gold := ToInt(source.get("Gold", 0), 0)
	if _gold > 0:
		_rows.append({"Type": "gold", "Value": _gold})
	# 旧版 Items 逐条转成物品奖励
	for _entry in AsArray(source.get("Items", [])):
		# 规范化物品后读取编号与数量
		var _item := NormalizeItem(_entry)
		# 物品编号为空时忽略该条
		var _itemId := str(_item.get("id", "")).strip_edges()
		if not _itemId.is_empty():
			_rows.append({"Type": "item", "Id": _itemId, "Value": ToInt(_item.get("qty", 1), 1)})
	return _rows


# 规范化单条奖励, 非法类型只保留类型字段
func NormalizeRewardRow(raw: Variant) -> Dictionary:
	# 原始数据不是字典时按空行处理
	var _source := AsDict(raw)
	# 类型统一成标准写法
	var _typeText := TypeOf(_source.get("Type", ""))
	if not REWARD_TYPES.has(_typeText):
		return {"Type": _typeText}
	# 按类型写入数值或目标编号
	var _row := {"Type": _typeText}
	if REWARD_NUMERIC.has(_typeText):
		_row["Value"] = ToInt(_source.get("Value", 0), 0)
	elif _typeText == "item":
		_row["Id"] = NullableId(_source.get("Id", null))
		_row["Value"] = ToInt(_source.get("Value", 1), 1)
	else:
		_row["Id"] = NullableId(_source.get("Id", null))
	return _row


# 规范化初始节点约束列表
func NormalizeConstraints(source: Dictionary) -> Array:
	# 存放规范化后的约束行
	var _rows: Array = []
	# 逐条规范化约束行
	for _entry in AsArray(source.get("Constraints", [])):
		# 跳过非法类型产生的空行
		var _row := NormalizeConstraintRow(_entry)
		if not _row.is_empty():
			_rows.append(_row)
	return _rows


# 规范化单条约束, 非法类型只保留类型字段
func NormalizeConstraintRow(raw: Variant) -> Dictionary:
	# 原始数据不是字典时按空行处理
	var _source := AsDict(raw)
	# 类型统一成标准写法
	var _typeText := TypeOf(_source.get("Type", ""))
	if not CONSTRAINT_TYPES.has(_typeText):
		return {"Type": _typeText}
	# 按类型写入数值或目标编号
	var _row := {"Type": _typeText}
	if CONSTRAINT_NUMERIC.has(_typeText):
		_row["Value"] = ToInt(_source.get("Value", 0), 0)
	else:
		_row["Id"] = NullableId(_source.get("Id", null))
	return _row


# 规范化物品条目, 兼容字符串简写
func NormalizeItem(raw: Variant) -> Dictionary:
	# 统一输出 id 与 qty 两个字段
	var _item := {}
	if raw is Dictionary:
		# 字典形态保留扩展字段
		var _source: Dictionary = raw
		_item["id"] = str(_source.get("id", ""))
		_item["qty"] = ToInt(_source.get("qty", 1), 1)
		AppendExtras(_item, _source, ["id", "qty"])
	# 字符串简写当作物品编号, 数量默认为 1
	elif raw is String:
		_item["id"] = raw
		_item["qty"] = 1
	else:
		_item["id"] = ""
		_item["qty"] = 1
	return _item


# 把未知扩展字段原样复制到目标字典
func AppendExtras(target: Dictionary, source: Dictionary, known: Array) -> void:
	# 已知字段或目标已有字段不覆盖
	for _key in source.keys():
		# 键名统一转成字符串判断
		var _keyText := str(_key)
		if known.has(_keyText) or target.has(_keyText):
			continue
		target[_key] = source[_key]


# ------------------------------------------------------------------ 校验

func Validate(graph: Dictionary) -> Array:
	# 收集所有校验错误文案
	var _errors: Array = []
	if graph.is_empty():
		_errors.append("图数据为空")
		return _errors
	# 基本根字段校验
	var _tag := str(graph.get("Tag", "")).strip_edges()
	if _tag.is_empty():
		_errors.append("标签不能为空")
	# 取出对话节点表
	var _nodes := AsDict(graph.get("Nodes", {}))
	# 取出动作节点表
	var _triggers := AsDict(graph.get("EditorTriggers", {}))
	# 统计初始节点数量并记录其键名
	var _rootId := ""
	# 初始节点必须以 root 类型存在
	var _rootCount := 0
	# 遍历动作节点查找初始节点
	for _rawKey in _triggers.keys():
		if TypeOf(AsDict(_triggers[_rawKey]).get("Type", "")) == ROOT_TYPE:
			_rootCount += 1
			_rootId = str(_rawKey)
	if _rootCount == 0:
		_errors.append("缺少初始节点")
	elif _rootCount > 1:
		_errors.append("初始节点只能有一个")
	if not _rootId.is_empty():
		# 初始节点未衔接任何节点时事件无法开始
		var _rootTrigger := AsDict(_triggers[_rootId])
		if IdOrEmpty(_rootTrigger.get("NextNodeId", null)).is_empty() \
				and IdOrEmpty(_rootTrigger.get("NextTriggerId", null)).is_empty():
			_errors.append("初始节点未衔接任何节点，事件无法执行")
	if _nodes.is_empty():
		_errors.append("至少需要一个对话节点")
	# 起始对话节点必须存在且指向有效节点
	var _start := str(graph.get("StartNodeId", "")).strip_edges()
	if _start.is_empty():
		_errors.append("起始对话节点不能为空")
	elif not _nodes.has(_start):
		_errors.append("起始节点指向不存在的对话节点：" + _start)

	# 逐个校验对话节点的编号与选项
	var _seenNodeIds := {}
	# 遍历每个对话节点
	for _rawKey in _nodes.keys():
		# 键名统一转成字符串
		var _key := str(_rawKey)
		# 取出节点字典
		var _node := AsDict(_nodes[_rawKey])
		# 节点编号不能为空且必须与键名一致
		var _nodeId := str(_node.get("Id", "")).strip_edges()
		if _nodeId.is_empty():
			_errors.append("对话节点 %s 的编号不能为空" % _key)
		elif _nodeId != _key:
			_errors.append("对话节点键名 %s 与编号 %s 不一致" % [_key, _nodeId])
		if not _nodeId.is_empty():
			if _seenNodeIds.has(_nodeId):
				_errors.append("对话节点编号重复：" + _nodeId)
			_seenNodeIds[_nodeId] = true
		# 选项必须是数组
		var _optionsValue: Variant = _node.get("Options", [])
		if not (_optionsValue is Array):
			_errors.append("对话节点 %s 的选项必须是数组" % _key)
		# 统一转成数组后逐项校验
		var _options := AsArray(_optionsValue)
		# 校验每个选项的文字与衔接目标
		for _index in range(_options.size()):
			# 取出选项字典
			var _option := AsDict(_options[_index])
			if str(_option.get("Text", "")).strip_edges().is_empty():
				_errors.append("对话节点 %s 的第 %d 个选项缺少文字" % [_key, _index + 1])
			# 选项衔接的对话节点必须存在
			var _optionNext := IdOrEmpty(_option.get("NextNodeId", null))
			if not _optionNext.is_empty() and not _nodes.has(_optionNext):
				_errors.append("对话节点 %s 的第 %d 个选项衔接对话指向不存在的对话节点：%s" % [_key, _index + 1, _optionNext])
			# 选项衔接的动作节点必须存在且不能指向初始节点
			var _optionTrigger := IdOrEmpty(_option.get("TriggerEventId", null))
			if not _optionTrigger.is_empty() and not _triggers.has(_optionTrigger):
				_errors.append("对话节点 %s 的第 %d 个选项衔接动作指向不存在的事件：%s" % [_key, _index + 1, _optionTrigger])
			if not _rootId.is_empty() and _optionTrigger == _rootId:
				_errors.append("对话节点 %s 的第 %d 个选项不能指向初始节点" % [_key, _index + 1])
		# 节点的继续对话目标必须存在
		var _nodeNext := IdOrEmpty(_node.get("NextNodeId", null))
		if not _nodeNext.is_empty() and not _nodes.has(_nodeNext):
			_errors.append("对话节点 %s 的继续对话指向不存在的对话节点：%s" % [_key, _nodeNext])

	# 逐个校验动作节点的编号与类型字段
	var _seenTriggerIds := {}
	# 遍历每个动作节点
	for _rawKey in _triggers.keys():
		# 键名统一转成字符串
		var _key := str(_rawKey)
		# 取出动作节点字典
		var _trigger := AsDict(_triggers[_rawKey])
		# 动作节点编号不能为空且必须与键名一致
		var _triggerId := str(_trigger.get("Id", "")).strip_edges()
		if _triggerId.is_empty():
			_errors.append("动作节点 %s 的编号不能为空" % _key)
		elif _triggerId != _key:
			_errors.append("动作节点键名 %s 与编号 %s 不一致" % [_key, _triggerId])
		if not _triggerId.is_empty():
			if _seenTriggerIds.has(_triggerId):
				_errors.append("动作节点编号重复：" + _triggerId)
			_seenTriggerIds[_triggerId] = true
		# 动作类型必须在已知列表内
		var _typeText := TypeOf(_trigger.get("Type", ""))
		if not TRIGGER_TYPES.has(_typeText):
			_errors.append("动作节点 %s 的类型非法：%s（应为 战斗 / 奖励 / 传送 / 禁锢 / 任务 / 交付请求 / 打开功能面板 / 初始）" % [_key, _typeText])
		if _typeText == "battle" or _typeText == "reward":
			# 战斗与奖励节点校验金币与物品
			var _gold := ToInt(_trigger.get("Gold", 0), 0)
			if _gold < 0:
				_errors.append("动作节点 %s 的金币不能为负" % _key)
			# 逐条校验旧版物品设置
			var _items := AsArray(_trigger.get("Items", []))
			# 遍历物品条目
			for _index in range(_items.size()):
				# 取出物品字典
				var _item := AsDict(_items[_index])
				if str(_item.get("id", "")).strip_edges().is_empty():
					_errors.append("动作节点 %s 的第 %d 个物品缺少编号" % [_key, _index + 1])
				if ToInt(_item.get("qty", 0), 0) <= 0:
					_errors.append("动作节点 %s 的第 %d 个物品数量必须大于 0" % [_key, _index + 1])
		if _typeText == "battle":
			# 战斗节点至少需要一个非空敌人
			var _enemyCount := 0
			# 统计有效敌人数量
			for _entry in AsArray(_trigger.get("Enemies", [])):
				if not str(_entry).strip_edges().is_empty():
					_enemyCount += 1
			if _enemyCount == 0:
				_errors.append("战斗触发 %s 没有敌人" % _key)
			if ToInt(_trigger.get("Level", 0), 0) < 1:
				_errors.append("战斗触发 %s 的等级必须 >= 1" % _key)
		elif _typeText == "reward":
			# 奖励节点至少需要一条奖励并逐条校验
			var _rewards := AsArray(_trigger.get("Rewards", []))
			if _rewards.is_empty():
				_errors.append("奖励触发 %s 至少需要一条奖励" % _key)
			# 遍历奖励条目
			for _index in range(_rewards.size()):
				# 取出奖励字典
				var _reward := AsDict(_rewards[_index])
				# 奖励类型必须合法
				var _rewardType := TypeOf(_reward.get("Type", ""))
				if not REWARD_TYPES.has(_rewardType):
					_errors.append("奖励触发 %s 的第 %d 条类型非法：%s" % [_key, _index + 1, _rewardType])
				# 数值类奖励校验数值下限
				elif REWARD_NUMERIC.has(_rewardType):
					if ToInt(_reward.get("Value", 0), 0) < 1:
						_errors.append("奖励触发 %s 的第 %d 条数值必须 >= 1" % [_key, _index + 1])
				# 物品奖励校验编号与数量
				elif _rewardType == "item":
					if IdOrEmpty(_reward.get("Id", null)).is_empty():
						_errors.append("奖励触发 %s 的第 %d 条缺少物品编号" % [_key, _index + 1])
					if ToInt(_reward.get("Value", 0), 0) < 1:
						_errors.append("奖励触发 %s 的第 %d 条数量必须 >= 1" % [_key, _index + 1])
				elif IdOrEmpty(_reward.get("Id", null)).is_empty():
					_errors.append("奖励触发 %s 的第 %d 条缺少目标编号" % [_key, _index + 1])
		# 奖励校验结束, 传送节点校验坐标下限
		elif _typeText == "teleport":
			if ToInt(_trigger.get("X", 1), 1) < 1:
				_errors.append("传送事件 %s 的横坐标必须 >= 1" % _key)
			if ToInt(_trigger.get("Y", 1), 1) < 1:
				_errors.append("传送事件 %s 的纵坐标必须 >= 1" % _key)
		elif _typeText == "panel":
			if str(_trigger.get("PanelId", "")).strip_edges().is_empty():
				_errors.append("打开功能面板节点 %s 缺少面板编号" % _key)
			# 功能面板节点需要编号且参数必须是字典
			var _panelArgs: Variant = _trigger.get("PanelArgs", {})
			if not (_panelArgs is Dictionary):
				_errors.append("打开功能面板节点 %s 的参数必须是对象" % _key)
		elif _typeText == "imprison":
			# 禁锢模式必须合法并校验时间或回合数
			var _mode := str(_trigger.get("Mode", "time")).strip_edges().to_lower()
			if not IMPRISON_MODES.has(_mode):
				_errors.append("禁锢事件 %s 的模式非法：%s（应为 按时间 或 按回合）" % [_key, _mode])
			# 按时间模式校验秒数, 按回合模式校验回合数
			elif _mode == "time":
				if ToInt(_trigger.get("Time", 0), 0) < 1:
					_errors.append("禁锢事件 %s 的时间必须 >= 1 秒" % _key)
			elif ToInt(_trigger.get("Turns", 0), 0) < 1:
				_errors.append("禁锢事件 %s 的回合数必须 >= 1" % _key)
		elif _typeText == "quest":
			if str(_trigger.get("QuestId", "")).strip_edges().is_empty():
				_errors.append("任务触发 %s 缺少任务编号" % _key)
		elif _typeText == "request":
			if str(_trigger.get("QuestId", "")).strip_edges().is_empty():
				_errors.append("交付请求 %s 缺少任务编号" % _key)
			# 需求物品逐条校验编号与数量
			var _reqItems := AsArray(_trigger.get("ReqItems", []))
			for _index in range(_reqItems.size()):
				# 当前需求条目
				var _reqRow := AsDict(_reqItems[_index])
				if str(_reqRow.get("Id", "")).strip_edges().is_empty():
					_errors.append("交付请求 %s 的第 %d 条需求缺少物品编号" % [_key, _index + 1])
				if ToInt(_reqRow.get("Value", 0), 0) < 1:
					_errors.append("交付请求 %s 的第 %d 条需求数量必须 >= 1" % [_key, _index + 1])
			# 不足与完成分支指向的对话必须存在
			for _branchField in ["PoorNodeId", "DoneNodeId"]:
				var _branchId := IdOrEmpty(_trigger.get(_branchField, null))
				if not _branchId.is_empty() and not _nodes.has(_branchId):
					_errors.append("动作节点 %s 的交付分支对话不存在：%s" % [_key, _branchId])
		elif _typeText == "root":
			# 初始节点逐条校验约束
			var _constraints := AsArray(_trigger.get("Constraints", []))
			# 遍历约束条目
			for _index in range(_constraints.size()):
				# 取出约束字典
				var _constraint := AsDict(_constraints[_index])
				# 约束类型必须合法
				var _constraintType := TypeOf(_constraint.get("Type", ""))
				if not CONSTRAINT_TYPES.has(_constraintType):
					_errors.append("初始节点 %s 的第 %d 条类型非法：%s" % [_key, _index + 1, _constraintType])
				elif CONSTRAINT_NUMERIC.has(_constraintType):
					if ToInt(_constraint.get("Value", 0), 0) < 1:
						_errors.append("初始节点 %s 的第 %d 条数值必须 >= 1" % [_key, _index + 1])
				elif IdOrEmpty(_constraint.get("Id", null)).is_empty():
					_errors.append("初始节点 %s 的第 %d 条缺少目标编号" % [_key, _index + 1])
		# 动作节点衔接的对话必须存在
		var _nextNode := IdOrEmpty(_trigger.get("NextNodeId", null))
		if not _nextNode.is_empty() and not _nodes.has(_nextNode):
			_errors.append("动作节点 %s 的衔接对话指向不存在的对话节点：%s" % [_key, _nextNode])
		# 衔接的动作必须存在且不能指向初始节点
		var _nextTrigger := IdOrEmpty(_trigger.get("NextTriggerId", null))
		if not _nextTrigger.is_empty() and not _triggers.has(_nextTrigger):
			_errors.append("动作节点 %s 的衔接动作指向不存在的动作节点：%s" % [_key, _nextTrigger])
		if not _rootId.is_empty() and _nextTrigger == _rootId:
			_errors.append("动作节点 %s 的衔接动作不能指向初始节点" % _key)
		if not _nextNode.is_empty() and not _nextTrigger.is_empty():
			_errors.append("动作节点 %s 同时指定了衔接对话和衔接动作" % _key)

	if not _rootId.is_empty():
		# 从初始节点出发检查所有节点是否可达
		var _reach := CollectReachable(_rootId, _nodes, _triggers)
		# 取出可达对话节点集合
		var _reachNodes: Dictionary = _reach.get("nodes", {})
		# 取出可达动作节点集合
		var _reachTriggers: Dictionary = _reach.get("triggers", {})
		# 存在不可达对话节点则报错
		for _rawKey in _nodes.keys():
			if not _reachNodes.has(str(_rawKey)):
				_errors.append("对话节点 %s 从初始节点不可达（孤立节点）" % str(_rawKey))
		# 存在不可达动作节点则报错
		for _rawKey in _triggers.keys():
			if not _reachTriggers.has(str(_rawKey)):
				_errors.append("动作节点 %s 从初始节点不可达（孤立节点）" % str(_rawKey))
		if not HasEndPath(_reachNodes, _nodes, _reachTriggers, _triggers):
			_errors.append("事件图没有可到达的结束路径")
	return _errors


# 收集从初始节点可达的对话与动作节点
func CollectReachable(rootTrigger: String, nodes: Dictionary, triggers: Dictionary) -> Dictionary:
	# 可达对话节点集合, 以节点编号为键
	var _reachNodes := {}
	# 可达动作节点集合, 以动作编号为键
	var _reachTriggers := {}
	# 待处理的对话节点栈
	var _stackNodes: Array = []
	CollectTrigger(rootTrigger, _reachTriggers, nodes, triggers, _stackNodes)
	while not _stackNodes.is_empty():
		# 弹出并跳过已访问或不存在的节点
		var _nodeId := str(_stackNodes.pop_back())
		if _reachNodes.has(_nodeId) or not nodes.has(_nodeId):
			continue
		_reachNodes[_nodeId] = true
		# 取出节点字典
		var _node := AsDict(nodes[_nodeId])
		# 继续对话目标入栈
		var _nodeNext := IdOrEmpty(_node.get("NextNodeId", null))
		if nodes.has(_nodeNext):
			_stackNodes.append(_nodeNext)
		# 遍历选项的两个衔接方向
		for _entry in AsArray(_node.get("Options", [])):
			# 取出选项字典
			var _option := AsDict(_entry)
			# 选项衔接的对话节点入栈
			var _optionNext := IdOrEmpty(_option.get("NextNodeId", null))
			if nodes.has(_optionNext):
				_stackNodes.append(_optionNext)
			# 选项衔接的动作节点并入遍历
			var _optionTrigger := IdOrEmpty(_option.get("TriggerEventId", null))
			if triggers.has(_optionTrigger):
				CollectTrigger(_optionTrigger, _reachTriggers, nodes, triggers, _stackNodes)
	return {"nodes": _reachNodes, "triggers": _reachTriggers}


# 从指定动作节点出发收集可达动作与对话
func CollectTrigger(triggerId: String, reachTriggers: Dictionary, nodes: Dictionary, triggers: Dictionary, stackNodes: Array) -> void:
	# 待处理的动作节点栈, 初始放入起点
	var _queue: Array = [triggerId]
	while not _queue.is_empty():
		# 弹出并跳过已访问或不存在的节点
		var _current := str(_queue.pop_back())
		if reachTriggers.has(_current) or not triggers.has(_current):
			continue
		reachTriggers[_current] = true
		# 取出动作节点字典
		var _trigger := AsDict(triggers[_current])
		# 动作衔接的对话节点加入待处理栈
		var _nextNode := IdOrEmpty(_trigger.get("NextNodeId", null))
		if nodes.has(_nextNode):
			stackNodes.append(_nextNode)
		# 动作衔接的下一个动作入栈
		var _nextTrigger := IdOrEmpty(_trigger.get("NextTriggerId", null))
		if triggers.has(_nextTrigger):
			_queue.append(_nextTrigger)
		# 交付请求的不足分支与完成分支也算可达
		if str(_trigger.get("Type", "")).strip_edges().to_lower() == "request":
			for _branchField in ["PoorNodeId", "DoneNodeId"]:
				var _branchId := IdOrEmpty(_trigger.get(_branchField, null))
				if nodes.has(_branchId):
					stackNodes.append(_branchId)


# 判断是否存在可到达的结束路径
func HasEndPath(reachNodes: Dictionary, nodes: Dictionary, reachTriggers: Dictionary, triggers: Dictionary) -> bool:
	# 动作节点没有任何后续衔接即视为结束
	for _rawKey in reachTriggers.keys():
		# 取出动作节点字典
		var _trigger := AsDict(triggers[_rawKey])
		# 交付请求节点有不足或完成分支时不算结束
		var _hasBranch := false
		if str(_trigger.get("Type", "")).strip_edges().to_lower() == "request":
			_hasBranch = not IdOrEmpty(_trigger.get("PoorNodeId", null)).is_empty() \
				or not IdOrEmpty(_trigger.get("DoneNodeId", null)).is_empty()
		if IdOrEmpty(_trigger.get("NextNodeId", null)).is_empty() \
				and IdOrEmpty(_trigger.get("NextTriggerId", null)).is_empty() \
				and not _hasBranch:
			return true
	# 再检查对话节点是否能走到结束
	for _rawKey in reachNodes.keys():
		# 取出节点字典
		var _node := AsDict(nodes[_rawKey])
		# 无选项且无继续对话即可结束
		var _options := AsArray(_node.get("Options", []))
		if _options.is_empty():
			if IdOrEmpty(_node.get("NextNodeId", null)).is_empty():
				return true
			continue
		# 选项全部没有后续衔接即可结束
		for _entry in _options:
			# 取出选项字典
			var _option := AsDict(_entry)
			if IdOrEmpty(_option.get("NextNodeId", null)).is_empty() \
					and IdOrEmpty(_option.get("TriggerEventId", null)).is_empty():
				return true
	return false


# ------------------------------------------------------------------ 小工具

func TypeOf(value: Variant) -> String:
	# 先把值转成去掉两端空白的字符串
	var _text := str(value).strip_edges()
	# 同时准备小写形式便于匹配
	var _lowered := _text.to_lower()
	# 依次在各类取值列表中查找标准写法
	for _candidate in [REWARD_TYPES, CONSTRAINT_TYPES, TRIGGER_TYPES, IMPRISON_MODES, BATTLE_REQUIRES]:
		if _candidate.has(_text):
			return _text
		if _candidate.has(_lowered):
			return _lowered
	return _text


# 非字典值统一转成空字典
func AsDict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


# 非数组值统一转成空数组
func AsArray(value: Variant) -> Array:
	return value if value is Array else []


# 空值返回空字符串, 其余转成去掉空白的字符串
func IdOrEmpty(value: Variant) -> String:
	if value == null:
		return ""
	return str(value).strip_edges()


# 空值或纯空白字符串统一返回 null
func NullableId(value: Variant) -> Variant:
	if value == null:
		return null
	if value is String and (value as String).strip_edges().is_empty():
		return null
	# 转成字符串后判断是否为空
	var _text := str(value).strip_edges()
	return null if _text.is_empty() else _text


# 把常见类型宽松转换到整数, 失败时用备用值
func ToInt(value: Variant, fallback: int = 0) -> int:
	if value is int:
		return value
	if value is float:
		return int(round(value))
	if value is bool:
		return 1 if value else 0
	if value is String:
		# 字符串先去掉空白, 支持整数与浮点写法
		var _text := (value as String).strip_edges()
		if _text.is_valid_int():
			return _text.to_int()
		if _text.is_valid_float():
			return int(round(_text.to_float()))
	return fallback


# 把坐标统一成两个数字组成的数组
func NormalizePos(value: Variant, fallback: Array) -> Array:
	# 读取备用坐标的横坐标
	var _defaultX := int(fallback[0]) if fallback.size() >= 2 else 0
	# 读取备用坐标的纵坐标
	var _defaultY := int(fallback[1]) if fallback.size() >= 2 else 0
	# 默认结果先填备用坐标
	var _result: Array = [_defaultX, _defaultY]
	if value is Array:
		# 数组形态取前两项
		var _pair: Array = value
		if _pair.size() >= 2:
			_result = [NumberOr(_pair[0], _defaultX), NumberOr(_pair[1], _defaultY)]
	elif value is Vector2:
		# Vector2 形态直接取分量取整
		var _point: Vector2 = value
		_result = [int(round(_point.x)), int(round(_point.y))]
	elif value is Dictionary:
		# 字典形态读取 x 与 y 键
		var _pointMap: Dictionary = value
		_result = [NumberOr(_pointMap.get("x", _defaultX), _defaultX), NumberOr(_pointMap.get("y", _defaultY), _defaultY)]
	return _result


# 数字或合法数字字符串直接返回, 否则用备用值
func NumberOr(value: Variant, fallback: int) -> Variant:
	if value is int:
		return value
	if value is float:
		if is_equal_approx(value, round(value)):
			return int(round(value))
		return value
	if value is String:
		# 字符串先去掉空白再判断
		var _text := (value as String).strip_edges()
		if _text.is_valid_int():
			return _text.to_int()
		if _text.is_valid_float():
			return _text.to_float()
	return fallback
