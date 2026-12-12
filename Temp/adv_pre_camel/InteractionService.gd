extends RefCounted

# 大世界场景交互件,建筑进入,矿洞采集,树采集,地上金币拾取,宝箱打开 .

# 常量: 冒险模型定义 .
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
# 常量: interact形状表 .
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
# 常量: interactionprovider .
const INTERACTION_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/InteractionProvider.gd")
# 常量: callableprovider .
const CALLABLE_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/CallableProvider.gd")
# 常量: interactiongateway .
const INTERACTION_GATEWAY := preload("res://Assets/Scripts/Adventure/interactions/InteractionGateway.gd")
# 常量: 挖掘provider .
const DIG_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/DigProvider.gd")
# 常量: gatherprovider .
const GATHER_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/GatherProvider.gd")
# 常量: chestprovider .
const CHEST_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/ChestProvider.gd")
# 常量: enterprovider .
const ENTER_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/EnterProvider.gd")
# 常量: NPCtalkprovider .
const NPC_TALK_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/NpcTalkProvider.gd")
# 常量: 森林树provider .
const FOREST_TREE_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/ForestTreeProvider.gd")
# 常量: gathernode仓库 .
const GATHER_NODE_STORE := preload("res://Assets/Scripts/Adventure/GatherNodeStore.gd")

# NPC 表,物件上只存 variant 引用，名字/立绘/对话 id 都回表里读（生成器同一份文件） .
const NPCS_PATH := "res://Assets/Config/data/npcs.json"
# 临时测试,AI / 任务编辑器还没接进来，先按 NPC id 写死这两个字段 .
const TEST_TALK_BINDINGS := {
	"npcXingjiao": {"ai": "城镇日常_bt", "quest": "4"},
	"npcDaoren": {"ai": "城镇日常_bt"},
}

# 没配交互点的老物件,物件占地格到主角格的切比雪夫距离 <= 这个值 .
const INTERACT_RANGE := 1
# NPC 是人在走动，贴图也比一格大 .
const NPC_INTERACT_RANGE := 3
# 森林树（景物层）没有物件记录,这格有树且玩家在 2 格内就能采 .
const FOREST_TREE_RANGE := 2

# 仓库 .
var store = null
# events .
var events = null
# 数据 .
var data = null
# notify .
var notify: Callable
# 格walkable .
var cellWalkable: Callable
# 立绘矩形（世界像素）与格坐标互转,由 world_view 注入 .
var artRect: Callable
# 格中心f .
var cellCenterF: Callable
# 格at .
var cellAt: Callable
# tile .
var tile := Vector2(176.0, 88.0)
# interactables .
var interactables: Dictionary = {}
# 建筑表原始行,地图 interactables 没配场景时，按 variant 回退到数据编辑器行里的 scene_mode/scene_id .
var dataBuildings: Array = []
# NPC 表原始行（懒加载）,首次解析 NPC 绑定时才读文件 .
var npcs: Array = []
# 手动交互设定,有交互点的物件，范围/触发只认那个点 .
var shapes: Dictionary = {}
# 森林树（景物层）没有物件记录，由 world 注入两个回调,, 这格有没有树 / 采掉这格的树 .
var forestTreeHas: Callable
# 森林树移除 .
var forestTreeRemove: Callable
# 物件 id -> {anchor, trigger, outer_world, inner_world, outer_px, inner_px, obj} .
var pointInfo: Dictionary = {}
# 进入触发,上一拍在内圈里的物件 id（只在新进入时结算一次） .
var enterInside: Dictionary = {}
# 物件 id -> 立绘世界矩形 .
var artCache: Dictionary = {}
# 范围覆盖索引一次要扫主角周围多少格（按当前最大像素圈换算，rebuild_cover 时更新） .
var coverReach := 2

# type -> Callable(obj, hero_cell) -> bool .
var handlers: Dictionary = {}
# prop variant -> Callable(obj, hero_cell) -> bool, 交互提供者（按注册顺序认领目标） .
var providers: Array = []
# 交互网关,单机 local 同步 .
var gateway = null
# 挖地要问地形,world 注入 cell -> terrain int .
var cellTerrain: Callable
# 采集/挖掘读条 UI,world 注入 (duration,title,on_done,on_cancel) .
var timedStart: Callable
# timed激活 .
var timedActive := false
# gathernodes .
var gatherNodes = null
# rng .
var rng := RandomNumberGenerator.new()

# 格 -> 物件（外圈 + 占地）,只回答角色站到附近能不能发现它，不参与鼠标命中 .
var rangeCover: Dictionary = {}
# 格 -> 物件（内圈 + 没有交互点的老物件占地）,鼠标点击命中只认这张表 .
var clickCover: Dictionary = {}
# 物件 id -> 它占的全部格 .
var cellsById: Dictionary = {}

# 英雄格 .
var heroCell := Vector2i(-1, -1)
# in范围 .
var inRange: Dictionary = {}
# 待处理编号 .
var pendingId := ""
# 待处理obj .
var pendingObj: Dictionary = {}
# 建筑交互触发方式,true = 门直接触发（走到门格就开） .
var doorAuto := false


# 设置面板切了触发方式后由世界转发 .
func SetDoorAutoTrigger(enabled: bool) -> void:
	doorAuto = enabled


# 装配 .
func Setup(store, events, data, notify: Callable, cellWalkable: Callable,
		interactables: Dictionary = {}, shapes: Dictionary = {}, dataBuildings: Array = [],
		artRect: Callable = Callable(), cellCenter: Callable = Callable(),
		cellAt: Callable = Callable(), tile: Vector2 = Vector2(176.0, 88.0)) -> void:
	self.store = store
	self.events = events
	self.data = data
	self.notify = notify
	self.CellWalkable = cellWalkable
	self.interactables = interactables
	self.shapes = shapes
	self.DataBuildings = dataBuildings
	self.ArtRect = artRect
	cellCenterF = cellCenter
	self.CellAt = cellAt
	self.tile = tile
	gateway = INTERACTION_GATEWAY.new()
	gateway.Setup(Callable(self, "ResolveRequest"))
	gatherNodes = GATHER_NODE_STORE.new()
	gatherNodes.LoadAll()
	rng.randomize()
	RegisterHandlers()


# gathernode仓库 .
func GatherNodeStore():
	return gatherNodes


# 采集几率池（草药/伐木）,整张表的产出逐条按各自几率判定（WOW 式采集） .
func GatherPool(kind: String) -> Array:
	if gatherNodes == null:
		return []
	var _resolver := Callable()
	if DataMgr.IsLive() and DataMgr.Instance.has_method("TaskLootChance"):
		_resolver = Callable(DataMgr.Instance, "TaskLootChance")
	return gatherNodes.PoolRewards(kind, rng, _resolver)


