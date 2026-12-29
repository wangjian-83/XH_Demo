extends RefCounted

# 大世界场景交互服务, 负责建筑进入, 矿洞采集, 森林树采集, 地上金币拾取和宝箱打开

# 冒险模型定义脚本, 预加载后读取通用模型常量
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
# 交互形状配置脚本, 解析交互点, 触发圈和点击圈
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
# 交互 provider 基类脚本, 定义统一匹配和交互接口
const INTERACTION_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/InteractionProvider.gd")
# 可调用适配器脚本, 把 Callable 业务包装成 provider
const CALLABLE_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/CallableProvider.gd")
# 交互网关脚本, 单机同步和网络排队共用
const INTERACTION_GATEWAY := preload("res://Assets/Scripts/Adventure/interactions/InteractionGateway.gd")
# 空地挖掘 provider 脚本
const DIG_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/DigProvider.gd")
# 采集 provider 脚本, 负责树, 矿洞和资源点
const GATHER_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/GatherProvider.gd")
# 宝箱 provider 脚本
const CHEST_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/ChestProvider.gd")
# 建筑和城镇进入 provider 脚本
const ENTER_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/EnterProvider.gd")
# NPC 对话 provider 脚本
const NPC_TALK_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/NpcTalkProvider.gd")
# 森林树采集 provider 脚本
const FOREST_TREE_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/ForestTreeProvider.gd")
# 采药和伐木节点仓库脚本
const GATHER_NODE_STORE := preload("res://Assets/Scripts/Adventure/GatherNodeStore.gd")

# NPC 表路径, 物件上只存 variant 引用, 名字, 立绘和对话 id 都回表里读
const NPCS_PATH := "res://Assets/Config/data/npcs.json"
# 临时测试用的 NPC 对话和任务绑定, 等任务编辑器接入后替换
const TEST_TALK_BINDINGS := {
	"1": {"quest": "4"},
}

# 没配交互点的老物件, 物件占地格到主角格的切比雪夫距离不超过这个值才算可交互
const INTERACT_RANGE := 1
# NPC 会走动, 贴图也比一格大, 所以交互范围放宽到 3 格
const NPC_INTERACT_RANGE := 3
# 森林树在景物层没有物件记录, 这格有树且玩家在 2 格内就能采集
const FOREST_TREE_RANGE := 2

# 物件仓库, 存放当前地图上的物件记录
var store = null
# 事件总线, 用于广播进入范围, 离开范围等交互事件
var events = null
# 数据管理器, 读取数据编辑器表和玩家数据
var data = null
# 提示回调, 把交互提示文案交给界面显示
var notify: Callable
# 地形可走回调, 判断目标格能否站立
var cellWalkable: Callable
# 立绘矩形与格坐标互转回调, 由 WorldView 注入
var artRect: Callable
# 格中心世界坐标回调, 把格坐标换算成世界像素
var cellCenterF: Callable
# 世界像素转格回调, 鼠标命中点换算成格坐标
var cellAt: Callable
# 单格像素尺寸, 用于格坐标与像素圆的换算
var tile := Vector2(176.0, 88.0)
# 地图交互配置表, 记录每个物件的交互点, 触发方式和半径
var interactables: Dictionary = {}
# 建筑表原始行, 地图交互配置没写场景时按 variant 回退到编辑器的场景字段
var dataBuildings: Array = []
# 副本表原始行, 洞进入时查 sceneMode 和 sceneId
var dataCaves: Array = []
# NPC 表原始行, 懒加载, 第一次解析 NPC 绑定时才读文件
var npcs: Array = []
# 手动交互设定, 配了交互点的物件, 范围和触发只认这个点
var shapes: Dictionary = {}
# 森林树景物层回调注入, 判断某格有没有树以及采掉某格的树
var forestTreeHas: Callable
# 森林树移除回调, 采树成功后从景物层删掉树
var forestTreeRemove: Callable
# NPC 隐藏判定回调, 进屋的 NPC 不参与点击和按键交互
var npcHidden: Callable
# 物件 id 到交互点信息的映射, 包含锚点, 触发方式, 内外圈圆心, 像素半径和物件引用
var pointInfo: Dictionary = {}
# 进入触发的物件 id 集合, 记录上一拍在内圈里的物件, 只在新进入时结算一次
var enterInside: Dictionary = {}
# 物件 id 到立绘世界矩形的缓存
var artCache: Dictionary = {}
# 范围覆盖索引一次扫描主角周围多少格, 按当前最大像素圈换算, 重建覆盖表时更新
var coverReach := 2

# 物件类型到处理回调的映射, 回调接收物件和主角格, 返回是否处理成功
var handlers: Dictionary = {}
# 交互 provider 列表, 按注册顺序认领目标物件
var providers: Array = []
# 交互网关, 单机模式下 local 同步执行
var gateway = null
# 地形查询回调, 挖地时由 world 注入, 返回格子的地形编号
var cellTerrain: Callable
# 采集和挖掘读条 UI 启动回调, 由 world 注入开始读条, 完成和取消的处理函数
var timedStart: Callable
# 是否正在读条, 防止重复触发采集或挖掘
var timedActive := false
# 采药和伐木节点仓库实例
var gatherNodes = null
# 交互逻辑使用的随机数生成器
var rng := RandomNumberGenerator.new()

# 格到物件的覆盖表, 按外圈和占地登记, 只用于发现附近可交互物件, 不参与鼠标命中
var rangeCover: Dictionary = {}
# 格到物件的点击命中表, 按内圈和无交互点老物件的占地登记, 鼠标点击只认这张表
var clickCover: Dictionary = {}
# 物件 id 到它占用的全部格坐标
var cellsById: Dictionary = {}

# 主角当前所在格, 未初始化时为负坐标
var HeroCell := Vector2i(-1, -1)
# 当前在交互范围内的物件表, 物件 id 对应物件记录
var inRange: Dictionary = {}
# 点击后等待走位到达再交互的物件 id
var pendingId := ""
# 点击后等待走位到达再交互的物件记录
var pendingObj: Dictionary = {}
# 建筑交互触发方式, 为 true 时走到门格就自动触发, 否则需要点击或按键确认
var doorAuto := false


# 设置面板切换门触发方式后由世界转发更新
func SetDoorAutoTrigger(enabled: bool) -> void:
	doorAuto = enabled


# 初始化交互服务, 注入仓库, 事件, 数据和各类坐标回调, 并注册交互 provider
func Setup(store, events, data, notify: Callable, cellWalkable: Callable,
		interactables: Dictionary = {}, shapes: Dictionary = {}, dataBuildings: Array = [],
		artRect: Callable = Callable(), cellCenter: Callable = Callable(),
		cellAt: Callable = Callable(), tile: Vector2 = Vector2(176.0, 88.0),
		dataCaves: Array = []) -> void:
	# 注入仓库, 事件, 数据, 提示和选格回调
	self.store = store
	self.events = events
	self.data = data
	self.notify = notify
	self.cellWalkable = cellWalkable
	self.interactables = interactables
	self.shapes = shapes
	self.dataBuildings = dataBuildings
	self.dataCaves = dataCaves
	# 注入立绘矩形, 格中心, 像素转格回调和单格尺寸
	self.artRect = artRect
	cellCenterF = cellCenter
	self.cellAt = cellAt
	self.tile = tile
	# 创建交互网关并接管请求解析, 加载采集节点仓库, 注册内置 provider
	gateway = INTERACTION_GATEWAY.new()
	gateway.Setup(Callable(self, "ResolveRequest"))
	gatherNodes = GATHER_NODE_STORE.new()
	gatherNodes.LoadAll()
	rng.randomize()
	RegisterHandlers()


# 取采药和伐木节点仓库实例
func GatherNodeStore():
	return gatherNodes


# 采集几率池, 整张表的产出逐条按各自几率判定
func GatherPool(kind: String) -> Array:
	if gatherNodes == null:
		return []
	# 可选的掉落几率解析回调, 数据管理器在线时用于修正产出几率
	var _resolver := Callable()
	if DataMgr.IsLive() and DataMgr.Instance.has_method("TaskLootChance"):
		_resolver = Callable(DataMgr.Instance, "TaskLootChance")
	return gatherNodes.PoolRewards(kind, rng, _resolver)


# 设置地形查询回调, 供挖掘 provider 判断地形
func SetTerrainProvider(provider: Callable) -> void:
	cellTerrain = provider


# 设置森林树景物层回调, 判断这格有没有树以及采掉这格的树
func SetForestTreeProvider(hasTree: Callable, removeTree: Callable) -> void:
	forestTreeHas = hasTree
	forestTreeRemove = removeTree


