class_name WorldLogic
extends RefCounted

# 世界视图纯逻辑,涵盖等距投影与反投影,可见格矩形,寻路和迈步规则,行走范围 BFS,迷雾新揭开格,走路摆动相位,小地图与大图比例以及纹理居中矩形
@warning_ignore("shadowed_global_identifier")
# 预加载冒险模型定义脚本,提供地形等常量
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

# 八个方向的邻格偏移,含斜向移动
const NEIGHBORS := [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]


# ------------------------------------------------------------------ 九宫格块

# 每 32 格一块，块坐标由格坐标右移 5 位得到。
const BLOCK_SIZE := 32
# 块坐标的右移位数
const BLOCK_SHIFT := 5

# NPC 与野怪共用的活跃窗口半径，单位为块。
const activeWindowBlocks := 1


static func activeWindowRadius(settings: Dictionary) -> int:
	var value: Variant = settings.get("worldActiveWindowBlocks", activeWindowBlocks)
	if value is int or value is float:
		return maxi(int(value), 0)
	return activeWindowBlocks


# 求格子所在的块坐标
static func BlockOfCell(cell: Vector2i) -> Vector2i:
	return Vector2i(cell.x >> BLOCK_SHIFT, cell.y >> BLOCK_SHIFT)


# ------------------------------------------------------------------ 等距格几何

# 判断格子是否在地图边界内
static func InBounds(cell: Vector2i, mapW: int, mapH: int) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < mapW and cell.y < mapH


# 读取格子地形,越界按 0 处理
static func TerrainAt(map: Dictionary, cell: Vector2i) -> int:
	# 取出地图的行列表,缺省按空数组处理
	var _tiles: Array = map.get("tiles", [])
	if cell.y < 0 or cell.y >= _tiles.size():
		return 0
	# 取出目标行,行内越界由下面的列检查兜底
	var _row: Array = _tiles[cell.y]
	if cell.x < 0 or cell.x >= _row.size():
		return 0
	return int(_row[cell.x])


# 按地形和格子坐标算森林树哈希,非森林或未命中返回负一
static func ForestTreeHashOf(terrain: int, cell: Vector2i) -> int:
	if terrain != ADVENTURE_MODEL_DEFINE.FOREST:
		return -1
	# 用格坐标做哈希混合,得到稳定的非负树哈希
	var _treeHash := absi((cell.x * 2654435761) ^ (cell.y * 40503))
	if _treeHash % 100 >= 65:
		return -1
	return _treeHash


# 读取地图地形后计算森林树哈希
static func ForestTreeHash(mapData: Dictionary, cell: Vector2i) -> int:
	return ForestTreeHashOf(TerrainAt(mapData, cell), cell)


# 求格子中心的世界像素坐标
static func CellCenter(cell: Vector2i, mapH: int, tile: Vector2) -> Vector2:
	return Vector2(
		(cell.x - cell.y) * tile.x * 0.5 + mapH * tile.x * 0.5,
		(cell.x + cell.y) * tile.y * 0.5 + tile.y * 0.5
	)


# 把世界像素反向投影成格子坐标,出界时两坐标都返回负一
static func CellAt(local: Vector2, mapW: int, mapH: int, tile: Vector2) -> Vector2i:
	# 先算出未取整的浮点格坐标
	var _cellPos := CellAtFloat(local, mapH, tile)
	# 再四舍五入到最近的整格
	var _cell := Vector2i(roundi(_cellPos.x), roundi(_cellPos.y))
	if not InBounds(_cell, mapW, mapH):
		return Vector2i(-1, -1)
	return _cell


# 把世界像素反向投影成浮点格坐标且不取整,供移动中的连续位置使用
static func CellAtFloat(local: Vector2, mapH: int, tile: Vector2) -> Vector2:
	# 减掉等距投影的原点偏移,得到相对原点坐标
	var _u := local - Vector2(mapH * tile.x * 0.5, tile.y * 0.5)
	# 用逆投影公式解出格坐标 x
	var _x := (_u.x / (tile.x * 0.5) + _u.y / (tile.y * 0.5)) * 0.5
	# 用逆投影公式解出格坐标 y
	var _y := (_u.y / (tile.y * 0.5) - _u.x / (tile.x * 0.5)) * 0.5
	return Vector2(_x, _y)


# 求英雄棋子左上角位置,站在格子中心且底边贴住格子
static func HeroPos(cell: Vector2i, mapH: int, tile: Vector2, heroSize: Vector2) -> Vector2:
	return CellCenter(cell, mapH, tile) - Vector2(heroSize.x * 0.5, heroSize.y - 6.0)


# 求镜头位置,让英雄脚底落在裁剪区域中心
static func CameraPos(cell: Vector2i, mapH: int, tile: Vector2, heroSize: Vector2,
		zoom: float, clipSize: Vector2) -> Vector2:
	# 由英雄左上角位置换算出站在格子中心的脚底点
	var _feet := HeroPos(cell, mapH, tile, heroSize) + Vector2(heroSize.x * 0.5, heroSize.y - 6.0)
	return clipSize * 0.5 - _feet * zoom


