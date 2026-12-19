class_name AIService
extends RefCounted

# AI 决策服务：读取 Assets/Config/ai 下的行为树 JSON，为战斗单位选择一个技能与目标。
# 运行时只读取 JSON 数据，所有条件与动作都是白名单匹配，绝不使用 eval。
# JSON 由 Addons/AiGraph 编辑器插件导出。纯计算搬到 AILogic，这里只留读写与编排。

# 预载同名逻辑类：不依赖编辑器的 global class 缓存。
@warning_ignore("shadowed_global_identifier")
# AI 纯规则 .
const AI_LOGIC := preload("res://Assets/Scripts/AI/AILogic.gd")
# 情绪纯计算层：唯一写情绪的地方；这里只做节拍，事件入口与黑板镜像。
const EMOTION_MODEL := preload("res://Assets/Scripts/AI/EmotionModel.gd")
# 记忆服务入口。Instance 永远是有效对象，服务被换掉时 bias 固定 1.0，行为不变。
# 预先加载同名脚本，避免依赖编辑器里的全局类缓存。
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
	# perform 是通用表演动作：type 决定目标筛选与默认情绪包，anim 是表现 key（角色各播各的动画）。
	"provoke", "soothe", "perform", "vandalize", "hide",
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
# 每单位一块黑板（uid 为键）：图里 set/add 写，条件 bb_* 读；跨拍/跨图保留。
# 活引用，跨拍/跨图保留；执行器与情绪层也可以直接读写。
var blackboards: Dictionary = {}
# 事件时钟：由世界逻辑喂入秒数，不读 OS 时钟；断线/暂停时不乱跑。
var nowSeconds := 0.0
# 情绪层（data/emotions.json 没配时为 null，所有情绪条件读不到值自然落空）。
var emotionModel = null
# 战斗兜底行为树 id（data/aiSettings.json 的 battleAiDefault，未配置为空）。
var battleFallbackAi := ""
# 随机数发生器 .
var rng := RandomNumberGenerator.new()


# 初始化模块，读取行为树和技能表。
func Setup(module: Variant) -> bool:
	self.module = module
	treeCache.clear()
	sightRadiusCache.clear()
	badTrees.clear()
	blackboards.clear()
	# 清空黑板与缓存, 复位技能表, 计时和随机源
	skills.clear()
	skillsLoaded = false
	battleFallbackAi = ""
	nowSeconds = 0.0
	rng.randomize()
	if module == null or not module.has_method("Assets"):
		return false
	# 取模块资源网关，没有 LoadJson 方法就初始化失败。
	var _assets: Variant = module.Assets()
	if _assets == null or not _assets.has_method("LoadJson"):
		return false
	EnsureSkillTable()
	emotionModel = null
	# 读情绪规则表, 非空字典才启用情绪层
	var _rules: Variant = _assets.LoadJson("data/emotions.json", {})
	if _rules is Dictionary and not (_rules as Dictionary).is_empty():
		emotionModel = EMOTION_MODEL.new()
		emotionModel.Setup(_rules)
	# 读 AI 运行设置里的战斗兜底行为树名，未配置为空
	var _settings: Variant = _assets.LoadJson("data/aiSettings.json", {})
	if _settings is Dictionary:
		battleFallbackAi = str((_settings as Dictionary).get("battleAiDefault", "")).strip_edges()
	return true


# 战斗兜底行为树 id：来自 aiSettings.json 的 battleAiDefault，未配置返回空串。
func BattleFallbackAi() -> String:
	return battleFallbackAi


# 列出全部可用行为树 .
func ListTrees() -> Array:
	# 收集到的树名集合, 键为树 id
	var _found: Dictionary = {}
	CollectTreeDir("res://Assets/Config/ai", _found)
	# 取资源网关, 有远程根时补充扫描远程树目录
	var _assets := Assets()
	if _assets != null and _assets.has_method("RemoteRoot"):
		# 取远程根目录, 非空时拼接 AI 相对路径再扫描
		var _remote := str(_assets.RemoteRoot())
		if not _remote.is_empty():
			CollectTreeDir(_remote.path_join(AIModelDefine.ROOT_REL), _found)
	# 把收集到的树名转成数组并排序
	var _result: Array = _found.keys()
	_result.sort()
	return _result


# 收集目录下的树文件 .
func CollectTreeDir(dirPath: String, found: Dictionary) -> void:
	# 打开目录, 打不开直接返回
	var _dir := DirAccess.open(dirPath)
	if _dir == null:
		return
	_dir.list_dir_begin()
	# 逐个遍历目录项
	var _fileName := _dir.get_next()
	while not _fileName.is_empty():
		if not _dir.current_is_dir() and _fileName.get_extension().to_lower() == "json":
			found[_fileName.get_basename()] = true
		_fileName = _dir.get_next()
	_dir.list_dir_end()


