extends RefCounted

## 大世界场景交互件：建筑进入、矿洞采集、树采集、地上金币拾取、宝箱打开。
## 对外只有 interact(obj, hero_cell) -> bool；内部按 type（prop 再按 variant）查处理器表。
## 处理器表没有的类型/变体：物件照常显示，点下去什么都不发生。

const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const INTERACTION_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/InteractionProvider.gd")
const CALLABLE_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/CallableProvider.gd")
const INTERACTION_GATEWAY := preload("res://Assets/Scripts/Adventure/interactions/InteractionGateway.gd")
const DIG_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/DigProvider.gd")
const GATHER_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/GatherProvider.gd")
const CHEST_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/ChestProvider.gd")
const ENTER_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/EnterProvider.gd")
const NPC_TALK_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/NpcTalkProvider.gd")

## NPC 表：物件上只存 variant 引用，名字/立绘/对话 id 都回表里读（生成器同一份文件）。
const NPCS_PATH := "res://Assets/Config/data/npcs.json"
## 临时测试：AI / 任务编辑器还没接进来，先按 NPC id 写死这两个字段；
## 物件或 NPC 表里已经有值时以数据为准，不覆盖。编辑器接上后整张表删掉。
const TEST_TALK_BINDINGS := {
	"npcXingjiao": {"ai": "npcDaily", "quest": "1"},
	"npcDaoren": {"ai": "npcDaily"},
}

## 没配交互点的老物件：物件占地格到主角格的切比雪夫距离 <= 这个值。
const INTERACT_RANGE := 1
## NPC 是人在走动，贴图也比一格大；给三格容错，站附近按 E 就能聊。
const NPC_INTERACT_RANGE := 3

var store = null
var events = null
var data = null
var notify: Callable
var cellWalkable: Callable
## 立绘矩形（世界像素）与格坐标互转：由 world_view 注入。
## 交互点/半径都按立绘像素算，不再按格子欧氏距离。
var artRect: Callable
var cellCenterF: Callable
var cellAt: Callable
var tile := Vector2(176.0, 88.0)
var interactables: Dictionary = {}
## 建筑表原始行：地图 interactables 没配场景时，按 variant 回退到数据编辑器行里的 scene_mode/scene_id。
var dataBuildings: Array = []
## NPC 表原始行（懒加载）：_handle_npc_talk 第一次用到才读文件。
var npcs: Array = []
## 手动交互设定：有交互点的物件，范围/触发只认那个点。
var shapes: Dictionary = {}
## 物件 id -> {anchor, trigger, outer_world, inner_world, outer_px, inner_px, obj}
var pointInfo: Dictionary = {}
## 进入触发：上一拍在内圈里的物件 id（只在新进入时结算一次）。
var enterInside: Dictionary = {}
## 物件 id -> 立绘世界矩形；运行时立绘尺寸不变，refresh 不用每次重算全部物件。
var artCache: Dictionary = {}
## 范围覆盖索引一次要扫主角周围多少格（按当前最大像素圈换算，rebuild_cover 时更新）。
var coverReach := 2

## type -> Callable(obj, hero_cell) -> bool
var handlers: Dictionary = {}
## prop variant -> Callable(obj, hero_cell) -> bool
var propHandlers: Dictionary = {}
## 交互提供者（按注册顺序认领目标）；现在由旧 handler 表适配而来，
## 下一阶段把各业务的 Callable 搬成独立 provider，注册表不用动。
var providers: Array = []
## 交互网关：单机 local 同步；网络 queued 由 world 每帧 poll。
var gateway = null
## 挖地要问地形：world 注入 cell -> terrain int。
var cellTerrain: Callable
## 采集/挖掘读条 UI：world 注入 (duration,title,on_done,on_cancel)。没有就同步执行。
var timedStart: Callable
var timedActive := false

## 格 -> 物件（外圈 + 占地）：只回答“角色站到附近能不能发现它”，不参与鼠标命中。
var rangeCover: Dictionary = {}
## 格 -> 物件（内圈 + 没有交互点的老物件占地）：鼠标点击命中只认这张表。
var clickCover: Dictionary = {}
## 物件 id -> 它占的全部格。
var cellsById: Dictionary = {}