# 求视野覆盖到的格矩形,含四周余量,供流式加载使用
static func VisibleCellRect(rootPosition: Vector2, clipSize: Vector2, mapW: int, mapH: int,
		tile: Vector2, zoom: float, margin: int) -> Rect2i:
	# 缩放倒数,用来把屏幕裁剪区域换算回世界坐标
	var _inv := 1.0 / zoom
	# 根节点反向偏移后得到的世界视野矩形
	var _view := Rect2(-rootPosition * _inv, clipSize * _inv)
	# 记录视野四角反投影后的格坐标范围下界
	var _minX := INF
	# 记录视野四角反投影后的格坐标范围上界
	var _maxX := -INF
	# 记录格坐标 y 方向的范围下界
	var _minY := INF
	# 记录格坐标 y 方向的范围上界
	var _maxY := -INF
	# 遍历视野矩形的四个角,逐个反投影
	for _corner in [
		_view.position,
		_view.position + Vector2(_view.size.x, 0.0),
		_view.position + Vector2(0.0, _view.size.y),
		_view.position + _view.size,
	]:
		# 当前角的屏幕世界坐标横分量
		var _px: float = _corner.x
		# 当前角的屏幕世界坐标纵分量
		var _py: float = _corner.y
		# 减去原点横偏移后除以半格宽
		var _a: float = (_px - mapH * tile.x * 0.5) / (tile.x * 0.5)
		# 减去原点纵偏移后除以半格高
		var _b: float = (_py - tile.y * 0.5) / (tile.y * 0.5)
		_minX = minf(_minX, (_a + _b) * 0.5)
		_maxX = maxf(_maxX, (_a + _b) * 0.5)
		_minY = minf(_minY, (_b - _a) * 0.5)
		_maxY = maxf(_maxY, (_b - _a) * 0.5)
	# 最小格 x 向下取整并留出余量,再夹到地图范围内
	var _x0 := clampi(floori(_minX) - margin, 0, mapW - 1)
	# 最小格 y 同样向下取整并夹到地图范围
	var _y0 := clampi(floori(_minY) - margin, 0, mapH - 1)
	# 最大格 x 向上取整并留出余量,再夹到地图范围内
	var _x1 := clampi(ceili(_maxX) + margin, 0, mapW - 1)
	# 最大格 y 同样向上取整并夹到地图范围
	var _y1 := clampi(ceili(_maxY) + margin, 0, mapH - 1)
	return Rect2i(_x0, _y0, maxi(_x1 - _x0 + 1, 0), maxi(_y1 - _y0 + 1, 0))


# 求物件立绘左上角,底部对齐格子中心,按物件类型留出不同抬升
static func ObjectPos(cell: Vector2i, size: Vector2, objectType: String,
		mapH: int, tile: Vector2) -> Vector2:
	# 先取格子中心点
	var _center := CellCenter(cell, mapH, tile)
	# 默认抬升为 0,各物件类型再按需调整
	var _lift := 0.0
	match objectType:
		"town":
			_lift = 0.0
		"mine":
			_lift = 0.0
		"monster":
			_lift = 16.0
		# 资源点和宝箱稍微抬起,避免和地面图案重叠
		"resource", "chest":
			_lift = 10.0
		"mountain":
			_lift = 0.0
		"rock":
			_lift = 0.0
		"tree":
			_lift = 6.0
	return _center - Vector2(size.x * 0.5, size.y - _lift)


# 把贴图按比例缩放居中放进控件矩形,没有贴图时直接返回控件区域
static func FitTexture(controlSize: Vector2, texture: Texture2D, offset: Vector2) -> Rect2:
	# 贴图尺寸,没有贴图时保持 0
	var _texSize := Vector2.ZERO
	if texture != null:
		_texSize = texture.get_size()
	if _texSize.x <= 0.0 or _texSize.y <= 0.0:
		return Rect2(offset, controlSize)
	# 取横纵缩放比例里较小的一个,保证贴图完整放下
	var _fit := minf(controlSize.x / _texSize.x, controlSize.y / _texSize.y)
	# 按比例缩放后的实际绘制尺寸
	var _drawn := _texSize * _fit
	return Rect2(offset + (controlSize - _drawn) * 0.5, _drawn)


# 求采样点的包围盒并向外扩 2 像素
static func PointsBounds(points: PackedVector2Array) -> Rect2:
	# 用第一个点初始化包围盒
	var _rect := Rect2(points[0], Vector2.ZERO)
	# 逐个点扩展包围盒
	for _point in points:
		_rect = _rect.expand(_point)
	return _rect.grow(2.0)


# ------------------------------------------------------------------ 迈步 / 寻路 / 行走范围

# 判断两格之间是否属于城门通道的一步
static func IsGateStep(a: Vector2i, b: Vector2i, gatePairs: Array) -> bool:
	# 遍历所有城门通道格对
	for _raw in gatePairs:
		# 当前通道格对
		var _pair: Array = _raw
		if (_pair[0] == a and _pair[1] == b) or (_pair[0] == b and _pair[1] == a):
			return true
	return false


# 判断世界走动规则下能否从一格迈到另一格
static func CanStep(from: Vector2i, to: Vector2i, grid: AStarGrid2D, gatePairs: Array,
		mapW: int, mapH: int) -> bool:
	if not InBounds(to, mapW, mapH) or grid.is_point_solid(to):
		return false
	# 斜向迈步时额外检查两侧拐角,城门通道可以直接穿过
	if from.x != to.x and from.y != to.y:
		if IsGateStep(from, to, gatePairs):
			return true
		if grid.is_point_solid(Vector2i(to.x, from.y)) or grid.is_point_solid(Vector2i(from.x, to.y)):
			return false
	return true


