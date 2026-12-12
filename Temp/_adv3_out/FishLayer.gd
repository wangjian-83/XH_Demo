extends Node2D

## 鱼窝件：岸外水带的扫描/收回、逐帧跳鱼，以及任务/事件用的手工鱼窝登记接口。
## 鱼点只铺在镜头周围与陆地隔 1~3 格水的水带（贴岸那一圈是浅水，不算），
## 按格子哈希稀疏抽样；未探索水面的鱼和树/山一样被迷雾盖住，已探索水面至少保底 3 窝。
## 依赖全部由 setup/configure_map 显式传入，不找视图、不引用 world_view 类型、不上抛信号。
## update_fish_jump 仍由视图逐帧驱动；reset_for_map 仍在装载期原位调用。
## 手工窝带 "manual" 标记，自动重铺不会把它冲掉；remove_spot 的格子进黑名单，
## register_spot 登记同一格时解除黑名单。

@warning_ignore("shadowed_global_identifier")
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
@warning_ignore("shadowed_global_identifier")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
## 鱼跳特效节点脚本（逻辑脚本 preload，范式允许）。
const FISH_FX := preload("res://Assets/Scripts/Adventure/FishJumpFx.gd")
## 鱼窝水面标记（可点钓点的视觉提示）。
const FISH_MARKER := preload("res://Assets/Scripts/Adventure/FishSpotMarker.gd")

## 构建标记：聊天命令 fish 会把它打出来，用来确认跑的是新代码。
const BUILD_REV := "fish-hold10-bite-2026-12-03"
## 每条鱼自己的起跳间隔（秒），再乘各自的节奏倍率。
const FISH_GAP_MIN := 4.0
const FISH_GAP_MAX := 10.0
## 两个自动鱼窝至少隔这么多格；已探索水面的保底窝允许 2 格，小水面才塞得下 3 窝。
const FISH_SPOT_MIN := 3.0
## 鱼窝离岸的水带：鱼和陆地之间隔 1~3 格水（切比雪夫）。
## 贴着岸的那一圈是浅水，鱼在浅水里跳像搁浅；再远的水心出了通常视野，跳了也看不见。
const FISH_SHORE_GAP_MIN := 1
const FISH_SHORE_GAP_MAX := 3
const FISH_PER_SPOT_MIN := 3
const FISH_PER_SPOT_MAX := 4
## 一个窝里跳完一条，压这么久才许下一条跳：同一区域不会连着冒出一片。
const FISH_SPOT_COOL_MIN := 2.5
const FISH_SPOT_COOL_MAX := 4.0
## 每条鱼自己的节奏倍率。同样抽 4~10 秒，乘上它之后有的鱼几秒一回、有的要十几秒。
const FISH_TEMP_MIN := 0.6
const FISH_TEMP_MAX := 1.2
## 重铺鱼窝的节流：镜头格子范围变了也要等这么久才重算一次。
const FISH_SPOT_REBUILD := 2.0
## 新铺的窝第一条鱼最多压这么久就起跳，走到新岸边不用干等半分钟。
const FISH_WAKE_MAX := 3.0
## 收竿/离开鱼窝后的静默期：这窝鱼 10 秒内不跳，之后才恢复。
const FISH_RESUME_CD := 10.0

## —— 场景引用与依赖（setup 传入，不找视图）——
var objectsLayer: Node2D = null
var fogLayer = null
var tile := Vector2(176.0, 88.0)
var cameraZoom := 0.50
## 重排层序：视图 _resort_sprites（鱼换水线位置后跟景物一起重排）。
var resort: Callable

## —— 地图数据（configure_map 每次装载传入；Dictionary 按引用共享）——
var map: Dictionary = {}
var mapW := 64
var mapH := 64
var mapRoot: Node2D = null
var mapClip: Control = null

## 每个鱼窝：{ "cell": Vector2i, "fish": [{ "fx": Node2D, "next": float }] }
var fishSpots: Array = []
## 用完还回来的鱼节点，下次铺窝先从这里拿，不反复 new/free。
var fishFree: Array = []
var fishRebuild := 0.0
## remove_spot 摘除过的格子记在这儿，自动重铺不再往这些格子上补窝。
var spotBanned := {}
## 鼠标悬停格（世界输入 motion 喂进来）：只用来高亮该格鱼窝的水面标记。
var hoverCell := Vector2i(-1, -1)