# 设置地形provider .
func SetTerrainProvider(provider: Callable) -> void:
	cellTerrain = provider


# 森林树提供者,world 注入这格有没有树 / 采掉这格的树，景物层的树才进入范围/点击 .
func SetForestTreeProvider(hasTree: Callable, removeTree: Callable) -> void:
	forestTreeHas = hasTree
	forestTreeRemove = removeTree


# 读条 UI 注入,没有 UI 时 begin_timed 会直接执行 action，行为退回同步 .
func SetTimedUI(start: Callable) -> void:
	timedStart = start


# 采集/挖掘读条,action 返回结果文案（String）或 {success,text} .
func BeginTimed(duration: float, title: String, action: Callable,
		cancelAction: Callable = Callable()) -> bool:
	if timedActive:
		notify.call("正在%s，别急。" % title.trim_suffix("中"))
		return true
	if not timedStart.is_valid():
		action.call()
		return true
	timedActive = true
	timedStart.call(duration, title,
		func() -> Variant:
			timedActive = false
			return action.call(),
		func() -> void:
			timedActive = false
			if cancelAction.is_valid():
				cancelAction.call())
	return true


# 设置network模式 .
func SetNetworkMode(enabled: bool) -> void:
	gateway.SetMode(INTERACTION_GATEWAY.MODE_QUEUED if enabled else INTERACTION_GATEWAY.MODE_LOCAL)


# pollinteractions .
func PollInteractions() -> int:
	return gateway.Poll() if gateway != null else 0


# 注册哪些 provider 是交互件唯一知道的业务清单 .
func RegisterHandlers() -> void:
	providers = [
		NPC_TALK_PROVIDER.new(),
		FOREST_TREE_PROVIDER.new(),
		GATHER_PROVIDER.new(),
		CHEST_PROVIDER.new(),
		ENTER_PROVIDER.new(),
		DIG_PROVIDER.new(),
	]


# 热换注册缝,运行中可清空/重注册 provider（数据热更先走这里 .
func ClearProviders() -> void:
	providers.clear()


# registerprovider .
func RegisterProvider(provider) -> void:
	if provider != null and provider.has_method("Matches") and provider.has_method("Interact"):
		providers.append(provider)


# 对外一句调用,给物件记录和主角当前格，返回成了还是没成 .
func Interact(obj: Dictionary, heroCell: Vector2i, source := "key") -> bool:
	if gateway == null:
		return false
	var _request := {
		"kind": "object",
		"object": obj,
		"object_id": IdOf(obj),
		"actorCell": heroCell,
		"TargetCell": store.CellOf(obj) if store != null else Vector2i(-1, -1),
		"source": source,
	}
	var _out: Dictionary = gateway.Submit(_request)
	return bool(_out.get("ok", false))


# 空地交互,目标格由 world 传（面朝/相邻），没有物件时走地面 provider（挖掘） .
func InteractGround(groundCell: Vector2i, heroCell: Vector2i, source := "key") -> bool:
	if gateway == null or groundCell.x < 0:
		return false
	if maxi(absi(groundCell.x - heroCell.x), absi(groundCell.y - heroCell.y)) > 1:
		return false
	var _request := {
		"kind": "ground",
		"object": {},
		"object_id": "",
		"actorCell": heroCell,
		"TargetCell": groundCell,
		"source": source,
	}
	var _out: Dictionary = gateway.Submit(_request)
	return bool(_out.get("ok", false))


# 网关解析,单机同步/排队都从这里进 .
func ResolveRequest(request: Dictionary) -> Dictionary:
	var _requestId := int(request.get("requestId", 0))
	var _kind := str(request.get("kind", "object"))
	var _heroCell: Vector2i = request.get("actorCell", Vector2i(-1, -1))
	var _provider = null
	if _kind == "ground":
		_provider = ProviderForGround(request.get("TargetCell", Vector2i(-1, -1)))
	else:
		var _obj: Dictionary = request.get("object", {})
		_provider = ProviderFor(_obj)
		if _provider == null and not str(_obj.get("id", "")).is_empty():
			_obj = ObjectById(str(_obj.get("id", "")))
			_provider = ProviderFor(_obj)
		if _provider == null:
			print("INTERACTION_MISSING object_id=%s cell=%s" % [
				str(request.get("object_id", "")), str(request.get("TargetCell", Vector2i(-1, -1)))])
			return {"ok": false, "requestId": _requestId, "error": "noProvider"}
		var _objNow: Dictionary = request.get("object", {})
		# 白圈（交互圈）只管“...”图标；鼠标点击/走位结算只看黄圈（交互点内圈/门上的圈），
		# 或站到了门前落点。E 键是「可交互」动作：外圈内就认（用户 11-14 定案：
		# 可交互半径 = 进圈可以交互），否则站在圈里按 E 会被这条闸拦死。
		var _source := str(request.get("source", "key"))
		if pointInfo.has(str(request.get("object_id", ""))):
			if _source == "key":
				if not InRangeOf(_objNow, _heroCell):
					return {"ok": false, "requestId": _requestId, "error": "outOfRange"}
			elif not InTriggerZone(_objNow, _heroCell):
				return {"ok": false, "requestId": _requestId, "error": "outOfRange"}
		elif not InRangeOf(_objNow, _heroCell):
			return {"ok": false, "requestId": _requestId, "error": "outOfRange"}
		return {"ok": bool(_provider.Interact(self, _objNow, _heroCell)), "requestId": _requestId}
	if _provider == null:
		print("INTERACTION_MISSING ground=%s" % str(request.get("TargetCell", Vector2i(-1, -1))))
		return {"ok": false, "requestId": _requestId, "error": "noGroundProvider"}
	var _targetCell: Vector2i = request.get("TargetCell", Vector2i(-1, -1))
	if maxi(absi(_targetCell.x - _heroCell.x), absi(_targetCell.y - _heroCell.y)) > 1:
		return {"ok": false, "requestId": _requestId, "error": "groundOutOfRange"}
	return {"ok": bool(_provider.InteractGround(self, _targetCell, _heroCell)),
		"requestId": _requestId}


# provider用于地面 .
func ProviderForGround(cell: Vector2i):
	for _raw in providers:
		var _provider = _raw
		if _provider != null and _provider.has_method("MatchesGround") \
				and bool(_provider.MatchesGround(cell, self)):
			return _provider
	return null


# 物件按编号 .
func ObjectById(id: String) -> Dictionary:
	if id.is_empty() or store == null:
		return {}
	for _raw in store.All():
		if _raw is Dictionary and IdOf(_raw) == id:
			return _raw
	return {}


