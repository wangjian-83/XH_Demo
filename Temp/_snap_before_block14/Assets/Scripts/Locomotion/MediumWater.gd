extends "res://Assets/Scripts/Locomotion/LocomotionMedium.gd"

## 水面：按地形号放行。为了让 Locomotion 不反过来依赖 Adventure，
## 这里只收一个"格 → 地形号"的查询回调和可通行地形表，由调用方注入。
## 现在还没有游泳能力的数据来源，没 Bind 就是未接入。

var terrainAt: Callable = Callable()
var walkable: Array = []
var mapW := 0
var mapH := 0


func Bind(terrainAt: Callable, walkableTerrains: Array, mapW: int, mapH: int) -> void:
	self.terrainAt = terrainAt
	walkable = walkableTerrains.duplicate()
	self.mapW = mapW
	self.mapH = mapH


func ModeId() -> String:
	return "water"


func Ready() -> bool:
	return terrainAt.is_valid()


func AllowsCell(cell: Vector2i) -> bool:
	if not Ready():
		return false
	if cell.x < 0 or cell.y < 0 or cell.x >= mapW or cell.y >= mapH:
		return false
	return walkable.has(int(terrainAt.call(cell)))
