extends Node2D

# 鱼窝组件 , 负责岸外水带的扫描和收回 , 逐帧跳鱼 , 以及任务和事件使用的手工鱼窝登记接口 .

@warning_ignore("shadowed_global_identifier")
# 冒险模型定义 .
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
@warning_ignore("shadowed_global_identifier")
# 世界逻辑脚本 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
# 鱼跳特效节点脚本 .
const FISH_FX := preload("res://Assets/Scripts/Adventure/FishJumpFx.gd")
# 鱼窝水面标记 , 用于提示可钓鱼点 .
const FISH_MARKER := preload("res://Assets/Scripts/Adventure/FishSpotMarker.gd")

# 构建标记 , 聊天命令 fish 会打印它 , 用来确认运行的是新代码 .
const BUILD_REV := "fish-hold10-bite-2026-12-03"
# 每条鱼自己的起跳间隔秒数 , 还要乘以各自的节奏倍率 .
const FISH_GAP_MIN := 4.0
# 鱼起跳最大间隔秒数 .
const FISH_GAP_MAX := 10.0
# 两个自动鱼窝之间的最小格距 .
const FISH_SPOT_MIN := 3.0
# 鱼窝离岸的水带 , 鱼和陆地之间隔 1 到 3 格水 , 按切比雪夫距离计算 .
const FISH_SHORE_GAP_MIN := 1
# 鱼窝离岸最大格距 .
const FISH_SHORE_GAP_MAX := 3
# 每个鱼窝最少鱼数 .
const FISH_PER_SPOT_MIN := 3
# 每个鱼窝最多鱼数 .
const FISH_PER_SPOT_MAX := 4
# 一个鱼窝跳完一条后的冷却时间 , 同一区域不会连续冒出一片鱼 .
const FISH_SPOT_COOL_MIN := 2.5
# 鱼窝最大冷却秒数 .
const FISH_SPOT_COOL_MAX := 4.0
# 每条鱼的节奏倍率下限 .
const FISH_TEMP_MIN := 0.6
# 每条鱼的节奏倍率上限 .
const FISH_TEMP_MAX := 1.2
# 重铺鱼窝的节流时间 , 镜头格子范围变化后也要等待这么久才重算 .
const FISH_SPOT_REBUILD := 2.0
# 新鱼窝第一条鱼最多等待这么久起跳 , 避免走到新岸边还要干等很久 .
const FISH_WAKE_MAX := 3.0
# 收竿或离开鱼窝后的静默期 , 这窝鱼 10 秒内不跳 , 之后恢复 .
const FISH_RESUME_CD := 10.0
# 鱼跃节点并发上限 , 每个鱼跃节点约占 67 个实例槽 , 硬件全局上限 4096 .
# 超限后引擎每帧报错并卡在绘制上 , 所以取 48 留出余量给其他吃实例槽的特效 .
# 超限的鱼点降级为只有水面标记 , 不播放跳跃动画 .
const FISH_INSTANCE_CAP := 48

# 场景引用与依赖 , 由 setup 传入 , 不主动查找视图 .
var ObjectsLayer: Node2D = null
# 迷雾层 .
var FogLayer = null
# 单格尺寸 .
var tile := Vector2(176.0, 88.0)
# 镜头缩放 .
var CameraZoom := 0.50
# 重排层序回调 , 鱼改变水面线位置后与景物一起重新排序 .
var resort: Callable

# 地图数据 , 每次装载地图时传入 .
var map: Dictionary = {}
# 地图宽度 , 单位为格 .
var MapW := 64
# 地图高度 , 单位为格 .
var MapH := 64
# 地图根节点 .
var MapRoot: Node2D = null
# 地图裁剪控件 .
var MapClip: Control = null