# 世界输入入口,点一格先问这里 .
func HandleCellClick(cell: Vector2i, heroCell: Vector2i, allowWalk := true) -> Dictionary:
	var _obj := ObjectAt(cell)
	if _obj.is_empty():
		ClearPendingImpl()
		return {"handled": false, "WalkTo": cell}
	var _info: Variant = pointInfo.get(IdOf(_obj), null)
	# 进入触发：点击只负责走到内圈（触发区），踩进去自动结算，不挂待办。
	if _info is Dictionary \
			and str(_info.get("trigger", INTERACT_SHAPES.TRIGGER_DEFAULT)) == "enter":
		ClearPendingImpl()
		# 进入触发只认交互点内圈：直接走到点所在格，不做落地投影（不然可能停在圈外）。
		return {"handled": false, "WalkTo": NearestWalkable(_obj, heroCell, true)}
	if InTriggerZone(_obj, heroCell):
		ClearPendingImpl()
		return {"handled": Interact(_obj, heroCell, "click"), "WalkTo": cell}
	if allowWalk:
		# 确定触发：带门的建筑点击只当走位指令——走到门口不自动开门，
		# 要玩家站在门口再点一下或按 E 才算确认（用户 11-14 复报：选了确定触发还是自动开）。
		# 门直接触发：挂待办，走到门格由接触触发结算。
		var _doorObj: bool = _info is Dictionary and _info.get("DoorCell") is Vector2i
		if _doorObj and not doorAuto:
			ClearPendingImpl()
		else:
			pendingId = IdOf(_obj)
			pendingObj = _obj
	else:
		ClearPendingImpl()
	# 点击够不着：走到“真正的交互点”（内圈/黄圈）再结算，不是走到外圈边缘。
	return {"handled": false, "WalkTo": NearestWalkable(_obj, heroCell, true)}


# 某格上鼠标能点到的物件,只查点击命中表（内圈 / 老物件占地） .
func ObjectAt(cell: Vector2i) -> Dictionary:
	var _list: Variant = clickCover.get(cell, [])
	if _list is Array:
		for _raw in _list:
			if _raw is Dictionary and HandlesObject(_raw):
				return _raw
	# 森林树的树冠画在树干上方：点树冠时按“树干在点击格下方”回找 0~2 格。
	if forestTreeHas.is_valid():
		for _k in range(0, 3):
			var _trunk := cell + Vector2i(_k, _k)
			if store != null and store.Has(_trunk):
				continue
			if bool(forestTreeHas.call(_trunk)):
				return ForestTreeObj(_trunk)
	return {}


# 主角换格,重算范围内物件，进/出各发一条消息 .
func UpdateHeroCell(cell: Vector2i, checkPending: bool) -> void:
	heroCell = cell
	var _now := CollectInRange(cell)
	for _rawId in inRange.keys():
		var _id := str(_rawId)
		if not _now.has(_id):
			DispatchRange(Topics.INTERACT_RANGE_EXITED, inRange[_id])
	for _rawId in _now.keys():
		var _id := str(_rawId)
		if not inRange.has(_id):
			DispatchRange(Topics.INTERACT_RANGE_ENTERED, _now[_id])
	inRange = _now
	UpdateEnterTriggers(cell)
	if checkPending and not pendingId.is_empty():
		# 确定触发（_door_auto=false）下，带门的建筑点击只算走位指令：到达门格不自动结算，
		# 要玩家再点一下（站在门格上点）或按 E 才算确认；
		# 门直接触发（_door_auto=true）由上面的接触触发结算，这里同样不重复。
		var _pendingInfo: Variant = pointInfo.get(pendingId, null)
		var _pendingDoor: bool = _pendingInfo is Dictionary \
			and (_pendingInfo as Dictionary).get("DoorCell") is Vector2i
		if _pendingDoor:
			ClearPendingImpl()
		elif InTriggerZone(pendingObj, cell) \
			or (not pointInfo.has(pendingId) and inRange.has(pendingId)):
			# 走到位的结算只认触发区（黄圈/门前替身格）；白圈只管图标，不算数。
			# 没配交互点的（NPC/宝箱）维持原有到达可达判定。
			Interact(pendingObj, cell, "click")
			ClearPendingImpl()
		elif not StillExists(pendingObj):
			ClearPendingImpl()


# 物件增删/占地变化后重铺覆盖索引，并把已经不在范围内的物件退出 .
func Refresh() -> void:
	RebuildCover()
	if heroCell.x >= 0:
		UpdateHeroCell(heroCell, false)


# NPC 挪格,不重建整张覆盖表，只把这件的格表平移到新锚点，再重算一次范围 .
func MoveObject(obj: Dictionary, oldCell: Vector2i, newCell: Vector2i) -> void:
	var _id := IdOf(obj)
	var _oldCells: Array = cellsById.get(_id, [])
	# 不是可交互物（怪/普通道具/树）的挪格：交互表里根本没它，直接忽略。
	# 以前这里会 refresh() 整张表——怪每走一格就全量重建一次，单步实测 100ms+。
	if not pointInfo.has(_id) and _oldCells.is_empty():
		return
	if pointInfo.has(_id) or _oldCells.is_empty():
		Refresh()
		return
	var _delta := newCell - oldCell
	for _raw in _oldCells:
		var _cell: Vector2i = _raw
		CoverRemove(rangeCover, _cell, _id)
		CoverRemove(clickCover, _cell, _id)
	var _newCells: Array = []
	for _raw in _oldCells:
		var _shifted: Vector2i = (_raw as Vector2i) + _delta
		_newCells.append(_shifted)
		CoverAdd(rangeCover, _shifted, obj)
		CoverAdd(clickCover, _shifted, obj)
	cellsById[_id] = _newCells
	UpdateHeroCell(heroCell, false)


# cover移除 .
func CoverRemove(cover: Dictionary, cell: Vector2i, id: String) -> void:
	var _list: Variant = cover.get(cell, null)
	if not (_list is Array):
		return
	var _kept: Array = []
	for _raw in _list:
		if _raw is Dictionary and IdOf(_raw) == id:
			continue
		_kept.append(_raw)
	if _kept.is_empty():
		cover.erase(cell)
	else:
		cover[cell] = _kept


# 当前范围内的全部可交互物件（id -> obj 活引用） .
func InRangeObjects() -> Dictionary:
	return inRange


# 森林树虚拟目标,景物层的树没有仓库记录，靠格坐标当一个物件喂给 provider/气泡/点击 .
func ForestTreeObj(cell: Vector2i) -> Dictionary:
	return {
		"id": ForestTreeId(cell),
		"type": "forestTree",
		"x": cell.x,
		"y": cell.y,
		"name": "树",
	}


# 森林树编号 .
func ForestTreeId(cell: Vector2i) -> String:
	return "ftree_%d_%d" % [cell.x, cell.y]


