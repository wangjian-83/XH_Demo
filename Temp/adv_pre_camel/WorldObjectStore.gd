extends RefCounted

# 场景物件仓库,物件数组,格→物件,格→占地登记的唯一写入口 .

# 信号: 物件added .
signal ObjectAdded(obj: Dictionary, cell: Vector2i)
# 信号: 物件removed .
signal ObjectRemoved(obj: Dictionary, cell: Vector2i, _footprint: Array)
# NPC 原地挪格,只改格索引与坐标，不删不增也不动数组顺序（散步每步都走这条） .
signal ObjectMoved(obj: Dictionary, old_cell: Vector2i, new_cell: Vector2i)
# 信号: 占地changed .
signal FootprintChanged(cell: Vector2i, offsets: Array)

# 物件 .
var objects: Array = []
# 按格 .
var byCell: Dictionary = {}
# 占地 .
var footprints: Dictionary = {}
# ids .
var ids: Dictionary = {}
# next编号 .
var nextId := 1


# 装载整张图的物件,objects 必须是 map["objects"] 的同一个数组引用，, 这样增删直接落在存档数据上，地图 JSON 不用再抄一份 .
func LoadFrom(objects: Array) -> void:
	self.objects = objects
	byCell.clear()
	footprints.clear()
	ids.clear()
	for _raw in self.objects:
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
	nextId = maxi(self.objects.size(), 1)


# all .
func All() -> Array:
	return objects


# 数量 .
func Count() -> int:
	return objects.size()


# 按格 .
func ByCell() -> Dictionary:
	return byCell


# 占地 .
func Footprints() -> Dictionary:
	return footprints


# at .
func At(cell: Vector2i) -> Dictionary:
	return byCell.get(cell, {})


# 是否有 .
func Has(cell: Vector2i) -> bool:
	return byCell.has(cell)


# 占地at .
func FootprintAt(cell: Vector2i) -> Array:
	return footprints.get(cell, [])


# 是否有占地 .
func HasFootprint(cell: Vector2i) -> bool:
	return footprints.has(cell)


# 渲染件算完占地后回填 .
func SetFootprint(cell: Vector2i, offsets: Array) -> void:
	if offsets.is_empty():
		footprints.erase(cell)
	else:
		footprints[cell] = offsets
	FootprintChanged.emit(cell, offsets)


# 新增一件,格子被占则拒绝 .
func Add(obj: Dictionary) -> bool:
	var _cell := CellOf(obj)
	if _cell.x < 0 or byCell.has(_cell):
		return false
	if str(obj.get("id", "")).is_empty():
		obj["id"] = MakeId(str(obj.get("type", "obj")))
	objects.append(obj)
	byCell[_cell] = obj
	ids[str(obj.get("id", ""))] = true
	ObjectAdded.emit(obj, _cell)
	return true


# 拆掉一格上的物件 .
func RemoveAt(cell: Vector2i) -> Dictionary:
	var _obj: Dictionary = byCell.get(cell, {})
	if _obj.is_empty():
		return {}
	var _footprint: Array = footprints.get(cell, [])
	ObjectRemoved.emit(_obj, cell, _footprint)
	byCell.erase(cell)
	footprints.erase(cell)
	var _index := IndexOf(cell)
	if _index >= 0:
		objects.remove_at(_index)
	return _obj


# 挪一件已知对象（NPC 散步）,按对象身份确认旧格上确实是它，再改格索引和 x/y .
func MoveNpc(obj: Dictionary, oldCell: Vector2i, newCell: Vector2i) -> bool:
	if oldCell == newCell or byCell.has(newCell):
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
	ObjectMoved.emit(obj, oldCell, newCell)
	return true


# make编号 .
func MakeId(kind: String) -> String:
	var _id := ""
	while true:
		_id = "%s_%d" % [kind, nextId]
		nextId += 1
		if not ids.has(_id):
			return _id
	return ""


# 格的 .
func CellOf(obj: Dictionary) -> Vector2i:
	var _x := int(obj.get("x", -1))
	var _y := int(obj.get("y", -1))
	if _x < 0 or _y < 0:
		return Vector2i(-1, -1)
	return Vector2i(_x, _y)


# 索引的 .
func IndexOf(cell: Vector2i) -> int:
	for _i in range(objects.size()):
		var _raw: Variant = objects[_i]
		if _raw is Dictionary and CellOf(_raw as Dictionary) == cell:
			return _i
	return -1