# 默认的等距格尺寸,宽 176 像素,高 88 像素
const DEFAULT_TILE := Vector2(176.0, 88.0)


# 求一步跨到相邻格在屏幕上的像素长度
static func StepPixels(step: Vector2i, tile: Vector2) -> float:
	return Vector2(step.x * tile.x * 0.5 - step.y * tile.x * 0.5,
		step.x * tile.y * 0.5 + step.y * tile.y * 0.5).length()


# 用 A* 求从起点到终点的完整路径,找不到返回空数组
static func FindPath(from: Vector2i, to: Vector2i, grid: AStarGrid2D, gatePairs: Array,
		map: Dictionary, mapW: int, mapH: int, tile := DEFAULT_TILE, nodeBudget := -1) -> Array:
	if from == to:
		return [from]
	if not InBounds(from, mapW, mapH) or not InBounds(to, mapW, mapH) or grid.is_point_solid(to):
		return []
	# 终点格的世界像素坐标,供启发估价使用
	var _targetPx := CellCenter(to, mapH, tile)
	# 小根堆形式的开放列表,元素为估价,已走代价和格坐标
	var _open: Array = []
	# 记录各格已知的最小代价,起点代价为 0
	var _bestG: Dictionary = {from: 0.0}
	# 记录每格的前驱格,用于回溯路径
	var _came: Dictionary = {}
	# 已展开的格子数,用于限制单次搜索规模
	var _expanded := 0
	HeapPush(_open, [0.0, 0.0, from])
	while not _open.is_empty():
		# 取出估价最小的待展开项
		var _item: Array = HeapPop(_open)
		# 待展开的格子
		var _cell: Vector2i = _item[2]
		# 到该格的实际代价
		var _g: float = _item[1]
		if _cell == to:
			# 从终点开始回溯路径
			var _path: Array = [to]
			# 回溯游标,沿前驱一路退回起点
			var _cursor := to
			while _came.has(_cursor):
				_cursor = _came[_cursor]
				_path.push_front(_cursor)
			return _path
		# 检查单次搜索的展开次数预算,超出就放弃这条路径
		if nodeBudget > 0:
			_expanded += 1
			if _expanded > nodeBudget:
				return []
		if _g > float(_bestG.get(_cell, INF)):
			continue
		# 枚举八个方向的邻格
		for _raw in NEIGHBORS:
			# 当前方向偏移
			var _dir: Vector2i = _raw
			# 要尝试的下一格
			var _next := _cell + _dir
			if not CanStep(_cell, _next, grid, gatePairs, mapW, mapH):
				continue
			# 迈一步在屏幕上的像素长度
			var _step := StepPixels(_dir, tile)
			if TerrainAt(map, _next) == ADVENTURE_MODEL_DEFINE.FOREST:
				_step *= 2.0
			# 经过这条边到达下一格的新代价
			var _ng := _g + _step
			if _ng >= float(_bestG.get(_next, INF)):
				continue
			_bestG[_next] = _ng
			_came[_next] = _cell
			# 直线距离是路径长度的下界,拿它当估价不会高估,保证 A* 找到最短路径
			var _h := CellCenter(_next, mapH, tile).distance_to(_targetPx)
			HeapPush(_open, [_ng + _h, _ng, _next])
	return []


# 把新元素压入二叉小根堆,键值取元素第一项
static func HeapPush(heap: Array, item: Array) -> void:
	heap.append(item)
	# 新元素先放到堆尾,再向上调整
	var _i: int = heap.size() - 1
	while _i > 0:
		# 父节点下标
		var _parent: int = (_i - 1) >> 1
		if float(heap[_parent][0]) <= float(item[0]):
			break
		heap[_i] = heap[_parent]
		_i = _parent
	heap[_i] = item


# 弹出并返回堆顶的最小元素,再重建堆序
static func HeapPop(heap: Array) -> Array:
	# 堆顶就是最小元素,先记下来
	var _top: Array = heap[0]
	# 取出堆尾元素,用来补到堆顶
	var _last: Array = heap.pop_back()
	if not heap.is_empty():
		# 从堆顶开始向下调整
		var _i: int = 0
		# 调整前的堆大小
		var _size: int = heap.size()
		while true:
			# 左孩子下标
			var _left: int = _i * 2 + 1
			if _left >= _size:
				break
			# 右孩子下标
			var _right: int = _left + 1
			# 默认选较小的左孩子,右孩子更小时再换
			var _child: int = _left
			if _right < _size and float(heap[_right][0]) < float(heap[_left][0]):
				_child = _right
			if float(heap[_child][0]) >= float(_last[0]):
				break
			heap[_i] = heap[_child]
			_i = _child
		heap[_i] = _last
	return _top


# ------------------------------------------------------------------ 视野窗口寻路

