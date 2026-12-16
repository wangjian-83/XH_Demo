class_name AIService
extends RefCounted

# AI 决策服务：读取 Assets/Config/ai 下的行为树 JSON，为战斗单位选择一个技能与目标。
# 运行时只读取 JSON 数据，所有条件与动作都是白名单匹配，绝不使用 eval。
# JSON 由 Addons/AiGraph 编辑器插件导出。纯计算搬到 AILogic，这里只留读写与编排。

# 预载同名逻辑类：不依赖编辑器的 global class 缓存。
@warning_ignore("shadowed_global_identifier")
# AI 纯规则 .
const AI_LOGIC := preload("res://Assets/Scripts/AI/AILogic.gd")
# 情绪纯计算层：唯一写情绪的地方；这里只做节拍、事件入口与黑板镜像。
const EMOTION_MODEL := preload("res://Assets/Scripts/AI/EmotionModel.gd")
# 记忆插座：Instance 永不为 null（拔掉/空壳时 bias 恒 1.0，行为不变）。
# 预载同名插座：不依赖编辑器的 global class 缓存。
@warning_ignore("shadowed_global_identifier")
# 记忆入口 .
const MEMORY_MGR := preload("res://Assets/Scripts/AI/MemoryMgr.gd")
# 节点注册表：框架条件（比较算子）+ 业务条件节点（在雨中 / 靠近主角 …）都按类型 id 派发。
const NODE_CATALOG := preload("res://Assets/Scripts/AI/nodes/NodeCatalog.gd")

# 行为树最大深度 .
const MAX_DEPTH := 24
# 单次执行最大步数 .
const MAX_STEPS := 512
# 单节点最大重复 .
const MAX_REPEAT := 16
# 低血线比例 .
const LOW_HP_RATIO := 0.4

# 世界侧动作总表：飞行 + 地面怪/日常（走格 / 追 / 打 / 回家）。
# 行为树的动作叶子命中这张表就原样透传给执行器，不查技能表。
const WORLD_ACTIONS := ["cruise", "circle", "land", "perch", "takeoff", "flee", "path",
	"wander", "chase", "engage", "home", "goto", "follow",
	"patrolRoute", "guardPoint", "face", "sit", "sleep", "work", "eat", "useObject", "talk",
	# 社交动作（2026-11-15）：对着另一个 NPC / 可破坏物做事，情绪结果全部发 EMOTION_EVENT。
	"provoke", "soothe", "vandalize", "hide",
	# 对话动作（2026-11-16）：AI 只给台词 ID/目标，执行器取文本显示并按事件 ID 投递。
	"say"]
# 棋战动作：不走技能表，原样交给棋战计划器（防御/撤退/道具）。
const BATTLE_ACTIONS := ["defend", "retreat", "useItem"]

# 所属模块 .
var module: Variant = null
# 行为树缓存 .
var treeCache: Dictionary = {}
# 每张图的视野半径缓存（取图里最大的 actorNear 感知圈） .
var sightRadiusCache: Dictionary = {}
# 坏树记录 .
var badTrees: Dictionary = {}
# 技能表 .
var skills: Dictionary = {}
# 技能表是否已加载 .
var skillsLoaded := false
# 每单位一块黑板（uid 为键）：图里 set/add 写、条件 bb_* 读；跨拍/跨图保留。
# 活引用，跨拍/跨图保留；执行器与情绪层也可以直接读写。
var blackboards: Dictionary = {}
# 事件时钟：由世界逻辑喂入秒数，不读 OS 时钟；断线/暂停时不乱跑。
var nowSeconds := 0.0
# 情绪层（data/emotions.json 没配时为 null，所有情绪条件读不到值自然落空）。
var emotionModel = null
# 随机数发生器 .
var rng := RandomNumberGenerator.new()


# 装配模块并读取树与技能表 .
func Setup(module: Variant) -> bool:
	self.module = module
	treeCache.clear()
	sightRadiusCache.clear()
	badTrees.clear()
	blackboards.clear()
	skills.clear()
	skillsLoaded = false
	nowSeconds = 0.0
	rng.randomize()
	if module == null or not module.has_method("Assets"):
		return false
	var _assets: Variant = module.Assets()
	if _assets == null or not _assets.has_method("LoadJson"):
		return false
	EnsureSkillTable()
	emotionModel = null
	var _rules: Variant = _assets.LoadJson("data/emotions.json", {})
	if _rules is Dictionary and not (_rules as Dictionary).is_empty():
		emotionModel = EMOTION_MODEL.new()
		emotionModel.Setup(_rules)
	return true


# 列出全部可用行为树 .
func ListTrees() -> Array:
	var _found: Dictionary = {}
	CollectTreeDir("res://Assets/Config/ai", _found)
	var _assets := Assets()
	if _assets != null and _assets.has_method("RemoteRoot"):
		var _remote := str(_assets.RemoteRoot())
		if not _remote.is_empty():
			CollectTreeDir(_remote.path_join(AIModelDefine.ROOT_REL), _found)
	var _result: Array = _found.keys()
	_result.sort()
	return _result


# 收集目录下的树文件 .
func CollectTreeDir(dirPath: String, found: Dictionary) -> void:
	var _dir := DirAccess.open(dirPath)
	if _dir == null:
		return
	_dir.list_dir_begin()
	var _fileName := _dir.get_next()
	while not _fileName.is_empty():
		if not _dir.current_is_dir() and _fileName.get_extension().to_lower() == "json":
			found[_fileName.get_basename()] = true
		_fileName = _dir.get_next()
	_dir.list_dir_end()


# 按 id 读行为树 .
func LoadTree(treeId: String) -> Dictionary:
	var _id := treeId.strip_edges()
	if not IsSafeId(_id):
		return {}
	if treeCache.has(_id):
		var _cached: Variant = treeCache[_id]
		if _cached is Dictionary:
			return _cached
	if badTrees.has(_id):
		return {}
	var _assets := Assets()
	if _assets == null:
		return {}
	var _raw: Variant = _assets.LoadJson("%s/%s.json" % [AIModelDefine.ROOT_REL, _id], null)
	if not (_raw is Dictionary):
		badTrees[_id] = true
		return {}
	var _normalized := NormalizeTree(_raw, _id)
	if _normalized.is_empty():
		badTrees[_id] = true
		return {}
	treeCache[_id] = _normalized
	return _normalized


