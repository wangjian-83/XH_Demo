extends "res://Assets/Scripts/Locomotion/LocomotionMedium.gd"

## 地面 -- 直接吃世界现有的 AStarGrid2D(solid 为不能过).
## 水面/熔岩不在这里判 -- 那是水面介质的权限; 地面只认"实心".

var grid: AStarGrid2D = null
# 地图宽度格数.
var mapW := 0
# 地图高度格数.
var mapH := 0
## 没有 AStarGrid2D 的来源(战斗棋盘)直接注入两个查询.
var passable: Callable = Callable()
# 可选的一步代价查询回调.
var cost: Callable = Callable()
## 实心格里额外放行的判定(主角用它走进怪格 -- 怪格在网格里是封的).
var extraPass: Callable = Callable()


## 绑定世界现成的 AStarGrid2D 与地图尺寸.
func Bind(grid: AStarGrid2D, mapW: int, mapH: int) -> void:
	self.grid = grid
	self.mapW = mapW
	self.mapH = mapH


## 改用注入的回调判断通行与代价, 不依赖 AStarGrid2D.
func BindSource(passable: Callable, cost := Callable()) -> void:
	self.passable = passable
	self.cost = cost


## 返回地面介质标识.
func ModeId() -> String:
	return "ground"


## 有网格或通行回调任意一个就绪就算可用.
func Ready() -> bool:
	return grid != null or passable.is_valid()


## 判断一格能否通行, 优先用注入回调, 否则查网格实心与额外放行.
func AllowsCell(cell: Vector2i) -> bool:
	if passable.is_valid():
		return bool(passable.call(cell))
	if grid == null:
		return false
	# 越界的格一律不允许通行.
	if cell.x < 0 or cell.y < 0 or cell.x >= mapW or cell.y >= mapH:
		return false
	if not grid.is_point_solid(cell):
		return true
	return extraPass.is_valid() and bool(extraPass.call(cell))


## 返回走这一步的代价, 没注入代价回调时恒为 1.
func StepCost(from: Vector2i, to: Vector2i) -> float:
	if cost.is_valid():
		return maxf(float(cost.call(from, to)), 0.0)
	return 1.0