# 全部鱼窝数据 , 每项包含格子坐标和鱼列表 , 每条鱼包含特效节点和下次起跳时间 .
var fishSpots: Array = []
# 回收后可复用的鱼节点列表 , 下次铺窝优先从这里取 , 减少重复创建和销毁 .
var fishFree: Array = []
# 已创建且未销毁的鱼跃节点总数 , 包含空闲复用的节点 . 它决定实例槽占用 , 上限为 48 .
var liveFishNodes := 0
# 距离下次重铺鱼窝的剩余秒数 .
var fishRebuild := 0.0
# 已摘除过的格子记录 , 自动重铺时不再往这些格子上补鱼窝 .
var spotBanned := {}
# 鼠标悬停格 , 由世界输入传入 , 只用来高亮该格鱼窝的水面标记 .
var hoverCell := Vector2i(-1, -1)


# 依赖显式传入 , objectsLayerNode 是鱼特效挂载父层 .
func Setup(objectsLayerNode: Node2D, fogLayerNode,
		tile: Vector2, cameraZoom: float, resort: Callable) -> void:
	ObjectsLayer = objectsLayerNode
	FogLayer = fogLayerNode
	self.tile = tile
	self.CameraZoom = cameraZoom
	self.resort = resort


# 设置世界滚轮缩放 , 鱼窝的屏幕矩形换算和刷鱼范围按新缩放计算 .
func SetCameraZoom(zoom: float) -> void:
	CameraZoom = zoom


# 每次装载新地图时调用 , 地图数据按引用传入 .
func ConfigureMap(mapData: Dictionary, mapW: int, mapH: int,
		mapRootNode: Node2D, mapClipNode: Control) -> void:
	map = mapData
	self.MapW = mapW
	self.MapH = mapH
	MapRoot = mapRootNode
	MapClip = mapClipNode


# 重置鱼窝 , 清空鱼窝并回收鱼节点 , 同时清除节流计时 .
func ResetForMap() -> void:
	# 逐个释放鱼窝里的鱼 .
	for _rawSpot in fishSpots:
		ReleaseSpotFish(_rawSpot)
	fishSpots.clear()
	fishRebuild = 0.0
	spotBanned.clear()


# 卸载组件 , 回收所有鱼窝里的鱼并清空登记 .
func Teardown() -> void:
	# 逐个释放鱼窝里的鱼 .
	for _rawSpot in fishSpots:
		ReleaseSpotFish(_rawSpot)
	fishSpots.clear()
	# 释放空闲鱼节点 .
	for _rawFx in fishFree:
		# 当前空闲鱼节点 .
		var _fx := _rawFx as Node2D
		if _fx != null and is_instance_valid(_fx):
			_fx.queue_free()
	# 清空空闲池和所有登记状态 .
	fishFree.clear()
	liveFishNodes = 0
	spotBanned.clear()
	fishRebuild = 0.0
	map = {}
	# 清空地图和场景引用 .
	MapRoot = null
	MapClip = null
	ObjectsLayer = null
	FogLayer = null
	resort = Callable()


# 只读访问器 , 返回当前鱼窝数组的活引用 , 供视图和任务事件系统读取 .
func Spots() -> Array:
	return fishSpots


# 判断指定格是否已有鱼窝 , 自动窝和手工窝都算 .
func HasSpot(cell: Vector2i) -> bool:
	# 遍历全部鱼窝查找目标格 .
	for _rawSpot in fishSpots:
		if ((_rawSpot as Dictionary)["cell"] as Vector2i) == cell:
			return true
	return false


# 设置鼠标悬停格 , 只切换该格鱼窝标记的高亮 , 不改变鱼窝本身 .
func SetHoverCell(cell: Vector2i) -> void:
	if cell == hoverCell:
		return
	hoverCell = cell
	# 刷新每个鱼窝标记的高亮状态 .
	for _rawSpot in fishSpots:
		# 当前鱼窝数据 .
		var _spot: Dictionary = _rawSpot
		# 当前鱼窝的水面标记 .
		var _marker: Variant = _spot.get("marker", null)
		if _marker != null and is_instance_valid(_marker):
			_marker.call("SetHighlighted", (_spot["cell"] as Vector2i) == hoverCell)