## 依赖显式传入：
##   objects_layer_node = %Objects（鱼 fx 挂载父层；视图层序靠节点上的 "fish_fx" meta 认鱼）
##   fog_layer_node     = fog_minimap_layer 实例（is_explored：已探索水面至少保底 3 窝）
##   tile               = TILE（cell_center 算水线像素位）
##   camera_zoom        = CAMERA_ZOOM（屏幕矩形反算可视区）
##   resort             = 视图 _resort_sprites（窝重铺/登记/摘除后重排层序）
func Setup(objectsLayerNode: Node2D, fogLayerNode,
		tile: Vector2, cameraZoom: float, resort: Callable) -> void:
	objectsLayer = objectsLayerNode
	fogLayer = fogLayerNode
	self.tile = tile
	self.CameraZoom = cameraZoom
	self.resort = resort


## 世界滚轮缩放：鱼窝的屏幕矩形反算与刷鱼范围按新缩放走。
func SetCameraZoom(zoom: float) -> void:
	cameraZoom = zoom


## 每次装载新地图时调用：地图数据按引用灌进来。
func ConfigureMap(mapData: Dictionary, mapW: int, mapH: int,
		mapRootNode: Node2D, mapClipNode: Control) -> void:
	map = mapData
	self.MapW = mapW
	self.MapH = mapH
	mapRoot = mapRootNode
	mapClip = mapClipNode


## 鱼窝重置：清窝还鱼、清节流计时；摘除黑名单随图作废。
## 必须在 configure_map 之后调。
func ResetForMap() -> void:
	for _rawSpot in fishSpots:
		ReleaseSpotFish(_rawSpot)
	fishSpots.clear()
	fishRebuild = 0.0
	spotBanned.clear()


## 摘件：还清所有窝里的鱼、清空自有登记；场景节点与地图数据归视图，这里只放开引用。
## 池里闲着的鱼节点是本件自有的（挂在 %Objects 上），一并 queue_free 回收。
func Teardown() -> void:
	for _rawSpot in fishSpots:
		ReleaseSpotFish(_rawSpot)
	fishSpots.clear()
	for _rawFx in fishFree:
		var _fx := _rawFx as Node2D
		if _fx != null and is_instance_valid(_fx):
			_fx.queue_free()
	fishFree.clear()
	spotBanned.clear()
	fishRebuild = 0.0
	map = {}
	mapRoot = null
	mapClip = null
	objectsLayer = null
	fogLayer = null
	resort = Callable()


## —— 只读访问器：视图旧读者/任务事件系统经这里拿活引用 ——
## 当前鱼窝数组（活引用，原 _fish_spots）。
func Spots() -> Array:
	return fishSpots


## 该格是否已有鱼窝（自动窝或手工窝都算）。
func HasSpot(cell: Vector2i) -> bool:
	for _rawSpot in fishSpots:
		if ((_rawSpot as Dictionary)["cell"] as Vector2i) == cell:
			return true
	return false


## 鼠标悬停格：只切该格鱼窝标记的高亮，不动窝本身（悬停=确认这里可以钓）。
func SetHoverCell(cell: Vector2i) -> void:
	if cell == hoverCell:
		return
	hoverCell = cell
	for _rawSpot in fishSpots:
		var _spot: Dictionary = _rawSpot
		var _marker: Variant = _spot.get("marker", null)
		if _marker != null and is_instance_valid(_marker):
			_marker.call("SetHighlighted", (_spot["cell"] as Vector2i) == hoverCell)


## 可立鱼窝的水：图内、本格是水、且与陆地隔 1~3 格水（_shore_water 的岸外水带）。
## 自动铺窝和任务/事件的手工登记共用这一条判据，不会再出现“自动一处、手工一处”。
func IsOpenWater(cell: Vector2i) -> bool:
	if map.is_empty() or not WORLD_LOGIC.InBounds(cell, mapW, mapH):
		return false
	return Water4(cell) and ShoreWater(cell)


