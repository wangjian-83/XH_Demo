extends "res://Assets/Scripts/Locomotion/LocomotionMedium.gd"

## 水面 -- 按地形号放行. 为了让 Locomotion 不反过来依赖 Adventure,
## 这里只收一个"格 到 地形号"的查询回调和可通行地形表, 由调用方注入.
## 现在还没有游泳能力的数据来源, 没 Bind 就是未接入.

var terrainAt: Callable = Callable()
# 允许通行的地形号列表.
var walkable: Array = []
# 地图宽度格数.
var mapW := 0
# 地图高度格数.
var mapH := 0


## 注入格到地形号查询回调, 可通行地形表与地图尺寸.
func Bind(terrainAt: Callable, walkableTerrains: Array, mapW: int, mapH: int) -> void:
	self.terrainAt = terrainAt
	walkable = walkableTerrains.duplicate()
	self.mapW = mapW
	self.mapH = mapH


## 返回水面介质标识.
func ModeId() -> String:
	return "water"


## 注入了地形查询回调才算可用.
func Ready() -> bool:
	return terrainAt.is_valid()


## 地形号在可通行表里且不越界时该格可进水.
func AllowsCell(cell: Vector2i) -> bool:
	if not Ready():
		return false
	if cell.x < 0 or cell.y < 0 or cell.x >= mapW or cell.y >= mapH:
		return false
	return walkable.has(int(terrainAt.call(cell)))