# 判断该格是否可以布置鱼窝 , 要求在地图内 , 本格是水 , 且与陆地隔 1 到 3 格水 .
func IsOpenWater(cell: Vector2i) -> bool:
	if map.is_empty() or not WORLD_LOGIC.InBounds(cell, MapW, MapH):
		return false
	return Water4(cell) and ShoreWater(cell)


# 在指定格登记鱼窝 , 供任务 , 事件或钓鱼使用 .
func RegisterSpot(cell: Vector2i) -> bool:
	if map.is_empty() or not WORLD_LOGIC.InBounds(cell, MapW, MapH):
		return false
	# 已有鱼窝时转为手工窝并重新启用 .
	if HasSpot(cell):
		spotBanned.erase(cell)
		MarkManual(cell)
		return true
	# 检查该格是否允许布置鱼窝 .
	if not IsOpenWater(cell):
		return false
	spotBanned.erase(cell)
	# 新建的鱼窝数据 .
	var _spot := MakeFishSpot(cell)
	_spot["manual"] = true
	fishSpots.append(_spot)
	if resort.is_valid():
		resort.call()
	return true


# 把已有鱼窝标记为手工窝 , 自动窝原地保留 , 只是不再随镜头收回 .
func MarkManual(cell: Vector2i) -> void:
	# 查找指定格子的鱼窝 .
	for _rawSpot in fishSpots:
		# 当前鱼窝数据 .
		var _spot: Dictionary = _rawSpot
		if (_spot["cell"] as Vector2i) == cell:
			_spot["manual"] = true
			return


# 摘除指定格的鱼窝 , 自动窝和手工窝都摘除 .
func RemoveSpot(cell: Vector2i) -> bool:
	# 遍历鱼窝列表 .
	for _i in range(fishSpots.size()):
		# 当前鱼窝数据 .
		var _spot: Dictionary = fishSpots[_i]
		if (_spot["cell"] as Vector2i) != cell:
			continue
		ReleaseSpotFish(_spot)
		fishSpots.remove_at(_i)
		spotBanned[cell] = true
		return true
	return false


# 解除手工标记 , 供钓鱼收竿使用 , 鱼窝本身留在水里仍可再次使用 .
func ReleaseSpot(cell: Vector2i) -> void:
	# 查找指定格子的鱼窝 .
	for _rawSpot in fishSpots:
		# 当前鱼窝数据 .
		var _spot: Dictionary = _rawSpot
		if (_spot["cell"] as Vector2i) == cell:
			_spot["manual"] = false
			return


# 把鱼竿甩到鱼窝时 , 这窝鱼停止跳出水面 , 计时冻结等待咬钩 .
func HoldSpot(cell: Vector2i) -> bool:
	# 查找要停跳的鱼窝 .
	for _rawSpot in fishSpots:
		# 当前鱼窝数据 .
		var _spot: Dictionary = _rawSpot
		if (_spot["cell"] as Vector2i) == cell:
			_spot["held"] = true
			_spot["holdCd"] = 0.0
			return true
	return false


# 收竿或离开鱼窝时解除停跳 , 进入静默期 .
func ReleaseHold(cell: Vector2i) -> void:
	# 查找要恢复跳跃的鱼窝 .
	for _rawSpot in fishSpots:
		# 当前鱼窝数据 .
		var _spot: Dictionary = _rawSpot
		if (_spot["cell"] as Vector2i) != cell:
			continue
		if not bool(_spot.get("held", false)):
			return
		_spot["held"] = false
		_spot["holdCd"] = FISH_RESUME_CD
		# 调整每条鱼的起跳计时 .
		for _rawFish in _spot["fish"]:
			# 当前鱼数据 .
			var _fish: Dictionary = _rawFish
			_fish["next"] = maxf(float(_fish["next"]), 0.0) + randf_range(0.0, 2.0)
		return


