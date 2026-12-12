extends "res://Assets/Scripts/Locomotion/LocomotionMedium.gd"

## 地面：直接吃世界现有的 AStarGrid2D（solid = 不能过）。
## 水面/熔岩不在这里判——那是水面介质的权限；地面只认"实心"。

var grid: AStarGrid2D = null
var mapW := 0
var mapH := 0
## 没有 AStarGrid2D 的来源（战斗棋盘）直接注入两个查询。
var passable: Callable = Callable()
var cost: Callable = Callable()
## 实心格里额外放行的判定（主角用它走进怪格：怪格在网格里是封的） .
var extraPass: Callable = Callable()


func Bind(grid: AStarGrid2D, mapW: int, mapH: int) -> void:
	self.grid = grid
	self.mapW = mapW
	self.mapH = mapH


func BindSource(passable: Callable, cost := Callable()) -> void:
	self.passable = passable
	self.cost = cost


func ModeId() -> String:
	return "ground"


func Ready() -> bool:
	return grid != null or passable.is_valid()


func AllowsCell(cell: Vector2i) -> bool:
	if passable.is_valid():
		return bool(passable.call(cell))
	if grid == null:
		return false
	if cell.x < 0 or cell.y < 0 or cell.x >= mapW or cell.y >= mapH:
		return false
	if not grid.is_point_solid(cell):
		return true
	return extraPass.is_valid() and bool(extraPass.call(cell))


func StepCost(from: Vector2i, to: Vector2i) -> float:
	if cost.is_valid():
		return maxf(float(cost.call(from, to)), 0.0)
	return 1.0