# 按 id 读行为树 .
func LoadTree(treeId: String) -> Dictionary:
	# 去掉 id 首尾空白, 不安全的 id 直接返回空
	var _id := treeId.strip_edges()
	if not IsSafeId(_id):
		return {}
	if treeCache.has(_id):
		# 缓存命中且是字典时直接返回
		var _cached: Variant = treeCache[_id]
		if _cached is Dictionary:
			return _cached
	if badTrees.has(_id):
		return {}
	# 取资源网关, 没有就返回空
	var _assets := Assets()
	if _assets == null:
		return {}
	# 按 AI 目录相对路径读树 JSON, 非字典记为坏树
	var _raw: Variant = _assets.LoadJson("%s/%s.json" % [AIModelDefine.ROOT_REL, _id], null)
	if not (_raw is Dictionary):
		badTrees[_id] = true
		return {}
	# 整理失败记为坏树 , 成功则写入缓存 .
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
	# 去掉 id 空白, 空 id 半径返回 0
	var _id := treeId.strip_edges()
	if _id.is_empty():
		return 0.0
	if sightRadiusCache.has(_id):
		return float(sightRadiusCache[_id])
	# 访问集合防子树循环引用, 然后递归计算最大视野半径
	var _visited: Dictionary = {}
	# 计算最大视野半径并写入缓存
	var _radius := MaxSightRadiusInTree(_id, _visited)
	sightRadiusCache[_id] = _radius
	return _radius


# 在单棵行为树里找 actorNear 的最大视野半径 , 带环路访问标记 .
func MaxSightRadiusInTree(treeId: String, visited: Dictionary) -> float:
	if visited.has(treeId):
		return 0.0
	visited[treeId] = true
	# 加载树定义, 加载失败返回 0
	var _definition := LoadTree(treeId)
	if _definition.is_empty():
		return 0.0
	return MaxSightRadiusInNode(_definition.get("tree", {}) as Dictionary, visited)


# 在单个行为树节点子树里递归找最大视野半径 .
func MaxSightRadiusInNode(node: Dictionary, visited: Dictionary) -> float:
	# 当前找到的最大视野半径
	var _max := 0.0
	# 取节点类型, actorNear 时用 props.value 作为感知半径
	var _nodeType := str(node.get("type", ""))
	# 取节点属性字典, props 不是字典时用空字典
	var _props: Dictionary = node.get("props", {}) if node.get("props") is Dictionary else {}
	if _nodeType == "actorNear":
		_max = maxf(_max, float(_props.get("value", 0.0)))
	if _nodeType == "subtree":
		# 子树节点取引用的树 id, 非空时递归统计该子树
		var _ref := str(_props.get("tree", "")).strip_edges()
		if not _ref.is_empty():
			_max = maxf(_max, MaxSightRadiusInTree(_ref, visited))
	# 遍历子节点, 是字典就递归合并最大半径
	for _rawChild in node.get("children", []):
		if _rawChild is Dictionary:
			_max = maxf(_max, MaxSightRadiusInNode(_rawChild, visited))
	return _max


# 该单位的黑板（活引用）：没有就建一块。uid / name:side 同一套身份。
func Blackboard(actor: Dictionary) -> Dictionary:
	# 取单位黑板键, 键为空返回空字典
	var _key := ActorKey(actor)
	if _key.is_empty():
		return {}
	if not blackboards.has(_key):
		blackboards[_key] = {}
	return blackboards[_key]


# 对话事件的系统黑板键（3 个）。AI 层只读事件 ID 和引用，不读具体文本。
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
	# 规整事件 id 与目标键, 任一为空或不需要回应时不投递
	var _eid := str(eventId).strip_edges()
	# 取目标单位黑板键, 空键不投递
	var _targetUid := ActorKey(targetActor)
	if _eid.is_empty() or _targetUid.is_empty() or not expectsResponse:
		return false
	# 取目标黑板, 解析来源和目标引用 id
	var _board := Blackboard(targetActor)
	# 来源引用转成字符串 id, 目标引用为空时用目标单位键兜底
	var _sourceId := EventRefId(source)
	# 目标引用转成字符串 id
	var _targetId := EventRefId(target)
	if _targetId.is_empty():
		_targetId = _targetUid
	_board[EVENT_KEY_ID] = _eid
	_board[EVENT_KEY_SOURCE] = _sourceId
	_board[EVENT_KEY_TARGET] = _targetId
	_board[EVENT_KEY_EXPIRES] = nowSeconds + maxf(ttlSeconds, 0.0)
	return true


# 当前要处理的事件 ID。没有事件时返回空串；只给执行器和测试读，不参与选台词。
func PendingEventId(actor: Dictionary) -> String:
	# 取单位黑板键, 空键或没有黑板时返回空串
	var _key := ActorKey(actor)
	if _key.is_empty() or not blackboards.has(_key):
		return ""
	# 取黑板, 非字典返回空串
	var _board: Variant = blackboards[_key]
	if not (_board is Dictionary):
		return ""
	return str((_board as Dictionary).get(EVENT_KEY_ID, ""))