# 初始化视野窗口内的寻路状态,出发格无效或等于点击格时直接完成
static func WindowSearchBegin(from: Vector2i, click: Vector2i, grid: AStarGrid2D,
		gatePairs: Array, map: Dictionary, mapW: int, mapH: int, window: Rect2i,
		tile := DEFAULT_TILE, maxExpanded := -1) -> Dictionary:
	# 点击格的世界像素坐标
	var _clickPx := CellCenter(click, mapH, tile)
	# 出发格中心像素坐标
	var _fromPx := CellCenter(from, mapH, tile)
	# 点击格必须在地图内,在窗口内且不是实心才作为目标
	var _goalOk := InBounds(click, mapW, mapH) and window.has_point(click) \
		and not grid.is_point_solid(click)
	# 开放列表,存放估价,已走代价和格坐标
	var _open: Array = []
	# 搜索状态字典,保存地图,规则,窗口,进度与结果
	var _state := {
		# 寻路网格和城门通道规则
		"grid": grid,
		"gates": gatePairs,
		"map": map,
		# 地图尺寸和等距格尺寸
		"w": mapW,
		"h": mapH,
		"tile": tile,
		"window": window,
		# 出发格和点击格相关数据
		"from": from,
		"click": click,
		"clickPx": _clickPx,
		"fromPx": _fromPx,
		"fromClick": _fromPx.distance_to(_clickPx),
		# 目标是否有效以及对应的坐标
		"hasGoal": _goalOk,
		"goal": click if _goalOk else Vector2i(-1, -1),
		"goalPx": _clickPx,
		# 搜索过程的开放列表和已知代价
		"open": _open,
		"bestG": {from: 0.0},
		"came": {},
		"visited": [],
		"expanded": 0,
		# 搜索预算和完成标志
		"maxExpanded": maxExpanded,
		"done": false,
		"path": [],
		"target": Vector2i(-1, -1),
		"fallback": false,
	}
	# 出发格无效或不在窗口内时直接结束,不再展开
	if not InBounds(from, mapW, mapH) or not window.has_point(from):
		_state["done"] = true
		return _state
	if from == click:
		_state["done"] = true
		_state["path"] = [from]
		_state["target"] = from
		return _state
	# 起点估价,只有目标有效时才用两点直线距离
	var _h0 := _fromPx.distance_to(_clickPx) if _goalOk else 0.0
	HeapPush(_open, [_h0, 0.0, from])
	return _state


# 在时间预算内推进一帧窗口寻路,到达目标或预算耗尽时结束
static func WindowSearchStep(state: Dictionary, budgetUsec: int) -> bool:
	if bool(state["done"]):
		return true
	# 取出开放列表
	var _open: Array = state["open"]
	# 已走过的最小代价表
	var _bestG: Dictionary = state["bestG"]
	# 前驱格记录,用于回溯路径
	var _came: Dictionary = state["came"]
	# 已经弹出过的格子,供收尾阶段挑选
	var _visited: Array = state["visited"]
	# 寻路用的网格
	var _grid: AStarGrid2D = state["grid"]
	# 可穿行的城门通道格对
	var _gates: Array = state["gates"]
	# 地图数据,用来判断森林地形
	var _map: Dictionary = state["map"]
	# 地图宽度
	var _w: int = int(state["w"])
	# 地图高度
	var _h: int = int(state["h"])
	# 等距格尺寸
	var _tile: Vector2 = state["tile"]
	# 允许搜索的视野窗口矩形
	var _window: Rect2i = state["window"]
	# 出发格
	var _from: Vector2i = state["from"]
	# 最终目标格,没有目标时为负一
	var _goal: Vector2i = state["goal"]
	# 目标格的像素坐标
	var _goalPx: Vector2 = state["goalPx"]
	# 本次搜索是否存在有效目标
	var _hasGoal := bool(state["hasGoal"])
	# 已经展开的格数
	var _expanded := int(state["expanded"])
	# 本帧的时间截止点,预算至少 1 微秒
	var _deadline := Time.get_ticks_usec() + maxi(budgetUsec, 1)
	while not _open.is_empty():
		# 弹出估价最小的待展开项
		var _item: Array = HeapPop(_open)
		# 待展开的格子
		var _cell: Vector2i = _item[2]
		# 到该格的已走代价
		var _g: float = _item[1]
		if _g > float(_bestG.get(_cell, INF)):
			continue
		_expanded += 1
		# 到达目标格就把回溯出的路径写进状态并结束
		if _hasGoal and _cell == _goal:
			state["expanded"] = _expanded
			state["done"] = true
			state["target"] = _goal
			state["path"] = WindowBuildPath(_came, _from, _goal)
			return true
		_visited.append(_cell)
		# 展开次数上限,小于等于 0 表示不限制
		var _cap := int(state["maxExpanded"])
		if _cap > 0 and _expanded >= _cap:
			# 展开预算用尽后不再铺新前沿,改从已弹出的可达格里挑比出发更靠近点击的格子收尾
			state["expanded"] = _expanded
			WindowFinishFallback(state)
			return true
		# 枚举八个方向的邻格
		for _raw in NEIGHBORS:
			# 当前方向偏移
			var _dir: Vector2i = _raw
			# 要尝试的下一格
			var _next := _cell + _dir
			if not _window.has_point(_next):
				continue
			if not CanStep(_cell, _next, _grid, _gates, _w, _h):
				continue
			# 迈一步的屏幕像素长度
			var _step := StepPixels(_dir, _tile)
			if TerrainAt(_map, _next) == ADVENTURE_MODEL_DEFINE.FOREST:
				_step *= 2.0
			# 到达下一格的新代价
			var _ng := _g + _step
			if _ng >= float(_bestG.get(_next, INF)):
				continue
			_bestG[_next] = _ng
			_came[_next] = _cell
			# 启发估价,没有目标时保持 0
			var _estimate := 0.0
			if _hasGoal:
				_estimate = CellCenter(_next, _h, _tile).distance_to(_goalPx)
			HeapPush(_open, [_ng + _estimate, _ng, _next])
		# 超出本帧时间预算就停下,等下一帧继续
		if Time.get_ticks_usec() >= _deadline:
			break
	state["expanded"] = _expanded
	if _open.is_empty():
		WindowFinishFallback(state)
	return bool(state["done"])