# 清空行为树缓存 .
func ClearCache() -> void:
	treeCache.clear()
	sightRadiusCache.clear()
	badTrees.clear()


# 该 AI 图的视野半径：递归找 actorNear 的最大值（含战斗子树），没有就 0。
func SightRadius(treeId: String) -> float:
	var _id := treeId.strip_edges()
	if _id.is_empty():
		return 0.0
	if sightRadiusCache.has(_id):
		return float(sightRadiusCache[_id])
	var _visited: Dictionary = {}
	var _radius := MaxSightRadiusInTree(_id, _visited)
	sightRadiusCache[_id] = _radius
	return _radius


# 在单棵行为树里找 actorNear 的最大视野半径 , 带环路访问标记 .
func MaxSightRadiusInTree(treeId: String, visited: Dictionary) -> float:
	if visited.has(treeId):
		return 0.0
	visited[treeId] = true
	var _definition := LoadTree(treeId)
	if _definition.is_empty():
		return 0.0
	return MaxSightRadiusInNode(_definition.get("tree", {}) as Dictionary, visited)


# 在单个行为树节点子树里递归找最大视野半径 .
func MaxSightRadiusInNode(node: Dictionary, visited: Dictionary) -> float:
	var _max := 0.0
	var _nodeType := str(node.get("type", ""))
	var _props: Dictionary = node.get("props", {}) if node.get("props") is Dictionary else {}
	if _nodeType == "actorNear":
		_max = maxf(_max, float(_props.get("value", 0.0)))
	if _nodeType == "subtree":
		var _ref := str(_props.get("tree", "")).strip_edges()
		if not _ref.is_empty():
			_max = maxf(_max, MaxSightRadiusInTree(_ref, visited))
	for _rawChild in node.get("children", []):
		if _rawChild is Dictionary:
			_max = maxf(_max, MaxSightRadiusInNode(_rawChild, visited))
	return _max


# 该单位的黑板（活引用）：没有就建一块。uid / name:side 同一套身份。
func Blackboard(actor: Dictionary) -> Dictionary:
	var _key := ActorKey(actor)
	if _key.is_empty():
		return {}
	if not blackboards.has(_key):
		blackboards[_key] = {}
	return blackboards[_key]


# 对话事件契约（2026-11-16）：三枚系统黑板键，AI 层只读 ID/引用，不读文本。
# event.id = 当前待处理事件的执行 ID；不带事件时这些键不存在。
# 单槽：新事件覆盖旧事件；短 TTL 到期自动清；目标产出 say 后由执行器调用 consume 清。
const EVENT_KEY_ID := "event.id"
# 事件来源键 .
const EVENT_KEY_SOURCE := "event.source"
# 事件目标键 .
const EVENT_KEY_TARGET := "event.target"
# 事件过期时间键 .
const EVENT_KEY_EXPIRES := "event.expiresAt"
# 默认 5 秒，可由 aiSettings.npcDialogueEventTtl 覆盖；防 NPC 走远/死亡后留旧事。
const EVENT_TTL_DEFAULT := 5.0

# 投递一件对话事件：非目标不写，expects_response=false 不写；单槽覆盖。
# source/target 传单位引用字典或字符串 ID；黑板里只存 ID 字符串。
# 返回是否真的投递，方便投递方统计/调试；不产生文本，不改对方行为。
func DeliverEvent(targetActor: Dictionary, eventId: String, source: Variant = null,
		target: Variant = null, expectsResponse: bool = true,
		ttlSeconds: float = EVENT_TTL_DEFAULT) -> bool:
	var _eid := str(eventId).strip_edges()
	var _targetUid := ActorKey(targetActor)
	if _eid.is_empty() or _targetUid.is_empty() or not expectsResponse:
		return false
	var _board := Blackboard(targetActor)
	var _sourceId := EventRefId(source)
	var _targetId := EventRefId(target)
	if _targetId.is_empty():
		_targetId = _targetUid
	_board[EVENT_KEY_ID] = _eid
	_board[EVENT_KEY_SOURCE] = _sourceId
	_board[EVENT_KEY_TARGET] = _targetId
	_board[EVENT_KEY_EXPIRES] = nowSeconds + maxf(ttlSeconds, 0.0)
	return true


# 当前待处理事件 ID：没有事件时返回空串；只给执行器/探针读，不参与选台词。
func PendingEventId(actor: Dictionary) -> String:
	var _key := ActorKey(actor)
	if _key.is_empty() or not blackboards.has(_key):
		return ""
	var _board: Variant = blackboards[_key]
	if not (_board is Dictionary):
		return ""
	return str((_board as Dictionary).get(EVENT_KEY_ID, ""))


# 当前事件的来源 ID（说给谁的那位）；没有事件返回空串。只读，不解析内容。
func PendingEventSource(actor: Dictionary) -> String:
	var _key := ActorKey(actor)
	if _key.is_empty() or not blackboards.has(_key):
		return ""
	var _board: Variant = blackboards[_key]
	if not (_board is Dictionary):
		return ""
	return str((_board as Dictionary).get(EVENT_KEY_SOURCE, ""))


# 对方产出 say 后消费事件：只清当前这一件，没事件时是空操作。
func ConsumeEvent(actor: Dictionary) -> void:
	var _board := Blackboard(actor)
	for _key in [EVENT_KEY_ID, EVENT_KEY_SOURCE, EVENT_KEY_TARGET, EVENT_KEY_EXPIRES]:
		_board.erase(_key)