# 设置咬钩状态 , 水面标记切换为急促翻腾模式 .
func SetBite(cell: Vector2i, on: bool) -> void:
	# 查找要切换咬钩状态的鱼窝 .
	for _rawSpot in fishSpots:
		# 当前鱼窝数据 .
		var _spot: Dictionary = _rawSpot
		if (_spot["cell"] as Vector2i) != cell:
			continue
		# 当前鱼窝的水面标记 .
		var _marker: Variant = _spot.get("marker", null)
		if _marker != null and is_instance_valid(_marker):
			_marker.call("SetBite", on)
		return


# 逐帧推进每条鱼的起跳计时 , 鱼窝内冷却和跳跃动画 .
func UpdateFishJump(delta: float) -> void:
	if map.is_empty() or MapRoot == null or ObjectsLayer == null:
		return
	fishRebuild -= delta
	if fishRebuild <= 0.0:
		fishRebuild = FISH_SPOT_REBUILD
		RefreshFishSpots()
	# 逐窝推进跳鱼计时 .
	for _rawSpot in fishSpots:
		# 当前鱼窝数据 .
		var _spot: Dictionary = _rawSpot
		# 鱼竿在窝上时 , 这窝鱼不跳 , 所有计时冻结 .
		if bool(_spot.get("held", false)):
			continue
		# 收竿后的静默期内 , 时钟照常走 , 但这窝鱼不跳 .
		var _holdCd := float(_spot.get("holdCd", 0.0))
		if _holdCd > 0.0:
			_spot["holdCd"] = maxf(_holdCd - delta, 0.0)
			continue
		# 当前鱼窝的世界坐标 .
		var _at := WORLD_LOGIC.CellCenter(_spot["cell"], MapH, tile)
		# 鱼窝刚跳过一条后进入冷却 , 第二条不能在同一时刻起跳 .
		var _cool := float(_spot["cool"]) - delta
		# 逐条处理窝里的鱼 .
		for _rawFish in _spot["fish"]:
			# 当前鱼数据 .
			var _fish: Dictionary = _rawFish
			# 距下次起跳的剩余秒数 .
			var _next := float(_fish["next"]) - delta
			if _next > 0.0:
				_fish["next"] = _next
				continue
			if _cool > 0.0:
				_fish["next"] = _cool + randf_range(0.4, 2.6)
				continue
			# 当前鱼跃特效节点 .
			var _fx = _fish["fx"]
			# 特效节点无效时推迟下次起跳 .
			if _fx == null or not is_instance_valid(_fx):
				_fish["next"] = FISH_GAP_MIN
				continue
			# 特效还在播放时短延迟后再检查 .
			if _fx.IsBusy():
				_fish["next"] = 0.3
				continue
			# 重置下次起跳时间并可能触发跳跃 .
			_fish["next"] = randf_range(FISH_GAP_MIN, FISH_GAP_MAX) * float(_fish["temp"])
			_cool = randf_range(FISH_SPOT_COOL_MIN, FISH_SPOT_COOL_MAX)
			_fx.position = _at
			_fx.Play(1.0 if randf() < 0.5 else -1.0)
		_spot["cool"] = maxf(_cool, 0.0)