var heroCell := Vector2i(-1, -1)
var inRange: Dictionary = {}
var pendingId := ""
var pendingObj: Dictionary = {}


func Setup(store, events, data, notify: Callable, cellWalkable: Callable,
		interactables: Dictionary = {}, shapes: Dictionary = {}, dataBuildings: Array = [],
		artRect: Callable = Callable(), cellCenter: Callable = Callable(),
		cellAt: Callable = Callable(), tile: Vector2 = Vector2(176.0, 88.0)) -> void:
	self.store = store
	self.events = events
	self.data = data
	self.notify = notify
	self.cellWalkable = cellWalkable
	self.interactables = interactables
	self.shapes = shapes
	self.dataBuildings = dataBuildings
	self.artRect = artRect
	cellCenterF = cellCenter
	self.cellAt = cellAt
	self.tile = tile
	gateway = INTERACTION_GATEWAY.new()
	gateway.Setup(Callable(self, "ResolveRequest"))
	RegisterHandlers()


func SetTerrainProvider(provider: Callable) -> void:
	cellTerrain = provider


## 读条 UI 注入：没有 UI 时 begin_timed 会直接执行 action，行为退回同步。
func SetTimedUi(start: Callable) -> void:
	timedStart = start


## 采集/挖掘读条：action 返回结果文案（String）或 {success,text}；成功后才真正发奖/删物件。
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


func SetNetworkMode(enabled: bool) -> void:
	gateway.SetMode(INTERACTION_GATEWAY.MODE_QUEUED if enabled else INTERACTION_GATEWAY.MODE_LOCAL)


func PollInteractions() -> int:
	return gateway.poll() if gateway != null else 0


## 注册哪些 provider 是交互件唯一知道的业务清单；每个 provider 自己的逻辑在独立文件。
## 摘掉一种交互 = 删这里一行 + 删它的 provider 文件；其他 provider 不受影响。
func RegisterHandlers() -> void:
	providers = [
		NPC_TALK_PROVIDER.new(),
		GATHER_PROVIDER.new(),
		CHEST_PROVIDER.new(),
		ENTER_PROVIDER.new(),
		DIG_PROVIDER.new(),
	]


## 热换注册缝：运行中可清空/重注册 provider（数据热更先走这里；代码热更换文件后重注册）。
func ClearProviders() -> void:
	providers.clear()


func RegisterProvider(provider) -> void:
	if provider != null and provider.has_method("matches") and provider.has_method("interact"):
		providers.append(provider)


## 对外一句调用：给物件记录和主角当前格，返回成了还是没成。
func Interact(obj: Dictionary, heroCell: Vector2i, source := "key") -> bool:
	if gateway == null:
		return false
	var _request := {
		"kind": "object",
		"object": obj,
		"objectId": IdOf(obj),
		"actorCell": heroCell,
		"targetCell": store.CellOf(obj) if store != null else Vector2i(-1, -1),
		"source": source,
	}
	var _out: Dictionary = gateway.submit(_request)
	return bool(_out.get("ok", false))


## 空地交互：目标格由 world 传（面朝/相邻），没有物件时走地面 provider（挖掘）。
func InteractGround(groundCell: Vector2i, heroCell: Vector2i, source := "key") -> bool:
	if gateway == null or groundCell.x < 0:
		return false
	if maxi(absi(groundCell.x - heroCell.x), absi(groundCell.y - heroCell.y)) > 1:
		return false
	var _request := {
		"kind": "ground",
		"object": {},
		"objectId": "",
		"actorCell": heroCell,
		"targetCell": groundCell,
		"source": source,
	}
	var _out: Dictionary = gateway.submit(_request)
	return bool(_out.get("ok", false))