# 世界逻辑拍调（1Hz）：遍历黑板查到期键，过期自动清；无事件时只做一次空键检查，
# 不逐帧、不扫整张地图，成本随在场单位数线性且很低。
func ExpireEvents(nowSeconds: float) -> void:
	nowSeconds = maxf(nowSeconds, 0.0)
	for _key in blackboards.keys():
		var _board: Variant = blackboards[_key]
		if not (_board is Dictionary) or not (_board as Dictionary).has(EVENT_KEY_EXPIRES):
			continue
		if nowSeconds >= float((_board as Dictionary).get(EVENT_KEY_EXPIRES, 0.0)):
			ConsumeEvent({"uid": str(_key)})


# 事件 ID 的取法：字典优先 uid/id/name，其他类型转文本；不解析内容。
func EventRefId(reference: Variant) -> String:
	if reference is Dictionary:
		var _ref: Dictionary = reference
		for _key in ["uid", "id", "name"]:
			var _got := str(_ref.get(_key, "")).strip_edges()
			if not _got.is_empty():
				return _got
		return ""
	return str(reference).strip_edges()


# 拷贝上下文并挂上黑板：图里的条件与动作都从 ctx["bb"] 读写同一块。
# 情绪值每拍镜像成只读的 emotion.* 键（图只读；写入由 _write_blackboard 拒绝）。
# 对外状态名每拍镜像成只读的 self.state 键：分支可以表达"我现在在哪个阶段 + 这个阶段多久"
# （纯守卫树复现"停留 N 秒再换"这类计时行为靠它，不靠阶段变量）。
func ContextWithBb(actor: Dictionary, context: Dictionary) -> Dictionary:
	var _ctx := NormalizeContext(context)
	var _key := ActorKey(actor)
	if not _key.is_empty():
		var _board := Blackboard(actor)
		_ctx["bb"] = _board
		if emotionModel != null:
			var _values: Dictionary = emotionModel.Values(_key)
			for _name in _values.keys():
				_board["emotion." + str(_name)] = _values[_name]
		_board["self.state"] = str(_ctx.get("selfState", ""))
	return _ctx


# 取 actor 黑板键 .
func ActorKey(actor: Dictionary) -> String:
	var _uid := Uid(actor)
	if _uid.is_empty():
		_uid = "%s:%s" % [str(actor.get("name", "")), str(actor.get("side", ""))]
	return _uid


# 选择战斗动作 .
func ChooseAction(actor: Dictionary, context: Dictionary) -> Dictionary:
	if actor.is_empty():
		return {"skillId": "", "targetUid": ""}
	var _ctx := ContextWithBb(actor, context)
	var _treeId := str(actor.get("ai", "")).strip_edges()
	if _treeId.is_empty():
		return FallbackAction(actor, _ctx)
	var _definition := LoadTree(_treeId)
	if _definition.is_empty():
		return FallbackAction(actor, _ctx)
	var _rawAction := RunDefinition(_definition, actor, _ctx, _treeId)
	var _rawKindRaw := str((_rawAction as Dictionary).get("action", "")).strip_edges() 		if _rawAction is Dictionary else ""
	var _rawKind := _rawKindRaw.to_lower()
	if BATTLE_ACTIONS.has(_rawKindRaw) or BATTLE_ACTIONS.has(_rawKind):
		return (_rawAction as Dictionary).duplicate(true)
	var _action := SanitizeAction(_rawAction, actor, _ctx)
	if not _action.is_empty():
		return _action
	return FallbackAction(actor, _ctx)


# 供编辑器预览或测试使用：直接跑一份内存中的图定义，不读取文件。
func ChooseActionFromTree(actor: Dictionary, context: Dictionary, definition: Dictionary) -> Dictionary:
	if actor.is_empty() or definition.is_empty():
		return {}
	var _ctx := ContextWithBb(actor, context)
	var _treeId := str(definition.get("id", "<inline>"))
	var _rawAction := RunDefinition(definition, actor, _ctx, _treeId)
	return SanitizeAction(_rawAction, actor, _ctx)


# 世界侧入口：把选中的状态和动作原样交还执行器。
# 与 choose_action 的区别：不查技能表、不过 _sanitize_action、不抽范围随机数。
# BT 用叶子节点 id 当状态 id（stateTime 照用），动作原样透传。
# 返回 {state, action}；没有定义 / 没有状态 / 没有可执行动作时返回 {}。
func ChooseIntent(actor: Dictionary, ctx: Dictionary) -> Dictionary:
	if actor.is_empty():
		return {}
	var _treeId := str(actor.get("ai", "")).strip_edges()
	if _treeId.is_empty():
		return {}
	var _definition := LoadTree(_treeId)
	if _definition.is_empty():
		return {}
	var _context := ContextWithBb(actor, ctx)
	return IntentFromDefinition(_definition, actor, _context, _treeId)


# 供编辑器预览或测试使用：直接跑一份内存中的行为树定义，不读取文件。
func ChooseIntentFromTree(actor: Dictionary, ctx: Dictionary, definition: Dictionary) -> Dictionary:
	if actor.is_empty() or definition.is_empty():
		return {}
	var _context := ContextWithBb(actor, ctx)
	var _treeId := str(definition.get("id", "<inline>"))
	return IntentFromDefinition(definition, actor, _context, _treeId)


# 世界侧意图：行为树跑一遍取叶子的动作。
func IntentFromDefinition(definition: Dictionary, actor: Dictionary, context: Dictionary,
		treeId: String) -> Dictionary:
	SeedBlackboardDefaults(definition, context)
	# 行为树：叶子节点 id 当状态 id；动作已经由动作叶子原样带出来。
	# 叶子 / 子树声明了 stateName 时优先用它当对外状态名——执行器的对白与 stateTime 计时口径不变。
	var _result := RunBtResult(definition, actor, context)
	if not bool(_result.get("success", false)):
		return {}
	var _rawAction: Variant = _result.get("action", {})
	if not (_rawAction is Dictionary) or (_rawAction as Dictionary).is_empty():
		return {}
	var _node := str(_result.get("stateName", "")).strip_edges()
	if _node.is_empty():
		_node = str(_result.get("node", "")).strip_edges()
	if _node.is_empty():
		_node = treeId
	return {"state": _node, "action": (_rawAction as Dictionary).duplicate(true)}


# ------------------------------------------------------------------ 图定义