# 取窗口搜索当前得到的路径
static func WindowSearchPath(state: Dictionary) -> Array:
	# 取出状态里保存的路径,缺省为空数组
	var _path: Array = state.get("path", [])
	return _path


# 取窗口搜索最终选中的目标格
static func WindowSearchTarget(state: Dictionary) -> Vector2i:
	# 取出状态里保存的目标格,缺省为负一
	var _target: Vector2i = state.get("target", Vector2i(-1, -1))
	return _target


# 整理窗口搜索的进度统计,供调试和界面读取
static func WindowSearchStats(state: Dictionary) -> Dictionary:
	# 取已访问格列表,只统计数量
	var _visited: Array = state.get("visited", [])
	# 取当前路径,只统计长度
	var _path: Array = state.get("path", [])
	return {
		"done": bool(state.get("done", false)),
		"expanded": int(state.get("expanded", 0)),
		"visited": _visited.size(),
		# 目标,路径长度和是否回退的统计
		"hasGoal": bool(state.get("hasGoal", false)),
		"target": state.get("target", Vector2i(-1, -1)),
		"pathLen": _path.size(),
		"fallback": bool(state.get("fallback", false)),
	}


# 窗口扫完仍没到点击格时,从已弹出的可达格里挑一个比出发更靠近点击的新目标
static func WindowFinishFallback(state: Dictionary) -> void:
	if bool(state["done"]):
		return
	# 已弹出过的可达格列表
	var _visited: Array = state["visited"]
	# 各格的最小代价表
	var _bestG: Dictionary = state["bestG"]
	# 出发格
	var _from: Vector2i = state["from"]
	# 地图高度
	var _h: int = int(state["h"])
	# 等距格尺寸
	var _tile: Vector2 = state["tile"]
	# 点击格的像素坐标
	var _clickPx: Vector2 = state["clickPx"]
	# 出发格到点击格的基准距离
	var _fromClick := float(state["fromClick"])
	# 选中的新目标格,横坐标为负表示没有更近的格子
	var _best := Vector2i(-1, -1)
	# 当前最佳距离,先以出发到点击的距离为上限
	var _bestDist := _fromClick
	# 距离相同时再比较到达代价
	var _bestCost := INF
	# 遍历所有已弹出的可达格
	for _raw in _visited:
		# 当前候选格
		var _cell: Vector2i = _raw
		if _cell == _from:
			continue
		# 候选格到点击格的距离
		var _d := CellCenter(_cell, _h, _tile).distance_to(_clickPx)
		if _d >= _fromClick - 0.001:
			continue
		# 到达候选格的代价
		var _cost := float(_bestG.get(_cell, INF))
		if _d < _bestDist - 0.001 or (absf(_d - _bestDist) <= 0.001 and _cost < _bestCost):
			_best = _cell
			_bestDist = _d
			_bestCost = _cost
	state["done"] = true
	state["fallback"] = true
	state["target"] = _best
	state["path"] = [] if _best.x < 0 else WindowBuildPath(state["came"], _from, _best)


# 按前驱表从起点回溯出到目标格的路径
static func WindowBuildPath(came: Dictionary, from: Vector2i, to: Vector2i) -> Array:
	if to == from:
		return [from]
	if not came.has(to):
		return []
	# 从终点开始往前回溯
	var _path: Array = [to]
	# 回溯游标
	var _cursor := to
	while _cursor != from:
		if not came.has(_cursor):
			return []
		_cursor = came[_cursor]
		_path.push_front(_cursor)
	return _path


# 按步数上限广度优先算出起点周围的可达范围
static func ComputeMoveRange(start: Vector2i, grid: AStarGrid2D, gatePairs: Array,
		mapW: int, mapH: int, maxRange: int, cellLimit := -1) -> Dictionary:
	# 可达格集合,键为格坐标
	var _result: Dictionary = {}
	# 记录起点到各格的步数,起点为 0 步
	var _depth: Dictionary = {start: 0}
	# 广度优先的待扩展队列
	var _frontier: Array = [start]
	# 队头下标
	var _head := 0
	while _head < _frontier.size():
		if cellLimit > 0 and _result.size() >= cellLimit:
			break
		# 取出队头格子
		var _cell: Vector2i = _frontier[_head]
		_head += 1
		# 到当前格已走的步数
		var _steps := int(_depth.get(_cell, 0))
		if _steps >= maxRange:
			continue
		# 枚举八个方向的邻格
		for _raw in NEIGHBORS:
			# 当前方向偏移
			var _dir: Vector2i = _raw
			# 要尝试的下一格
			var _next := _cell + _dir
			if _depth.has(_next) or not CanStep(_cell, _next, grid, gatePairs, mapW, mapH):
				continue
			_depth[_next] = _steps + 1
			_result[_next] = true
			_frontier.append(_next)
	return _result