## 网关解析：单机同步/排队都从这里进；一次请求只允许一个 provider 认领。
func ResolveRequest(request: Dictionary) -> Dictionary:
	var _requestId := int(request.get("requestId", 0))
	var _kind := str(request.get("kind", "object"))
	var _heroCell: Vector2i = request.get("actorCell", Vector2i(-1, -1))
	var _provider = null
	if _kind == "ground":
		_provider = ProviderForGround(request.get("targetCell", Vector2i(-1, -1)))
	else:
		var _obj: Dictionary = request.get("object", {})
		_provider = ProviderFor(_obj)
		if _provider == null and not str(_obj.get("id", "")).is_empty():
			_obj = ObjectById(str(_obj.get("id", "")))
			_provider = ProviderFor(_obj)
		if _provider == null:
			print("INTERACTION_MISSING object_id=%s cell=%s" % [
				str(request.get("objectId", "")), str(request.get("targetCell", Vector2i(-1, -1)))])
			return {"ok": false, "requestId": _requestId, "error": "noProvider"}
		var _objNow: Dictionary = request.get("object", {})
		if not InRangeOf(_objNow, _heroCell) and not EnterInRange(_objNow, _heroCell):
			return {"ok": false, "requestId": _requestId, "error": "outOfRange"}
		return {"ok": bool(_provider.Interact(self, _objNow, _heroCell)), "requestId": _requestId}
	if _provider == null:
		print("INTERACTION_MISSING ground=%s" % str(request.get("targetCell", Vector2i(-1, -1))))
		return {"ok": false, "requestId": _requestId, "error": "noGroundProvider"}
	var _targetCell: Vector2i = request.get("targetCell", Vector2i(-1, -1))
	if maxi(absi(_targetCell.x - _heroCell.x), absi(_targetCell.y - _heroCell.y)) > 1:
		return {"ok": false, "requestId": _requestId, "error": "groundOutOfRange"}
	return {"ok": bool(_provider.InteractGround(self, _targetCell, _heroCell)),
		"requestId": _requestId}


func ProviderForGround(cell: Vector2i):
	for _raw in providers:
		var _provider = _raw
		if _provider != null and _provider.has_method("MatchesGround") \
				and bool(_provider.MatchesGround(cell, self)):
			return _provider
	return null


func ObjectById(id: String) -> Dictionary:
	if id.is_empty() or store == null:
		return {}
	for _raw in store.all():
		if _raw is Dictionary and IdOf(_raw) == id:
			return _raw
	return {}


## 世界输入入口：点一格先问这里。
## handled=true：这一下已经处理完，世界不要再走。
## handled=false：world 按 walk_to 走原移动逻辑。
## allow_walk=false（摇杆/键盘直走）：范围外物件不挂“走到再交互”的待办，
## 世界也不走 walk_to；只保留眼前范围内能直接生效的点选。
func HandleCellClick(cell: Vector2i, heroCell: Vector2i, allowWalk := true) -> Dictionary:
	var _obj := ObjectAt(cell)
	if _obj.is_empty():
		ClearPending()
		return {"handled": false, "walkTo": cell}
	var _info: Variant = pointInfo.get(IdOf(_obj), null)
	if _info is Dictionary:
		var _trigger := str(_info.get("trigger", INTERACT_SHAPES.TRIGGER_DEFAULT))
		if _trigger == "mouse":
			# 鼠标点击/走位以数据编辑器里设的「可交互点」point 为准；
			# click_point 只作为可选的点击圈，不再抢占走位目标。
			if InRangeOf(_obj, heroCell):
				ClearPending()
				return {"handled": Interact(_obj, heroCell), "walkTo": cell}
			if allowWalk:
				pendingId = IdOf(_obj)
				pendingObj = _obj
			else:
				ClearPending()
			return {"handled": false, "walkTo": NearestWalkable(_obj, heroCell, false)}
		# 按键/进入触发：鼠标点击只负责走到可交互点。
		ClearPending()
		return {"handled": false, "walkTo": NearestWalkable(_obj, heroCell, false)}
	if InRangeOf(_obj, heroCell):
		ClearPending()
		return {"handled": Interact(_obj, heroCell), "walkTo": cell}
	if allowWalk:
		pendingId = IdOf(_obj)
		pendingObj = _obj
	else:
		ClearPending()
	return {"handled": false, "walkTo": NearestWalkable(_obj, heroCell)}


## 某格上鼠标能点到的物件：只查点击命中表（内圈 / 老物件占地）。
func ObjectAt(cell: Vector2i) -> Dictionary:
	var _list: Variant = clickCover.get(cell, [])
	if _list is Array:
		for _raw in _list:
			if _raw is Dictionary and HandlesObject(_raw):
				return _raw
	return {}