# 图定义归一化交给 AILogic，这里保留同名入口给 load_tree 用。
func NormalizeTree(raw: Dictionary, fallbackId: String) -> Dictionary:
	return AI_LOGIC.NormalizeTree(raw, fallbackId)


# 图级黑板声明：单位第一次跑这张图时，把 blackboard.vars 的初值补进它的黑板。
# emotion.* 由情绪层每拍镜像，这里跳过；已经有值的键不覆盖（set/add 写过的保持现值）。
func SeedBlackboardDefaults(definition: Dictionary, ctx: Dictionary) -> void:
	var _rawBoard: Variant = ctx.get("bb", null)
	if not (_rawBoard is Dictionary):
		return
	var _board: Dictionary = _rawBoard
	var _meta := AsDict(definition.get("blackboard", {}))
	for _entry in AsArray(_meta.get("vars", [])):
		if not (_entry is Dictionary):
			continue
		var _key := str((_entry as Dictionary).get("key", "")).strip_edges()
		if _key.is_empty() or _key.begins_with("emotion.") or _board.has(_key):
			continue
		_board[_key] = (_entry as Dictionary).get("default", 0)


# 按图定义执行一次 .
func RunDefinition(definition: Dictionary, actor: Dictionary, ctx: Dictionary, treeId: String) -> Dictionary:
	SeedBlackboardDefaults(definition, ctx)
	return RunBt(definition, actor, ctx)


# ------------------------------------------------------------------ 行为树

func RunBt(definition: Dictionary, actor: Dictionary, ctx: Dictionary) -> Dictionary:
	var _result := RunBtResult(definition, actor, ctx)
	if not bool(_result.get("success", false)):
		return {}
	var _action: Variant = _result.get("action", {})
	return _action if _action is Dictionary else {}


# 跑一遍行为树，返回完整结果（success / action / halt / node）。
# node 是产出动作的叶子节点 id：世界侧把它当状态 id 用（stateTime 按它计时）。
func RunBtResult(definition: Dictionary, actor: Dictionary, ctx: Dictionary) -> Dictionary:
	var _budget := {"steps": 0}
	return RunBtSubtree(definition, actor, ctx, 0, _budget)


# 从一张图的根开跑（子图复用同一份 budget/depth，防止循环引用把栈跑爆）。
func RunBtSubtree(definition: Dictionary, actor: Dictionary, ctx: Dictionary,
		depth: int, budget: Dictionary) -> Dictionary:
	var _tree := AsDict(definition.get("tree", {}))
	var _root: Variant = _tree.get("root", {})
	if not (_root is Dictionary):
		return {}
	return RunBtNode(_root, actor, ctx, depth, budget)