# 重铺鱼窝 , 以镜头中心扫描一圈岸边水格 , 按格子哈希稀疏创建鱼窝 , 并收回出圈的鱼窝 .
func RefreshFishSpots() -> void:
	if map.is_empty() or MapRoot == null or MapClip == null:
		return
	# 镜头中心所在格 .
	var _center := CameraCenterCell()
	if _center.x < 0:
		return
	# 重铺鱼窝的扫描半径 .
	var _radius := ScreenCellRadius() + 2
	# 当前遍历的鱼窝下标 .
	var _index := fishSpots.size() - 1
	while _index >= 0:
		# 当前鱼窝数据 .
		var _spot: Dictionary = fishSpots[_index]
		# 当前鱼窝格子坐标 .
		var _cell: Vector2i = _spot["cell"]
		if not _spot.get("manual", false):
			# 鱼窝到镜头中心的切比雪夫距离 .
			var _d := maxi(absi(_cell.x - _center.x), absi(_cell.y - _center.y))
			if _d > _radius + 2:
				ReleaseSpotFish(_spot)
				fishSpots.remove_at(_index)
		_index -= 1
	# 已有鱼窝的格子列表 .
	var _others: Array = []
	# 收集现有鱼窝格子 .
	for _rawSpot in fishSpots:
		_others.append((_rawSpot as Dictionary)["cell"])
	# 本次新增鱼窝数量 .
	var _added := 0
	# 视野内可用的备选水格 .
	var _fallback: Array = []
	# 遍历扫描范围的行 .
	for _y in range(_center.y - _radius, _center.y + _radius + 1):
		# 遍历扫描范围的列 .
		for _x in range(_center.x - _radius, _center.x + _radius + 1):
			# 当前扫描到的格子 .
			var _cell := Vector2i(_x, _y)
			if spotBanned.has(_cell) or HasSpot(_cell):
				continue
			if not Water4(_cell):
				continue
			_fallback.append(_cell)
			# 鱼点只铺在岸外水带 , 鱼和陆地隔 1 到 3 格水 , 贴岸浅水格不跳 ,
			# 更远的水心全是雾 , 放了也看不见 .
			if not ShoreWater(_cell):
				continue
			if NearAnyFishSpot(_cell, _others, FISH_SPOT_MIN):
				continue
			# 按格子哈希固定抽样 , 约每 8 个岸边水格取 1 个 , 同一片岸铺过后会一直保留 ,
			# 不会每次重铺时随机漏掉一块 .
			if absi(hash(_cell)) % 8 != 0:
				continue
			_others.append(_cell)
			fishSpots.append(MakeFishSpot(_cell))
			_added += 1
	# 已探索水面至少保证 3 个鱼窝 , 避免开局那一小片水域只剩一条鱼 .
	var _exploredHave := 0
	# 统计已探索水面上的鱼窝数量 .
	for _rawSpot in fishSpots:
		# 当前鱼窝格子 .
		var _spotCell: Vector2i = (_rawSpot as Dictionary)["cell"]
		if CellExplored(_spotCell):
			_exploredHave += 1
	if _exploredHave < 3:
		# 已探索的岸边水格候选 .
		var _exploredPicks: Array = []
		# 筛选已探索的岸边水格 .
		for _rawCell in _fallback:
			# 当前候选格子 .
			var _cell: Vector2i = _rawCell
			if CellExplored(_cell) and ShoreWater(_cell):
				_exploredPicks.append(_cell)
		_exploredPicks.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return Vector2(a - _center).length_squared() < Vector2(b - _center).length_squared())
		# 按距离补足保底鱼窝 .
		for _rawCell in _exploredPicks:
			if _exploredHave >= 3:
				break
			# 当前候选格子 .
			var _cell: Vector2i = _rawCell
			# 已探索水面本来就小 , 保底鱼窝使用 2 格间距 , 3 个鱼窝才能放进开局那片水 .
			if HasSpot(_cell) or NearAnyFishSpot(_cell, _others, 2.0):
				continue
			_others.append(_cell)
			fishSpots.append(MakeFishSpot(_cell))
			_exploredHave += 1
			_added += 1
	if _added > 0 and resort.is_valid():
		resort.call()


# 判断这格水是否已探索 , 保底鱼窝只落在玩家看得见的水面上 .
func CellExplored(cell: Vector2i) -> bool:
	if FogLayer == null or not is_instance_valid(FogLayer):
		return false
	if not FogLayer.has_method("IsExplored"):
		return false
	return bool(FogLayer.IsExplored(cell))


# 窄水也算水 , 本格是水 , 上下左右至少有一个相邻水格 , 用于粗略判断是否属于水域 .
func Water4(cell: Vector2i) -> bool:
	if WORLD_LOGIC.TerrainAt(map, cell) != ADVENTURE_MODEL_DEFINE.WATER:
		return false
	# 检查上下左右相邻格 .
	for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if WORLD_LOGIC.TerrainAt(map, cell + _dir) == ADVENTURE_MODEL_DEFINE.WATER:
			return true
	return false