# 当前事件的来源 ID（说给谁的那位）；没有事件返回空串。只读，不解析内容。
func PendingEventSource(actor: Dictionary) -> String:
	# 取单位黑板键, 空键或没有黑板时返回空串
	var _key := ActorKey(actor)
	if _key.is_empty() or not blackboards.has(_key):
		return ""
	# 取黑板, 非字典返回空串
	var _board: Variant = blackboards[_key]
	if not (_board is Dictionary):
		return ""
	return str((_board as Dictionary).get(EVENT_KEY_SOURCE, ""))


# 对方产出 say 后消费事件：只清当前这一件，没事件时是空操作。
func ConsumeEvent(actor: Dictionary) -> void:
	# 取当前黑板, 逐个擦除事件相关的四个系统键
	var _board := Blackboard(actor)
	# 遍历四个事件键并擦除, 达到消费或过期清理的效果
	for _key in [EVENT_KEY_ID, EVENT_KEY_SOURCE, EVENT_KEY_TARGET, EVENT_KEY_EXPIRES]:
		_board.erase(_key)


# 世界逻辑拍调（1Hz）：遍历黑板查到期键，过期自动清；无事件时只做一次空键检查，
# 不逐帧，不扫整张地图，成本随在场单位数线性且很低。
# 时钟口径：参数是世界已运行的秒数，写回成员 nowSeconds，投递时用同一把尺算到期时刻。
func ExpireEvents(elapsedSeconds: float) -> void:
	nowSeconds = maxf(elapsedSeconds, 0.0)
	# 遍历全部黑板, 检查是否带过期时间键
	for _key in blackboards.keys():
		# 取黑板, 非字典或没有过期键就跳过
		var _board: Variant = blackboards[_key]
		if not (_board is Dictionary) or not (_board as Dictionary).has(EVENT_KEY_EXPIRES):
			continue
		if nowSeconds >= float((_board as Dictionary).get(EVENT_KEY_EXPIRES, 0.0)):
			ConsumeEvent({"uid": str(_key)})


# 事件 ID 的取法：字典优先 uid/id/name，其他类型转文本；不解析内容。
func EventRefId(reference: Variant) -> String:
	if reference is Dictionary:
		# 引用是字典时按 uid / id / name 顺序取第一个非空值
		var _ref: Dictionary = reference
		# 依次尝试三个候选键, 命中即返回
		for _key in ["uid", "id", "name"]:
			# 规整候选键的值, 非空就返回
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
	# 规整上下文, 再挂上黑板与只读镜像
	var _ctx := NormalizeContext(context)
	# 取单位黑板键, 空键时只返回规整后的上下文
	var _key := ActorKey(actor)
	if not _key.is_empty():
		# 取黑板并挂到 ctx.bb
		var _board := Blackboard(actor)
		_ctx["bb"] = _board
		if emotionModel != null:
			# 情绪层存在时把情绪值镜像成 emotion.* 只读键
			var _values: Dictionary = emotionModel.Values(_key)
			# 遍历情绪名, 写入对应 emotion.* 键
			for _name in _values.keys():
				_board["emotion." + str(_name)] = _values[_name]
		_board["self.state"] = str(_ctx.get("selfState", ""))
	return _ctx


# 取 actor 黑板键 .
func ActorKey(actor: Dictionary) -> String:
	# 优先用 uid 作黑板键, 没有 uid 时用 name 和 side 拼键
	var _uid := Uid(actor)
	if _uid.is_empty():
		_uid = "%s:%s" % [str(actor.get("name", "")), str(actor.get("side", ""))]
	return _uid


# 选择战斗动作 .
func ChooseAction(actor: Dictionary, context: Dictionary) -> Dictionary:
	if actor.is_empty():
		return {"skillId": "", "targetUid": ""}
	# 挂载黑板的上下文, 取 actor.ai 指定的树
	var _ctx := ContextWithBb(actor, context)
	# 取行为树 id, 空 id 或树加载失败时走兜底动作
	var _treeId := str(actor.get("ai", "")).strip_edges()
	if _treeId.is_empty():
		return FallbackAction(actor, _ctx)
	# 加载行为树定义, 失败时走兜底动作
	var _definition := LoadTree(_treeId)
	if _definition.is_empty():
		return FallbackAction(actor, _ctx)
	# 跑一遍行为树拿到原始动作
	var _rawAction := RunDefinition(_definition, actor, _ctx, _treeId)
	# 取动作类别原名, 棋战动作直接深拷贝透传给执行器
	var _rawKindRaw := str((_rawAction as Dictionary).get("action", "")).strip_edges() 		if _rawAction is Dictionary else ""
	# 动作类别转小写, 兼容大小写写法
	var _rawKind := _rawKindRaw.to_lower()
	if BATTLE_ACTIONS.has(_rawKindRaw) or BATTLE_ACTIONS.has(_rawKind):
		return (_rawAction as Dictionary).duplicate(true)
	# 规整技能动作, 失败时走兜底动作
	var _action := SanitizeAction(_rawAction, actor, _ctx)
	if not _action.is_empty():
		return _action
	return FallbackAction(actor, _ctx)