# 执行一个行为树节点 .
func RunBtNode(node: Variant, actor: Dictionary, ctx: Dictionary, depth: int, budget: Dictionary) -> Dictionary:
	if depth > MAX_DEPTH:
		return BtResult(false)
	budget["steps"] = int(budget.get("steps", 0)) + 1
	if int(budget.get("steps", 0)) > MAX_STEPS:
		return BtResult(false)
	if not (node is Dictionary):
		return BtResult(false)
	var _dictNode: Dictionary = node
	var _nodeTypeRaw := str(_dictNode.get("type", "")).strip_edges()
	var _nodeType := _nodeTypeRaw.to_lower()
	var _nodeId := str(_dictNode.get("id", "")).strip_edges()
	var _props := AsDict(_dictNode.get("props", {}))
	var _children := AsArray(_dictNode.get("children", []))
	# 业务条件节点：图里的独立节点类型（在雨中 / 靠近主角 / 附近有 NPC …），
	# 自己的实现文件判定成立与否；框架不认识它们，只按注册表派发。
	var _bizNode := NODE_CATALOG.Business(_nodeTypeRaw)
	if _bizNode == null:
		_bizNode = NODE_CATALOG.Business(_nodeType)
	if _bizNode != null:
		return BtResult(_bizNode.Evaluate(_props, actor, ctx, LOW_HP_RATIO), {}, false, _nodeId)
	match _nodeType:
		"sequence":
			var _namedSeen := ""
			for _child in _children:
				var _seqResult := RunBtNode(_child, actor, ctx, depth + 1, budget)
				_namedSeen = KeepStateName(_namedSeen, _seqResult)
				if bool(_seqResult.get("halt", false)):
					if not _namedSeen.is_empty():
						_seqResult["stateName"] = _namedSeen
					return _seqResult
				if not bool(_seqResult.get("success", false)):
					return BtResult(false)
			var _seqDone := BtResult(true)
			if not _namedSeen.is_empty():
				_seqDone["stateName"] = _namedSeen
			return _seqDone
		"selector":
			for _child in _children:
				var _selResult := RunBtNode(_child, actor, ctx, depth + 1, budget)
				if bool(_selResult.get("halt", false)):
					return _selResult
				if bool(_selResult.get("success", false)):
					return _selResult
			return BtResult(false)
		"prioritySelector":
			# 按子节点 props.priority 从大到小依次判断；相同优先级保持连线顺序。
			if _children.is_empty():
				return BtResult(false)
			var _ranked: Array = []
			for _i in range(_children.size()):
				_ranked.append({"node": _children[_i], "priority": BtPriorityOf(_children[_i]), "index": _i})
			_ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				if int(a.get("priority", 0)) == int(b.get("priority", 0)):
					return int(a.get("index", 0)) < int(b.get("index", 0))
				return int(a.get("priority", 0)) > int(b.get("priority", 0)))
			for _entry in _ranked:
				var _psResult := RunBtNode(_entry.get("node"), actor, ctx, depth + 1, budget)
				if bool(_psResult.get("halt", false)):
					return _psResult
				if bool(_psResult.get("success", false)):
					return _psResult
			return BtResult(false)
		"condition":
			return BtResult(CheckCondition(_props, actor, ctx), {}, false, _nodeId)
		"action":
			var _actionResult := RunActionNode(_props, actor, ctx)
			_actionResult["node"] = _nodeId
			var _named := BtStateNameOf(_dictNode)
			if not _named.is_empty():
				# 动作叶子自己声明对外状态名：比叶子 id 更稳定，
				# 阶段内部换叶子也不算换状态（对白 / stateTime 不会被打断）。
				_actionResult["stateName"] = _named
			return _actionResult
		"wait", "skip":
			return BtResult(true, {}, true, _nodeId)
		"inverter":
			if _children.is_empty():
				return BtResult(false)
			var _invertResult := RunBtNode(_children[0], actor, ctx, depth + 1, budget)
			if bool(_invertResult.get("halt", false)):
				return BtResult(false)
			return BtResult(not bool(_invertResult.get("success", false)))
		"repeat":
			if _children.is_empty():
				return BtResult(false)
			var _times := clampi(int(Num(_props.get("times", 1), 1.0)), 1, MAX_REPEAT)
			for _i in range(_times):
				var _repeatResult := RunBtNode(_children[0], actor, ctx, depth + 1, budget)
				if bool(_repeatResult.get("halt", false)):
					return _repeatResult
				if not bool(_repeatResult.get("success", false)):
					return BtResult(false)
			return BtResult(true)
		"subtree":
			# 子树：引用另一张行为树，共用同一份 ctx / 黑板 / budget。
			# 叶子 id 带上被引用图名，避免两张子树里同名的叶子互相顶掉状态。
			var _ref := str(_props.get("tree", "")).strip_edges()
			if _ref.is_empty():
				return BtResult(false, {}, false, _nodeId)
			var _refDefinition := LoadTree(_ref)
			if _refDefinition.is_empty() \
					or str(_refDefinition.get("type", "behaviorTree")).to_lower() != "behaviortree":
				return BtResult(false, {}, false, _nodeId)
			var _subResult := RunBtSubtree(_refDefinition, actor, ctx, depth + 1, budget)
			if not bool(_subResult.get("success", false)):
				return BtResult(false, {}, false, _nodeId)
			var _subNode := str(_subResult.get("node", "")).strip_edges()
			if not _subNode.is_empty():
				_subResult["node"] = "%s:%s" % [_ref, _subNode]
			# 子树也可以声明对外状态名：多张图拼成一个阶段时，状态名由引用处统一决定。
			var _subNamed := BtStateNameOf(_dictNode)
			if not _subNamed.is_empty():
				_subResult["stateName"] = _subNamed
			return _subResult
		"parallel":
			# 单动作并行：条件/写入并行跑，动作取第一个 halt；任一失败整条失败。
			for _child in _children:
				var _parResult := RunBtNode(_child, actor, ctx, depth + 1, budget)
				if bool(_parResult.get("halt", false)):
					return _parResult
				if not bool(_parResult.get("success", false)):
					return BtResult(false)
			return BtResult(true)
		"randomSelector":
			# 稳定随机：用 ctx.roll（执行器进入状态时摇一次）选一支；缺失选第一支。
			if _children.is_empty():
				return BtResult(false)
			var _roll := 0.0
			var _rawRoll: Variant = ctx.get("roll", null)
			if _rawRoll is int or _rawRoll is float:
				_roll = clampf(float(_rawRoll), 0.0, 0.999999)
			var _index := mini(int(floor(_roll * float(_children.size()))), _children.size() - 1)
			return RunBtNode(_children[_index], actor, ctx, depth + 1, budget)
		"cooldown":
			# 冷却：黑板记 cd.<key> 时间戳；冷却中整支失败，成功动作后刷新时间戳。
			if _children.is_empty():
				return BtResult(false)
			var _cdKey := str(_props.get("key", "")).strip_edges()
			var _seconds := maxf(Num(_props.get("seconds", 0), 0.0), 0.0)
			var _rawBoard: Variant = ctx.get("bb", null)
			if _cdKey.is_empty() or not (_rawBoard is Dictionary):
				return RunBtNode(_children[0], actor, ctx, depth + 1, budget)
			var _board: Dictionary = _rawBoard
			var _stampKey := "cd." + _cdKey
			var _now := float(Time.get_ticks_msec()) / 1000.0
			var _last := float(_board.get(_stampKey, -1.0e12))
			if _now - _last < _seconds:
				return BtResult(false)
			var _cdResult := RunBtNode(_children[0], actor, ctx, depth + 1, budget)
			if bool(_cdResult.get("success", false)):
				_board[_stampKey] = _now
			return _cdResult
		"forceSuccess":
			if _children.is_empty():
				return BtResult(true)
			var _okResult := RunBtNode(_children[0], actor, ctx, depth + 1, budget)
			if bool(_okResult.get("halt", false)):
				return _okResult
			return BtResult(true)
		"forceFail":
			if not _children.is_empty():
				RunBtNode(_children[0], actor, ctx, depth + 1, budget)
			return BtResult(false)
		_:
			return BtResult(false, {}, false, _nodeId)


# 构造节点返回 .
func BtResult(success: bool, action: Dictionary = {}, halt: bool = false,
		node: String = "") -> Dictionary:
	return {"success": success, "action": action, "halt": halt, "node": node}


# 对外状态名：动作叶子 / 子树的可选属性 stateName。
# 图里写了它，执行器看到的状态就是这个名字，而不是内部叶子 id——
# 这样一张纯 BT 也能对世界侧保持稳定的“阶段名”（对白 / stateTime 计时 / 换图都按它走）。
func BtStateNameOf(node: Dictionary) -> String:
	var _props := AsDict(node.get("props", {}))
	return str(_props.get("stateName", "")).strip_edges()


# 沿执行链收集对外状态名：子节点报了就记下来，后面没报的沿用前一个。
# 只在本拍真正走到的分支里发生，所以不会串到别的分支。
func KeepStateName(current: String, result: Dictionary) -> String:
	var _named := str(result.get("stateName", "")).strip_edges()
	return _named if not _named.is_empty() else current


# 优先级选择的子节点优先级；缺省 0。数字大的先执行。
func BtPriorityOf(node: Variant) -> int:
	if not (node is Dictionary):
		return 0
	var _props := AsDict((node as Dictionary).get("props", {}))
	return int(Num(_props.get("priority", 0), 0.0))