## 主角换格：重算范围内物件，进/出各发一条消息；到达时结算待交互。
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
		if inRange.has(pendingId):
			Interact(pendingObj, cell)
			ClearPending()
		elif not StillExists(pendingObj):
			ClearPending()


## 物件增删/占地变化后重铺覆盖索引，并把已经不在范围内的物件退出。
func Refresh() -> void:
	RebuildCover()
	if heroCell.x >= 0:
		UpdateHeroCell(heroCell, false)


## NPC 挪格：不重建整张覆盖表，只把这件的格表平移到新锚点，再重算一次范围。
## 有交互点的物件（建筑/矿洞等）仍走整表重建。
func MoveObject(obj: Dictionary, oldCell: Vector2i, newCell: Vector2i) -> void:
	var _id := IdOf(obj)
	var _oldCells: Array = cellsById.get(_id, [])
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


## 当前范围里第一个可交互物件的显示名；视图用它刷提示行。
## 有按键型物件时优先报它（NPC 的 E 提示不被旁边的建筑"点它"盖掉）。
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


func RebuildCover() -> void:
	rangeCover.clear()
	clickCover.clear()
	cellsById.clear()
	pointInfo.clear()
	coverReach = 2
	if store == null:
		return
	for _raw in store.all():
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
				"trigger": INTERACT_SHAPES.TriggerOf(_shape),
				"outer": _outerUnits,
				"inner": _innerUnits,
				"outerPx": Px(_outerUnits),
				"innerPx": Px(_innerUnits),
				"obj": _obj,
			}
			pointInfo[IdOf(_obj)] = _info
			for _rawCell in CircleCellsWorld(_outerWorld, float(_info["outerPx"])):
				CoverAdd(rangeCover, _rawCell, _obj)
			for _rawCell in CircleCellsWorld(_innerWorld, float(_info["innerPx"])):
				CoverAdd(clickCover, _rawCell, _obj)
			# 「可交互点」本身所在格始终可点（不管内外圈半径怎么设）。
			var _outerCell := WorldCell(_outerWorld)
			if _outerCell.x >= 0:
				CoverAdd(clickCover, _outerCell, _obj)
			var _reach := int(ceil(float(_info["outerPx"]) / tile.x
				+ float(_info["outerPx"]) / tile.y)) + 1
			coverReach = maxi(coverReach, _reach)


func CoverAdd(cover: Dictionary, cell: Vector2i, obj: Dictionary) -> void:
	if not cover.has(cell):
		cover[cell] = []
	var _list: Array = cover[cell]
	var _id := IdOf(obj)
	for _raw in _list:
		if _raw is Dictionary and IdOf(_raw) == _id:
			return
	_list.append(obj)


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
	return _result


func HandlesObject(obj: Dictionary) -> bool:
	return ProviderFor(obj) != null


func ProviderFor(obj: Dictionary):
	for _raw in providers:
		var _provider = _raw
		if _provider != null and _provider.has_method("matches") and bool(_provider.matches(obj)):
			return _provider
	return null


func InRangeOf(obj: Dictionary, heroCell: Vector2i) -> bool:
	if heroCell.x < 0:
		return false
	var _id := IdOf(obj)
	var _info: Variant = pointInfo.get(_id, null)
	if _info is Dictionary:
		# 进入触发不走"可交互"判定：它只看内圈，由 update_hero_cell 结算。
		if str(_info.get("trigger", INTERACT_SHAPES.TRIGGER_DEFAULT)) == "enter":
			return false
		return HeroWorld(heroCell).distance_to(_info["outerWorld"]) <= float(_info["outerPx"]) + 0.5
	var _cells: Array = cellsById.get(_id, [])
	if _cells.is_empty():
		return false
	var _reach := NPC_INTERACT_RANGE if str(obj.get("type", "")) == "npc" else INTERACT_RANGE
	for _raw in _cells:
		var _cell: Vector2i = _raw
		if maxi(absi(_cell.x - heroCell.x), absi(_cell.y - heroCell.y)) <= _reach:
			return true
	return false


