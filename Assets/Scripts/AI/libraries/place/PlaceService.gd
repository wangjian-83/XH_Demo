class_name PlaceService
extends RefCounted

# 地点库真实实现：按地点种类在物件仓库里找最近的匹配实例。
# 地点来源先用物件表变体（type 为 prop 且 variant 命中的实例），不另画地点层。
# 方法集与 NullPlaceService 对齐，拔库时门面换回空壳，调用方无需判空。

# 地点表数据路径（相对配置根） .
const PLACES_PATH := "data/places.json"
# 地点模型脚本 .
const PLACE_MODEL := preload("res://Assets/Scripts/AI/libraries/place/PlaceModel.gd")

# 地点数据模型 .
var model = null
# 物件仓库引用 .
var store = null
# 按种类建好的实例索引：kind -> Array of {kind, id, variant, name, cell}，首次查询时懒建 .
var kindIndex: Dictionary = {}


# 初始化：读地点表并绑定物件仓库，数据或仓库缺失时返回 false。
func Setup(assets: Variant, objectStore: Variant) -> bool:
	model = null
	store = null
	kindIndex.clear()
	if assets == null or not assets.has_method("LoadJson"):
		return false
	if objectStore == null or not objectStore.has_method("ByCell"):
		return false
	var _raw: Variant = assets.LoadJson(PLACES_PATH, {})
	if not (_raw is Dictionary):
		return false
	var _model = PLACE_MODEL.new()
	if not _model.Load(_raw as Dictionary):
		return false
	model = _model
	store = objectStore
	return true


# 取该种类的实例列表，首次查询时扫一遍仓库建索引，之后直接复用。
func KindList(kind: String) -> Array:
	if kindIndex.has(kind):
		return kindIndex[kind]
	var _list: Array = []
	if model != null and store != null and model.Has(kind):
		for _raw in store.All():
			if not (_raw is Dictionary):
				continue
			# 当前物件记录 .
			var _obj: Dictionary = _raw
			if str(_obj.get("type", "")) != "prop":
				continue
			var _variant := str(_obj.get("variant", ""))
			if not model.Matches(kind, _variant):
				continue
			var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
			if _cell.x < 0:
				continue
			_list.append({"kind": kind, "id": str(_obj.get("id", "")), "variant": _variant,
				"name": str(_obj.get("name", "")), "cell": _cell})
	kindIndex[kind] = _list
	return _list


# 从 from 格出发找最近的地点实例，返回 {kind, id, variant, name, cell, dist}，找不到返回空字典。
func Nearest(kind: String, from: Vector2i) -> Dictionary:
	if model == null or store == null or from.x < 0:
		return {}
	var _best: Dictionary = {}
	var _bestDist := INF
	for _raw in KindList(kind.strip_edges()):
		# 当前实例记录 .
		var _entry: Dictionary = _raw
		var _cell: Vector2i = _entry["cell"]
		var _dist := Vector2(_cell - from).length()
		if _dist < _bestDist:
			_bestDist = _dist
			_best = _entry
	if _best.is_empty():
		return {}
	var _out := _best.duplicate()
	_out["dist"] = _bestDist
	return _out


# 从 from 格出发，该种类最近实例是否在 dist 格内 .
func Near(kind: String, from: Vector2i, dist: float) -> bool:
	var _hit := Nearest(kind, from)
	if _hit.is_empty():
		return false
	return float(_hit.get("dist", INF)) <= maxf(dist, 0.0)


# 仓库里是否存在该种类的实例 .
func Exists(kind: String) -> bool:
	return not KindList(kind.strip_edges()).is_empty()


# 全部种类的最近距离表：{kind -> dist}，供 placeNear 条件查 ctx.placeDists。
func Distances(from: Vector2i) -> Dictionary:
	var _out: Dictionary = {}
	if model == null or store == null or from.x < 0:
		return _out
	for _kind in model.Kinds():
		var _hit := Nearest(str(_kind), from)
		if not _hit.is_empty():
			_out[str(_kind)] = float(_hit.get("dist", 9999.0))
	return _out


# 仓库物件增删改后调用，清掉按种类建的实例索引 .
func Invalidate() -> void:
	kindIndex.clear()