# 找出范围图里要描红边的格子,它们紧贴可达格,超出范围且本身实心
static func BlockedEdgeCells(rangeCells: Dictionary, start: Vector2i, grid: AStarGrid2D,
		mapW: int, mapH: int, maxRange: int) -> Dictionary:
	# 需要描红边的格子集合
	var _redCells: Dictionary = {}
	# 遍历所有可达格
	for _rawCell in rangeCells.keys():
		# 当前可达格
		var _cell: Vector2i = _rawCell
		# 检查它的八个邻格
		for _rawDir in NEIGHBORS:
			# 当前方向偏移
			var _dir: Vector2i = _rawDir
			# 邻格位置的边缘格
			var _edge := _cell + _dir
			if not InBounds(_edge, mapW, mapH) or rangeCells.has(_edge) or _redCells.has(_edge):
				continue
			if maxi(absi(_edge.x - start.x), absi(_edge.y - start.y)) > maxRange:
				continue
			if grid.is_point_solid(_edge):
				_redCells[_edge] = true
	return _redCells


# 收集瞭望塔及其背后通道格组成的可穿行对
static func GatePassages(objects: Array, grid: AStarGrid2D, mapW: int, mapH: int,
		passage: Vector2i) -> Array:
	# 收集到的通道格对
	var _pairs: Array = []
	# 遍历地图上的物件
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		# 当前物件字典
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "prop" or str(_obj.get("variant", "")) != "watchtower":
			continue
		# 瞭望塔所在的格子
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		# 瞭望塔背后的通道格
		var _back := _cell + passage
		if not InBounds(_cell, mapW, mapH) or not InBounds(_back, mapW, mapH):
			continue
		if grid.is_point_solid(_cell) or grid.is_point_solid(_back):
			continue
		_pairs.append([_cell, _back])
	return _pairs


# ------------------------------------------------------------------ 水面

# 统计地图上水域面积超过上限的深水格集合
static func DeepWaterCells(map: Dictionary, mapW: int, mapH: int, maxCells: int) -> Dictionary:
	# 记录属于深水区的格子
	var _deep: Dictionary = {}
	# 已访问过的水域格,避免重复搜索
	var _seen: Dictionary = {}
	# 逐行扫描地图
	for _y in range(mapH):
		# 逐列扫描地图
		for _x in range(mapW):
			# 当前扫描到的格子
			var _start := Vector2i(_x, _y)
			if _seen.has(_start) or TerrainAt(map, _start) != ADVENTURE_MODEL_DEFINE.WATER:
				continue
			# 当前水域连通块的格列表
			var _group: Array = [_start]
			_seen[_start] = true
			# 连通块遍历的队头下标
			var _head := 0
			while _head < _group.size():
				# 取出队头水域格
				var _cell: Vector2i = _group[_head]
				_head += 1
				# 只沿上下左右四个方向扩展水域
				for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					# 相邻的待检查格
					var _next: Vector2i = _cell + _dir
					if not InBounds(_next, mapW, mapH) or _seen.has(_next):
						continue
					if TerrainAt(map, _next) != ADVENTURE_MODEL_DEFINE.WATER:
						continue
					_seen[_next] = true
					_group.append(_next)
			if _group.size() > maxCells:
				# 水域连通块超过上限,整块标记为深水
				for _rawCell in _group:
					_deep[_rawCell] = true
	return _deep


# 初始化深水扫描的分帧状态
static func DeepWaterScanBegin(map: Dictionary, mapW: int, mapH: int, maxCells: int) -> Dictionary:
	return {
		"map": map,
		"w": mapW,
		"h": mapH,
		# 地图尺寸和深水格数上限
		"max": maxCells,
		"x": 0,
		"y": 0,
		"active": false,
		"group": [],
		# 扫描游标,连通块进度以及结果容器
		"head": 0,
		"seen": {},
		"deep": {},
		"done": mapW <= 0 or mapH <= 0,
	}