# 采掉一格森林树,立绘移除,从范围表摘掉并补发离开事件（气泡当帧收掉） .
func RemoveForestTree(cell: Vector2i) -> bool:
	if not forestTreeRemove.is_valid() or not bool(forestTreeRemove.call(cell)):
		return false
	var _id := ForestTreeId(cell)
	if inRange.has(_id):
		var _obj: Dictionary = inRange[_id]
		inRange.erase(_id)
		DispatchRange(Topics.INTERACT_RANGE_EXITED, _obj)
	return true


# 物件稳定 id,头顶气泡的 key 与交互/仓库共用同一套 .
func ObjectId(obj: Dictionary) -> String:
	return IdOf(obj)


# 物件立绘的世界矩形 .
func ArtRectOf(obj: Dictionary) -> Rect2:
	return ArtOf(obj)


# 当前范围里第一个可交互物件的显示名 .
func CurrentTargetName() -> String:
	var _fallback := ""
	for _raw in inRange.values():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _info: Variant = pointInfo.get(IdOf(_obj), null)
		var _trigger := "key" if not (_info is Dictionary) \
			else str(_info.get("trigger", INTERACT_SHAPES.TRIGGER_DEFAULT))
		var _name := str(_obj.get("name", ""))
		if _trigger == "key":
			return _name
		if _fallback.is_empty():
			_fallback = _name
	return _fallback


# 重建cover .
func RebuildCover() -> void:
	rangeCover.clear()
	clickCover.clear()
	cellsById.clear()
	pointInfo.clear()
	coverReach = 2
	if store == null:
		return
	for _raw in store.All():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if not HandlesObject(_obj):
			continue
		var _anchor: Vector2i = store.CellOf(_obj)
		if _anchor.x < 0:
			continue
		var _cells: Array = [_anchor]
		for _rawOff in store.FootprintAt(_anchor):
			if _rawOff is Vector2i:
				var _off: Vector2i = _rawOff
				if _off != Vector2i.ZERO:
					_cells.append(_anchor + _off)
		cellsById[IdOf(_obj)] = _cells
		for _rawCell in _cells:
			CoverAdd(rangeCover, _rawCell, _obj)
		# 交互点：外圈只登记“站到圈边能发现它”；鼠标点击只认内圈。
		var _shape := INTERACT_SHAPES.ShapeOf(shapes, INTERACT_SHAPES.KeyOf(_obj))
		var _outerPoint: Variant = INTERACT_SHAPES.PointOf(_shape)
		var _innerPoint: Variant = INTERACT_SHAPES.ClickPointOf(_shape)
		var _outerUv: Variant = INTERACT_SHAPES.PointUvOf(_shape)
		var _innerUv: Variant = INTERACT_SHAPES.ClickUvOf(_shape)
		# 点击命中：建筑/矿洞/树自己的占地格始终可点；
		# 有交互点的再登记交互点格和内圈。以前有交互点时只登记内圈，
		# 点你设的可交互点/建筑本体反而 miss（用户 11-05 复报）。
		for _rawCell in _cells:
			CoverAdd(clickCover, _rawCell, _obj)
		if _outerPoint is Vector2 or _outerUv is Vector2:
			var _art := ArtOf(_obj)
			var _outerWorld := ResolvePoint(_art, _anchor, _outerUv, _outerPoint)
			var _innerWorld := ResolvePoint(_art, _anchor, _innerUv, _innerPoint)
			var _outerUnits := INTERACT_SHAPES.InteractRangeOf(_shape)
			var _innerUnits := INTERACT_SHAPES.ClickRangeOf(_shape)
			var _info := {
				"anchor": _anchor,
				"outerWorld": _outerWorld,
				"innerWorld": _innerWorld,
				# 编辑器画的「门」= 寻路落点。门格本身可走（画在红格缺口/门洞里）就直接用它；
				# 画在门板等抬高位置时用落地投影（door_world）再取最近可走格。
				"DoorCell": DoorCell(_anchor, INTERACT_SHAPES.DoorOf(_shape)),
				"DoorWorld": DoorWorld(_anchor, INTERACT_SHAPES.DoorOf(_shape), _art),
				# 落地投影：交互点画在抬高的立绘上（门口/正面），格空间里会落到物件身后。
				# 进入触发的判定圈和走位都用它，站到“门前地上”才算进门。
				"innerGround": GroundPoint(_innerWorld, _art),
				"outerGround": GroundPoint(_outerWorld, _art),
				"trigger": INTERACT_SHAPES.TriggerOf(_shape),
				"outer": _outerUnits,
				"inner": _innerUnits,
				"outerPx": Px(_outerUnits),
				"innerPx": Px(_innerUnits),
				"obj": _obj,
			}
			pointInfo[IdOf(_obj)] = _info
			for _rawCell in CircleCellsWorld(_info["outerGround"], float(_info["outerPx"])):
				CoverAdd(rangeCover, _rawCell, _obj)
			for _rawCell in CircleCellsWorld(_info["innerGround"], float(_info["innerPx"])):
				CoverAdd(clickCover, _rawCell, _obj)
			# 「可交互点」本身所在格始终可点（不管内外圈半径怎么设）。
			var _outerCell := WorldCell(_outerWorld)
			if _outerCell.x >= 0:
				CoverAdd(clickCover, _outerCell, _obj)
			# 「门」格始终可点、可发现：站在门口点门/门格就能进。
			var _doorV: Variant = INTERACT_SHAPES.DoorOf(_shape)
			if _doorV is Vector2:
				var _doorCell := WorldCell(CellWorld(Vector2(_anchor) + (_doorV as Vector2)))
				if _doorCell.x >= 0:
					CoverAdd(clickCover, _doorCell, _obj)
					CoverAdd(rangeCover, _doorCell, _obj)
			var _reach := int(ceil(float(_info["outerPx"]) / tile.x
				+ float(_info["outerPx"]) / tile.y)) + 1
			coverReach = maxi(coverReach, _reach)


# cover添加 .
func CoverAdd(cover: Dictionary, cell: Vector2i, obj: Dictionary) -> void:
	if not cover.has(cell):
		cover[cell] = []
	var _list: Array = cover[cell]
	var _id := IdOf(obj)
	for _raw in _list:
		if _raw is Dictionary and IdOf(_raw) == _id:
			return
	_list.append(obj)