# 供编辑器预览或测试使用：直接跑一份内存中的图定义，不读取文件。
func ChooseActionFromTree(actor: Dictionary, context: Dictionary, definition: Dictionary) -> Dictionary:
	if actor.is_empty() or definition.is_empty():
		return {}
	# 挂载黑板的上下文, 取内联图定义 id
	var _ctx := ContextWithBb(actor, context)
	# 图 id 缺省为 inline, 然后执行图定义
	var _treeId := str(definition.get("id", "<inline>"))
	# 跑图定义并规整动作结果
	var _rawAction := RunDefinition(definition, actor, _ctx, _treeId)
	return SanitizeAction(_rawAction, actor, _ctx)


# 世界侧入口：把选中的状态和动作原样交还执行器。
# 与 choose_action 的区别：不查技能表，不过 _sanitize_action，不抽范围随机数。
# BT 用叶子节点 id 当状态 id（stateTime 照用），动作原样透传。
# 返回 {state, action}；没有定义 / 没有状态 / 没有可执行动作时返回 {}。
func ChooseIntent(actor: Dictionary, ctx: Dictionary) -> Dictionary:
	if actor.is_empty():
		return {}
	# 取行为树 id, 空 id 返回空意图
	var _treeId := str(actor.get("ai", "")).strip_edges()
	if _treeId.is_empty():
		return {}
	# 加载行为树, 失败返回空意图
	var _definition := LoadTree(_treeId)
	if _definition.is_empty():
		return {}
	# 挂载黑板后从图定义提取意图
	var _context := ContextWithBb(actor, ctx)
	return IntentFromDefinition(_definition, actor, _context, _treeId)


# 供编辑器预览或测试使用：直接跑一份内存中的行为树定义，不读取文件。
func ChooseIntentFromTree(actor: Dictionary, ctx: Dictionary, definition: Dictionary) -> Dictionary:
	if actor.is_empty() or definition.is_empty():
		return {}
	# 挂载黑板的上下文, 取内联定义 id
	var _context := ContextWithBb(actor, ctx)
	# 图 id 缺省为 inline, 然后提取意图
	var _treeId := str(definition.get("id", "<inline>"))
	return IntentFromDefinition(definition, actor, _context, _treeId)


# 世界侧意图：行为树跑一遍取叶子的动作。
func IntentFromDefinition(definition: Dictionary, actor: Dictionary, context: Dictionary,
		treeId: String) -> Dictionary:
	SeedBlackboardDefaults(definition, context)
	# 行为树：叶子节点 id 当状态 id；动作已经由动作叶子原样带出来。
	# 叶子和子树如果声明了 stateName，对外状态名就用它。执行器的对白和 stateTime 计时不受影响。
	var _result := RunBtResult(definition, actor, context)
	if not bool(_result.get("success", false)):
		return {}
	# 取执行结果里的原始动作, 非字典或空字典返回空意图
	var _rawAction: Variant = _result.get("action", {})
	if not (_rawAction is Dictionary) or (_rawAction as Dictionary).is_empty():
		return {}
	# 取对外状态名, 缺省回退叶子节点 id, 再缺省回退图 id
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
	# 取黑板引用, 非字典直接返回
	var _rawBoard: Variant = ctx.get("bb", null)
	if not (_rawBoard is Dictionary):
		return
	# 收窄黑板字典, 读黑板的变量声明
	var _board: Dictionary = _rawBoard
	# 取黑板声明元数据, 非字典当空字典
	var _meta := AsDict(definition.get("blackboard", {}))
	# 遍历声明的变量, 跳过非字典项
	for _entry in AsArray(_meta.get("vars", [])):
		if not (_entry is Dictionary):
			continue
		# 取变量键名, 跳过空键 / emotion.* 键 / 已有值的键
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
	# 跑完整棵树, 失败或动作不是字典时返回空
	var _result := RunBtResult(definition, actor, ctx)
	if not bool(_result.get("success", false)):
		return {}
	# 取结果里的动作, 是字典才返回
	var _action: Variant = _result.get("action", {})
	return _action if _action is Dictionary else {}


# 跑一遍行为树，返回完整结果（success / action / halt / node）。
# node 是产出动作的叶子节点 id：世界侧把它当状态 id 用（stateTime 按它计时）。
func RunBtResult(definition: Dictionary, actor: Dictionary, ctx: Dictionary) -> Dictionary:
	# 步数预算字典, 一次执行共用同一份防止死循环
	var _budget := {"steps": 0}
	return RunBtSubtree(definition, actor, ctx, 0, _budget)