# 在时间预算内推进一帧深水扫描,全部扫完时返回 true
static func DeepWaterScanStep(state: Dictionary, budgetUsec: int) -> bool:
	if bool(state.get("done", false)):
		return true
	# 地图数据
	var _map: Dictionary = state["map"]
	# 地图宽度
	var _mapW: int = int(state["w"])
	# 地图高度
	var _mapH: int = int(state["h"])
	# 深水连通块的格数上限
	var _maxCells: int = int(state["max"])
	# 已访问过的水域格
	var _seen: Dictionary = state["seen"]
	# 已确认的深水格
	var _deep: Dictionary = state["deep"]
	# 当前正在扩展的连通块
	var _group: Array = state["group"]
	# 连通块的队头下标
	var _head: int = int(state["head"])
	# 扫描游标的列
	var _x: int = int(state["x"])
	# 扫描游标的行
	var _y: int = int(state["y"])
	# 是否正在处理某个连通块
	var _active := bool(state["active"])
	# 本帧时间截止点,预算至少 1 微秒
	var _deadline := Time.get_ticks_usec() + maxi(budgetUsec, 1)
	# 扫描阶段每扫这么多格才看一次表,逐格取表会把这段的性能优势吃掉
	var _scanTick := 256
	while true:
		if not _active:
			if _y >= _mapH:
				# 扫描到地图末尾就保存游标并标记完成
				state["done"] = true
				state["x"] = _x
				state["y"] = _y
				state["active"] = false
				state["group"] = []
				state["head"] = 0
				return true
			# 先看表再找起点,本分支暂停时手上没有半截连通块,active 一定是 false,
			# 断点只落在格与格之间,起点不会连同已标记的 seen 一起丢掉
			_scanTick -= 1
			if _scanTick <= 0:
				_scanTick = 256
				# 到时间截止点就保存扫描进度并暂停
				if Time.get_ticks_usec() >= _deadline:
					state["x"] = _x
					state["y"] = _y
					state["active"] = false
					state["group"] = _group
					state["head"] = _head
					return false
			# 记录当前扫描起点
			var _start := Vector2i(_x, _y)
			_x += 1
			if _x >= _mapW:
				_x = 0
				_y += 1
			# 没访问过的水格作为新连通块的起点
			if not _seen.has(_start) and TerrainAt(_map, _start) == ADVENTURE_MODEL_DEFINE.WATER:
				_group = [_start]
				_head = 0
				_seen[_start] = true
				_active = true
			continue
		if _head < _group.size():
			# 取出队头水域格
			var _cell: Vector2i = _group[_head]
			_head += 1
			# 只沿上下左右四个方向扩展水域
			for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				# 相邻的待检查格
				var _next: Vector2i = _cell + _dir
				if not InBounds(_next, _mapW, _mapH) or _seen.has(_next):
					continue
				if TerrainAt(_map, _next) != ADVENTURE_MODEL_DEFINE.WATER:
					continue
				_seen[_next] = true
				_group.append(_next)
			# 扩展连通块时到时间截止点就保存进度并暂停
			if Time.get_ticks_usec() >= _deadline:
				state["x"] = _x
				state["y"] = _y
				state["active"] = true
				state["group"] = _group
				state["head"] = _head
				return false
			continue
		# 当前连通块扫完,超过格数上限才整块记成深水,然后回去扫下一个起点
		if _group.size() > _maxCells:
			# 连通块超过格数上限,整块记为深水
			for _rawCell in _group:
				_deep[_rawCell] = true
		# 连通块扫描完成后清空临时队列和头部
		_group = []
		_head = 0
		_active = false
		# 超时同样保存游标和连通块状态,等下一帧再继续
		if Time.get_ticks_usec() >= _deadline:
			state["x"] = _x
			state["y"] = _y
			state["active"] = false
			state["group"] = _group
			state["head"] = _head
			return false
	return true


# 取深水扫描得到的深水格集合
static func DeepWaterScanResult(state: Dictionary) -> Dictionary:
	# 取出扫描状态里的深水格集合
	var _deep: Dictionary = state.get("deep", {})
	return _deep


# ------------------------------------------------------------------ 图像字节

# 把颜色打包成 32 位整数,按 R G B A 从低字节到高字节排列
static func RgbaWord(color: Color) -> int:
	# 取红色分量并夹到 0 到 255
	var _r := int(clampf(color.r * 255.0, 0.0, 255.0))
	# 取绿色分量并夹到 0 到 255
	var _g := int(clampf(color.g * 255.0, 0.0, 255.0))
	# 取蓝色分量并夹到 0 到 255
	var _b := int(clampf(color.b * 255.0, 0.0, 255.0))
	# 取透明度分量并夹到 0 到 255
	var _a := int(clampf(color.a * 255.0, 0.0, 255.0))
	# 按 R G B A 顺序拼进一个 32 位整数
	var _word := _r | (_g << 8) | (_b << 16) | (_a << 24)
	# 收进有符号 32 位整数,因为 A 在最高字节,数值常溢出成负数,PackedInt32Array 存的就是这个补码
	if _word >= 0x80000000:
		_word -= 0x100000000
	return _word


# ------------------------------------------------------------------ 迷雾

# 使用揭雾的投影距离判断当前视野。
static func isInCurrentSight(center: Vector2i, cell: Vector2i, radius: int, tile: Vector2) -> bool:
	if center.x < 0 or center.y < 0 or cell.x < 0 or cell.y < 0 or radius < 0:
		return false
	var offset := cell - center
	if maxi(absi(offset.x), absi(offset.y)) > radius:
		return false
	var halfTile := tile * 0.5
	var projected := Vector2((offset.x - offset.y) * halfTile.x, (offset.x + offset.y) * halfTile.y)
	return projected.length() <= float(radius) * halfTile.length()


# 按屏幕上的圆形视野给出新揭开的格子,半径按格子距离折算
static func RevealCells(center: Vector2i, radius: int, explored: Dictionary,
		mapW: int, mapH: int, tile: Vector2) -> Array:
	# 收集新揭开的格子
	var _out: Array = []
	# 半格尺寸,用来换算等距投影
	var _half := Vector2(tile.x * 0.5, tile.y * 0.5)
	# 视野圆在等距投影下的半径上限
	var _limit := float(radius) * _half.length()
	# 遍历半径内所有格偏移
	for _dy in range(-radius, radius + 1):
		# 逐个横向偏移计算格心距离
		for _dx in range(-radius, radius + 1):
			# 两个格心的世界距离等于差值的投影长度,原点偏移在相减时抵消,因此不用传 mapH
			var _delta := Vector2((_dx - _dy) * _half.x, (_dx + _dy) * _half.y)
			if _delta.length() > _limit:
				continue
			# 偏移后的地图格子
			var _cell := center + Vector2i(_dx, _dy)
			if not InBounds(_cell, mapW, mapH) or explored.has(_cell):
				continue
			_out.append(_cell)
	return _out


