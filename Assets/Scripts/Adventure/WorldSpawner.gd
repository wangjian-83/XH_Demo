extends RefCounted

# 场景内容唯一写入口,一条代码在指定格刷/拆 .

# 常量: 冒险模型定义 .
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
# 常量: 世界逻辑 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

# 仓库 .
var store = null
# 地图 .
var map: Dictionary = {}
# 地图w .
var MapW := 0
# 地图h .
var MapH := 0


# 装配 .
func Setup(store, mapData: Dictionary, mapW: int, mapH: int) -> void:
	self.store = store
	map = mapData
	self.MapW = mapW
	self.MapH = mapH


# 在指定格刷一件 .
func Spawn(kind: StringName, cell: Vector2i, data: Dictionary = {}) -> bool:
	if store == null or not WORLD_LOGIC.InBounds(cell, MapW, MapH):
		return false
	if store.Has(cell):
		return false
	var _objectType := str(kind)
	# 显式带 id 的数据按原 id 落库（补刷复用账本槽位 id，同一只怪回场）；不带的照旧现造新 id。
	var _wantedId := str(data.get("id", ""))
	var _obj: Dictionary = {
		"id": _wantedId if not _wantedId.is_empty() else store.MakeId(_objectType),
		"type": _objectType,
		"x": cell.x,
		"y": cell.y,
		"zone": int(data.get("zone", 0)),
		"name": str(data.get("name", ADVENTURE_MODEL_DEFINE.OBJECT_NAMES.get(_objectType, _objectType))),
	}
	for _key in data.keys():
		var _name := str(_key)
		if _name == "x" or _name == "y" or _name == "id" or _name == "type":
			continue
		_obj[_name] = data[_key]
	return store.Add(_obj)


# despawn .
func Despawn(cell: Vector2i) -> bool:
	if store == null:
		return false
	return not store.RemoveAt(cell).is_empty()


# 仓库 .
func Store():
	return store