## 登记（升格）：任务/事件/钓鱼在指定格立一个鱼窝。
## 规则：图已装、格在图内、且是岸边水（is_open_water，同自动铺窝的落点标准）；
## 该格已有窝（自动或手工）直接幂等成功，并升格为 manual（自动重铺不再收回它）；
## 曾 remove_spot 的格子，登记即解除摘除。
## 手工窝带 "manual" 标记：自动重铺不会把它冲掉（出了屏幕也不摘，任务窝必须稳定在场）。
## 返回是否立成了。
func RegisterSpot(cell: Vector2i) -> bool:
	if map.is_empty() or not WORLD_LOGIC.InBounds(cell, mapW, mapH):
		return false
	if HasSpot(cell):
		spotBanned.erase(cell)
		MarkManual(cell)
		return true
	if not IsOpenWater(cell):
		return false
	spotBanned.erase(cell)
	var _spot := MakeFishSpot(cell)
	_spot["manual"] = true
	fishSpots.append(_spot)
	if resort.is_valid():
		resort.call()
	return true


## 把已有窝升格为 manual（自动窝原地保留，只是不再随镜头收回）。
func MarkManual(cell: Vector2i) -> void:
	for _rawSpot in fishSpots:
		var _spot: Dictionary = _rawSpot
		if (_spot["cell"] as Vector2i) == cell:
			_spot["manual"] = true
			return


## 摘除（升格）：任务/事件系统摘掉指定格的鱼窝（自动窝/手工窝都摘）。
## 格子记入摘除黑名单：自动重铺不会再往这儿补窝；register_spot 可解除。
## 返回是否真的摘掉了什么。
func RemoveSpot(cell: Vector2i) -> bool:
	for _i in range(fishSpots.size()):
		var _spot: Dictionary = fishSpots[_i]
		if (_spot["cell"] as Vector2i) != cell:
			continue
		ReleaseSpotFish(_spot)
		fishSpots.remove_at(_i)
		spotBanned[cell] = true
		return true
	return false


## 解除手工登记（钓鱼收杆用）：只清 manual 标记，窝本身留在水里可再钓；
## 不存在的格子静默忽略。自动重铺以后照常按视野收回/补铺。
func ReleaseSpot(cell: Vector2i) -> void:
	for _rawSpot in fishSpots:
		var _spot: Dictionary = _rawSpot
		if (_spot["cell"] as Vector2i) == cell:
			_spot["manual"] = false
			return


## 甩杆到窝：这窝鱼停止跳出水面（计时冻结，鱼在下面等咬钩）。
## 返回是否找到了这个窝。
func HoldSpot(cell: Vector2i) -> bool:
	for _rawSpot in fishSpots:
		var _spot: Dictionary = _rawSpot
		if (_spot["cell"] as Vector2i) == cell:
			_spot["held"] = true
			_spot["holdCd"] = 0.0
			return true
	return false


## 收竿/离开窝：解除停跳，进入 10 秒静默；静默结束这窝才恢复跳鱼。
## 每条鱼的起跳计时顺延一点，恢复时不会几条鱼同一拍齐跳。
func ReleaseHold(cell: Vector2i) -> void:
	for _rawSpot in fishSpots:
		var _spot: Dictionary = _rawSpot
		if (_spot["cell"] as Vector2i) != cell:
			continue
		if not bool(_spot.get("held", false)):
			return
		_spot["held"] = false
		_spot["holdCd"] = FISH_RESUME_CD
		for _rawFish in _spot["fish"]:
			var _fish: Dictionary = _rawFish
			_fish["next"] = maxf(float(_fish["next"]), 0.0) + randf_range(0.0, 2.0)
		return


## 咬钩扑腾：窝的水面标记换急促翻腾模式（中心白点上下点动 + 快速外扩涟漪）。
## 竿还握着，跳鱼本来就被 hold_spot 停着；on=false 回到普通涟漪。
func SetBite(cell: Vector2i, on: bool) -> void:
	for _rawSpot in fishSpots:
		var _spot: Dictionary = _rawSpot
		if (_spot["cell"] as Vector2i) != cell:
			continue
		var _marker: Variant = _spot.get("marker", null)
		if _marker != null and is_instance_valid(_marker):
			_marker.call("SetBite", on)
		return


