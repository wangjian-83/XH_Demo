extends RefCounted

## 场景内容唯一写入口：一条代码在指定格刷/拆。
## 只写数据；立绘、封格、迷雾、小地图都由仓库信号驱动，这里不碰。

const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

var store = null
var map: Dictionary = {}
var mapW := 0
var mapH := 0


func Setup(Store, mapData: Dictionary, mapW: int, mapH: int) -> void:
	store = Store
	map = mapData
	mapW = mapW
	mapH = mapH


## 在指定格刷一件；越界或被占则拒绝。data 里的字段原样带上（enemy_id/level 等）。
func Spawn(kind: StringName, cell: Vector2i, data: Dictionary = {}) -> bool:
	if store == null or not WORLD_LOGIC.InBounds(cell, mapW, mapH):
		return false
	if store.has(cell):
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
	return store.add(_obj)


func Despawn(cell: Vector2i) -> bool:
	if store == null:
		return false
	return not store.remove_at(cell).is_empty()


func Store():
	return store