# 判断本格是否属于岸外水带 , 要求本格是水 .
func ShoreWater(cell: Vector2i) -> bool:
	if WORLD_LOGIC.TerrainAt(map, cell) != ADVENTURE_MODEL_DEFINE.WATER:
		return false
	if LandWithin(cell, FISH_SHORE_GAP_MIN):
		return false
	return LandWithin(cell, FISH_SHORE_GAP_MAX + 1)


# 判断该格切比雪夫半径内是否有陆地 , 包含半径圈 .
func LandWithin(cell: Vector2i, radius: int) -> bool:
	# 遍历纵向偏移 .
	for _dy in range(-radius, radius + 1):
		# 遍历横向偏移 .
		for _dx in range(-radius, radius + 1):
			# 当前探测格子 .
			var _probe := cell + Vector2i(_dx, _dy)
			if not WORLD_LOGIC.InBounds(_probe, MapW, MapH):
				continue
			if WORLD_LOGIC.TerrainAt(map, _probe) != ADVENTURE_MODEL_DEFINE.WATER:
				return true
	return false


# 计算镜头中心所在的格子 , 先把屏幕中心换算成世界像素 , 再反解格子坐标 .
func CameraCenterCell() -> Vector2i:
	# 镜头中心对应的世界像素坐标 .
	var _px: Vector2 = (-MapRoot.position + MapClip.size * 0.5) / CameraZoom
	return WORLD_LOGIC.CellAt(_px, MapW, MapH, tile)


# 估算当前画面覆盖的格子半径 , 取横纵半径较大值并留出余量 .
func ScreenCellRadius() -> int:
	# 当前画面覆盖的世界像素尺寸 .
	var _view := MapClip.size / CameraZoom
	# 横向覆盖的格子半径 .
	var _rx := int(ceil(_view.x / (2.0 * tile.x)))
	# 纵向覆盖的格子半径 .
	var _ry := int(ceil(_view.y / (2.0 * tile.y)))
	return maxi(6, maxi(_rx, _ry) + 3)


# 判断格子与已有鱼窝的距离是否足够远 .
func NearAnyFishSpot(cell: Vector2i, others: Array, limit: float) -> bool:
	# 检查与已有鱼窝的距离 .
	for _raw in others:
		if Vector2(cell - (_raw as Vector2i)).length() <= limit:
			return true
	return false


# 创建一个鱼窝及其鱼列表和水面标记 .
func MakeFishSpot(cell: Vector2i) -> Dictionary:
	# 鱼窝里的鱼列表 .
	var _fish: Array = []
	# 鱼窝中心的世界坐标 .
	var _at := WORLD_LOGIC.CellCenter(cell, MapH, tile)
	# 按数量生成鱼窝里的鱼 .
	for _i in range(randi_range(FISH_PER_SPOT_MIN, FISH_PER_SPOT_MAX)):
		# 起跳时刻先随机铺开，每条再给一个自己的节奏倍率，
		# 不然一个窝里的几条鱼会永远齐步跳。
		var _fx := TakeFishNode()
		if _fx == null:
			# 并发到顶（实例槽上限）：这个窝少几条鱼，水面标记照留。
			break
		_fx.position = _at
		_fish.append({
			"fx": _fx,
			"next": randf_range(0.0, FISH_WAKE_MAX),
			"temp": randf_range(FISH_TEMP_MIN, FISH_TEMP_MAX),
		})
	return { "cell": cell, "fish": _fish, "cool": 0.0, "marker": MakeSpotMarker(_at, cell),
		"held": false, "holdCd": 0.0 }


# 创建水面涟漪标记 , 和鱼跳使用同一层序 .
func MakeSpotMarker(at: Vector2, cell: Vector2i) -> Node2D:
	if ObjectsLayer == null:
		return null
	# 新建的水面标记 .
	var _marker := FISH_MARKER.new()
	_marker.name = "FishSpotMark"
	_marker.position = at
	_marker.set_meta("fishFx", true)
	ObjectsLayer.add_child(_marker)
	if cell == hoverCell:
		_marker.call("SetHighlighted", true)
	return _marker