# 执行动作节点 .
func RunActionNode(props: Dictionary, actor: Dictionary, ctx: Dictionary) -> Dictionary:
	var _actionKindRaw := str(props.get("action", "cast")).strip_edges()
	var _actionKind := _actionKindRaw.to_lower()
	if _actionKind.is_empty():
		_actionKind = "cast"
	match _actionKind:
		"cast":
			var _action := ResolveCast(props, actor, ctx)
			if _action.is_empty():
				return BtResult(false)
			return BtResult(true, _action, true)
		"wait", "skip", "pass", "none":
			# 世界侧要看到"待机"这个动作本身（执行器才知道该站住）；战斗侧没有 skillId 会自然回落。
			return BtResult(true, ActionProps(props), true)
		"defend", "retreat", "useitem", "useItem":
			# 棋战动作：AI 层只出意图，计划器解释（防御/撤退/道具）。
			return BtResult(true, ActionProps(props), true)
		"set", "add":
			# 黑板写入：不 halt，序列里的后续节点同一拍继续跑（先备参数，再干活）。
			return WriteBlackboard(_actionKind, props, ctx)
		_:
			# 世界侧动作（飞行 / 走格 / 追 / 打 / 回家）：AI 层只透传，执行器解释。
			if WORLD_ACTIONS.has(_actionKindRaw) or WORLD_ACTIONS.has(_actionKind):
				var _worldAction: Dictionary = ActionProps(props)
				# 社交目标可以由图里的 set 写入黑板 target.npc；动作参数 target 为空时从黑板补。
				if (_actionKind == "provoke" or _actionKind == "soothe") \
						and str(_worldAction.get("target", "")).strip_edges().is_empty():
					var _board: Variant = ctx.get("bb", null)
					if _board is Dictionary and (_board as Dictionary).has("target.npc"):
						_worldAction["target"] = str((_board as Dictionary).get("target.npc", ""))
				return BtResult(true, _worldAction, true)
			return BtResult(false)


# 交给执行器的动作字典：深拷贝去掉 AI 层专用元属性（stateName 只给 AI 层识别状态用）。
func ActionProps(props: Dictionary) -> Dictionary:
	var _out: Dictionary = props.duplicate(true)
	_out.erase("stateName")
	return _out


# 黑板写入：set 直接赋值（数字/字符串都行），add 按数字累加；失败不 halt 也不改黑板。
func WriteBlackboard(kind: String, props: Dictionary, ctx: Dictionary) -> Dictionary:
	var _key := str(props.get("key", "")).strip_edges()
	var _rawBoard: Variant = ctx.get("bb", null)
	if _key.is_empty() or not (_rawBoard is Dictionary):
		return BtResult(false)
	# 情绪只能由情绪层（事件 + 衰减）写；行为节点最多发事件，不能直接改分。
	# self.* 是执行器每拍镜像的只读事实（当前对外状态名），同样禁止图里写入。
	if _key.begins_with("emotion.") or _key.begins_with("self."):
		return BtResult(false)
	var _board: Dictionary = _rawBoard
	if kind == "set":
		_board[_key] = props.get("value", 0)
		return BtResult(true)
	_board[_key] = Num(_board.get(_key, 0), 0.0) + Num(props.get("value", 0), 0.0)
	return BtResult(true)


# 情绪节拍：世界侧每个逻辑拍调一次（现实秒）。
func TickEmotions(deltaSeconds: float) -> void:
	if emotionModel != null:
		emotionModel.Tick(deltaSeconds)


# 情绪事件入口：actor 上的性格系数从 emotions.json 取（缺省 default）。
# 记忆缝线：冲量乘 MemoryMgr 的 bias（拔掉/空壳恒 1.0，与没缝线时逐位一致），
# 并给记忆层记一笔（空壳只进内存表）；source 标记忆来源，默认 player 向后兼容。
func ApplyEmotionEvent(actor: Dictionary, eventId: String, source: String = "player") -> void:
	if emotionModel == null or actor.is_empty():
		return
	var _key := ActorKey(actor)
	if _key.is_empty():
		return
	var _personality := str(actor.get("personality", "default"))
	var _bias: float = MEMORY_MGR.Instance.Bias(_key, source)
	MEMORY_MGR.Instance.Remember(_key, eventId, source)
	# 性格系数 × 记忆偏置：情绪层算法不动，把每个情绪的基础系数乘上 bias 再传入。
	# 覆盖面 = 情绪板 + 性格表的名字（default 性格表是空的，必须在这里补齐系数，
	# 否则空表会把偏置吞掉；两边都没覆盖到的名字在情绪层仍按系数 1.0 落地，与缝线前一致）。
	var _coeffs: Dictionary = emotionModel.PersonalityCoeffs(_personality)
	var _names := {}
	for _rawName in emotionModel.Values(_key).keys():
		_names[str(_rawName)] = true
	for _rawName in _coeffs.keys():
		_names[str(_rawName)] = true
	var _scaled: Dictionary = {}
	for _emotionName in _names.keys():
		var _base: Variant = _coeffs.get(_emotionName, 1.0)
		_scaled[_emotionName] = (float(_base) if (_base is int or _base is float) else 1.0) * _bias
	emotionModel.ApplyEvent(_key, eventId, _scaled)


# 该 actor 的情绪值（只读快照；探针/预览用）。
func EmotionValues(actor: Dictionary) -> Dictionary:
	if emotionModel == null:
		return {}
	return emotionModel.Values(ActorKey(actor)).duplicate(true)


# 当前情绪名（calm / angry / moved / …）；没有情绪层时 calm。
func CurrentEmotion(actor: Dictionary) -> String:
	if emotionModel == null:
		return "calm"
	return emotionModel.Current(ActorKey(actor))


# 久别重逢阈值（emotions.json reunion_days，天）；没有情绪层时 0 = 不判重逢。
# 世界侧对话开始时用它决定要不要发 reunion 事件。
func EmotionReunionDays() -> int:
	return emotionModel.ReunionDays() if emotionModel != null else 0