## 鱼跳：逐帧推进每条鱼的起跳计时、窝内冷却和跳跃。仍由视图逐帧驱动。
func UpdateFishJump(delta: float) -> void:
	if map.is_empty() or mapRoot == null or objectsLayer == null:
		return
	fishRebuild -= delta
	if fishRebuild <= 0.0:
		fishRebuild = FISH_SPOT_REBUILD
		RefreshFishSpots()
	for _rawSpot in fishSpots:
		var _spot: Dictionary = _rawSpot
		# 竿在窝上（甩杆到收竿）：这窝鱼不跳，所有计时冻结。
		if bool(_spot.get("held", false)):
			continue
		# 收竿后的 10 秒静默期：计时照常走时钟、但这窝鱼不跳。
		var _holdCd := float(_spot.get("holdCd", 0.0))
		if _holdCd > 0.0:
			_spot["holdCd"] = maxf(_holdCd - delta, 0.0)
			continue
		var _at := WORLD_LOGIC.CellCenter(_spot["cell"], mapH, tile)
		# 窝里刚跳过一条就压着冷却，第二条不许跟着同一时刻冒头。
		var _cool := float(_spot["cool"]) - delta
		for _rawFish in _spot["fish"]:
			var _fish: Dictionary = _rawFish
			var _next := float(_fish["next"]) - delta
			if _next > 0.0:
				_fish["next"] = _next
				continue
			if _cool > 0.0:
				_fish["next"] = _cool + randf_range(0.4, 2.6)
				continue
			var _fx = _fish["fx"]
			if _fx == null or not is_instance_valid(_fx):
				_fish["next"] = FISH_GAP_MIN
				continue
			if _fx.IsBusy():
				_fish["next"] = 0.3
				continue
			_fish["next"] = randf_range(FISH_GAP_MIN, FISH_GAP_MAX) * float(_fish["temp"])
			_cool = randf_range(FISH_SPOT_COOL_MIN, FISH_SPOT_COOL_MAX)
			_fx.position = _at
			_fx.play(1.0 if randf() < 0.5 else -1.0)
		_spot["cool"] = maxf(_cool, 0.0)


## 重铺鱼窝：以镜头中心扫一圈岸带水格，按格子哈希稀疏立窝、收回出圈的窝；
## 已探索水面不足 3 窝时补到 3 个。鱼在雾下照常存在，只是和树一样被雾遮住。
func RefreshFishSpots() -> void:
	if map.is_empty() or mapRoot == null or mapClip == null:
		return
	var _center := CameraCenterCell()
	if _center._x < 0:
		return
	var _radius := ScreenCellRadius() + 2
	var _index := fishSpots.size() - 1
	while _index >= 0:
		var _spot: Dictionary = fishSpots[_index]
		var _cell: Vector2i = _spot["cell"]
		if not _spot.get("manual", false):
			var _d := maxi(absi(_cell._x - _center._x), absi(_cell._y - _center._y))
			if _d > _radius + 2:
				ReleaseSpotFish(_spot)
				fishSpots.remove_at(_index)
		_index -= 1
	var _others: Array = []
	for _rawSpot in fishSpots:
		_others.append((_rawSpot as Dictionary)["cell"])
	var _added := 0
	var _fallback: Array = []
	for _y in range(_center._y - _radius, _center._y + _radius + 1):
		for _x in range(_center._x - _radius, _center._x + _radius + 1):
			var _cell := Vector2i(_x, _y)
			if spotBanned.has(_cell) or HasSpot(_cell):
				continue
			if not Water4(_cell):
				continue
			_fallback.append(_cell)
			# 鱼点只铺岸外水带（鱼和陆地隔 1~3 格水）：贴岸的浅水格不跳，
			# 更远的水心全是雾，鱼放了也看不见（将来钓鱼也要站在岸边下钩）。
			if not ShoreWater(_cell):
				continue
			if NearAnyFishSpot(_cell, _others, FISH_SPOT_MIN):
				continue
			# 按格子哈希固定抽样（约 1/8 的岸边水格）：同一片岸铺过就一直在，
			# 不会每次重铺随机漏掉一块。
			if absi(hash(_cell)) % 8 != 0:
				continue
			_others.append(_cell)
			fishSpots.append(MakeFishSpot(_cell))
			_added += 1
	# 已探索水面至少保证 3 个窝：哈希稀疏时开局那一小片水里不会只剩一条鱼。
	var _exploredHave := 0
	for _rawSpot in fishSpots:
		var _spotCell: Vector2i = (_rawSpot as Dictionary)["cell"]
		if CellExplored(_spotCell):
			_exploredHave += 1
	if _exploredHave < 3:
		var _exploredPicks: Array = []
		for _rawCell in _fallback:
			var _cell: Vector2i = _rawCell
			if CellExplored(_cell) and ShoreWater(_cell):
				_exploredPicks.append(_cell)
		_exploredPicks.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return Vector2(a - _center).length_squared() < Vector2(b - _center).length_squared())
		for _rawCell in _exploredPicks:
			if _exploredHave >= 3:
				break
			var _cell: Vector2i = _rawCell
			# 已探索水面本来就小，保底窝用 2 格间距，3 个窝才塞得下开局那片水。
			if HasSpot(_cell) or NearAnyFishSpot(_cell, _others, 2.0):
				continue
			_others.append(_cell)
			fishSpots.append(MakeFishSpot(_cell))
			_exploredHave += 1
			_added += 1
	if _added > 0 and resort.is_valid():
		resort.call()