# collectin范围 .
func CollectInRange(cell: Vector2i) -> Dictionary:
	var _result: Dictionary = {}
	if cell.x < 0:
		return _result
	var _scan := maxi(coverReach, NPC_INTERACT_RANGE)
	for _dy in range(-_scan, _scan + 1):
		for _dx in range(-_scan, _scan + 1):
			var _list: Variant = rangeCover.get(cell + Vector2i(_dx, _dy), [])
			if not (_list is Array):
				continue
			for _raw in _list:
				if not (_raw is Dictionary):
					continue
				var _obj: Dictionary = _raw
				if InRangeOf(_obj, cell):
					_result[IdOf(_obj)] = _obj
	# 森林树是景物层画的，不在仓库/覆盖表里：按树格现扫周围几格，虚拟成可交互目标。
	# 出界格由 has_tree 回调自己判断（地形不在表里就当没树）。
	if forestTreeHas.is_valid():
		for _dy in range(-FOREST_TREE_RANGE, FOREST_TREE_RANGE + 1):
			for _dx in range(-FOREST_TREE_RANGE, FOREST_TREE_RANGE + 1):
				var _treeCell := cell + Vector2i(_dx, _dy)
				if store != null and store.Has(_treeCell):
					continue
				if bool(forestTreeHas.call(_treeCell)):
					var _obj := ForestTreeObj(_treeCell)
					_result[str(_obj["id"])] = _obj
	return _result


# handles物件 .
func HandlesObject(obj: Dictionary) -> bool:
	return ProviderFor(obj) != null


# provider用于 .
func ProviderFor(obj: Dictionary):
	for _raw in providers:
		var _provider = _raw
		if _provider != null and _provider.has_method("Matches") and bool(_provider.Matches(obj)):
			return _provider
	return null


# 门格能不能当站立点,必须在立绘落地线及以下（门前地面） .
func DoorCellOnGround(obj: Dictionary, cell: Vector2i) -> bool:
	var _art := ArtOf(obj)
	if _art.size.y <= 0.0:
		return true
	return CellWorld(cell).y >= _art.position.y + _art.size.y - tile.y * 0.5


# 黄圈（门上的圈）圆心,门格可走（画在门洞/缺口里）就用门格中心 .
func DoorCircleCenter(info: Dictionary) -> Vector2:
	var _doorRaw: Variant = info.get("DoorCell", null)
	if _doorRaw is Vector2i:
		var _doorCell: Vector2i = _doorRaw
		var _circleObj: Variant = info.get("obj", null)
		if Walkable(_doorCell) and _circleObj is Dictionary:
			if DoorCellOnGround(_circleObj, _doorCell):
				return CellWorld(_doorCell)
	return AsVec2(info.get("DoorWorld", info.get("innerGround", Vector2.ZERO)))


# 真正触发判定（黄圈=触发区）,进圈，或站在门前替身格（黄圈被堵死时唯一可达落点） .
func InTriggerZone(obj: Dictionary, heroCell: Vector2i) -> bool:
	if InTouchRange(obj, heroCell) or EnterInRange(obj, heroCell):
		return true
	if heroCell.x < 0 or not pointInfo.has(IdOf(obj)):
		return false
	var _info: Dictionary = pointInfo[IdOf(obj)]
	if str(_info.get("trigger", INTERACT_SHAPES.TRIGGER_DEFAULT)) != "mouse":
		return false
	return NearestWalkable(obj, heroCell, true) == heroCell


# 点击够得着的距离,有交互点的用内圈（click_range），森林树 1 格，无点物件贴 1 格 .
func InTouchRange(obj: Dictionary, heroCell: Vector2i) -> bool:
	if heroCell.x < 0:
		return false
	if str(obj.get("type", "")) == "forestTree":
		var _treeCell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
		return maxi(absi(_treeCell.x - heroCell.x), absi(_treeCell.y - heroCell.y)) <= 1
	var _info: Variant = pointInfo.get(IdOf(obj), null)
	if _info is Dictionary:
		if str(_info.get("trigger", INTERACT_SHAPES.TRIGGER_DEFAULT)) == "enter":
			return false
		# 画了「门」的建筑：门是点击触发点（也是寻路落点）——站在门格上点击立即结算；
		# 从远处点击时走位到门格再结算（一条连续指令）。不用 click_range 大圈提前触发。
		var _doorRaw: Variant = _info.get("DoorCell", null)
		if _doorRaw is Vector2i:
			return NearestWalkable(obj, heroCell, true) == heroCell
		return HeroWorld(heroCell).distance_to(_info["innerGround"]) \
			<= float(_info["innerPx"]) + 0.5
	var _cells: Array = cellsById.get(IdOf(obj), [])
	for _raw in _cells:
		var _cell: Vector2i = _raw
		if maxi(absi(_cell.x - heroCell.x), absi(_cell.y - heroCell.y)) <= 1:
			return true
	return false


# in范围的 .
func InRangeOf(obj: Dictionary, heroCell: Vector2i) -> bool:
	if heroCell.x < 0:
		return false
	if str(obj.get("type", "")) == "forestTree":
		var _treeCell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
		return maxi(absi(_treeCell.x - heroCell.x), absi(_treeCell.y - heroCell.y)) \
			<= FOREST_TREE_RANGE
	var _id := IdOf(obj)
	var _info: Variant = pointInfo.get(_id, null)
	if _info is Dictionary:
		# 进入触发不走"可交互"判定：它只看内圈，由 update_hero_cell 结算。
		if str(_info.get("trigger", INTERACT_SHAPES.TRIGGER_DEFAULT)) == "enter":
			return false
		# 白圈=交互圈：圆心在交互点，进圈只显示“...”图标，与触发无关。
		return HeroWorld(heroCell).distance_to(_info["outerGround"]) \
			<= float(_info["outerPx"]) + 0.5
	var _cells: Array = cellsById.get(_id, [])
	if _cells.is_empty():
		return false
	var _reach := NPC_INTERACT_RANGE if str(obj.get("type", "")) == "npc" else INTERACT_RANGE
	for _raw in _cells:
		var _cell: Vector2i = _raw
		if maxi(absi(_cell.x - heroCell.x), absi(_cell.y - heroCell.y)) <= _reach:
			return true
	return false


# enterin范围 .
func EnterInRange(obj: Dictionary, heroCell: Vector2i) -> bool:
	var _info: Variant = pointInfo.get(IdOf(obj), null)
	if not (_info is Dictionary):
		return false
	if str(_info.get("trigger", "")) != "enter":
		return false
	# 画了门：黄圈圆心在门上，进入黄圈（触发区）才算数。
	var _doorRaw: Variant = _info.get("DoorCell", null)
	if _doorRaw is Vector2i:
		return HeroWorld(heroCell).distance_to(DoorCircleCenter(_info)) \
			<= float(_info["innerPx"]) + 0.5
	return HeroWorld(heroCell).distance_to(_info["innerGround"]) \
		<= float(_info["innerPx"]) + 0.5