func EnterInRange(obj: Dictionary, heroCell: Vector2i) -> bool:
	var _info: Variant = pointInfo.get(IdOf(obj), null)
	if not (_info is Dictionary):
		return false
	if str(_info.get("trigger", "")) != "enter":
		return false
	return HeroWorld(heroCell).distance_to(_info["innerWorld"]) <= float(_info["innerPx"]) + 0.5


## 进入触发：只在新踏进内圈的那一拍结算一次；离开后清掉，下次再进还能触发。
func UpdateEnterTriggers(heroCell: Vector2i) -> void:
	if heroCell.x < 0:
		enterInside.clear()
		return
	var _heroWorld := HeroWorld(heroCell)
	var _now: Dictionary = {}
	for _rawId in pointInfo.keys():
		var _id := str(_rawId)
		var _info: Dictionary = pointInfo[_id]
		if str(_info.get("trigger", "")) != "enter":
			continue
		if _heroWorld.distance_to(_info["innerWorld"]) <= float(_info["innerPx"]) + 0.5:
			_now[_id] = true
	for _rawId in _now.keys():
		var _id := str(_rawId)
		if enterInside.has(_id):
			continue
		var _info: Dictionary = pointInfo.get(_id, {})
		var _obj: Variant = _info.get("obj", null)
		if _obj is Dictionary:
			Interact(_obj, heroCell)
	enterInside = _now


## 格心世界坐标（主角站位/覆盖索引都用同一套等距投影）。
func HeroWorld(heroCell: Vector2i) -> Vector2:
	return CellWorld(heroCell)


func CellWorld(cell: Variant) -> Vector2:
	if cellCenterF.is_valid():
		var _out: Variant = cellCenterF.call(AsVec2(cell))
		if _out is Vector2:
			var _vec: Vector2 = _out
			return _vec
	return AsVec2(cell)


## 世界像素 -> 格（出界返回 (-1,-1)）。
func WorldCell(world: Vector2) -> Vector2i:
	if cellAt.is_valid():
		var _out: Variant = cellAt.call(world)
		if _out is Vector2i:
			var _cell: Vector2i = _out
			return _cell
	return Vector2i(-1, -1)


## 数据里的半径单位仍是“格”（默认 3/2），但口径改成“立绘像素圆”：
## 1 格 = TILE.y/2 像素，和编辑器画布画出来的圆完全一致。
func Px(rangeUnits: float) -> float:
	return maxf(0.0, rangeUnits) * tile.y * 0.5


## 物件立绘的世界矩形（由 ObjectStreamLayer 按实际显示尺寸算）。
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


## 交互点世界坐标：新数据走“立绘矩形 + UV”，旧数据退回格心，保证升级后不突跳。
func ResolvePoint(art: Rect2, anchor: Vector2i, uv: Variant, cellPoint: Variant) -> Vector2:
	if uv is Vector2 and art.size.x > 0.0 and art.size.y > 0.0:
		return art.position + (uv as Vector2) * art.size
	if cellPoint is Vector2:
		return CellWorld(Vector2(anchor) + (cellPoint as Vector2))
	return CellWorld(anchor)


## 交互点已经变成浮点格坐标，这里统一把 Vector2i / Vector2 都收成 Vector2。
func AsVec2(value: Variant) -> Vector2:
	if value is Vector2:
		return value as Vector2
	if value is Vector2i:
		return Vector2(value as Vector2i)
	return Vector2.ZERO


## 世界像素圆覆盖到的格：逐格用格心世界坐标算距离。等距投影下它看起来是圆，
## 但在格空间是斜菱形，所以不能再拿格欧氏距离近似。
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


## 按键触发：在可交互圈内挑最近的一个按键型物件。
## 没配交互点的物件（NPC/宝箱/资源点）默认也认 E；配了点的只认 trigger=key，
## 鼠标/进入触发不抢 E。
func TryInteractKey(heroCell: Vector2i, groundCell: Vector2i = Vector2i(-1, -1)) -> bool:
	var _best: Dictionary = {}
	var _bestDist := 1e18
	for _raw in inRange.values():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _info: Variant = pointInfo.get(IdOf(_obj), null)
		var _trigger := "key"
		var _dist := 1e18
		if _info is Dictionary:
			_trigger = str(_info.get("trigger", INTERACT_SHAPES.TRIGGER_DEFAULT))
			_dist = HeroWorld(heroCell).distance_to(_info["outerWorld"])
		else:
			var _objCell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
			_dist = float(absi(_objCell.x - heroCell.x) + absi(_objCell.y - heroCell.y))
		if _trigger != "key":
			continue
		if _dist < _bestDist:
			_bestDist = _dist
			_best = _obj
	if not _best.is_empty():
		return Interact(_best, heroCell)
	# 面前没有可交互物件：交给地面 provider（挖掘）；不能挖就返回 false。
	if groundCell.x >= 0 and ProviderForGround(groundCell) != null:
		return InteractGround(groundCell, heroCell, "key")
	return false