# 调试账本 , 供聊天命令 fish 使用 . 按当前镜头重铺一次 , 返回版本 , 岸带水格数 , 鱼窝数 , 并让视野内所有鱼立刻起跳 .
func DebugReport() -> Dictionary:
	if map.is_empty() or MapRoot == null or MapClip == null:
		return {"rev": BUILD_REV, "candidates": 0, "spots": 0,
			"inViewCandidates": 0, "jumped": 0}
	RefreshFishSpots()
	# 视野内可立窝的水格数量 .
	var _inView := 0
	# 镜头中心所在格 .
	var _center := CameraCenterCell()
	# 调试扫描半径 .
	var _radius := ScreenCellRadius()
	if _center.x >= 0:
		# 遍历扫描范围的行 .
		for _y in range(_center.y - _radius, _center.y + _radius + 1):
			# 遍历扫描范围的列 .
			for _x in range(_center.x - _radius, _center.x + _radius + 1):
				# 当前扫描到的格子 .
				var _cell := Vector2i(_x, _y)
				if Water4(_cell) and ShoreWater(_cell):
					_inView += 1
	# 本次触发跳跃的鱼数量 .
	var _jumped := 0
	# 遍历全部鱼窝 .
	for _rawSpot in fishSpots:
		# 当前鱼窝数据 .
		var _spot: Dictionary = _rawSpot
		# 当前鱼窝的世界坐标 .
		var _at := WORLD_LOGIC.CellCenter(_spot["cell"], MapH, tile)
		# 逐条检查窝里的鱼 .
		for _rawFish in _spot["fish"]:
			# 当前鱼跃特效节点 .
			var _fx = (_rawFish as Dictionary)["fx"]
			if _fx == null or not is_instance_valid(_fx) or _fx.IsBusy():
				continue
			_fx.position = _at
			_fx.Play(1.0 if randf() < 0.5 else -1.0)
			_jumped += 1
	return {"rev": BUILD_REV, "candidates": _inView, "spots": fishSpots.size(),
		"inViewCandidates": _inView, "jumped": _jumped}


# 从空闲列表取一个鱼节点 , 空闲列表为空时新建 .
func TakeFishNode() -> Node2D:
	while not fishFree.is_empty():
		# 从空闲表取出的鱼节点 .
		var _fx := fishFree.pop_back() as Node2D
		if _fx != null and is_instance_valid(_fx):
			return _fx
	# 新建前检查并发上限 , 每个鱼跃节点约占 67 个实例槽 , 超过硬件 4096 会每帧报错并卡绘制 .
	# 到顶就返回 null , 鱼点保留水面标记 , 不播放跳跃动画 .
	if liveFishNodes >= FISH_INSTANCE_CAP:
		return null
	# 新建的鱼跃节点 .
	var _node := FISH_FX.new()
	_node.name = "FishJump"
	# 鱼和景物使用同一套层序 , 由物件流式件按 Y 排序写入 z , 迷雾层级会盖住所有物件 .
	# 未探索水面上的鱼会被雾遮住 , 和树或山保持一致 .
	_node.set_meta("fishFx", true)
	ObjectsLayer.add_child(_node)
	liveFishNodes += 1
	return _node


# 回收一个鱼窝里的全部鱼节点并释放水面标记 .
func ReleaseSpotFish(spot: Dictionary) -> void:
	# 当前鱼窝的水面标记 .
	var _marker = spot.get("marker", null)
	if _marker != null and is_instance_valid(_marker):
		_marker.queue_free()
	# 逐条回收鱼节点 .
	for _rawFish in spot["fish"]:
		# 当前鱼跃特效节点 .
		var _fx = (_rawFish as Dictionary)["fx"]
		if _fx == null or not is_instance_valid(_fx):
			continue
		_fx.visible = false
		fishFree.append(_fx)