# 设置 NPC 隐藏判定回调, 进屋躲起来的 NPC 不可点击不可交互, 世界视图注入
func SetNpcHiddenCheck(check: Callable) -> void:
	npcHidden = check


# NPC 是否在屋里（隐藏中）, 没有注入回调时一律当作在外面
func NpcHidden(obj: Dictionary) -> bool:
	if not npcHidden.is_valid():
		return false
	if str(obj.get("type", "")) != "npc":
		return false
	return bool(npcHidden.call(obj))


# 设置读条 UI 启动回调, 没有 UI 时读条会直接执行动作, 行为退回同步
func SetTimedUI(start: Callable) -> void:
	timedStart = start


# 开始采集或挖掘读条, 动作返回结果文案或成功标记和文案字典
func BeginTimed(duration: float, title: String, action: Callable,
		cancelAction: Callable = Callable()) -> bool:
	# 正在读条时提示玩家不要重复触发, 直接返回
	if timedActive:
		notify.call("正在%s，别急。" % title.trim_suffix("中"))
		return true
	# 没有读条界面时直接执行动作, 保持同步行为
	if not timedStart.is_valid():
		action.call()
		return true
	# 标记读条中并把完成和取消回调交给读条界面
	timedActive = true
	timedStart.call(duration, title,
		func() -> Variant:
			timedActive = false
			return action.call(),
		# 取消回调, 清理读条状态并按需执行取消动作
		func() -> void:
			timedActive = false
			if cancelAction.is_valid():
				cancelAction.call())
	return true


# 设置网络模式, 开启时网关改为排队执行, 关闭时本地同步执行
func SetNetworkMode(enabled: bool) -> void:
	gateway.SetMode(INTERACTION_GATEWAY.MODE_QUEUED if enabled else INTERACTION_GATEWAY.MODE_LOCAL)


# 轮询网关处理排队请求, 返回本次处理的请求数量
func PollInteractions() -> int:
	return gateway.Poll() if gateway != null else 0


# 注册内置 provider, 这是交互服务唯一知道的业务清单
func RegisterHandlers() -> void:
	providers = [
		NPC_TALK_PROVIDER.new(),
		FOREST_TREE_PROVIDER.new(),
		GATHER_PROVIDER.new(),
		CHEST_PROVIDER.new(),
		ENTER_PROVIDER.new(),
		DIG_PROVIDER.new(),
	]


# 清空全部 provider, 运行中支持热替换后重新注册
func ClearProviders() -> void:
	providers.clear()


# 注册单个自定义 provider, 必须具备匹配和交互方法
func RegisterProvider(provider) -> void:
	if provider != null and provider.has_method("Matches") and provider.has_method("Interact"):
		providers.append(provider)


# 对外交互入口, 传入物件记录和主角当前格, 返回是否交互成功
func Interact(obj: Dictionary, heroCell: Vector2i, source := "key") -> bool:
	if gateway == null:
		return false
	# 物件交互请求, 交给网关在单机或网络模式下执行
	var _request := {
		"kind": "object",
		"object": obj,
		"objectId": IdOf(obj),
		"actorCell": heroCell,
		"targetCell": store.CellOf(obj) if store != null else Vector2i(-1, -1),
		"source": source,
	}
	# 网关返回的执行结果, 读取成功标记
	var _out: Dictionary = gateway.Submit(_request)
	return bool(_out.get("ok", false))


# 空地交互入口, 目标格由 world 传入, 没有物件时交给地面 provider 处理挖掘
func InteractGround(groundCell: Vector2i, heroCell: Vector2i, source := "key") -> bool:
	if gateway == null or groundCell.x < 0:
		return false
	if maxi(absi(groundCell.x - heroCell.x), absi(groundCell.y - heroCell.y)) > 1:
		return false
	# 空地交互请求, 交给网关路由到地面 provider
	var _request := {
		"kind": "ground",
		"object": {},
		"objectId": "",
		"actorCell": heroCell,
		"targetCell": groundCell,
		"source": source,
	}
	# 网关返回的执行结果, 读取成功标记
	var _out: Dictionary = gateway.Submit(_request)
	return bool(_out.get("ok", false))


# 网关请求解析入口, 单机同步和排队模式都从这里进入
func ResolveRequest(request: Dictionary) -> Dictionary:
	# 请求编号, 原样带回结果
	var _requestId := int(request.get("requestId", 0))
	# 请求类型, 分为物件交互和空地交互
	var _kind := str(request.get("kind", "object"))
	# 主角当前所在格, 用于范围校验
	var _heroCell: Vector2i = request.get("actorCell", Vector2i(-1, -1))
	# 最终认领这次请求的 provider
	var _provider = null
	if _kind == "ground":
		_provider = ProviderForGround(request.get("targetCell", Vector2i(-1, -1)))
	else:
		# 请求携带的物件记录
		var _obj: Dictionary = request.get("object", {})
		_provider = ProviderFor(_obj)
		if _provider == null and not str(_obj.get("id", "")).is_empty():
			_obj = ObjectById(str(_obj.get("id", "")))
			_provider = ProviderFor(_obj)
		if _provider == null:
			print("INTERACTION_MISSING objectId=%s cell=%s" % [
				str(request.get("objectId", "")), str(request.get("targetCell", Vector2i(-1, -1)))])
			return {"ok": false, "requestId": _requestId, "error": "noProvider"}
		# 用于范围校验的最新物件记录
		var _objNow: Dictionary = request.get("object", {})
		# 屋里隐藏的 NPC 不接受交互, 点不到也按不到
		if NpcHidden(_objNow):
			return {"ok": false, "requestId": _requestId, "error": "hidden"}
		# 白圈只负责显示可交互图标, 鼠标点击和走位结算只看黄圈或门前落点
		# E 键和触屏交互按可交互动作处理, 只要在外圈内就允许
		# 否则站在圈里按 E 会被范围校验拦住
		var _source := str(request.get("source", "key"))
		# 物件请求按来源区分判定, 按键走外圈范围, 点击和走位走触发区
		if pointInfo.has(str(request.get("objectId", ""))):
			if _source == "key":
				if not InRangeOf(_objNow, _heroCell):
					return {"ok": false, "requestId": _requestId, "error": "outOfRange"}
			elif not InTriggerZone(_objNow, _heroCell):
				return {"ok": false, "requestId": _requestId, "error": "outOfRange"}
		elif not InRangeOf(_objNow, _heroCell):
			return {"ok": false, "requestId": _requestId, "error": "outOfRange"}
		return {"ok": bool(_provider.Interact(self, _objNow, _heroCell)), "requestId": _requestId}
	# 地面请求找不到 provider 时打印缺失日志并返回错误
	if _provider == null:
		print("INTERACTION_MISSING ground=%s" % str(request.get("targetCell", Vector2i(-1, -1))))
		return {"ok": false, "requestId": _requestId, "error": "noGroundProvider"}
	# 地面交互的目标格, 必须与主角相邻
	var _targetCell: Vector2i = request.get("targetCell", Vector2i(-1, -1))
	if maxi(absi(_targetCell.x - _heroCell.x), absi(_targetCell.y - _heroCell.y)) > 1:
		return {"ok": false, "requestId": _requestId, "error": "groundOutOfRange"}
	return {"ok": bool(_provider.InteractGround(self, _targetCell, _heroCell)),
		"requestId": _requestId}


# 查找能处理指定地面格的 provider
func ProviderForGround(cell: Vector2i):
	# 按注册顺序遍历全部 provider, 找能认领这块地面的
	for _raw in providers:
		# 当前检查的 provider
		var _provider = _raw
		if _provider != null and _provider.has_method("MatchesGround") \
				and bool(_provider.MatchesGround(cell, self)):
			return _provider
	return null


# 按编号查找仓库里的物件记录
func ObjectById(id: String) -> Dictionary:
	if id.is_empty() or store == null:
		return {}
	# 遍历仓库全部物件查找同编号记录
	for _raw in store.All():
		if _raw is Dictionary and IdOf(_raw) == id:
			return _raw
	return {}