# 从一张图的根开跑（子图复用同一份 budget/depth，防止循环引用把栈跑爆）。
func RunBtSubtree(definition: Dictionary, actor: Dictionary, ctx: Dictionary,
		depth: int, budget: Dictionary) -> Dictionary:
	# 取 tree 字典, 再取 root 节点
	var _tree := AsDict(definition.get("tree", {}))
	# root 不是字典时返回空结果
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
	# 收窄节点字典
	var _dictNode: Dictionary = node
	# 取节点类型原名与小写, 以及节点 id / 属性 / 子节点
	var _nodeTypeRaw := str(_dictNode.get("type", "")).strip_edges()
	# 类型原名优先匹配内置节点, 全小写写法兜底
	var _nodeType := _nodeTypeRaw if _nodeTypeRaw in [
		"sequence", "selector", "prioritySelector", "condition", "action", "wait", "skip",
		"inverter", "repeat", "subtree", "parallel", "randomSelector", "cooldown",
		"forceSuccess", "forceFail"] else _nodeTypeRaw.to_lower()
	# 取节点 id, 作为叶子状态名的兜底
	var _nodeId := str(_dictNode.get("id", "")).strip_edges()
	# 取节点属性字典, 不是字典时用空字典
	var _props := AsDict(_dictNode.get("props", {}))
	# 取子节点列表, 不是数组时用空数组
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
			# 记录已走到的分支声明的对外状态名
			var _namedSeen := ""
			# 依次执行子节点, 记录状态名, 遇到 halt 或失败即提前返回
			for _child in _children:
				# 执行单个子节点, 深度加一
				var _seqResult := RunBtNode(_child, actor, ctx, depth + 1, budget)
				_namedSeen = KeepStateName(_namedSeen, _seqResult)
				if bool(_seqResult.get("halt", false)):
					if not _namedSeen.is_empty():
						_seqResult["stateName"] = _namedSeen
					return _seqResult
				if not bool(_seqResult.get("success", false)):
					return BtResult(false)
			# 全部子节点成功, 构造成功结果并带上已见状态名
			var _seqDone := BtResult(true)
			if not _namedSeen.is_empty():
				_seqDone["stateName"] = _namedSeen
			return _seqDone
		"selector":
			# 依次尝试子节点, 遇到 halt 或成功即返回
			for _child in _children:
				# 执行单个子节点, 深度加一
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
			# 收集带优先级和原始序号的子节点, 然后按优先级降序排序
			var _ranked: Array = []
			# 为每个子节点包一层优先级与序号, 便于稳定排序
			for _i in range(_children.size()):
				_ranked.append({"node": _children[_i], "priority": BtPriorityOf(_children[_i]), "index": _i})
			_ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				if int(a.get("priority", 0)) == int(b.get("priority", 0)):
					return int(a.get("index", 0)) < int(b.get("index", 0))
				return int(a.get("priority", 0)) > int(b.get("priority", 0)))
			# 按优先级从高到低执行子节点, 遇到 halt 或成功即返回
			for _entry in _ranked:
				# 执行当前优先级的子节点, 深度加一
				var _psResult := RunBtNode(_entry.get("node"), actor, ctx, depth + 1, budget)
				if bool(_psResult.get("halt", false)):
					return _psResult
				if bool(_psResult.get("success", false)):
					return _psResult
			return BtResult(false)
		"condition":
			return BtResult(CheckCondition(_props, actor, ctx), {}, false, _nodeId)
		"action":
			# 执行动作节点, 把叶子 id 写进结果的 node 字段
			var _actionResult := RunActionNode(_props, actor, ctx)
			_actionResult["node"] = _nodeId
			# 叶子声明了 stateName 时用它覆盖对外状态名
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
			# 反转节点只取第一个子节点, 失败变成功, halt 当作失败
			var _invertResult := RunBtNode(_children[0], actor, ctx, depth + 1, budget)
			if bool(_invertResult.get("halt", false)):
				return BtResult(false)
			return BtResult(not bool(_invertResult.get("success", false)))
		"repeat":
			if _children.is_empty():
				return BtResult(false)
			# 重复次数夹在 1 到最大重复之间
			var _times := clampi(int(Num(_props.get("times", 1), 1.0)), 1, MAX_REPEAT)
			# 重复执行第一个子节点, halt 原样返回, 失败整体失败
			for _i in range(_times):
				# 执行一次子节点并检查 halt 与成功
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
			# 加载被引用的子树, 必须是行为树类型
			var _refDefinition := LoadTree(_ref)
			if _refDefinition.is_empty() \
					or str(_refDefinition.get("type", "behaviorTree")).to_lower() != "behaviortree":
				return BtResult(false, {}, false, _nodeId)
			# 递归执行子树, 失败返回节点级失败
			var _subResult := RunBtSubtree(_refDefinition, actor, ctx, depth + 1, budget)
			if not bool(_subResult.get("success", false)):
				return BtResult(false, {}, false, _nodeId)
			# 叶子 id 前加上被引用树名, 避免不同子树叶子重名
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
				# 并行节点按序执行子节点, 遇到 halt 即返回, 失败整体失败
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
			# 取 ctx.roll 并夹在 0 到 0.999999 之间, 缺失时取 0
			var _roll := 0.0
			# 读取随机数, 只有数字类型才采用
			var _rawRoll: Variant = ctx.get("roll", null)
			if _rawRoll is int or _rawRoll is float:
				_roll = clampf(float(_rawRoll), 0.0, 0.999999)
			# 按随机数映射到子节点下标, 只执行被选中的那一支
			var _index := mini(int(floor(_roll * float(_children.size()))), _children.size() - 1)
			return RunBtNode(_children[_index], actor, ctx, depth + 1, budget)
		"cooldown":
			# 冷却：黑板记 cd.<key> 时间戳；冷却中整支失败，成功动作后刷新时间戳。
			if _children.is_empty():
				return BtResult(false)
			# 取冷却键名与冷却秒数
			var _cdKey := str(_props.get("key", "")).strip_edges()
			# 冷却秒数不为负
			var _seconds := maxf(Num(_props.get("seconds", 0), 0.0), 0.0)
			# 取黑板引用, 没有冷却键或黑板不可用时直接透传执行子节点
			var _rawBoard: Variant = ctx.get("bb", null)
			if _cdKey.is_empty() or not (_rawBoard is Dictionary):
				return RunBtNode(_children[0], actor, ctx, depth + 1, budget)
			# 收窄黑板字典
			var _board: Dictionary = _rawBoard
			# 冷却时间戳键名, 形如 cd.xxx
			var _stampKey := "cd." + _cdKey
			# 当前时间戳, 来自引擎毫秒时钟
			var _now := float(Time.get_ticks_msec()) / 1000.0
			# 上次成功时间戳, 缺省给很小的负数保证首次可用
			var _last := float(_board.get(_stampKey, -1.0e12))
			if _now - _last < _seconds:
				return BtResult(false)
			# 冷却已到, 执行子节点, 成功时刷新时间戳
			var _cdResult := RunBtNode(_children[0], actor, ctx, depth + 1, budget)
			if bool(_cdResult.get("success", false)):
				_board[_stampKey] = _now
			return _cdResult
		"forceSuccess":
			if _children.is_empty():
				return BtResult(true)
			# 执行第一个子节点, halt 原样返回, 否则一律算成功
			var _okResult := RunBtNode(_children[0], actor, ctx, depth + 1, budget)
			if bool(_okResult.get("halt", false)):
				return _okResult
			return BtResult(true)
		# forceFail 忽略子节点结果固定返回失败, 未知类型同样返回失败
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
	# 取节点属性里的 stateName 并去空白
	var _props := AsDict(node.get("props", {}))
	return str(_props.get("stateName", "")).strip_edges()


