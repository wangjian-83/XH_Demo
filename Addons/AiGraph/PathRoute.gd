@tool
extends RefCounted

## 轨迹预设的编辑期数据, 视野尺寸, 默认起终点, 把路线读成世界坐标.
##
## 几何算法 (格和世界互转, 每段弯曲, 整体平滑) 只有一份, 在
## Assets/Scripts/Adventure/PathTask.gd 里, 运行时飞的线和你画出来的线必须是同一套.
## 这里只放编辑器需要, 运行时不关心的东西.
##
## 坐标约定 (用户 11.03).
##   * 路径点按格子存, 原点是视野中心, 不是地图原点,
##     镜头跟英雄走, 钉在地图坐标上的路线一挪就偏出屏幕;
##   * 一格的屏幕步长按等距投影算, 横 (88, 44), 竖 (负 88, 44) (世界像素);
##   * 视野尺寸按当前显示像素填 (默认 1920x1080), 除以相机缩放才是世界像素;
##   * 起始点 / 结束点默认在视野外 2 格 (格数是参数).

const PATH_TASK := preload("res://Assets/Scripts/Adventure/PathTask.gd")

## 相机缩放, 世界像素转显示像素. 和 WorldView.gd 的相机缩放常量一致.
const CAMERA_ZOOM := 0.5
## 一格的斜边步长, 直接沿用运行时的常量 (画布画网格用).
const CELL := PATH_TASK.CELL
## 一格斜边在屏幕上的世界像素步长, 与运行时路径任务共用同一份数值.
const CELL_STEP := PATH_TASK.CELL_STEP


## 视野在编辑器里的世界尺寸 (显示像素 / 缩放).
static func ViewWorldSize(viewPx: Vector2, zoom := CAMERA_ZOOM) -> Vector2:
	# 防御异常缩放值, 过小或非正数时回退到默认相机缩放.
	var _z: float = zoom if zoom > 0.01 else CAMERA_ZOOM
	return viewPx / _z


## 新建一条默认路线, 起点在视野左边外 margin 格, 终点在右边外 margin 格,
## 两点都在视野的水平中线上, 和鸟现在的进场方向一致.
static func DefaultRoute(viewPx: Vector2, zoom: float, marginCells: float) -> Dictionary:
	# 换算视野在编辑器里的世界宽度.
	var _worldW := ViewWorldSize(viewPx, zoom).x
	# 半宽加上外扩格数对应的世界距离, 作为默认路线两端横向偏移.
	var _half := _worldW * 0.5 + maxf(marginCells, 0.0) * PATH_TASK.CELL_STEP
	# 起点格坐标, 位于视野左侧外扩格数处.
	var _a := PATH_TASK.WorldToCell(Vector2(-_half, 0.0))
	# 终点格坐标, 位于视野右侧外扩格数处.
	var _b := PATH_TASK.WorldToCell(Vector2(_half, 0.0))
	return {
		"anchor": "view",
		"smooth": 0.0,
		"points": [[_a.x, _a.y], [_b.x, _b.y]],
		"bends": [0.0],
	}


## 格坐标转世界像素, 直接复用运行时的路径几何算法.
static func CellToWorld(cellPos: Vector2) -> Vector2:
	return PATH_TASK.CellToWorld(cellPos)


## 世界像素转格坐标, 直接复用运行时的路径几何算法.
static func WorldToCell(worldPos: Vector2) -> Vector2:
	return PATH_TASK.WorldToCell(worldPos)


## 路线里存的是格坐标; 画布上要画, 先换成世界像素 (相对视野中心).
static func RoutePoints(points: Array, bends: Array, smooth: float) -> PackedVector2Array:
	return PATH_TASK.RoutePoints(points, bends, smooth, Vector2.ZERO)