# 世界输入入口, 鼠标点击某格时先交给这里判断
func HandleCellClick(cell: Vector2i, heroCell: Vector2i, allowWalk := true) -> Dictionary:
	# 查点击格命中的物件, 没有命中时交还给走位
	var _obj := ObjectAt(cell)
	if _obj.is_empty():
		ClearPendingImpl()
		return {"handled": false, "walkTo": cell}
	# 取该物件的交互点信息, 没有配置时为 null
	var _info: Variant = pointInfo.get(IdOf(_obj), null)
	# 进入触发的物件点击只走到内圈触发区, 踩进去自动结算, 不挂起待办
	if _info is Dictionary \
			and str(_info.get("trigger", INTERACT_SHAPES.TRIGGER_DEFAULT)) == "enter":
		ClearPendingImpl()
		# 进入触发直接走到交互点所在格, 不做落地投影, 避免停在圈外
		return {"handled": false, "walkTo": NearestWalkable(_obj, heroCell, true)}
	if InTriggerZone(_obj, heroCell):
		ClearPendingImpl()
		return {"handled": Interact(_obj, heroCell, "click"), "walkTo": cell}
	if allowWalk:
		# 确定触发时带门建筑点击只算走位指令, 走到门口不会自动开门
		# 需要玩家站在门口再点一下或按 E 才确认
		# 门直接触发时挂起待办, 走到门格后由接触触发结算
		var _doorObj: bool = _info is Dictionary and _info.get("doorCell") is Vector2i
		if _doorObj and not doorAuto:
			ClearPendingImpl()
		else:
			pendingId = IdOf(_obj)
			pendingObj = _obj
	else:
		ClearPendingImpl()
	# 点击够不着时走到真正的交互点再结算, 不是走到外圈边缘
	return {"handled": false, "walkTo": NearestWalkable(_obj, heroCell, true)}


# 查询某格能被鼠标点到的物件, 只查点击命中表
func ObjectAt(cell: Vector2i) -> Dictionary:
	# 取点击命中表里这个格的物件列表
	var _list: Variant = clickCover.get(cell, [])
	if _list is Array:
		# 遍历格里的物件, 找第一个能交互的
		for _raw in _list:
			if _raw is Dictionary and HandlesObject(_raw) and not NpcHidden(_raw):
				return _raw
	# 森林树树冠画在树干上方, 点树冠时按树干在点击格下方回找 0 到 2 格
	if forestTreeHas.is_valid():
		# 从点击格向下最多回找两格, 定位树冠对应的树干格
		for _k in range(0, 3):
			# 候选树干格, 沿等距投影的对角方向下移
			var _trunk := cell + Vector2i(_k, _k)
			if store != null and store.Has(_trunk):
				continue
			if bool(forestTreeHas.call(_trunk)):
				return ForestTreeObj(_trunk)
	return {}


# 主角换格时重算范围内物件, 对进入和离开范围各发一条事件
func UpdateHeroCell(cell: Vector2i, checkPending: bool) -> void:
	HeroCell = cell
	# 重算主角新格周围的可交互物件表
	var _now := CollectInRange(cell)
	# 检查上一拍在范围内, 现在离开的物件
	for _rawId in inRange.keys():
		# 物件编号, 统一转成字符串
		var _id := str(_rawId)
		if not _now.has(_id):
			DispatchRange(Topics.INTERACT_RANGE_EXITED, inRange[_id])
	# 检查新进入范围的物件
	for _rawId in _now.keys():
		# 物件编号, 统一转成字符串
		var _id := str(_rawId)
		if not inRange.has(_id):
			DispatchRange(Topics.INTERACT_RANGE_ENTERED, _now[_id])
	inRange = _now
	UpdateEnterTriggers(cell)
	if checkPending and not pendingId.is_empty():
		# 确定触发下带门建筑点击只算走位指令, 到达门格不自动结算
		# 要玩家再点一下或按 E 才算确认
		# 门直接触发由接触触发结算, 这里不重复处理
		var _pendingInfo: Variant = pointInfo.get(pendingId, null)
		# 判断挂起物件是不是带门的建筑, 带门时到达不自动结算
		var _pendingDoor: bool = _pendingInfo is Dictionary \
			and (_pendingInfo as Dictionary).get("doorCell") is Vector2i
		if _pendingDoor:
			ClearPendingImpl()
		elif InTriggerZone(pendingObj, cell) \
			or (not pointInfo.has(pendingId) and inRange.has(pendingId)):
			# 走到位的结算只认触发区, 白圈只管图标不算数
			# 没配交互点的 NPC 或宝箱维持原有的到达判定
			Interact(pendingObj, cell, "click")
			ClearPendingImpl()
		elif not StillExists(pendingObj):
			ClearPendingImpl()


# 物件增删或占地变化后重建覆盖索引, 并让不在范围内的物件退出
func Refresh() -> void:
	RebuildCover()
	if HeroCell.x >= 0:
		UpdateHeroCell(HeroCell, false)


# NPC 挪格时只把它的格表平移到新锚点再重算范围, 不重建整张覆盖表
func MoveObject(obj: Dictionary, oldCell: Vector2i, newCell: Vector2i) -> void:
	# 要挪动物件的稳定编号
	var _id := IdOf(obj)
	# 取挪动前登记的占地格列表
	var _oldCells: Array = cellsById.get(_id, [])
	# 怪物, 普通道具和树不在交互表里, 挪格直接忽略
	# 以前这里会重建整张覆盖表, 怪物每走一格都全量重建, 单步超过 100 毫秒
	if not pointInfo.has(_id) and _oldCells.is_empty():
		return
	if pointInfo.has(_id) or _oldCells.is_empty():
		Refresh()
		return
	# 锚点位移, 用来平移全部占地格
	var _delta := newCell - oldCell
	# 遍历旧占地格, 从两张覆盖表里移除该物件
	for _raw in _oldCells:
		# 当前要移除的旧格坐标
		var _cell: Vector2i = _raw
		CoverRemove(rangeCover, _cell, _id)
		CoverRemove(clickCover, _cell, _id)
	# 挪动后新的占地格列表
	var _newCells: Array = []
	# 遍历旧占地格, 平移后重新登记到覆盖表
	for _raw in _oldCells:
		# 平移后的新格坐标
		var _shifted: Vector2i = (_raw as Vector2i) + _delta
		_newCells.append(_shifted)
		CoverAdd(rangeCover, _shifted, obj)
		CoverAdd(clickCover, _shifted, obj)
	cellsById[_id] = _newCells
	UpdateHeroCell(HeroCell, false)


# 从覆盖表指定格里移除一个物件
func CoverRemove(cover: Dictionary, cell: Vector2i, id: String) -> void:
	# 取覆盖表在这个格的物件列表
	var _list: Variant = cover.get(cell, null)
	if not (_list is Array):
		return
	# 删除目标编号后剩下的物件列表
	var _kept: Array = []
	# 遍历格内物件, 过滤掉要移除的编号
	for _raw in _list:
		if _raw is Dictionary and IdOf(_raw) == id:
			continue
		_kept.append(_raw)
	if _kept.is_empty():
		cover.erase(cell)
	else:
		cover[cell] = _kept


# 取当前范围内的全部可交互物件, 返回物件 id 到物件记录的映射
func InRangeObjects() -> Dictionary:
	return inRange


# 构造森林树虚拟目标, 景物层树没有仓库记录, 用格坐标生成临时物件
func ForestTreeObj(cell: Vector2i) -> Dictionary:
	return {
		"id": ForestTreeId(cell),
		"type": "forestTree",
		"x": cell.x,
		"y": cell.y,
		"name": "树",
	}


# 生成森林树的稳定编号, 由格坐标拼出
func ForestTreeId(cell: Vector2i) -> String:
	return "ftree_%d_%d" % [cell.x, cell.y]


# 采掉一格森林树, 移除立绘并从范围表摘掉, 补发离开事件
func RemoveForestTree(cell: Vector2i) -> bool:
	if not forestTreeRemove.is_valid() or not bool(forestTreeRemove.call(cell)):
		return false
	# 被采掉的森林树编号
	var _id := ForestTreeId(cell)
	if inRange.has(_id):
		# 取范围表里对应的虚拟物件记录
		var _obj: Dictionary = inRange[_id]
		inRange.erase(_id)
		DispatchRange(Topics.INTERACT_RANGE_EXITED, _obj)
	return true


# 取物件稳定 id, 头顶气泡和交互仓库共用同一套编号
func ObjectId(obj: Dictionary) -> String:
	return IdOf(obj)


# 取物件立绘的世界矩形
func ArtRectOf(obj: Dictionary) -> Rect2:
	return ArtOf(obj)