# 沿执行链收集对外状态名：子节点报了就记下来，后面没报的沿用前一个。
# 只在本拍真正走到的分支里发生，所以不会串到别的分支。
func KeepStateName(current: String, result: Dictionary) -> String:
	# 子结果带状态名就用它, 否则沿用当前状态名
	var _named := str(result.get("stateName", "")).strip_edges()
	return _named if not _named.is_empty() else current


# 优先级选择的子节点优先级；缺省 0。数字大的先执行。
func BtPriorityOf(node: Variant) -> int:
	if not (node is Dictionary):
		return 0
	# 取节点属性字典, 读 priority 字段
	var _props := AsDict((node as Dictionary).get("props", {}))
	return int(Num(_props.get("priority", 0), 0.0))


# 执行动作节点 .
func RunActionNode(props: Dictionary, actor: Dictionary, ctx: Dictionary) -> Dictionary:
	# 取动作类别, 缺省为 cast
	var _actionKindRaw := str(props.get("action", "cast")).strip_edges()
	# 动作类别转小写匹配, 空串回退 cast
	var _actionKind := _actionKindRaw.to_lower()
	if _actionKind.is_empty():
		_actionKind = "cast"
	match _actionKind:
		"cast":
			# 施放技能, 解析失败返回失败结果, 成功则 halt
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
				# 世界侧动作原样透传, 社交动作目标为空时从黑板 target.npc 补
				var _worldAction: Dictionary = ActionProps(props)
				# 社交目标可以由图里的 set 写入黑板 target.npc；动作参数 target 为空时从黑板补。
				if (_actionKind == "provoke" or _actionKind == "soothe" or _actionKind == "perform") \
						and str(_worldAction.get("target", "")).strip_edges().is_empty():
					# 取黑板, 有 target.npc 时补到动作参数 target
					var _board: Variant = ctx.get("bb", null)
					if _board is Dictionary and (_board as Dictionary).has("target.npc"):
						_worldAction["target"] = str((_board as Dictionary).get("target.npc", ""))
				return BtResult(true, _worldAction, true)
			return BtResult(false)


# 交给执行器的动作字典：深拷贝去掉 AI 层专用元属性（stateName 只给 AI 层识别状态用）。
func ActionProps(props: Dictionary) -> Dictionary:
	# 深拷贝属性, 去掉 AI 专用的 stateName 再交给执行器
	var _out: Dictionary = props.duplicate(true)
	_out.erase("stateName")
	return _out