# 解析施放目标 .
func ResolveCast(props: Dictionary, actor: Dictionary, ctx: Dictionary) -> Dictionary:
	var _explicitId := ConstDefine.IdText(props.get("skillId", ""))
	var _tag := str(props.get("tag", "")).strip_edges()
	var _picked := ""
	if not _explicitId.is_empty() and SkillAvailable(actor, _explicitId, ctx):
		_picked = _explicitId
	if _picked.is_empty() and not _tag.is_empty():
		for _candidate in RankedAvailable(actor, ctx):
			var _candidateId := ConstDefine.IdText(_candidate.get("id", ""))
			var _candidateDef := SkillDef(_candidateId, ctx)
			if TagsContain(_candidateDef, _tag):
				_picked = _candidateId
				break
	elif _picked.is_empty() and _explicitId.is_empty() and _tag.is_empty():
		for _candidate in RankedAvailable(actor, ctx):
			var _candidateId := ConstDefine.IdText(_candidate.get("id", ""))
			var _candidateDef := SkillDef(_candidateId, ctx)
			if IsDamageSkill(_candidateDef) and not IsHealSkill(_candidateDef):
				_picked = _candidateId
				break
	if _picked.is_empty():
		return {}
	var _definition := SkillDef(_picked, ctx)
	if _definition.is_empty():
		return {}
	var _modeOverride := str(props.get("target", "")).strip_edges()
	var _targetUid := PickTarget(_picked, _definition, actor, ctx, _modeOverride)
	if _targetUid.is_empty():
		return {}
	return {"skillId": _picked, "targetUid": _targetUid}


# ------------------------------------------------------------------ 条件

# 条件判定交给 AILogic；低血线常量仍由这里持有并传入。
func CheckCondition(condition: Variant, actor: Dictionary, ctx: Dictionary) -> bool:
	return AI_LOGIC.CheckCondition(condition, actor, ctx, LOW_HP_RATIO)


# 取比例参数 .
func RatioParam(cond: Dictionary, fallback: float) -> float:
	return AI_LOGIC.RatioParam(cond, fallback)


# ------------------------------------------------------------------ 技能与目标

func FallbackAction(actor: Dictionary, ctx: Dictionary) -> Dictionary:
	var _ranked := RankedAvailable(actor, ctx)
	var _healId := ""
	var _damageId := ""
	for _candidate in _ranked:
		var _candidateId := ConstDefine.IdText(_candidate.get("id", ""))
		var _candidateDef := SkillDef(_candidateId, ctx)
		if IsHealSkill(_candidateDef):
			if _healId.is_empty():
				_healId = _candidateId
		elif IsDamageSkill(_candidateDef):
			if _damageId.is_empty():
				_damageId = _candidateId
	if HpRatio(actor) < LOW_HP_RATIO and not _healId.is_empty() and HealNeeded(actor, ctx):
		var _healDef := SkillDef(_healId, ctx)
		var _healTarget := PickTarget(_healId, _healDef, actor, ctx)
		if not _healTarget.is_empty():
			return {"skillId": _healId, "targetUid": _healTarget}
	if not _damageId.is_empty():
		var _enemies := LivingEnemies(ctx)
		if not _enemies.is_empty():
			return {"skillId": _damageId, "targetUid": Uid(LowestHp(_enemies))}
	if not _healId.is_empty() and HealNeeded(actor, ctx):
		var _supportDef := SkillDef(_healId, ctx)
		var _supportTarget := PickTarget(_healId, _supportDef, actor, ctx)
		if not _supportTarget.is_empty():
			return {"skillId": _healId, "targetUid": _supportTarget}
	return {"skillId": "", "targetUid": ""}


# 规整动作结果 .
func SanitizeAction(action: Variant, actor: Dictionary, ctx: Dictionary) -> Dictionary:
	if not (action is Dictionary):
		return {}
	var _actionDict: Dictionary = action
	var _skillId := str(_actionDict.get("skillId", "")).strip_edges()
	if _skillId.is_empty():
		return {}
	if not OwnsSkill(actor, _skillId):
		return {}
	if not SkillReady(actor, _skillId):
		return {}
	var _definition := SkillDef(_skillId, ctx)
	if _definition.is_empty():
		return {}
	if IsHealSkill(_definition) and not HealNeeded(actor, ctx):
		return {}
	var _targetUid := str(_actionDict.get("targetUid", "")).strip_edges()
	if not TargetValid(_definition, _targetUid, actor, ctx):
		_targetUid = PickTarget(_skillId, _definition, actor, ctx)
	if _targetUid.is_empty():
		return {}
	return {"skillId": _skillId, "targetUid": _targetUid}


# 目标是否有效交给 AILogic，本服务不再拆目标判定。
func TargetValid(definition: Dictionary, targetUid: String, actor: Dictionary, ctx: Dictionary) -> bool:
	return AI_LOGIC.TargetValid(definition, targetUid, actor, ctx)


# 目标选择交给 AILogic；随机源仍用本服务的 _rng，保证随机序列跟原来一样。
func PickTarget(skillId: String, definition: Dictionary, actor: Dictionary, ctx: Dictionary, modeOverride: String = "") -> String:
	return AI_LOGIC.PickTarget(skillId, definition, actor, ctx, modeOverride, rng)


# 按优先级取可用技能 .
func RankedAvailable(actor: Dictionary, ctx: Dictionary) -> Array:
	var _ranked: Array = []
	for _skillId in OwnedSkillIds(actor):
		if not SkillAvailable(actor, _skillId, ctx):
			continue
		var _definition := SkillDef(_skillId, ctx)
		_ranked.append({"id": _skillId, "weight": Num(_definition.get("weight", 1), 1.0)})
	_ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var _weightA := float(a.get("weight", 0.0))
		var _weightB := float(b.get("weight", 0.0))
		if is_equal_approx(_weightA, _weightB):
			return str(a.get("id", "")) < str(b.get("id", ""))
		return _weightA > _weightB
	)
	return _ranked