# 取当前范围里第一个可交互物件的显示名
func CurrentTargetName() -> String:
	# 非按键触发物件的备选显示名
	var _fallback := ""
	# 遍历范围内物件, 优先返回按键触发目标的名字
	for _raw in inRange.values():
		if not (_raw is Dictionary):
			continue
		# 当前遍历到的物件记录
		var _obj: Dictionary = _raw
		# 取物件的交互点信息
		var _info: Variant = pointInfo.get(IdOf(_obj), null)
		# 取物件的触发方式, 没配交互点的按按键触发处理
		var _trigger := "key" if not (_info is Dictionary) \
			else str(_info.get("trigger", INTERACT_SHAPES.TRIGGER_DEFAULT))
		# 物件显示名
		var _name := str(_obj.get("name", ""))
		if _trigger == "key":
			return _name
		if _fallback.is_empty():
			_fallback = _name
	return _fallback


# 重建覆盖表, 扫描全部可交互物件并登记占地, 交互圈和点击圈
func RebuildCover() -> void:
	rangeCover.clear()
	clickCover.clear()
	cellsById.clear()
	pointInfo.clear()
	coverReach = 2
	if store == null:
		return
	# 遍历仓库全部物件, 登记可交互物件的覆盖信息
	for _raw in store.All():
		if not (_raw is Dictionary):
			continue
		# 当前处理的物件记录
		var _obj: Dictionary = _raw
		if not HandlesObject(_obj):
			continue
		# 物件锚点格, 负坐标表示无效
		var _anchor: Vector2i = store.CellOf(_obj)
		if _anchor.x < 0:
			continue
		# 物件占用的全部格, 先放锚点格
		var _cells: Array = [_anchor]
		# 遍历物件占地偏移, 把锚点之外占的格也加进来
		for _rawOff in store.FootprintAt(_anchor):
			if _rawOff is Vector2i:
				# 当前占地偏移坐标
				var _off: Vector2i = _rawOff
				if _off != Vector2i.ZERO:
					_cells.append(_anchor + _off)
		cellsById[IdOf(_obj)] = _cells
		# 遍历物件全部占地格, 登记到范围覆盖表
		for _rawCell in _cells:
			CoverAdd(rangeCover, _rawCell, _obj)
		# 交互点外圈只登记能发现它的格子, 鼠标点击只认内圈
		var _shape := INTERACT_SHAPES.ShapeOf(shapes, INTERACT_SHAPES.KeyOf(_obj))
		# 外圈交互点在格空间的配置坐标
		var _outerPoint: Variant = INTERACT_SHAPES.PointOf(_shape)
		# 内圈点击点在格空间的配置坐标
		var _innerPoint: Variant = INTERACT_SHAPES.ClickPointOf(_shape)
		# 外圈交互点在立绘上的相对位置
		var _outerUv: Variant = INTERACT_SHAPES.PointUvOf(_shape)
		# 内圈点击点在立绘上的相对位置
		var _innerUv: Variant = INTERACT_SHAPES.ClickUvOf(_shape)
		# 建筑, 矿洞和树自己的占地格始终可点击
		# 有交互点的再登记交互点格和内圈
		# 避免点交互点或建筑本体反而没有命中
		for _rawCell in _cells:
			CoverAdd(clickCover, _rawCell, _obj)
		if _outerPoint is Vector2 or _outerUv is Vector2:
			# 物件的立绘世界矩形
			var _art := ArtOf(_obj)
			# 外圈交互点的世界坐标
			var _outerWorld := ResolvePoint(_art, _anchor, _outerUv, _outerPoint)
			# 内圈点击点的世界坐标
			var _innerWorld := ResolvePoint(_art, _anchor, _innerUv, _innerPoint)
			# 外圈交互半径, 单位是格
			var _outerUnits := INTERACT_SHAPES.InteractRangeOf(_shape)
			# 内圈点击半径, 单位是格
			var _innerUnits := INTERACT_SHAPES.ClickRangeOf(_shape)
			# 汇总该物件的交互点信息
			var _info := {
				"anchor": _anchor,
				"outerWorld": _outerWorld,
				"innerWorld": _innerWorld,
				# 编辑器画的门是寻路落点, 门格可走时直接用它
				# 门画在门板等抬高位置时用落地投影再取最近可走格
				"doorCell": DoorCell(_anchor, INTERACT_SHAPES.DoorOf(_shape)),
				"doorWorld": DoorWorld(_anchor, INTERACT_SHAPES.DoorOf(_shape), _art),
				# 落地投影把抬高的交互点垂到立绘底边, 避免格空间里落到物件身后
				# 进入触发的判定圈和走位都用落地投影, 站到门前地上才算进门
				"innerGround": GroundPoint(_innerWorld, _art),
				"outerGround": GroundPoint(_outerWorld, _art),
				# 触发方式, 内外圈格半径和像素半径一起写入交互点信息
				"trigger": INTERACT_SHAPES.TriggerOf(_shape),
				"outer": _outerUnits,
				"inner": _innerUnits,
				"outerPx": Px(_outerUnits),
				"innerPx": Px(_innerUnits),
				"obj": _obj,
			}
			pointInfo[IdOf(_obj)] = _info
			# 把外圈像素圆覆盖的格登记到范围覆盖表
			for _rawCell in CircleCellsWorld(_info["outerGround"], float(_info["outerPx"])):
				CoverAdd(rangeCover, _rawCell, _obj)
			# 把内圈像素圆覆盖的格登记到点击命中表
			for _rawCell in CircleCellsWorld(_info["innerGround"], float(_info["innerPx"])):
				CoverAdd(clickCover, _rawCell, _obj)
			# 可交互点本身所在格始终可点击, 不受内外圈半径限制
			var _outerCell := WorldCell(_outerWorld)
			if _outerCell.x >= 0:
				CoverAdd(clickCover, _outerCell, _obj)
			# 门格始终可点击且可发现, 站在门口点门或门格就能进
			var _doorV: Variant = INTERACT_SHAPES.DoorOf(_shape)
			if _doorV is Vector2:
				# 门的世界坐标所在格
				var _doorCell := WorldCell(CellWorld(Vector2(_anchor) + (_doorV as Vector2)))
				if _doorCell.x >= 0:
					CoverAdd(clickCover, _doorCell, _obj)
					CoverAdd(rangeCover, _doorCell, _obj)
			# 按最大外圈像素半径估算需要扫描的格数
			var _reach := int(ceil(float(_info["outerPx"]) / tile.x
				+ float(_info["outerPx"]) / tile.y)) + 1
			coverReach = maxi(coverReach, _reach)


# 向覆盖表的指定格添加物件, 同编号物件只登记一次
func CoverAdd(cover: Dictionary, cell: Vector2i, obj: Dictionary) -> void:
	if not cover.has(cell):
		cover[cell] = []
	# 这个格当前的物件列表
	var _list: Array = cover[cell]
	# 待添加物件的稳定编号
	var _id := IdOf(obj)
	# 检查同编号物件是否已登记, 避免重复
	for _raw in _list:
		if _raw is Dictionary and IdOf(_raw) == _id:
			return
	_list.append(obj)


# 收集主角格周围一定范围内的全部可交互物件
func CollectInRange(cell: Vector2i) -> Dictionary:
	# 收集结果, 物件编号对应物件记录
	var _result: Dictionary = {}
	if cell.x < 0:
		return _result
	# 扫描半径, 至少覆盖 NPC 的交互范围
	var _scan := maxi(coverReach, NPC_INTERACT_RANGE)
	# 逐行扫描主角格周围的覆盖表
	for _dy in range(-_scan, _scan + 1):
		# 逐列扫描主角格周围的覆盖表
		for _dx in range(-_scan, _scan + 1):
			# 取该格范围覆盖表里的物件列表
			var _list: Variant = rangeCover.get(cell + Vector2i(_dx, _dy), [])
			if not (_list is Array):
				continue
			# 遍历格内候选物件, 逐个做范围判定
			for _raw in _list:
				if not (_raw is Dictionary):
					continue
				# 当前候选物件记录
				var _obj: Dictionary = _raw
				if NpcHidden(_obj):
					continue
				if InRangeOf(_obj, cell):
					_result[IdOf(_obj)] = _obj
	# 森林树在景物层绘制, 不在仓库和覆盖表里, 按树格直接扫描周围几格
	# 出界格由树存在回调自行判断, 地形不在表里就当没有树
	if forestTreeHas.is_valid():
		# 逐行扫描森林树范围内的格
		for _dy in range(-FOREST_TREE_RANGE, FOREST_TREE_RANGE + 1):
			# 逐列扫描森林树范围内的格
			for _dx in range(-FOREST_TREE_RANGE, FOREST_TREE_RANGE + 1):
				# 当前扫描的候选树格
				var _treeCell := cell + Vector2i(_dx, _dy)
				if store != null and store.Has(_treeCell):
					continue
				if bool(forestTreeHas.call(_treeCell)):
					# 为这格的树生成临时虚拟物件
					var _obj := ForestTreeObj(_treeCell)
					_result[str(_obj["id"])] = _obj
	return _result


