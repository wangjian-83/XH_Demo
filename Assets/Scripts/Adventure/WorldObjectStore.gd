extends RefCounted

# 场景物件仓库,物件数组,格与物件的对应,格与占地登记的对应,都由这里统一写入

# 新增物件后发出,携带物件字典和所在格
signal ObjectAdded(obj: Dictionary, cell: Vector2i)
# 移除物件前发出,携带物件字典,所在格和占地偏移列表
signal ObjectRemoved(obj: Dictionary, cell: Vector2i, footprint: Array)
# NPC 原地挪格时发出,只改格索引和坐标,不删不增也不动数组顺序,散步每步都走这条
signal ObjectMoved(obj: Dictionary, oldCell: Vector2i, newCell: Vector2i)
# 占地登记变化后发出,携带所在格和新的占地偏移列表
signal FootprintChanged(cell: Vector2i, offsets: Array)

# 场景物件数组,和地图存档数据共用同一个数组引用
var objects: Array = []
# 格到物件的索引,每个有物件的格子对应一个物件字典
var byCell: Dictionary = {}
# 格到占地偏移列表的登记,记录每个物件占用的格子偏移
var footprints: Dictionary = {}
# 已占用物件编号的集合,用来生成不重复的新编号
var ids: Dictionary = {}
# 生成新物件编号时使用的自增起点,只增不减
var nextId := 1


# 装载整张图的物件,objects 必须是 map["objects"] 的同一个数组引用,这样增删直接落在存档数据上,地图 JSON 不用再抄一份
func LoadFrom(objects: Array) -> void:
	self.objects = objects
	byCell.clear()
	footprints.clear()
	ids.clear()
	# 逐个遍历存档里的原始物件条目
	for _raw in self.objects:
		if not (_raw is Dictionary):
			continue
		# 跳过非字典条目后,把当前条目当作物件字典
		var _obj: Dictionary = _raw
		# 解析物件所在格,坐标无效时跳过该物件
		var _cell := CellOf(_obj)
		if _cell.x < 0:
			continue
		byCell[_cell] = _obj
		# 读取物件编号并登记,空编号不登记
		var _id := str(_obj.get("id", ""))
		if not _id.is_empty():
			ids[_id] = true
	nextId = maxi(self.objects.size(), 1)


# 返回全部物件的数组引用,调用方可以直接增删
func All() -> Array:
	return objects


# 返回当前物件数量
func Count() -> int:
	return objects.size()


# 返回格到物件的索引字典
func ByCell() -> Dictionary:
	return byCell


# 返回格到占地偏移列表的登记字典
func Footprints() -> Dictionary:
	return footprints


# 取指定格上的物件,没有时返回空字典
func At(cell: Vector2i) -> Dictionary:
	return byCell.get(cell, {})


# 判断指定格上是否有物件
func Has(cell: Vector2i) -> bool:
	return byCell.has(cell)


# 取指定格的占地偏移列表,没有时返回空数组
func FootprintAt(cell: Vector2i) -> Array:
	return footprints.get(cell, [])


# 判断指定格是否登记了占地偏移
func HasFootprint(cell: Vector2i) -> bool:
	return footprints.has(cell)


# 渲染件算完占地后回填登记,同时广播占地变化
func SetFootprint(cell: Vector2i, offsets: Array) -> void:
	if offsets.is_empty():
		footprints.erase(cell)
	else:
		footprints[cell] = offsets
	FootprintChanged.emit(cell, offsets)


# 新增一件物件,所在格已被占用时拒绝并返回 false
func Add(obj: Dictionary) -> bool:
	# 解析待新增物件所在格,坐标无效或格子已占用时拒绝
	var _cell := CellOf(obj)
	if _cell.x < 0 or byCell.has(_cell):
		return false
	if str(obj.get("id", "")).is_empty():
		obj["id"] = MakeId(str(obj.get("type", "obj")))
	# 编号就绪后写入物件数组和格索引,并广播新增信号
	objects.append(obj)
	byCell[_cell] = obj
	ids[str(obj.get("id", ""))] = true
	ObjectAdded.emit(obj, _cell)
	return true


# 拆掉指定格上的物件并返回被拆掉的字典,没有物件时返回空字典
func RemoveAt(cell: Vector2i) -> Dictionary:
	# 取该格上的物件,没有时直接返回空字典
	var _obj: Dictionary = byCell.get(cell, {})
	if _obj.is_empty():
		return {}
	# 先取出并记下该格的占地偏移,供移除信号携带
	var _footprint: Array = footprints.get(cell, [])
	ObjectRemoved.emit(_obj, cell, _footprint)
	byCell.erase(cell)
	footprints.erase(cell)
	# 在物件数组里找到该格的下标并移除
	var _index := IndexOf(cell)
	if _index >= 0:
		objects.remove_at(_index)
	return _obj


# 挪动一个已知对象,用于 NPC 散步,先按对象身份确认旧格上确实是它,再改格索引和 x/y 坐标
func MoveNpc(obj: Dictionary, oldCell: Vector2i, newCell: Vector2i) -> bool:
	if oldCell == newCell or byCell.has(newCell):
		return false
	if not is_same(byCell.get(oldCell, {}), obj):
		return false
	byCell.erase(oldCell)
	obj["x"] = newCell.x
	obj["y"] = newCell.y
	byCell[newCell] = obj
	# NPC 的贴图占地若有,也一起挪到新格,别在旧格留下幽灵占地
	var _footprint: Array = footprints.get(oldCell, [])
	footprints.erase(oldCell)
	if not _footprint.is_empty():
		footprints[newCell] = _footprint
	ObjectMoved.emit(obj, oldCell, newCell)
	return true


# 按类型前缀生成一个未被占用的新物件编号
func MakeId(kind: String) -> String:
	# 用类型前缀加自增编号拼出候选编号
	var _id := ""
	while true:
		_id = "%s_%d" % [kind, nextId]
		nextId += 1
		if not ids.has(_id):
			return _id
	return ""


# 把物件字典里的 x/y 坐标转成格子坐标,坐标缺失或为负时返回无效格
func CellOf(obj: Dictionary) -> Vector2i:
	# 读取物件横坐标,缺失时按无效坐标处理
	var _x := int(obj.get("x", -1))
	# 读取物件纵坐标,缺失时按无效坐标处理
	var _y := int(obj.get("y", -1))
	if _x < 0 or _y < 0:
		return Vector2i(-1, -1)
	return Vector2i(_x, _y)


# 在物件数组里线性查找指定格对应的下标,找不到时返回负一
func IndexOf(cell: Vector2i) -> int:
	# 按下标遍历物件数组
	for _i in range(objects.size()):
		# 取出当前下标的原始条目并判断是否为字典
		var _raw: Variant = objects[_i]
		if _raw is Dictionary and CellOf(_raw as Dictionary) == cell:
			return _i
	return -1