## 这格水是否已探索（决定“至少 3 个窝”的保底只落在玩家看得见的水面上）。
func CellExplored(cell: Vector2i) -> bool:
	if fogLayer == null or not is_instance_valid(fogLayer):
		return false
	if not fogLayer.has_method("IsExplored"):
		return false
	return bool(fogLayer.IsExplored(cell))


## 窄水也算水：本格是水、上下左右至少有一个相邻水格（只做“是不是一片水”的粗筛，
## 真正的落点带由 _shore_water 决定）。
func Water4(cell: Vector2i) -> bool:
	if WORLD_LOGIC.TerrainAt(map, cell) != ADVENTURE_MODEL_DEFINE.WATER:
		return false
	for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if WORLD_LOGIC.TerrainAt(map, cell + _dir) == ADVENTURE_MODEL_DEFINE.WATER:
			return true
	return false


## 岸外水带：本格是水；贴着岸的那一圈（切比雪夫 1 格内有陆地）不要——那是浅水带，
## 鱼在浅水里跳像搁浅；和陆地隔 1~3 格水（切比雪夫 2~4 格内有陆地）才算落点带。
## 图外不算岸，和原口径一致。
func ShoreWater(cell: Vector2i) -> bool:
	if WORLD_LOGIC.TerrainAt(map, cell) != ADVENTURE_MODEL_DEFINE.WATER:
		return false
	if LandWithin(cell, FISH_SHORE_GAP_MIN):
		return false
	return LandWithin(cell, FISH_SHORE_GAP_MAX + 1)


## 该格切比雪夫半径 radius 内（含半径圈）有没有图内陆地（非水格）。
func LandWithin(cell: Vector2i, radius: int) -> bool:
	for _dy in range(-radius, radius + 1):
		for _dx in range(-radius, radius + 1):
			var _probe := cell + Vector2i(_dx, _dy)
			if not WORLD_LOGIC.InBounds(_probe, mapW, mapH):
				continue
			if WORLD_LOGIC.TerrainAt(map, _probe) != ADVENTURE_MODEL_DEFINE.WATER:
				return true
	return false


## 镜头中心落在哪一格：屏幕中心反算世界像素，再按等距反解。
func CameraCenterCell() -> Vector2i:
	var _px: Vector2 = (-mapRoot.position + mapClip.size * 0.5) / cameraZoom
	return WORLD_LOGIC.CellAt(_px, mapW, mapH, tile)


## 当前画面大致覆盖多少格（取横纵半径的较大者），再加一点余量；缩放越小覆盖越大。
func ScreenCellRadius() -> int:
	var _view := mapClip.size / cameraZoom
	var _rx := int(ceil(_view.x / (2.0 * tile.x)))
	var _ry := int(ceil(_view.y / (2.0 * tile.y)))
	return maxi(6, maxi(_rx, _ry) + 3)


## 一格离已有的窝够不够远（欧氏距离，规则同原版）：不够就跳过这个候选。
func NearAnyFishSpot(cell: Vector2i, others: Array, limit: float) -> bool:
	for _raw in others:
		if Vector2(cell - (_raw as Vector2i)).length() <= limit:
			return true
	return false