# 判断物件是否有 provider 认领
func HandlesObject(obj: Dictionary) -> bool:
	return ProviderFor(obj) != null


# 查找能处理指定物件的 provider
func ProviderFor(obj: Dictionary):
	# 按注册顺序遍历 provider, 找能认领该物件的
	for _raw in providers:
		# 当前检查的 provider
		var _provider = _raw
		if _provider != null and _provider.has_method("Matches") and bool(_provider.Matches(obj)):
			return _provider
	return null


# 判断门格能否作为站立点, 必须在立绘落地线及以下
func DoorCellOnGround(obj: Dictionary, cell: Vector2i) -> bool:
	# 取物件立绘矩形, 用来判断落地线位置
	var _art := ArtOf(obj)
	if _art.size.y <= 0.0:
		return true
	return CellWorld(cell).y >= _art.position.y + _art.size.y - tile.y * 0.5


# 取门上黄圈圆心, 门格可走且在地面时直接用门格中心
func DoorCircleCenter(info: Dictionary) -> Vector2:
	# 交互点信息里记录的门格
	var _doorRaw: Variant = info.get("doorCell", null)
	if _doorRaw is Vector2i:
		# 门格坐标, 类型确认后转成整数格
		var _doorCell: Vector2i = _doorRaw
		# 交互点关联的物件记录
		var _circleObj: Variant = info.get("obj", null)
		if Walkable(_doorCell) and _circleObj is Dictionary:
			if DoorCellOnGround(_circleObj, _doorCell):
				return CellWorld(_doorCell)
	return AsVec2(info.get("doorWorld", info.get("innerGround", Vector2.ZERO)))


# 真正触发判定, 进黄圈触发区或站在门前替身格就返回真
func InTriggerZone(obj: Dictionary, heroCell: Vector2i) -> bool:
	if InTouchRange(obj, heroCell) or EnterInRange(obj, heroCell):
		return true
	if heroCell.x < 0 or not pointInfo.has(IdOf(obj)):
		return false
	# 取物件的交互点信息
	var _info: Dictionary = pointInfo[IdOf(obj)]
	if str(_info.get("trigger", INTERACT_SHAPES.TRIGGER_DEFAULT)) != "mouse":
		return false
	return NearestWalkable(obj, heroCell, true) == heroCell


# 判断点击是否够得着, 有交互点的用内圈, 森林树和无点物件按格距离
func InTouchRange(obj: Dictionary, heroCell: Vector2i) -> bool:
	if heroCell.x < 0:
		return false
	if str(obj.get("type", "")) == "forestTree":
		# 森林树所在格, 从虚拟物件坐标读取
		var _treeCell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
		return maxi(absi(_treeCell.x - heroCell.x), absi(_treeCell.y - heroCell.y)) <= 1
	# 取物件的交互点信息
	var _info: Variant = pointInfo.get(IdOf(obj), null)
	if _info is Dictionary:
		if str(_info.get("trigger", INTERACT_SHAPES.TRIGGER_DEFAULT)) == "enter":
			return false
		# 画了门的建筑以门为点击触发点和寻路落点, 站在门格上点击立即结算
		# 从远处点击时先走到门格再结算, 不用点击圈大圈提前触发
		var _doorRaw: Variant = _info.get("doorCell", null)
		if _doorRaw is Vector2i:
			return NearestWalkable(obj, heroCell, true) == heroCell
		return HeroWorld(heroCell).distance_to(_info["innerGround"]) \
			<= float(_info["innerPx"]) + 0.5
	# 物件登记的占地格列表
	var _cells: Array = cellsById.get(IdOf(obj), [])
	# 遍历物件占地格, 检查是否贴近主角
	for _raw in _cells:
		# 当前检查的占地格
		var _cell: Vector2i = _raw
		if maxi(absi(_cell.x - heroCell.x), absi(_cell.y - heroCell.y)) <= 1:
			return true
	return false


# 判断物件是否在主角的交互范围内
func InRangeOf(obj: Dictionary, heroCell: Vector2i) -> bool:
	if heroCell.x < 0:
		return false
	if str(obj.get("type", "")) == "forestTree":
		# 森林树所在格, 从虚拟物件坐标读取
		var _treeCell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
		return maxi(absi(_treeCell.x - heroCell.x), absi(_treeCell.y - heroCell.y)) \
			<= FOREST_TREE_RANGE
	# 物件稳定编号
	var _id := IdOf(obj)
	# 取物件的交互点信息
	var _info: Variant = pointInfo.get(_id, null)
	if _info is Dictionary:
		# 进入触发不走可交互判定, 只看内圈, 由更新主角格时结算
		if str(_info.get("trigger", INTERACT_SHAPES.TRIGGER_DEFAULT)) == "enter":
			return false
		# 白圈是交互圈, 圆心在交互点, 进圈只显示图标, 与触发方式无关
		return HeroWorld(heroCell).distance_to(_info["outerGround"]) \
			<= float(_info["outerPx"]) + 0.5
	# 物件登记的占地格列表
	var _cells: Array = cellsById.get(_id, [])
	if _cells.is_empty():
		return false
	# 普通物件按 1 格判定, NPC 用放宽后的交互范围
	var _reach := NPC_INTERACT_RANGE if str(obj.get("type", "")) == "npc" else INTERACT_RANGE
	# 遍历物件占地格, 检查切比雪夫距离
	for _raw in _cells:
		# 当前检查的占地格
		var _cell: Vector2i = _raw
		if maxi(absi(_cell.x - heroCell.x), absi(_cell.y - heroCell.y)) <= _reach:
			return true
	return false


# 判断进入触发物件是否进入触发区, 只看内圈
func EnterInRange(obj: Dictionary, heroCell: Vector2i) -> bool:
	# 取物件的交互点信息
	var _info: Variant = pointInfo.get(IdOf(obj), null)
	if not (_info is Dictionary):
		return false
	if str(_info.get("trigger", "")) != "enter":
		return false
	# 画了门时黄圈圆心在门上, 进入黄圈触发区才算数
	var _doorRaw: Variant = _info.get("doorCell", null)
	if _doorRaw is Vector2i:
		return HeroWorld(heroCell).distance_to(DoorCircleCenter(_info)) \
			<= float(_info["innerPx"]) + 0.5
	return HeroWorld(heroCell).distance_to(_info["innerGround"]) \
		<= float(_info["innerPx"]) + 0.5


# 更新进入触发, 只处理进入触发物件, 在新踏进内圈的那一拍结算一次
func UpdateEnterTriggers(heroCell: Vector2i) -> void:
	if heroCell.x < 0:
		enterInside.clear()
		return
	# 主角格对应的世界坐标
	var _heroWorld := HeroWorld(heroCell)
	# 这一拍进入触发区的物件编号集合
	var _now: Dictionary = {}
	# 遍历所有配置了交互点的物件
	for _rawId in pointInfo.keys():
		# 物件编号, 统一转成字符串
		var _id := str(_rawId)
		# 该物件的交互点信息
		var _info: Dictionary = pointInfo[_id]
		# 交互点信息里记录的门格
		var _doorRaw: Variant = _info.get("doorCell", null)
		if _doorRaw is Vector2i and doorAuto:
			# 交互点关联的物件记录
			var _doorObj: Variant = _info.get("obj", null)
			if _doorObj is Dictionary \
					and NearestWalkable(_doorObj, heroCell, true) == heroCell:
				_now[_id] = true
			continue
		if str(_info.get("trigger", "")) != "enter":
			continue
		if _doorRaw is Vector2i:
			# 门格坐标, 后续按门上黄圈判定
			var _doorCell: Vector2i = _doorRaw
			if _heroWorld.distance_to(DoorCircleCenter(_info)) <= float(_info["innerPx"]) + 0.5:
				_now[_id] = true
			continue
		if _heroWorld.distance_to(_info["innerGround"]) <= float(_info["innerPx"]) + 0.5:
			_now[_id] = true
	# 遍历这一拍新进入触发区的物件
	for _rawId in _now.keys():
		# 物件编号, 统一转成字符串
		var _id := str(_rawId)
		if enterInside.has(_id):
			continue
		# 取物件的交互点信息
		var _info: Dictionary = pointInfo.get(_id, {})
		# 交互点关联的物件记录
		var _obj: Variant = _info.get("obj", null)
		if _obj is Dictionary:
			# 门直接触发可能正好是点击走位的终点, 先清挂起避免同一拍重复触发
			if _id == pendingId:
				ClearPendingImpl()
			Interact(_obj, heroCell, "contact")
	enterInside = _now