# 判断技能可用 .
func SkillAvailable(actor: Dictionary, skillId: String, ctx: Dictionary) -> bool:
	if not SkillReady(actor, skillId):
		return false
	var _definition := SkillDef(skillId, ctx)
	if _definition.is_empty():
		return false
	if IsHealSkill(_definition) and not HealNeeded(actor, ctx):
		return false
	return true


# 冷却判定只读 actor.cooldowns，实现在 AILogic。
func SkillReady(actor: Dictionary, skillId: String) -> bool:
	return AI_LOGIC.SkillReady(actor, skillId)


# 取单位已学技能 .
func OwnedSkillIds(actor: Dictionary) -> Array:
	var _result: Array = []
	var _skills: Variant = actor.get("skills", [])
	if not (_skills is Array):
		return _result
	for _entry in _skills:
		var _skillId := ""
		if _entry is Dictionary:
			var _entryDict: Dictionary = _entry
			_skillId = str(_entryDict.get("id", "")).strip_edges()
		elif _entry is String:
			_skillId = ConstDefine.IdText(_entry)
		if _skillId.is_empty() or _result.has(_skillId):
			continue
		_result.append(_skillId)
	return _result


# 判断是否学会技能 .
func OwnsSkill(actor: Dictionary, skillId: String) -> bool:
	return OwnedSkillIds(actor).has(skillId)


# 取技能定义 .
func SkillDef(skillId: String, ctx: Dictionary) -> Dictionary:
	var _data: Variant = ctx.get("data", null)
	if _data != null and _data is Object and _data.has_method("Skill"):
		var _row: Variant = _data.Skill(skillId)
		if _row is Dictionary and not (_row as Dictionary).is_empty():
			return _row
	EnsureSkillTable()
	return AsDict(skills.get(skillId, {}))


# 确保技能表已载入 .
func EnsureSkillTable() -> void:
	if skillsLoaded:
		return
	skillsLoaded = true
	var _assets := Assets()
	if _assets == null:
		return
	var _rows: Variant = _assets.LoadJson("data/skills.json", [])
	if not (_rows is Array):
		return
	for _row in _rows:
		if _row is Dictionary:
			var _rowDict: Dictionary = _row
			var _key := str(_rowDict.get("tag", "")).strip_edges()
			if _key.is_empty():
				_key = str(_rowDict.get("name", "")).strip_edges()
			if _key.is_empty():
				_key = str(_rowDict.get("id", ""))
			if not _key.is_empty():
				skills[_key] = _rowDict
			# 数字 id 也认一份：技能树 / 面板参数里常写数字 id。
			var _numeric := ConstDefine.IdText(_rowDict.get("id", ""))
			if not _numeric.is_empty() and not skills.has(_numeric):
				skills[_numeric] = _rowDict


# 技能是不是治疗 / 伤害 / 打友方、tag 匹配，全是纯判断，内容在 AILogic。
# 服务保留同名入口，避免调用点改动。
func IsHealSkill(definition: Dictionary) -> bool:
	return AI_LOGIC.IsHealSkill(definition)


# 判断伤害技能 .
func IsDamageSkill(definition: Dictionary) -> bool:
	return AI_LOGIC.IsDamageSkill(definition)


# 判断友方技能 .
func SkillTargetsAlly(definition: Dictionary) -> bool:
	return AI_LOGIC.SkillTargetsAlly(definition)


# 判断技能标签 .
func TagsContain(definition: Dictionary, tag: String) -> bool:
	return AI_LOGIC.TagsContain(definition, tag)


# 单位筛选与最低血选择是纯计算，实现在 AILogic；服务只保留同名入口。
func HealNeeded(actor: Dictionary, ctx: Dictionary) -> bool:
	return AI_LOGIC.HealNeeded(actor, ctx)


# 取存活敌人 .
func LivingEnemies(ctx: Dictionary) -> Array:
	return AI_LOGIC.LivingEnemies(ctx)


# 取存活友军 .
func LivingAllies(actor: Dictionary, ctx: Dictionary) -> Array:
	return AI_LOGIC.LivingAllies(actor, ctx)


# 取血量最低单位 .
func LowestHp(units: Array) -> Dictionary:
	return AI_LOGIC.LowestHp(units)


# 按 uid 查单位 .
func FindUnit(units: Array, uid: String) -> bool:
	return AI_LOGIC.FindUnit(units, uid)


# ------------------------------------------------------------------ 安全取值

# 上下文补全也是纯计算，实现在 AILogic。
func NormalizeContext(context: Dictionary) -> Dictionary:
	return AI_LOGIC.NormalizeContext(context)


# 判断标识是否安全 .
func IsSafeId(treeId: String) -> bool:
	if treeId.is_empty() or treeId.length() > 64:
		return false
	for _bad in ["/", "\\", ":", "..", "@", "\"", "%"]:
		if treeId.contains(str(_bad)):
			return false
	return true


# 取内容网关 .
func Assets() -> Variant:
	if module == null or not module.has_method("Assets"):
		return null
	var _assets: Variant = module.Assets()
	if _assets == null or not _assets.has_method("LoadJson"):
		return null
	return _assets


# 安全转字典 .
func AsDict(value: Variant) -> Dictionary:
	return AI_LOGIC.AsDict(value)


# 安全转数组 .
func AsArray(value: Variant) -> Array:
	return AI_LOGIC.AsArray(value)


# 安全转数字 .
func Num(value: Variant, fallback: float = 0.0) -> float:
	return AI_LOGIC.Num(value, fallback)


# 取单位 uid .
func Uid(unit: Dictionary) -> String:
	return AI_LOGIC.Uid(unit)


# 取当前生命 .
func Hp(unit: Dictionary) -> float:
	return AI_LOGIC.Hp(unit)


# 取最大生命 .
func MaxHp(unit: Dictionary) -> float:
	return AI_LOGIC.MaxHp(unit)


# 取生命比例 .
func HpRatio(unit: Dictionary) -> float:
	return AI_LOGIC.HpRatio(unit)


# 判断单位存活 .
func IsAlive(unit: Dictionary) -> bool:
	return AI_LOGIC.IsAlive(unit)