func MakeFishSpot(cell: Vector2i) -> Dictionary:
	var _fish: Array = []
	var _at := WORLD_LOGIC.CellCenter(cell, mapH, tile)
	for _i in range(randi_range(FISH_PER_SPOT_MIN, FISH_PER_SPOT_MAX)):
		# 起跳时刻先随机铺开、每条再给一个自己的节奏倍率，
		# 不然一个窝里的几条鱼会永远齐步跳。
		var _fx := TakeFishNode()
		if _fx != null:
			_fx.position = _at
		_fish.append({
			"fx": _fx,
			"next": randf_range(0.0, FISH_WAKE_MAX),
			"temp": randf_range(FISH_TEMP_MIN, FISH_TEMP_MAX),
		})
	return { "cell": cell, "fish": _fish, "cool": 0.0, "marker": MakeSpotMarker(_at, cell),
		"held": false, "holdCd": 0.0 }


## 水面涟漪标记：和鱼跳同一层序（"fish_fx" meta 由物件流式件按水线 Y 排序）。
## 新窝落在当前悬停格上时直接亮起（悬停中重铺不会丢高亮）。
func MakeSpotMarker(at: Vector2, cell: Vector2i) -> Node2D:
	if objectsLayer == null:
		return null
	var _marker := FISH_MARKER.new()
	_marker.name = "FishSpotMark"
	_marker.position = at
	_marker.set_meta("FISHFX", true)
	objectsLayer.add_child(_marker)
	if cell == hoverCell:
		_marker.call("SetHighlighted", true)
	return _marker


## 调试账本（聊天命令 fish）：按当前镜头重铺一次，报版本、岸带水格数、窝数，
## 并让视野内所有鱼立刻起跳，方便确认“这一片水里到底有没有鱼”。
func DebugReport() -> Dictionary:
	if map.is_empty() or mapRoot == null or mapClip == null:
		return {"rev": BUILD_REV, "candidates": 0, "spots": 0,
			"inViewCandidates": 0, "jumped": 0}
	RefreshFishSpots()
	var _inView := 0
	var _center := CameraCenterCell()
	var _radius := ScreenCellRadius()
	if _center._x >= 0:
		for _y in range(_center._y - _radius, _center._y + _radius + 1):
			for _x in range(_center._x - _radius, _center._x + _radius + 1):
				var _cell := Vector2i(_x, _y)
				if Water4(_cell) and ShoreWater(_cell):
					_inView += 1
	var _jumped := 0
	for _rawSpot in fishSpots:
		var _spot: Dictionary = _rawSpot
		var _at := WORLD_LOGIC.CellCenter(_spot["cell"], mapH, tile)
		for _rawFish in _spot["fish"]:
			var _fx = (_rawFish as Dictionary)["fx"]
			if _fx == null or not is_instance_valid(_fx) or _fx.IsBusy():
				continue
			_fx.position = _at
			_fx.play(1.0 if randf() < 0.5 else -1.0)
			_jumped += 1
	return {"rev": BUILD_REV, "candidates": _inView, "spots": fishSpots.size(),
		"inViewCandidates": _inView, "jumped": _jumped}


## 鱼节点用完收回空闲表，铺窝时先从这里拿，不反复 new/free。
## "fish_fx" meta 是层序契约：视图 _resort_sprites/bird_z_for_y 靠它认鱼节点，照旧打点。
func TakeFishNode() -> Node2D:
	while not fishFree.is_empty():
		var _fx := fishFree.pop_back() as Node2D
		if _fx != null and is_instance_valid(_fx):
			return _fx
	var _node := FISH_FX.new()
	_node.name = "FishJump"
	# 鱼和景物同一套层序：由物件流式件的 Y 排序写 z，迷雾（4096）盖在所有物件之上。
	# 未探索水面上的鱼会被雾遮住，和树/山一致。
	_node.set_meta("FISHFX", true)
	objectsLayer.add_child(_node)
	return _node


func ReleaseSpotFish(spot: Dictionary) -> void:
	var _marker = spot.get("marker", null)
	if _marker != null and is_instance_valid(_marker):
		_marker.queue_free()
	for _rawFish in spot["fish"]:
		var _fx = (_rawFish as Dictionary)["fx"]
		if _fx == null or not is_instance_valid(_fx):
			continue
		_fx.visible = false
		fishFree.append(_fx)