# 进入触发（只限 trigger=enter 的物件）,只在新踏进内圈的那一拍结算一次 .
func UpdateEnterTriggers(heroCell: Vector2i) -> void:
	if heroCell.x < 0:
		enterInside.clear()
		return
	var _heroWorld := HeroWorld(heroCell)
	var _now: Dictionary = {}
	for _rawId in pointInfo.keys():
		var _id := str(_rawId)
		var _info: Dictionary = pointInfo[_id]
		var _doorRaw: Variant = _info.get("DoorCell", null)
		if _doorRaw is Vector2i and doorAuto:
			var _doorObj: Variant = _info.get("obj", null)
			if _doorObj is Dictionary \
					and NearestWalkable(_doorObj, heroCell, true) == heroCell:
				_now[_id] = true
			continue
		if str(_info.get("trigger", "")) != "enter":
			continue
		if _doorRaw is Vector2i:
			var _doorCell: Vector2i = _doorRaw
			if _heroWorld.distance_to(DoorCircleCenter(_info)) <= float(_info["innerPx"]) + 0.5:
				_now[_id] = true
			continue
		if _heroWorld.distance_to(_info["innerGround"]) <= float(_info["innerPx"]) + 0.5:
			_now[_id] = true
	for _rawId in _now.keys():
		var _id := str(_rawId)
		if enterInside.has(_id):
			continue
		var _info: Dictionary = pointInfo.get(_id, {})
		var _obj: Variant = _info.get("obj", null)
		if _obj is Dictionary:
			# 门直接触发可能正好是点击走位的终点：先清挂起，避免同一拍再触发一次。
			if _id == pendingId:
				ClearPendingImpl()
			Interact(_obj, heroCell, "contact")
	enterInside = _now


# 格心世界坐标（主角站位/覆盖索引都用同一套等距投影） .
func HeroWorld(heroCell: Vector2i) -> Vector2:
	return CellWorld(heroCell)


# 格世界 .
func CellWorld(cell: Variant) -> Vector2:
	if cellCenterF.is_valid():
		var _out: Variant = cellCenterF.call(AsVec2(cell))
		if _out is Vector2:
			var _vec: Vector2 = _out
			return _vec
	return AsVec2(cell)


# 世界像素 -> 格（出界返回 (-1,-1)） .
func WorldCell(world: Vector2) -> Vector2i:
	if cellAt.is_valid():
		var _out: Variant = cellAt.call(world)
		if _out is Vector2i:
			var _cell: Vector2i = _out
			return _cell
	return Vector2i(-1, -1)


# 数据里的半径单位仍是格（默认 3/2），但口径改成立绘像素圆,, 1 格 = TILE.y/2 像素，和编辑器画布画出来的圆完全一致 .
func Px(rangeUnits: float) -> float:
	return maxf(0.0, rangeUnits) * tile.y * 0.5


# 物件立绘的世界矩形（由 ObjectStreamLayer 按实际显示尺寸算） .
func ArtOf(obj: Dictionary) -> Rect2:
	var _id := IdOf(obj)
	var _cached: Variant = artCache.get(_id, null)
	if _cached is Rect2:
		var _cachedRect: Rect2 = _cached
		if _cachedRect.size.x > 0.0 and _cachedRect.size.y > 0.0:
			return _cachedRect
	if not artRect.is_valid():
		return Rect2()
	var _out: Variant = artRect.call(obj)
	if _out is Rect2:
		var _rect: Rect2 = _out
		if _rect.size.x > 0.0 and _rect.size.y > 0.0:
			artCache[_id] = _rect
			return _rect
	return Rect2()


# 交互点世界坐标,新数据走立绘矩形 + UV，旧数据退回格心，保证升级后不突跳 .
func ResolvePoint(art: Rect2, anchor: Vector2i, uv: Variant, cellPoint: Variant) -> Vector2:
	if uv is Vector2 and art.size.x > 0.0 and art.size.y > 0.0:
		return art.position + (uv as Vector2) * art.size
	if cellPoint is Vector2:
		return CellWorld(Vector2(anchor) + (cellPoint as Vector2))
	return CellWorld(anchor)


# 编辑器画的「门」原始格（不投影）,门洞/红格缺口那格，可直接站 .
func DoorCell(anchor: Vector2i, door: Variant) -> Variant:
	if not (door is Vector2):
		return null
	return Vector2i(roundi((door as Vector2).x), roundi((door as Vector2).y)) + anchor


# 编辑器画的「门」,格子坐标（相对锚点）→ 世界坐标 .
func DoorWorld(anchor: Vector2i, door: Variant, art: Rect2) -> Variant:
	if not (door is Vector2):
		return null
	return GroundPoint(CellWorld(Vector2(anchor) + (door as Vector2)), art)


# 落地投影,交互点画在抬高的立绘正面，垂到立绘底边就是门前地上那一点 .
func GroundPoint(world: Vector2, art: Rect2) -> Vector2:
	if art.size.y <= 0.0:
		return world
	return Vector2(world.x, maxf(world.y, art.position.y + art.size.y))


# 交互点已经变成浮点格坐标，这里统一把 Vector2i / Vector2 都收成 Vector2 .
func AsVec2(value: Variant) -> Vector2:
	if value is Vector2:
		return value as Vector2
	if value is Vector2i:
		return Vector2(value as Vector2i)
	return Vector2.ZERO


# 世界像素圆覆盖到的格,逐格用格心世界坐标算距离 .
func CircleCellsWorld(center: Vector2, radiusPx: float) -> Array:
	var _out: Array = []
	if radiusPx <= 0.0:
		return _out
	var _base := WorldCell(center)
	if _base.x < 0:
		return _out
	var _reach := int(ceil(radiusPx / tile.x + radiusPx / tile.y)) + 1
	var _limit := radiusPx + 0.5
	for _dy in range(-_reach, _reach + 1):
		for _dx in range(-_reach, _reach + 1):
			var _cell := _base + Vector2i(_dx, _dy)
			if CellWorld(_cell).distance_to(center) <= _limit:
				_out.append(_cell)
	return _out


# 按键触发,E 和触屏点击是同一套交互——范围内挑最近的一个目标直接执行 .
func TryInteractKey(heroCell: Vector2i, _groundCell: Vector2i = Vector2i(-1, -1)) -> bool:
	var _best: Dictionary = {}
	var _bestDist := 1e18
	for _raw in inRange.values():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _info: Variant = pointInfo.get(IdOf(_obj), null)
		var _dist := 1e18
		if _info is Dictionary:
			_dist = HeroWorld(heroCell).distance_to(_info["outerGround"])
		else:
			# 没配交互点的（NPC/宝箱/资源点）也按像素比：和有点的一起挑最近，
			# 不能一个按格数一个按像素，两套单位混比建筑永远排最后。
			var _objCell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
			_dist = HeroWorld(heroCell).distance_to(CellWorld(_objCell))
		if _dist < _bestDist:
			_bestDist = _dist
			_best = _obj
	if not _best.is_empty():
		return Interact(_best, heroCell)
	return false