# 把主角格换算成格心世界坐标, 站位和覆盖索引共用同一套等距投影
func HeroWorld(heroCell: Vector2i) -> Vector2:
	return CellWorld(heroCell)


# 把格坐标换算成格心世界坐标, 优先使用注入的中心回调
func CellWorld(cell: Variant) -> Vector2:
	if cellCenterF.is_valid():
		# 调用注入的格中心回调计算世界坐标
		var _out: Variant = cellCenterF.call(AsVec2(cell))
		if _out is Vector2:
			# 回调返回的世界坐标, 确认类型后使用
			var _vec: Vector2 = _out
			return _vec
	return AsVec2(cell)


# 把世界像素换算成格坐标, 出界时返回负一格坐标
func WorldCell(world: Vector2) -> Vector2i:
	if cellAt.is_valid():
		# 调用注入的像素转格回调
		var _out: Variant = cellAt.call(world)
		if _out is Vector2i:
			# 回调返回的格坐标, 确认类型后使用
			var _cell: Vector2i = _out
			return _cell
	return Vector2i(-1, -1)


# 把交互半径从格单位换算成立绘像素半径, 1 格等于半格高像素, 与编辑器画布一致
func Px(rangeUnits: float) -> float:
	return maxf(0.0, rangeUnits) * tile.y * 0.5


# 取物件立绘的世界矩形, 由物件流显示层按实际显示尺寸计算并缓存
func ArtOf(obj: Dictionary) -> Rect2:
	# 物件稳定编号, 用作立绘缓存键
	var _id := IdOf(obj)
	# 从缓存取已算过的立绘矩形
	var _cached: Variant = artCache.get(_id, null)
	if _cached is Rect2:
		# 缓存命中时的矩形, 尺寸有效才复用
		var _cachedRect: Rect2 = _cached
		if _cachedRect.size.x > 0.0 and _cachedRect.size.y > 0.0:
			return _cachedRect
	if not artRect.is_valid():
		return Rect2()
	# 调用注入回调计算立绘世界矩形
	var _out: Variant = artRect.call(obj)
	if _out is Rect2:
		# 回调返回的矩形, 尺寸有效才缓存
		var _rect: Rect2 = _out
		if _rect.size.x > 0.0 and _rect.size.y > 0.0:
			artCache[_id] = _rect
			return _rect
	return Rect2()


# 解析交互点的世界坐标, 新数据用立绘矩形加 UV, 旧数据退回格心
func ResolvePoint(art: Rect2, anchor: Vector2i, uv: Variant, cellPoint: Variant) -> Vector2:
	if uv is Vector2 and art.size.x > 0.0 and art.size.y > 0.0:
		return art.position + (uv as Vector2) * art.size
	if cellPoint is Vector2:
		return CellWorld(Vector2(anchor) + (cellPoint as Vector2))
	return CellWorld(anchor)


# 取编辑器画的门原始格坐标, 不投影, 门洞或红格缺口那格可直接站
func DoorCell(anchor: Vector2i, door: Variant) -> Variant:
	if not (door is Vector2):
		return null
	return Vector2i(roundi((door as Vector2).x), roundi((door as Vector2).y)) + anchor


# 把编辑器画的门格坐标从相对锚点换算成世界坐标
func DoorWorld(anchor: Vector2i, door: Variant, art: Rect2) -> Variant:
	if not (door is Vector2):
		return null
	return GroundPoint(CellWorld(Vector2(anchor) + (door as Vector2)), art)


# 把交互点垂直投影到立绘底边, 得到门前地上的落点
func GroundPoint(world: Vector2, art: Rect2) -> Vector2:
	if art.size.y <= 0.0:
		return world
	return Vector2(world.x, maxf(world.y, art.position.y + art.size.y))


# 把格坐标统一转成浮点向量, 同时接受整数格和浮点格
func AsVec2(value: Variant) -> Vector2:
	if value is Vector2:
		return value as Vector2
	if value is Vector2i:
		return Vector2(value as Vector2i)
	return Vector2.ZERO


# 计算世界像素圆覆盖到的格, 逐格用格心世界坐标计算距离
func CircleCellsWorld(center: Vector2, radiusPx: float) -> Array:
	# 收集覆盖到的格坐标列表
	var _out: Array = []
	if radiusPx <= 0.0:
		return _out
	# 圆心所在格, 负坐标表示圆心出界
	var _base := WorldCell(center)
	if _base.x < 0:
		return _out
	# 按像素半径估算需要扫描的格范围
	var _reach := int(ceil(radiusPx / tile.x + radiusPx / tile.y)) + 1
	# 距离阈值, 加半像素容差避免边界漏判
	var _limit := radiusPx + 0.5
	# 逐行扫描圆心周围的格
	for _dy in range(-_reach, _reach + 1):
		# 逐列扫描圆心周围的格
		for _dx in range(-_reach, _reach + 1):
			# 当前要判定的候选格
			var _cell := _base + Vector2i(_dx, _dy)
			if CellWorld(_cell).distance_to(center) <= _limit:
				_out.append(_cell)
	return _out


# 按键触发交互, E 键和触屏点击共用同一套逻辑, 在范围内挑最近目标执行
func TryInteractKey(heroCell: Vector2i, _groundCell: Vector2i = Vector2i(-1, -1)) -> bool:
	# 当前找到的最近可交互物件
	var _best: Dictionary = {}
	# 最近物件的世界像素距离, 初始设成很大
	var _bestDist := 1e18
	# 遍历范围内的物件, 挑距离主角最近的
	for _raw in inRange.values():
		if not (_raw is Dictionary):
			continue
		# 当前候选物件记录
		var _obj: Dictionary = _raw
		if NpcHidden(_obj):
			continue
		# 取候选物件的交互点信息
		var _info: Variant = pointInfo.get(IdOf(_obj), null)
		# 候选物件到主角的像素距离
		var _dist := 1e18
		if _info is Dictionary:
			_dist = HeroWorld(heroCell).distance_to(_info["outerGround"])
		else:
			# 没配交互点的 NPC, 宝箱和资源点也按像素距离比较
			# 不能按格数比较, 否则建筑永远排在最后
			var _objCell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
			_dist = HeroWorld(heroCell).distance_to(CellWorld(_objCell))
		if _dist < _bestDist:
			_bestDist = _dist
			_best = _obj
	if not _best.is_empty():
		return Interact(_best, heroCell)
	return false


