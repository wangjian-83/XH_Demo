extends RefCounted

# 场景内容的唯一写入口,按格刷出或拆掉一件场景物件 .

# 冒险模型定义脚本,这里用来取物件默认显示名 .
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
# 世界逻辑脚本,用来判断格子是否在图内 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

# 场景物件仓库,负责物件落库和增删 .
var store = null
# 当前地图数据 .
var map: Dictionary = {}
# 地图宽度,单位是格 .
var MapW := 0
# 地图高度,单位是格 .
var MapH := 0


# 装配仓库和地图数据,同时记下地图宽高 .
func Setup(store, mapData: Dictionary, mapW: int, mapH: int) -> void:
	self.store = store
	map = mapData
	self.MapW = mapW
	self.MapH = mapH


# 在指定格刷一件物件,越界或该格已有物件时返回 false .
func Spawn(kind: StringName, cell: Vector2i, data: Dictionary = {}) -> bool:
	if store == null or not WORLD_LOGIC.InBounds(cell, MapW, MapH):
		return false
	if store.Has(cell):
		return false
	# 把物件类型转成字符串,后面生成 id 和默认名要用
	var _objectType := str(kind)
	# 显式带 id 的数据按原 id 落库,补刷时复用账本槽位 id,让同一只怪回场,不带 id 的照旧现造新 id .
	var _wantedId := str(data.get("id", ""))
	# 先填基础字段,再由外部数据覆盖扩展字段
	var _obj: Dictionary = {
		"id": _wantedId if not _wantedId.is_empty() else store.MakeId(_objectType),
		"type": _objectType,
		"x": cell.x,
		"y": cell.y,
		"zone": int(data.get("zone", 0)),
		"name": str(data.get("name", ADVENTURE_MODEL_DEFINE.OBJECT_NAMES.get(_objectType, _objectType))),
	}
	# 把调用方带来的扩展字段逐个并入物件数据
	for _key in data.keys():
		# 当前扩展字段名,统一转成字符串
		var _name := str(_key)
		if _name == "x" or _name == "y" or _name == "id" or _name == "type":
			continue
		_obj[_name] = data[_key]
	return store.Add(_obj)


# 拆掉指定格的物件,仓库为空或该格本来没物件时返回 false .
func Despawn(cell: Vector2i) -> bool:
	if store == null:
		return false
	return not store.RemoveAt(cell).is_empty()


# 返回底层物件仓库,没装配时是空值 .
func Store():
	return store