# nearestwalkable .
func NearestWalkable(obj: Dictionary, heroCell: Vector2i, useClickPoint := false) -> Vector2i:
	# 有交互点：走位目标就是“落地点”投到最近的可走格；点本身站不住（门洞/台阶）
	# 就在周围找最近的可走格。点击内圈发起的走位用 inner，按键/进入用 outer。
	# 落地点已经把抬高的交互点垂到门前地上；再只认“落地线及以下”的格子挑落点，
	# 绝不走到物件背后去站（用户 11-13 复报：点佛龛/建筑走到它身后）。
	var _id := IdOf(obj)
	var _info: Variant = pointInfo.get(_id, null)
	if _info is Dictionary:
		# 画了「门」：门格是寻路落点，但它只有在地面门口（门洞/台阶前的空地）时才站得住。
		# 门画在门板上 = 门格在红圈内部，站上去人会被立绘挡住、看着像走进建筑
		# （用户 11-14 复报）。这时退回门前半平面（dx+dy>=1，画面下方）找最近的
		# 门外可走格——客栈落到门槛台阶那格，仍在红圈外。
		var _doorRaw: Variant = _info.get("DoorCell", null)
		var _doorAnchor := Vector2i(-9999, -9999)
		if _doorRaw is Vector2i:
			_doorAnchor = _doorRaw
			if _doorAnchor.x >= 0 and Walkable(_doorAnchor) \
					and DoorCellOnGround(obj, _doorAnchor):
				return _doorAnchor
		var _door: Variant = _info.get("DoorWorld", null)
		if _door is Vector2:
			var _center := _doorAnchor if _doorAnchor.x >= 0 else WorldCell(_door)
			if _center.x >= 0:
				var _doorBest := _center
				var _doorBestD := 1 << 30
				var _doorBestSide := 1 << 30
				var _found := false
				for _dy in range(1, 9):
					for _dx in range(-8, 9):
						if _dx + _dy < 1:
							continue
						var _dc := _center + Vector2i(_dx, _dy)
						if not Walkable(_dc):
							continue
						var _d := maxi(absi(_dx), absi(_dy))
						var _side := absi(_dx)
						if _d < _doorBestD or (_d == _doorBestD and _side < _doorBestSide):
							_doorBestD = _d
							_doorBestSide = _side
							_doorBest = _dc
							_found = true
				if _found:
					return _doorBest
		var _world := AsVec2(_info["innerGround"] if useClickPoint else _info["outerGround"])
		var _art := ArtOf(obj)
		var _groundPoint := _world
		var _target := WorldCell(_groundPoint)
		if _target.x < 0:
			var _rawAnchor: Variant = _info.get("anchor", Vector2i(-1, -1))
			if _rawAnchor is Vector2i:
				var _anchorCell: Vector2i = _rawAnchor
				_target = _anchorCell
				_groundPoint = CellWorld(_anchorCell)
		var _frontLine := -INF
		if _art.size.y > 0.0:
			_frontLine = _art.position.y + _art.size.y - tile.y * 0.5
		# 没有立绘数据时用点所在行当落地线：水平及以下的格子可选，背后的格子绝不选。
		if _frontLine == -INF and _target.x >= 0:
			_frontLine = CellWorld(_target).y
		if Walkable(_target) \
			and (_frontLine == -INF or CellWorld(_target).y >= _frontLine):
			return _target
		# 只在落地线前面找替身，一遍找完就收手：绝不退到物件背后去站
		# （用户 11-13：点佛龛/建筑不走到身后；前面全堵宁可走不到位也不误触发）。
		var _pointBest := _target
		var _pointBestWorld := 1e18
		for _dy in range(-8, 9):
			for _dx in range(-8, 9):
				var _cand := _target + Vector2i(_dx, _dy)
				if not Walkable(_cand):
					continue
				var _candWorld := CellWorld(_cand)
				if _frontLine != -INF and _candWorld.y < _frontLine:
					continue
				# 按“格心离落地点”的像素距离挑，而不是按格步数：斜角格在画面上更近。
				var _d := _candWorld.distance_to(_groundPoint)
				if _d < _pointBestWorld:
					_pointBestWorld = _d
					_pointBest = _cand
		return _pointBest
	var _anchor: Vector2i = store.CellOf(obj) if store != null else Vector2i(-1, -1)
	var _cells: Array = cellsById.get(IdOf(obj), [])
	if _cells.is_empty():
		_cells = [_anchor]
	var _best := _anchor
	var _bestDist := 1 << 30
	for _raw in _cells:
		var _cell: Vector2i = _raw
		if Walkable(_cell):
			var _dist := maxi(absi(_cell.x - heroCell.x), absi(_cell.y - heroCell.y))
			if _dist < _bestDist:
				_bestDist = _dist
				_best = _cell
		for _dy in range(-1, 2):
			for _dx in range(-1, 2):
				if _dx == 0 and _dy == 0:
					continue
				var _other := _cell + Vector2i(_dx, _dy)
				if not Walkable(_other):
					continue
				var _otherDist := maxi(absi(_other.x - heroCell.x), absi(_other.y - heroCell.y))
				if _otherDist < _bestDist:
					_bestDist = _otherDist
					_best = _other
	return _best


# walkable .
func Walkable(cell: Vector2i) -> bool:
	return bool(cellWalkable.call(cell)) if cellWalkable.is_valid() else true


# ------------------------------------------------------------------ 处理器


# NPCrowimpl .
func NpcRowImpl(npcId: String) -> Dictionary:
	if npcs.is_empty():
		var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(NPCS_PATH)) \
				if FileAccess.file_exists(NPCS_PATH) else null
		if _parsed is Array:
			for _raw in _parsed:
				if _raw is Dictionary:
					npcs.append(_raw)
	for _raw in npcs:
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == npcId:
			return _raw
	return {}


# 采集产出的数据侧解析,只读数据编辑器「资源」表（kind/resource/variant/outputs） .
func RewardsForImpl(obj: Dictionary) -> Array:
	return RowOutputsFor(obj)


# 「资源」表里匹配行的产出列表,kind 必配 .
func RowOutputsFor(obj: Dictionary) -> Array:
	var _type := str(obj.get("type", "")).strip_edges()
	if _type.is_empty() or data == null or not data.has_method("Table"):
		return []
	var _rows: Variant = data.Table("resources")
	if not (_rows is Array):
		return []
	var _objResource := str(obj.get("resource", "")).strip_edges()
	var _objVariant := str(obj.get("variant", "")).strip_edges()
	var _generic: Dictionary = {}
	for _raw in (_rows as Array):
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		if str(_row.get("kind", "")) != _type:
			continue
		var _rowResource := str(_row.get("resource", "")).strip_edges()
		if not _rowResource.is_empty() and _rowResource != _objResource:
			continue
		var _rowVariant := str(_row.get("variant", "")).strip_edges()
		if not _rowVariant.is_empty() and _rowVariant != _objVariant:
			continue
		if not _rowResource.is_empty() or not _rowVariant.is_empty():
			return EvaluateResourceRow(_row)
		if _generic.is_empty():
			_generic = _row
	if _generic.is_empty():
		return []
	return EvaluateResourceRow(_generic)