## 可交互提示用：按键型优先；只有鼠标型时才报鼠标型。
func CurrentTargetTrigger() -> String:
	var _fallback := ""
	for _raw in inRange.values():
		if not (_raw is Dictionary):
			continue
		var _info: Variant = pointInfo.get(IdOf(_raw), null)
		var _trigger := "key" if not (_info is Dictionary) \
			else str(_info.get("trigger", INTERACT_SHAPES.TRIGGER_DEFAULT))
		if _trigger == "key":
			return "key"
		if _fallback.is_empty():
			_fallback = _trigger
	return _fallback


## 面前地面能不能挖；提示行用。
func GroundTargetName(cell: Vector2i) -> String:
	return "地面" if cell.x >= 0 and ProviderForGround(cell) != null else ""


func NearestWalkable(obj: Dictionary, heroCell: Vector2i, useClickPoint := false) -> Vector2i:
	# 有交互点：走位目标就是那个点的世界坐标投到最近的可走格；点本身站不住（门洞/台阶）
	# 就在周围找最近的可走格。点击内圈发起的走位用 inner，按键/进入用 outer。
	var _id := IdOf(obj)
	var _info: Variant = pointInfo.get(_id, null)
	if _info is Dictionary:
		var _world := AsVec2(_info["innerWorld"] if useClickPoint else _info["outerWorld"])
		var _target := WorldCell(_world)
		if _target.x < 0:
			var _rawAnchor: Variant = _info.get("anchor", Vector2i(-1, -1))
			if _rawAnchor is Vector2i:
				var _anchorCell: Vector2i = _rawAnchor
				_target = _anchorCell
		if Walkable(_target):
			return _target
		var _pointBest := _target
		var _pointBestWorld := 1e18
		for _dy in range(-8, 9):
			for _dx in range(-8, 9):
				var _cand := _target + Vector2i(_dx, _dy)
				if not Walkable(_cand):
					continue
				# 按“格心离交互点”的像素距离挑，而不是按格步数：斜角格在画面上更近。
				var _candWorld := CellWorld(_cand).distance_to(_world)
				if _candWorld < _pointBestWorld:
					_pointBestWorld = _candWorld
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


func Walkable(cell: Vector2i) -> bool:
	return bool(cellWalkable.call(cell)) if cellWalkable.is_valid() else true


# ------------------------------------------------------------------ 处理器

## NPC 交谈：查 NPC 表拿到对话 id，抛 NPC_TALK_REQUESTED；树推进由后续逻辑层接。
## 本处理器只负责"点到了谁、开哪段对话"，不删物件、不发奖。
func HandleNpcTalk(obj: Dictionary, _heroCell: Vector2i) -> bool:
	var _npcId := str(obj.get("variant", ""))
	var _row := NpcRow(_npcId)
	if _row.is_empty():
		notify.call("「%s」没在 NPC 表里，聊不了" % str(obj.get("name", "路人")))
		return true
	if events == null:
		notify.call("「%s」没有事件通道" % str(_row.get("name", "路人")))
		return true
	# 交谈事件：物件上带了对对话覆盖（组编辑器附加的）优先；没有读 NPC 表该行（角色数据）。
	var _dialogue := str(obj.get("dialogue", ""))
	if _dialogue.is_empty():
		_dialogue = str(_row.get("dialogue", ""))
	# AI / 任务同样是物件覆盖优先、没覆盖读表；表里也没有就走临时写死的测试绑定
	# （AI / 任务编辑器还没接）。目前只随事件带出去给测试看，行为与接取都还没接。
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
		notify.call("［硬编码测试］%s：%s" % [_displayName, " · ".join(_tags)])
	events.Dispatch(Topics.NPC_TALK_REQUESTED, {
		"npcId": _npcId,
		"dialogue": _dialogue,
		"ai": _ai,
		"quest": _quest,
		"name": _displayName,
		"portrait": str(_row.get("portrait", "")),
		"object": obj,
	})
	return true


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