# ------------------------------------------------------------------ 走路摆动

# 把行走量朝目标值平滑推进,移动时加速收敛,停下时缓慢回落
static func WalkAmountStep(current: float, moving: bool, delta: float) -> float:
	return move_toward(current, 1.0 if moving else 0.0, delta * (14.0 if moving else 8.0))


# 求走路相位推进速率,每走一格迈一步,长路线下频率封顶
static func WalkRate(stepTime: float, stepsPerCell: float, maxHz: float) -> float:
	return minf(PI * stepsPerCell / maxf(stepTime, 0.01), TAU * maxHz)


# 求某一相位下腿的摆角与抬升以及上身起伏,结果相对层原点
static func WalkPose(phase: float, amount: float, swingDeg: float, legLift: float,
		bodyBob: float) -> Dictionary:
	# 当前相位的摆动量,按行走量缩放
	var _swing := sin(phase) * amount
	# 腿的摆角,由摆动量乘最大摆角得到
	var _angle := deg_to_rad(swingDeg) * _swing
	return {
		"angle": _angle,
		"legLY": -legLift * maxf(0.0, _swing),
		"legRY": -legLift * maxf(0.0, -_swing),
		"bodyBob": bodyBob * amount * (0.5 - 0.5 * cos(phase * 2.0)),
	}


# 按两格在屏幕上的左右关系返回朝向,0 表示同列,1 表示向右,负一表示向左
static func FacingDir(fromCell: Vector2i, toCell: Vector2i) -> int:
	# 屏幕横坐标的方向差,等距投影下两格 x 与 y 相减
	var _screenDx := (toCell.x - fromCell.x) - (toCell.y - fromCell.y)
	if _screenDx == 0:
		return 0
	return 1 if _screenDx > 0 else -1


# ------------------------------------------------------------------ 小地图 / 曲线

# 求小地图上的英雄点,格子中心按等距投影落在地图画出的矩形里,再偏移半个点
static func MinimapHeroPos(cell: Vector2i, mapW: int, mapH: int, drawn: Rect2) -> Vector2:
	return MinimapHeroPosF(Vector2(cell), mapW, mapH, drawn)


# 浮点格坐标版本,移动途中按脚下连续位置计算,让点不会一格一格跳
static func MinimapHeroPosF(cellPos: Vector2, mapW: int, mapH: int, drawn: Rect2) -> Vector2:
	return drawn.position + IsoAnchorF(cellPos, mapW, mapH) * drawn.size - Vector2(3, 3)


# 求大图英雄点锚点,即格子在等距包围盒里的比例,范围 0 到 1
static func CellAnchor(cell: Vector2i, mapW: int, mapH: int) -> Vector2:
	return CellAnchorF(Vector2(cell), mapW, mapH)


# 浮点格坐标版的格子锚点
static func CellAnchorF(cellPos: Vector2, mapW: int, mapH: int) -> Vector2:
	return IsoAnchorF(cellPos, mapW, mapH)


# 把浮点格坐标换算成等距包围盒内 0 到 1 的锚点
static func IsoAnchorF(cellPos: Vector2, mapW: int, mapH: int) -> Vector2:
	# 等距包围盒的跨度,至少为 1 避免除以零
	var _span := float(maxi(mapW + mapH, 1))
	return Vector2(
		(cellPos.x - cellPos.y + float(mapH)) / _span,
		(cellPos.x + cellPos.y + 1.0) / _span)


# 把浮点格坐标换算成当前视野窗口内 0 到 1 的锚点
static func IsoAnchorView(cellPos: Vector2, mapH: int, viewCenter: Vector2, viewSpan: Vector2) -> Vector2:
	# 等距投影横轴坐标
	var _u := cellPos.x - cellPos.y + float(mapH)
	# 等距投影纵轴坐标
	var _v := (cellPos.x + cellPos.y) * 0.5 + 0.5
	# 视野窗口左边界
	var _left := viewCenter.x - viewSpan.x * 0.5
	# 视野窗口上边界
	var _top := viewCenter.y - viewSpan.y * 0.5
	return Vector2(
		(_u - _left) / maxf(viewSpan.x, 1.0),
		(_v - _top) / maxf(viewSpan.y, 1.0))


# 一维滑动平均,把逐列算出的曲线抹平,避免相邻列跳动
static func SmoothCurve(values: PackedFloat32Array, radius: int) -> PackedFloat32Array:
	# 平滑后的结果数组
	var _out := PackedFloat32Array()
	_out.resize(values.size())
	# 输入的采样点个数
	var _count := values.size()
	# 逐列计算滑动平均
	for _i in _count:
		# 窗口内数值总和
		var _total := 0.0
		# 窗口内有效采样个数
		var _hits := 0
		# 遍历半径内的相邻列
		for _k in range(-radius, radius + 1):
			# 相邻列下标夹到数组边界内
			var _j := clampi(_i + _k, 0, _count - 1)
			_total += values[_j]
			_hits += 1
		_out[_i] = _total / float(maxi(_hits, 1))
	return _out