# 黑板写入：set 直接赋值（数字/字符串都行），add 按数字累加；失败不 halt 也不改黑板。
func WriteBlackboard(kind: String, props: Dictionary, ctx: Dictionary) -> Dictionary:
	# 取写入键名, 空键或黑板不可用时失败
	var _key := str(props.get("key", "")).strip_edges()
	# 取黑板引用, 非字典时失败
	var _rawBoard: Variant = ctx.get("bb", null)
	if _key.is_empty() or not (_rawBoard is Dictionary):
		return BtResult(false)
	# 情绪只能由情绪层（事件 + 衰减）写；行为节点最多发事件，不能直接改分。
	# self.* 是执行器每拍镜像的只读事实（当前对外状态名），同样禁止图里写入。
	if _key.begins_with("emotion.") or _key.begins_with("self."):
		return BtResult(false)
	# 收窄黑板字典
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
# 记忆影响：冲量乘上 MemoryMgr 的 bias（服务被换成空实现时 bias 固定 1.0，结果和没接记忆时一样），
# 同时给记忆层记一笔（空实现只写内存表）。source 标记记忆来源，默认 player，兼容旧调用。
func ApplyEmotionEvent(actor: Dictionary, eventId: String, source: String = "player") -> void:
	if emotionModel == null or actor.is_empty():
		return
	# 取 actor 黑板键, 空键直接返回
	var _key := ActorKey(actor)
	if _key.is_empty():
		return
	# 取性格名, 缺省 default
	var _personality := str(actor.get("personality", "default"))
	# 取记忆偏置倍率并记录一次记忆事件
	var _bias: float = MEMORY_MGR.Instance.Bias(_key, source)
	MEMORY_MGR.Instance.Remember(_key, eventId, source)
	# 性格系数 × 记忆偏置：情绪层算法不动，把每个情绪的基础系数乘上 bias 再传入。
	# 覆盖面 = 情绪板 + 性格表的名字（default 性格表是空的，必须在这里补齐系数，
	# 否则空表会把偏置吞掉；两边都没覆盖到的名字在情绪层仍按系数 1.0 落地，与缝线前一致）。
	var _coeffs: Dictionary = emotionModel.PersonalityCoeffs(_personality)
	# 收集需要补系数的情绪名, 情绪板与性格表两边的名字都算
	var _names := {}
	# 情绪板里的情绪名加入集合
	for _rawName in emotionModel.Values(_key).keys():
		_names[str(_rawName)] = true
	# 性格系数表里的情绪名也加入集合
	for _rawName in _coeffs.keys():
		_names[str(_rawName)] = true
	# 构造缩放后的系数表, 每个系数乘上记忆偏置
	var _scaled: Dictionary = {}
	# 遍历情绪名, 非数字系数按 1.0 处理
	for _emotionName in _names.keys():
		# 取基础系数, 缺省 1.0
		var _base: Variant = _coeffs.get(_emotionName, 1.0)
		_scaled[_emotionName] = (float(_base) if (_base is int or _base is float) else 1.0) * _bias
	emotionModel.ApplyEvent(_key, eventId, _scaled)


# 这个角色的情绪值（只读快照，测试和预览用）。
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
	# 取显式指定的技能 id 与标签, 结果 id 先置空
	var _explicitId := ConstDefine.IdText(props.get("skillId", ""))
	# 取技能标签, 用于按标签筛选
	var _tag := str(props.get("tag", "")).strip_edges()
	# 最终选中的技能 id
	var _picked := ""
	if not _explicitId.is_empty() and SkillAvailable(actor, _explicitId, ctx):
		_picked = _explicitId
	if _picked.is_empty() and not _tag.is_empty():
		# 有标签时按可用技能排序逐个匹配标签
		for _candidate in RankedAvailable(actor, ctx):
			# 取候选技能 id
			var _candidateId := ConstDefine.IdText(_candidate.get("id", ""))
			# 取候选技能定义并检查标签
			var _candidateDef := SkillDef(_candidateId, ctx)
			if TagsContain(_candidateDef, _tag):
				_picked = _candidateId
				break
	elif _picked.is_empty() and _explicitId.is_empty() and _tag.is_empty():
		# 没有指定技能和标签时, 从可用技能里挑第一个伤害技能
		for _candidate in RankedAvailable(actor, ctx):
			# 取候选技能 id
			var _candidateId := ConstDefine.IdText(_candidate.get("id", ""))
			# 取候选技能定义并判断是否纯伤害技能
			var _candidateDef := SkillDef(_candidateId, ctx)
			if IsDamageSkill(_candidateDef) and not IsHealSkill(_candidateDef):
				_picked = _candidateId
				break
	if _picked.is_empty():
		return {}
	# 取选中技能的定义, 缺失返回空
	var _definition := SkillDef(_picked, ctx)
	if _definition.is_empty():
		return {}
	# 取目标模式覆盖值, 然后挑选目标 uid
	var _modeOverride := str(props.get("target", "")).strip_edges()
	# 选目标, 没有目标时返回空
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
	# 取排序后的可用技能, 分别找第一个治疗技能和第一个伤害技能
	var _ranked := RankedAvailable(actor, ctx)
	# 治疗技能 id, 空串表示没有
	var _healId := ""
	# 伤害技能 id, 空串表示没有
	var _damageId := ""
	# 遍历可用技能, 记录首个治疗与首个伤害技能
	for _candidate in _ranked:
		# 取候选技能 id
		var _candidateId := ConstDefine.IdText(_candidate.get("id", ""))
		# 取候选技能定义, 按类型归类
		var _candidateDef := SkillDef(_candidateId, ctx)
		if IsHealSkill(_candidateDef):
			if _healId.is_empty():
				_healId = _candidateId
		elif IsDamageSkill(_candidateDef):
			if _damageId.is_empty():
				_damageId = _candidateId
	if HpRatio(actor) < LOW_HP_RATIO and not _healId.is_empty() and HealNeeded(actor, ctx):
		# 低血且确实需要治疗时, 用治疗技能选目标
		var _healDef := SkillDef(_healId, ctx)
		# 给治疗技能选目标, 选到就返回治疗动作
		var _healTarget := PickTarget(_healId, _healDef, actor, ctx)
		if not _healTarget.is_empty():
			return {"skillId": _healId, "targetUid": _healTarget}
	if not _damageId.is_empty():
		# 有伤害技能且有存活敌人时, 打血量最低的敌人
		var _enemies := LivingEnemies(ctx)
		if not _enemies.is_empty():
			return {"skillId": _damageId, "targetUid": Uid(LowestHp(_enemies))}
	if not _healId.is_empty() and HealNeeded(actor, ctx):
		# 最后兜底, 有治疗技能且有人需要治疗就治疗
		var _supportDef := SkillDef(_healId, ctx)
		# 选治疗目标, 选到返回治疗动作
		var _supportTarget := PickTarget(_healId, _supportDef, actor, ctx)
		if not _supportTarget.is_empty():
			return {"skillId": _healId, "targetUid": _supportTarget}
	return {"skillId": "", "targetUid": ""}