func HandleProp(obj: Dictionary, heroCell: Vector2i) -> bool:
	var _variant := StringName(str(obj.get("variant", "")))
	var _handler: Callable = propHandlers.get(_variant, Callable())
	if not _handler.is_valid():
		return false
	return bool(_handler.call(obj, heroCell))


## 采集/拾取：矿洞、资源点、树。先删物件再发奖，保证同一件只结算一次。
func HandleGather(obj: Dictionary, _heroCell: Vector2i) -> bool:
	var _rewards := RewardsFor(obj)
	if _rewards.is_empty():
		return false
	if not RemoveObject(obj):
		return false
	var _lines: Array = []
	for _raw in _rewards:
		if not (_raw is Dictionary):
			continue
		var _line := GrantReward(_raw)
		if not _line.is_empty():
			_lines.append(_line)
	var _type := str(obj.get("type", ""))
	var _resource := str(obj.get("resource", ""))
	var _verb := "拾取" if _type == "resource" and _resource == "gold" else "采集"
	notify.call("%s「%s」：%s" % [
		_verb, str(obj.get("name", "物件")), "、".join(_lines)])
	return true


func HandleOpen(obj: Dictionary, _heroCell: Vector2i) -> bool:
	var _params: Dictionary = obj.get("params", {}) if obj.get("params", {}) is Dictionary else {}
	# 组编辑器里直接加了奖励 → 覆盖宝箱表的奖励规则（名称/图标等基础数据仍取表）。
	var _override: Variant = _params.get("rewards", [])
	if _override is Array and not (_override as Array).is_empty():
		if not RemoveObject(obj):
			return false
		var _lines: Array = []
		for _raw in _override:
			if _raw is Dictionary:
				var _line := GrantReward(_raw)
				if not _line.is_empty():
					_lines.append(_line)
		var _text := "、".join(_lines) if not _lines.is_empty() else "空奖励"
		notify.call("打开「%s」：%s" % [str(obj.get("name", "宝箱")), _text])
		return true
	var _lootKey := str(_params.get("loot", "battleCommon"))
	var _count := maxi(1, int(_params.get("lootCount", 1)))
	var _got: Array = data.GrantLoot(_lootKey, _count) if data != null else []
	if not RemoveObject(obj):
		return false
	notify.call("打开「%s」：%s" % [str(obj.get("name", "宝箱")), LootText(_got)])
	return true


## 建筑/城堡：物件上带了房间覆盖（组编辑器附加的）直接进；没带查地图参数里的
## 建筑行（interactables → 数据编辑器建筑行）。固定场景进 RoomRoot，随机地图下一步接。
func HandleEnter(obj: Dictionary, _heroCell: Vector2i) -> bool:
	var _display := str(obj.get("name", "建筑"))
	var _objScene := str(obj.get("sceneId", ""))
	if not _objScene.is_empty():
		if events == null:
			notify.call("进入「%s」：没有事件通道" % _display)
			return true
		events.Dispatch(Topics.ROOM_ENTER_REQUESTED, {
			"scenePath": _objScene,
			"kind": "scene",
			"building": obj,
		})
		return true
	var _entry := BuildingEntry(obj)
	if _entry.is_empty():
		notify.call("进入「%s」：没配场景" % _display)
		return true
	var _mode := str(_entry.get("sceneMode", "fixed"))
	var _sceneId := str(_entry.get("sceneId", ""))
	if _sceneId.is_empty():
		notify.call("进入「%s」：没配场景" % _display)
		return true
	if events == null:
		notify.call("进入「%s」：没有事件通道" % _display)
		return true
	events.Dispatch(Topics.ROOM_ENTER_REQUESTED, {
		"scenePath": _sceneId,
		"kind": "WorldMap" if _mode == "random" else "scene",
		"building": obj,
	})
	return true