# 找物件附近最近的可走站立格
func NearestWalkable(obj: Dictionary, heroCell: Vector2i, useClickPoint := false) -> Vector2i:
	# 有交互点时把落地点投到最近可走格, 点本身站不住时在周围找
	# 点击内圈发起走位用内圈落点, 按键和进入触发用外圈落点
	# 落地点已经垂到门前地上, 再只认落地线及以下的格子
	# 绝不走到物件背后去站
	var _id := IdOf(obj)
	# 取物件的交互点信息
	var _info: Variant = pointInfo.get(_id, null)
	if _info is Dictionary:
		# 画了门的建筑, 门格是寻路落点, 但必须在地面门口才站得住
		# 门画在门板上时门格在红圈内部, 站上去会被立绘挡住
		# 这时退回门前半平面, 即画面下方找最近的可走格
		# 例如客栈会落到门槛台阶那格, 仍在红圈外
		var _doorRaw: Variant = _info.get("doorCell", null)
		# 门格坐标, 未配置门时用很小的负坐标占位
		var _doorAnchor := Vector2i(-9999, -9999)
		if _doorRaw is Vector2i:
			_doorAnchor = _doorRaw
			if _doorAnchor.x >= 0 and Walkable(_doorAnchor) \
					and DoorCellOnGround(obj, _doorAnchor):
				return _doorAnchor
		# 门落地投影的世界坐标
		var _door: Variant = _info.get("doorWorld", null)
		if _door is Vector2:
			# 找门外可走格的基准格, 优先用门格
			var _center := _doorAnchor if _doorAnchor.x >= 0 else WorldCell(_door)
			if _center.x >= 0:
				# 门外找到的最近可走格
				var _doorBest := _center
				# 当前最优门外格到门的切比雪夫距离
				var _doorBestD := 1 << 30
				# 当前最优门外格的横向偏移, 距离相同时取横向更近的
				var _doorBestSide := 1 << 30
				# 是否已经找到门外可走格
				var _found := false
				# 逐行搜索门前半平面, 只看向画面下方的格
				for _dy in range(1, 9):
					# 逐列搜索门前半平面
					for _dx in range(-8, 9):
						if _dx + _dy < 1:
							continue
						# 当前候选门外格
						var _dc := _center + Vector2i(_dx, _dy)
						if not Walkable(_dc):
							continue
						# 候选格到基准格的切比雪夫距离
						var _d := maxi(absi(_dx), absi(_dy))
						# 候选格的横向偏移量
						var _side := absi(_dx)
						if _d < _doorBestD or (_d == _doorBestD and _side < _doorBestSide):
							_doorBestD = _d
							_doorBestSide = _side
							_doorBest = _dc
							_found = true
				if _found:
					return _doorBest
		# 按调用来源选择内圈或外圈落地点
		var _world := AsVec2(_info["innerGround"] if useClickPoint else _info["outerGround"])
		# 物件立绘矩形, 用于计算落地线
		var _art := ArtOf(obj)
		# 走位目标的落地点世界坐标
		var _groundPoint := _world
		# 落地点对应的目标格
		var _target := WorldCell(_groundPoint)
		if _target.x < 0:
			# 交互点信息里记录的锚点格
			var _rawAnchor: Variant = _info.get("anchor", Vector2i(-1, -1))
			if _rawAnchor is Vector2i:
				# 锚点格坐标, 类型确认后转成整数格
				var _anchorCell: Vector2i = _rawAnchor
				_target = _anchorCell
				_groundPoint = CellWorld(_anchorCell)
		# 立绘落地线所在的世界纵坐标, 未计算前为负无穷
		var _frontLine := -INF
		if _art.size.y > 0.0:
			_frontLine = _art.position.y + _art.size.y - tile.y * 0.5
		# 没有立绘数据时用交互点所在行当落地线, 水平及以下可选, 背后绝不选
		if _frontLine == -INF and _target.x >= 0:
			_frontLine = CellWorld(_target).y
		if Walkable(_target) \
			and (_frontLine == -INF or CellWorld(_target).y >= _frontLine):
			return _target
		# 只在落地线前面找替身格, 找一遍就收手, 绝不退到物件背后
		# 前面全堵时宁可走不到位也不误触发
		var _pointBest := _target
		# 当前最优替身格到落地点的像素距离
		var _pointBestWorld := 1e18
		# 在目标格周围逐行寻找替身可走格
		for _dy in range(-8, 9):
			# 在目标格周围逐列寻找替身可走格
			for _dx in range(-8, 9):
				# 当前候选替身格
				var _cand := _target + Vector2i(_dx, _dy)
				if not Walkable(_cand):
					continue
				# 候选替身格的世界坐标
				var _candWorld := CellWorld(_cand)
				if _frontLine != -INF and _candWorld.y < _frontLine:
					continue
				# 按格心到落地点的像素距离挑选, 斜角格在画面上更近
				var _d := _candWorld.distance_to(_groundPoint)
				if _d < _pointBestWorld:
					_pointBestWorld = _d
					_pointBest = _cand
		return _pointBest
	# 无交互点物件锚点格, 没有仓库时用负坐标
	var _anchor: Vector2i = store.CellOf(obj) if store != null else Vector2i(-1, -1)
	# 物件登记的占地格列表
	var _cells: Array = cellsById.get(IdOf(obj), [])
	if _cells.is_empty():
		_cells = [_anchor]
	# 当前找到的最近可走格, 默认退回锚点格
	var _best := _anchor
	# 最近可走格到主角的格距离
	var _bestDist := 1 << 30
	# 遍历物件占地格, 找离主角最近的可走位置
	for _raw in _cells:
		# 当前检查的占地格
		var _cell: Vector2i = _raw
		if Walkable(_cell):
			# 占地格到主角格的切比雪夫距离
			var _dist := maxi(absi(_cell.x - heroCell.x), absi(_cell.y - heroCell.y))
			if _dist < _bestDist:
				_bestDist = _dist
				_best = _cell
		# 逐行检查占地格周围一圈相邻格
		for _dy in range(-1, 2):
			# 逐列检查占地格周围一圈相邻格
			for _dx in range(-1, 2):
				if _dx == 0 and _dy == 0:
					continue
				# 当前候选相邻格
				var _other := _cell + Vector2i(_dx, _dy)
				if not Walkable(_other):
					continue
				# 相邻格到主角格的切比雪夫距离
				var _otherDist := maxi(absi(_other.x - heroCell.x), absi(_other.y - heroCell.y))
				if _otherDist < _bestDist:
					_bestDist = _otherDist
					_best = _other
	return _best


# 判断格坐标是否可走, 未注入回调时默认全部可走
func Walkable(cell: Vector2i) -> bool:
	return bool(cellWalkable.call(cell)) if cellWalkable.is_valid() else true


# 下面是对外暴露给 provider 的处理器和辅助接口


# 按 NPC 编号查 NPC 表原始行, 首次调用时懒加载表文件
func NpcRowImpl(npcId: String) -> Dictionary:
	if npcs.is_empty():
		# 读取并解析 NPC 表文件, 文件不存在时返回 null
		var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(NPCS_PATH)) \
				if FileAccess.file_exists(NPCS_PATH) else null
		if _parsed is Array:
			# 遍历解析出的 NPC 行, 只收集字典行
			for _raw in _parsed:
				if _raw is Dictionary:
					npcs.append(_raw)
	# 在已加载的 NPC 表里按编号匹配
	for _raw in npcs:
		if _raw is Dictionary and ConstDefine.IdText((_raw as Dictionary).get("id", "")) == ConstDefine.IdText(npcId):
			return _raw
	return {}


# 解析采集产出的数据侧入口, 只读数据编辑器的资源表
func RewardsForImpl(obj: Dictionary) -> Array:
	return RowOutputsFor(obj)


# 在资源表里匹配物件对应的行并返回产出列表, 物件类型必须配置
func RowOutputsFor(obj: Dictionary) -> Array:
	# 物件类型, 资源表按它过滤行
	var _type := str(obj.get("type", "")).strip_edges()
	if _type.is_empty() or data == null or not data.has_method("Table"):
		return []
	# 取数据编辑器的资源表
	var _rows: Variant = data.Table("resources")
	if not (_rows is Array):
		return []
	# 物件指定的资源名, 可为空
	var _objResource := str(obj.get("resource", "")).strip_edges()
	# 物件指定的变体名, 可为空
	var _objVariant := str(obj.get("variant", "")).strip_edges()
	# 类型匹配但没有指定资源名和变体的兜底行
	var _generic: Dictionary = {}
	# 遍历资源表行, 找与物件匹配的行
	for _raw in (_rows as Array):
		if not (_raw is Dictionary):
			continue
		# 当前检查的资源表行
		var _row: Dictionary = _raw
		if str(_row.get("kind", "")) != _type:
			continue
		# 资源行配置的资源名
		var _rowResource := str(_row.get("resource", "")).strip_edges()
		if not _rowResource.is_empty() and _rowResource != _objResource:
			continue
		# 资源行配置的变体名
		var _rowVariant := str(_row.get("variant", "")).strip_edges()
		if not _rowVariant.is_empty() and _rowVariant != _objVariant:
			continue
		# 找到指定资源名或变体的精确行后立即求值
		if not _rowResource.is_empty() or not _rowVariant.is_empty():
			return EvaluateResourceRow(_row)
		if _generic.is_empty():
			_generic = _row
	# 没有精确行时使用类型兜底行, 没有兜底行返回空列表
	if _generic.is_empty():
		return []
	return EvaluateResourceRow(_generic)


# 计算资源表某一行的产出, 按行内模式和随机数生成结果
func EvaluateResourceRow(row: Dictionary) -> Array:
	# 资源行配置的产出列表
	var _outputs: Variant = row.get("outputs", [])
	if not (_outputs is Array) or (_outputs as Array).is_empty():
		return []
	# 可选的掉落几率解析回调, 数据管理器在线时用于修正产出几率
	var _resolver := Callable()
	if DataMgr.IsLive() and DataMgr.Instance.has_method("TaskLootChance"):
		_resolver = Callable(DataMgr.Instance, "TaskLootChance")
	return GATHER_NODE_STORE.EvaluateOutputs(
		_outputs, str(row.get("mode", "fixed")), rng, _resolver)


# 给 provider 提供基础接口, 只暴露仓库, 事件, 通知, 发奖和地形
func Store():
	return store


# 取事件总线, 供 provider 广播业务事件
func Events():
	return events


# 向界面显示一条交互提示
func Notify(text: String) -> void:
	notify.call(text)