# 规整动作结果 .
func SanitizeAction(action: Variant, actor: Dictionary, ctx: Dictionary) -> Dictionary:
	if not (action is Dictionary):
		return {}
	# 收窄动作字典, 取技能 id, 空串判无效
	var _actionDict: Dictionary = action
	# 取技能 id, 空串返回空
	var _skillId := str(_actionDict.get("skillId", "")).strip_edges()
	if _skillId.is_empty():
		return {}
	if not OwnsSkill(actor, _skillId):
		return {}
	if not SkillReady(actor, _skillId):
		return {}
	# 取技能定义, 缺失返回空
	var _definition := SkillDef(_skillId, ctx)
	if _definition.is_empty():
		return {}
	if IsHealSkill(_definition) and not HealNeeded(actor, ctx):
		return {}
	# 取目标 uid, 无效时重新挑目标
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
	# 收集可用技能与权重
	var _ranked: Array = []
	# 遍历已学技能, 不可用的跳过
	for _skillId in OwnedSkillIds(actor):
		if not SkillAvailable(actor, _skillId, ctx):
			continue
		# 取技能定义, 权重缺省 1
		var _definition := SkillDef(_skillId, ctx)
		_ranked.append({"id": _skillId, "weight": Num(_definition.get("weight", 1), 1.0)})
	_ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		# 取两个待比较技能的权重
		var _weightA := float(a.get("weight", 0.0))
		# 取第二个技能的权重, 权重相同按 id 字典序排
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
	# 取技能定义, 缺失视为不可用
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
	# 已学技能 id 的结果数组
	var _result: Array = []
	# 取 actor.skills, 不是数组返回空
	var _skills: Variant = actor.get("skills", [])
	if not (_skills is Array):
		return _result
	# 遍历技能条目, 支持字典与字符串两种写法
	for _entry in _skills:
		# 当前条目的技能 id
		var _skillId := ""
		if _entry is Dictionary:
			# 字典条目取 id 字段, 字符串条目按 id 文本规整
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
	# 取 ctx 里的数据对象, 有 Skill 方法时优先查它
	var _data: Variant = ctx.get("data", null)
	if _data != null and _data is Object and _data.has_method("Skill"):
		# 查数据对象的技能行, 非空字典直接返回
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
	# 取资源网关, 缺失直接返回
	var _assets := Assets()
	if _assets == null:
		return
	# 读技能表 JSON, 非数组返回
	var _rows: Variant = _assets.LoadJson("data/skills.json", [])
	if not (_rows is Array):
		return
	# 遍历技能行, 只处理字典项
	for _row in _rows:
		if _row is Dictionary:
			# 收窄技能行字典
			var _rowDict: Dictionary = _row
			# 取索引键, 依次回退 tag / name / id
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


# 技能是不是治疗 / 伤害 / 打友方，tag 匹配，全是纯判断，内容在 AILogic。
# 保留同名方法，调用方不用改。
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
	# 遍历危险字符, id 含任意一个即不安全
	for _bad in ["/", "\\", ":", "..", "@", "\"", "%"]:
		if treeId.contains(str(_bad)):
			return false
	return true


# 取内容网关 .
func Assets() -> Variant:
	if module == null or not module.has_method("Assets"):
		return null
	# 取模块资源网关, 缺失 LoadJson 方法返回 null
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