func BuildingEntry(obj: Dictionary) -> Dictionary:
	var _id := str(obj.get("variant", ""))
	if _id.is_empty():
		_id = str(obj.get("type", ""))
	var _rows: Variant = interactables.get("buildings", [])
	if _rows is Array:
		for _raw in _rows:
			if _raw is Dictionary and str((_raw as Dictionary).get("buildingId", "")) == _id:
				var _entry: Dictionary = _raw
				if not str(_entry.get("sceneId", "")).is_empty():
					return _entry
				break
	# 地图 interactables 没配场景：回退到数据编辑器建筑行（variant 对应 building_id）。
	for _raw in dataBuildings:
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		if str(_row.get("variant", "")) == _id and not str(_row.get("sceneId", "")).is_empty():
			return _row
	return {}


func RewardsForImpl(obj: Dictionary) -> Array:
	var _params: Dictionary = obj.get("params", {}) if obj.get("params", {}) is Dictionary else {}
	var _configured: Variant = _params.get("rewards", [])
	if _configured is Array and not (_configured as Array).is_empty():
		return _configured
	var _type := str(obj.get("type", ""))
	if _type == "prop":
		return [{"Type": "item", "Id": "matWood", "Value": 2}]
	var _resource := str(obj.get("resource", ""))
	var _mine := _type == "mine"
	var _qty := 4 if _mine else 2
	match _resource:
		"gold":
			return [{"Type": "gold", "Value": 50 if _mine else 30}]
		"sawmill":
			return [{"Type": "item", "Id": "matWood", "Value": _qty}]
		"ore", "crystal":
			return [{"Type": "item", "Id": "matStone", "Value": _qty}]
	return []


## provider 可用的底座口：只暴露 store/events/通知/发奖/地形，不暴露交互内部表。
func Store():
	return store


func Events():
	return events


func Notify(text: String) -> void:
	notify.call(text)


func TerrainAt(cell: Vector2i) -> int:
	return int(cellTerrain.call(cell)) if cellTerrain.is_valid() else -1


func GrantRewards(rewards: Array) -> Array:
	var _lines: Array = []
	for _raw in rewards:
		if _raw is Dictionary:
			var _line := GrantReward(_raw)
			if not _line.is_empty():
				_lines.append(_line)
	return _lines


func GrantReward(row: Dictionary) -> String:
	return GrantRewardImpl(row)


func RemoveObject(obj: Dictionary) -> bool:
	return RemoveObjectImpl(obj)


func NpcRow(npcId: String) -> Dictionary:
	return NpcRowImpl(npcId)


func RewardsFor(obj: Dictionary) -> Array:
	return RewardsForImpl(obj)


func GrantLoot(key: String, count: int) -> Array:
	return data.GrantLoot(key, count) if data != null else []


func LootText(got: Array) -> String:
	return LootTextImpl(got)


func Interactables() -> Dictionary:
	return interactables


func DataBuildings() -> Array:
	return dataBuildings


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
			data.add_item(_id, _value)
			return "%s ×%d" % [ItemName(_id), _value]
		"talentPoint", "manualPoint", "spirit":
			data.AddCurrency(_type, _value)
			return "%s %d" % [_type, _value]
	return ""


func RemoveObjectImpl(obj: Dictionary) -> bool:
	if store == null:
		return false
	var _cell: Vector2i = store.CellOf(obj)
	if _cell.x < 0:
		return false
	return not store.remove_at(_cell).is_empty()


func StillExists(obj: Dictionary) -> bool:
	if store == null:
		return false
	var _cell: Vector2i = store.CellOf(obj)
	if _cell.x < 0:
		return false
	var _current: Dictionary = store.at(_cell)
	return not _current.is_empty() and IdOf(_current) == IdOf(obj)


func IdOf(obj: Dictionary) -> String:
	var _id := str(obj.get("id", ""))
	if not _id.is_empty():
		return _id
	return "%s_%d_%d" % [str(obj.get("type", "")), int(obj.get("x", -1)), int(obj.get("y", -1))]


func ItemName(id: String) -> String:
	if data != null:
		var _item: Dictionary = data._item(id)
		if not _item.is_empty():
			return str(_item.get("name", id))
	return id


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


func ClearPending() -> void:
	pendingId = ""
	pendingObj = {}