# evaluateresourcerow .
func EvaluateResourceRow(row: Dictionary) -> Array:
	var _outputs: Variant = row.get("outputs", [])
	if not (_outputs is Array) or (_outputs as Array).is_empty():
		return []
	var _resolver := Callable()
	if DataMgr.IsLive() and DataMgr.Instance.has_method("TaskLootChance"):
		_resolver = Callable(DataMgr.Instance, "TaskLootChance")
	return GATHER_NODE_STORE.EvaluateOutputs(
		_outputs, str(row.get("mode", "fixed")), rng, _resolver)


# provider 可用的底座口,只暴露 store/events/通知/发奖/地形，不暴露交互内部表 .
func Store():
	return store


# events .
func Events():
	return events


# notify .
func Notify(text: String) -> void:
	notify.call(text)


# 地形at .
func TerrainAt(cell: Vector2i) -> int:
	return int(cellTerrain.call(cell)) if cellTerrain.is_valid() else -1


# 挖掘账本,世界装载时注入 .
var digLedger = null


# 设置挖掘ledger .
func SetDigLedger(ledger) -> void:
	digLedger = ledger


# 挖掘ledger .
func DigLedger():
	return digLedger


# grantrewards .
func GrantRewards(rewards: Array) -> Array:
	var _lines: Array = []
	for _raw in rewards:
		if _raw is Dictionary:
			var _line := GrantRewardImpl(_raw)
			if not _line.is_empty():
				_lines.append(_line)
	return _lines


# grantreward .
func GrantReward(row: Dictionary) -> String:
	return GrantRewardImpl(row)


# 移除物件 .
func RemoveObject(obj: Dictionary) -> bool:
	return RemoveObjectImpl(obj)


# NPCrow .
func NpcRow(npcId: String) -> Dictionary:
	return NpcRowImpl(npcId)


# NPC→AI / 任务绑定解析只留一份,物件覆盖优先，其次 NPC 表，最后是临时测试绑定 .
func NpcAIId(obj: Dictionary) -> String:
	var _npcId := str(obj.get("variant", ""))
	var _row := NpcRowImpl(_npcId)
	var _ai := str(obj.get("ai", ""))
	if _ai.is_empty():
		_ai = str(_row.get("ai", ""))
	if _ai.is_empty():
		var _bindings: Dictionary = TEST_TALK_BINDINGS.get(_npcId, {})
		_ai = str(_bindings.get("ai", ""))
	return _ai


# NPC任务编号 .
func NpcQuestId(obj: Dictionary) -> String:
	var _npcId := str(obj.get("variant", ""))
	var _row := NpcRowImpl(_npcId)
	var _quest := str(obj.get("quest", ""))
	if _quest.is_empty():
		_quest = str(_row.get("quest", ""))
	if _quest.is_empty():
		var _bindings: Dictionary = TEST_TALK_BINDINGS.get(_npcId, {})
		_quest = str(_bindings.get("quest", ""))
	return _quest


# rewards用于 .
func RewardsFor(obj: Dictionary) -> Array:
	return RewardsForImpl(obj)


# grantloot .
func GrantLoot(key: String, count: int) -> Array:
	return data.GrantLoot(key, count) if data != null else []


# loot文本 .
func LootText(got: Array) -> String:
	return LootTextImpl(got)


# interactables .
func Interactables() -> Dictionary:
	return interactables


# 数据buildings .
func DataBuildings() -> Array:
	return dataBuildings


# grantrewardimpl .
func GrantRewardImpl(row: Dictionary) -> String:
	var _type := str(row.get("Type", row.get("type", ""))).to_lower()
	var _value := int(row.get("Value", row.get("value", 0)))
	var _id := str(row.get("Id", row.get("id", "")))
	if data == null or _value <= 0:
		return ""
	match _type:
		"gold":
			data.AddCurrency("gold", _value)
			return "金币 %d" % _value
		"item":
			if _id.is_empty():
				return ""
			data.AddItem(_id, _value)
			return "%s ×%d" % [ItemName(_id), _value]
		"talentPoint", "manualPoint", "spirit":
			data.AddCurrency(_type, _value)
			return "%s %d" % [_type, _value]
	return ""


# 移除物件impl .
func RemoveObjectImpl(obj: Dictionary) -> bool:
	if store == null:
		return false
	var _cell: Vector2i = store.CellOf(obj)
	if _cell.x < 0:
		return false
	return not store.RemoveAt(_cell).is_empty()


# stillexists .
func StillExists(obj: Dictionary) -> bool:
	if store == null:
		return false
	var _cell: Vector2i = store.CellOf(obj)
	if _cell.x < 0:
		return false
	var _current: Dictionary = store.At(_cell)
	return not _current.is_empty() and IdOf(_current) == IdOf(obj)


# 编号的 .
func IdOf(obj: Dictionary) -> String:
	var _id := str(obj.get("id", ""))
	if not _id.is_empty():
		return _id
	return "%s_%d_%d" % [str(obj.get("type", "")), int(obj.get("x", -1)), int(obj.get("y", -1))]


# item名字 .
func ItemName(id: String) -> String:
	if data != null:
		var _item: Dictionary = data.Item(id)
		if not _item.is_empty():
			return str(_item.get("name", id))
	return id


# loot文本impl .
func LootTextImpl(got: Array) -> String:
	if got.is_empty():
		return "空"
	var _parts: Array = []
	for _raw in got:
		if not (_raw is Dictionary):
			continue
		var _id := str(_raw.get("id", ""))
		var _qty := int(_raw.get("qty", 1))
		_parts.append("%s ×%d" % [ItemName(_id), _qty])
	return "、".join(_parts)


# dispatch范围 .
func DispatchRange(topic: StringName, obj: Dictionary) -> void:
	if events == null:
		return
	events.Dispatch(topic, {
		"id": IdOf(obj),
		"type": str(obj.get("type", "")),
		"variant": str(obj.get("variant", "")),
		"name": str(obj.get("name", "物件")),
		"cell": store.CellOf(obj) if store != null else Vector2i(-1, -1),
	})


# 清空待处理impl .
func ClearPendingImpl() -> void:
	pendingId = ""
	pendingObj = {}


# 直走/拖动抢回移动权时，清掉没走完的走过去再交互待办，避免以后某次到达误触发 .
func ClearPending() -> void:
	ClearPendingImpl()