# 查询指定格的地形编号, 未注入地形回调时返回负一
func TerrainAt(cell: Vector2i) -> int:
	return int(cellTerrain.call(cell)) if cellTerrain.is_valid() else -1


# 挖掘账本, 世界装载时注入, 记录已挖过的格
var digLedger = null


# 设置挖掘账本
func SetDigLedger(ledger) -> void:
	digLedger = ledger


# 取挖掘账本
func DigLedger():
	return digLedger


# 批量发放奖励, 逐条解析并返回成功发放的文案列表
func GrantRewards(rewards: Array) -> Array:
	# 发放成功后的奖励文案列表
	var _lines: Array = []
	# 遍历奖励行, 只处理字典项
	for _raw in rewards:
		if _raw is Dictionary:
			# 发放单条奖励得到的文案
			var _line := GrantRewardImpl(_raw)
			if not _line.is_empty():
				_lines.append(_line)
	return _lines


# 发放单条奖励, 返回奖励文案
func GrantReward(row: Dictionary) -> String:
	return GrantRewardImpl(row)


# 移除指定物件并返回是否成功
func RemoveObject(obj: Dictionary) -> bool:
	return RemoveObjectImpl(obj)


# 按 NPC 编号取 NPC 表行, 供 provider 查询对话和绑定信息
func NpcRow(npcId: String) -> Dictionary:
	return NpcRowImpl(npcId)


# 解析 NPC 的 AI 绑定, 物件覆盖优先, 其次 NPC 表, 最后临时测试绑定
func NpcAIId(obj: Dictionary) -> String:
	# 物件的 NPC 变体编号
	var _npcId := str(obj.get("variant", ""))
	# NPC 表里对应的行, 查不到时为空字典
	var _row := NpcRowImpl(_npcId)
	# AI 绑定, 优先取物件自身的覆盖字段
	var _ai := str(obj.get("ai", ""))
	if _ai.is_empty():
		_ai = str(_row.get("ai", ""))
	return _ai


# 解析 NPC 的任务绑定编号, 优先级与 AI 绑定一致
func NpcQuestId(obj: Dictionary) -> String:
	# 物件的 NPC 变体编号
	var _npcId := str(obj.get("variant", ""))
	# NPC 表里对应的行, 查不到时为空字典
	var _row := NpcRowImpl(_npcId)
	# 任务绑定编号, 优先取物件自身的覆盖字段
	var _quest := str(obj.get("quest", ""))
	if _quest.is_empty():
		_quest = str(_row.get("quest", ""))
	if _quest.is_empty():
		# 临时测试绑定里这 NPC 的配置
		var _bindings: Dictionary = TEST_TALK_BINDINGS.get(_npcId, {})
		_quest = str(_bindings.get("quest", ""))
	return _quest


# 解析物件对应的采集产出列表
func RewardsFor(obj: Dictionary) -> Array:
	return RewardsForImpl(obj)


# 按掉落键和数量发放战利品, 返回发放的奖励列表
func GrantLoot(key: String, count: int) -> Array:
	return data.GrantLoot(key, count) if data != null else []


# 把奖励列表拼成一行显示文案
func LootText(got: Array) -> String:
	return LootTextImpl(got)


# 取地图交互配置表
func Interactables() -> Dictionary:
	return interactables


# 取建筑表原始行
func DataBuildings() -> Array:
	return dataBuildings


# 取副本表原始行
func DataCaves() -> Array:
	return dataCaves


# 发放单条奖励的具体实现（返回显示文案，经济写入经 deferred 协程 DispatchRewardAsync await 兑现）
# TODO: InteractionGateway 异步化后，将 GrantRewards / GrantRewardImpl 整链改为 await。
func GrantRewardImpl(row: Dictionary) -> String:
	# 奖励类型: 原样优先匹配驼峰写法, 全小写写法兜底
	var _typeRaw := str(row.get("Type", row.get("type", ""))).strip_edges()
	var _type := _typeRaw if _typeRaw in ["talentPoint", "manualPoint", "spirit"] else _typeRaw.to_lower()
	# 奖励数值或数量
	var _value := int(row.get("Value", row.get("value", 0)))
	# 奖励道具编号, 金币等货币时可为空
	var _id := str(row.get("Id", row.get("id", "")))
	if data == null or _value <= 0:
		return ""
	# 按奖励类型校验并异步派发金币, 道具或点数货币
	match _type:
		"gold":
			call_deferred("DispatchRewardAsync", _type, _id, _value)
			return "金币 %d" % _value
		"item":
			if _id.is_empty():
				return ""
			call_deferred("DispatchRewardAsync", _type, _id, _value)
			return "%s ×%d" % [ItemName(_id), _value]
		# 点数货币直接加到对应货币余额并返回文案
		"talentPoint", "manualPoint", "spirit":
			call_deferred("DispatchRewardAsync", _type, _id, _value)
			return "%s %d" % [_type, _value]
	return ""


# 异步执行单条交互奖励发放，确保所有 *Async 调用均经过 await。
func DispatchRewardAsync(rewardType: String, itemId: String, value: int) -> Dictionary:
	if data == null or value <= 0:
		return {"ok": false, "error": "invalidReward"}
	match rewardType:
		"gold":
			return await data.AddCurrencyAsync("gold", value, data.NextRequestId("interactReward"))
		"item":
			if itemId.is_empty():
				return {"ok": false, "error": "missingItem"}
			return await data.AddItemAsync(itemId, value, -1, data.NextRequestId("interactReward"))
		"talentPoint", "manualPoint", "spirit":
			return await data.AddCurrencyAsync(rewardType, value, data.NextRequestId("interactReward"))
	return {"ok": false, "error": "unknownRewardType"}


# 从物件仓库移除指定物件, 返回是否移除成功
func RemoveObjectImpl(obj: Dictionary) -> bool:
	if store == null:
		return false
	# 物件在仓库里的锚点格, 负坐标表示不存在
	var _cell: Vector2i = store.CellOf(obj)
	if _cell.x < 0:
		return false
	return not store.RemoveAt(_cell).is_empty()


# 判断物件是否仍存在于仓库原格
func StillExists(obj: Dictionary) -> bool:
	if store == null:
		return false
	# 物件在仓库里的锚点格, 负坐标表示不存在
	var _cell: Vector2i = store.CellOf(obj)
	if _cell.x < 0:
		return false
	# 仓库该格当前的物件记录
	var _current: Dictionary = store.At(_cell)
	return not _current.is_empty() and IdOf(_current) == IdOf(obj)


# 取物件的稳定编号, 优先用自带 id, 没有时按类型和坐标拼出
func IdOf(obj: Dictionary) -> String:
	# 物件自带的编号字段
	var _id := str(obj.get("id", ""))
	if not _id.is_empty():
		return _id
	return "%s_%d_%d" % [str(obj.get("type", "")), int(obj.get("x", -1)), int(obj.get("y", -1))]


# 取道具显示名, 查不到时退回道具编号
func ItemName(id: String) -> String:
	if data != null:
		# 从数据管理器查道具定义
		var _item: Dictionary = data.Item(id)
		if not _item.is_empty():
			return str(_item.get("name", id))
	return id


# 把战利品列表拼成一行文本, 列表为空时返回空
func LootTextImpl(got: Array) -> String:
	if got.is_empty():
		return "空"
	# 每件战利品拼接出的文案片段
	var _parts: Array = []
	# 遍历战利品列表, 只处理字典项
	for _raw in got:
		if not (_raw is Dictionary):
			continue
		# 战利品道具编号
		var _id := str(_raw.get("id", ""))
		# 战利品数量, 默认 1
		var _qty := int(_raw.get("qty", 1))
		_parts.append("%s ×%d" % [ItemName(_id), _qty])
	return " / ".join(_parts)


# 广播范围事件, 把物件编号, 类型, 变体, 名字和所在格发给事件总线
func DispatchRange(topic: StringName, obj: Dictionary) -> void:
	if events == null:
		return
	# 组装物件摘要并广播到事件总线, 仓库为空时格坐标用负坐标
	events.Dispatch(topic, {
		"id": IdOf(obj),
		"type": str(obj.get("type", "")),
		"variant": str(obj.get("variant", "")),
		"name": str(obj.get("name", "物件")),
		"cell": store.CellOf(obj) if store != null else Vector2i(-1, -1),
	})


# 清空点击后挂起的交互待办
func ClearPendingImpl() -> void:
	pendingId = ""
	pendingObj = {}


# 直走或拖动抢回移动权时清掉未完成的走过去再交互待办, 避免以后误触发
func ClearPending() -> void:
	ClearPendingImpl()
