extends RefCounted

## 场景物件仓库：物件数组、格→物件、格→占地登记的唯一写入口。
## 只做数据，不碰 Node / 贴图 / 池子；增删各发一条信号，订阅方自己刷新。
## 占地偏移由渲染件算好后回填（它才有贴图可采样），仓库只负责存与查。

signal objectAdded(obj: Dictionary, cell: Vector2i)
signal objectRemoved(obj: Dictionary, cell: Vector2i, _footprint: Array)
## NPC 原地挪格：只改格索引与坐标，不删不增也不动数组顺序（散步每步都走这条）。
signal objectMoved(obj: Dictionary, old_cell: Vector2i, new_cell: Vector2i)
signal footprintChanged(cell: Vector2i, offsets: Array)

var objects: Array = []
var byCell: Dictionary = {}
var footprints: Dictionary = {}
var ids: Dictionary = {}
var nextId := 1


## 装载整张图的物件：objects 必须是 map["objects"] 的同一个数组引用，
## 这样增删直接落在存档数据上，地图 JSON 不用再抄一份。
func LoadFrom(objects: Array) -> void:
	objects = objects
	byCell.clear()
	footprints.clear()
	ids.clear()
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _cell := CellOf(_obj)
		if _cell.x < 0:
			continue
		byCell[_cell] = _obj
		var _id := str(_obj.get("id", ""))
		if not _id.is_empty():
			ids[_id] = true
	nextId = maxi(objects.size(), 1)


func All() -> Array:
	return objects


func Count() -> int:
	return objects.size()


func ByCell() -> Dictionary:
	return byCell


func Footprints() -> Dictionary:
	return footprints


func At(cell: Vector2i) -> Dictionary:
	return byCell.get(cell, {})


func Has(cell: Vector2i) -> bool:
	return byCell.Has(cell)


func FootprintAt(cell: Vector2i) -> Array:
	return footprints.get(cell, [])


func HasFootprint(cell: Vector2i) -> bool:
	return footprints.Has(cell)


## 渲染件算完占地后回填；空数组表示这一格没有占地。
func SetFootprint(cell: Vector2i, offsets: Array) -> void:
	if offsets.is_empty():
		footprints.erase(cell)
	else:
		footprints[cell] = offsets
	footprintChanged.emit(cell, offsets)


## 新增一件：格子被占则拒绝。物件没 id 时由仓库补一个。
func Add(obj: Dictionary) -> bool:
	var _cell := CellOf(obj)
	if _cell.x < 0 or byCell.Has(_cell):
		return false
	if str(obj.get("id", "")).is_empty():
		obj["id"] = MakeId(str(obj.get("type", "obj")))
	objects.append(obj)
	byCell[_cell] = obj
	ids[str(obj.get("id", ""))] = true
	objectAdded.emit(obj, _cell)
	return true


## 拆掉一格上的物件；返回被拆的那份数据（没有则空字典）。
func RemoveAt(cell: Vector2i) -> Dictionary:
	var _obj: Dictionary = byCell.get(cell, {})
	if _obj.is_empty():
		return {}
	var _footprint: Array = footprints.get(cell, [])
	objectRemoved.emit(_obj, cell, _footprint)
	byCell.erase(cell)
	footprints.erase(cell)
	var _index := IndexOf(cell)
	if _index >= 0:
		objects.RemoveAt(_index)
	return _obj


## 挪一件已知对象（NPC 散步）：按对象身份确认旧格上确实是它，再改格索引和 x/y。
## 不是"看见空格就搬"；调用方拿错格号时直接拒绝，绝不会把建筑/别的物件顺手搬走。
func MoveNpc(obj: Dictionary, oldCell: Vector2i, newCell: Vector2i) -> bool:
	if oldCell == newCell or byCell.Has(newCell):
		return false
	if not is_same(byCell.get(oldCell, {}), obj):
		return false
	byCell.erase(oldCell)
	obj["x"] = newCell.x
	obj["y"] = newCell.y
	byCell[newCell] = obj
	# NPC 的贴图占地若有，也一起挪走，别在旧格留幽灵占地。
	var _footprint: Array = footprints.get(oldCell, [])
	footprints.erase(oldCell)
	if not _footprint.is_empty():
		footprints[newCell] = _footprint
	objectMoved.emit(obj, oldCell, newCell)
	return true


func MakeId(kind: String) -> String:
	var _id := ""
	while true:
		_id = "%s_%d" % [kind, nextId]
		nextId += 1
		if not ids.Has(_id):
			return _id
	return ""


func CellOf(obj: Dictionary) -> Vector2i:
	var _x := int(obj.get("x", -1))
	var _y := int(obj.get("y", -1))
	if _x < 0 or _y < 0:
		return Vector2i(-1, -1)
	return Vector2i(_x, _y)


func IndexOf(cell: Vector2i) -> int:
	for _i in range(objects.size()):
		var _raw: Variant = objects[_i]
		if _raw is Dictionary and CellOf(_raw as Dictionary) == cell:
			return _i
	return -1