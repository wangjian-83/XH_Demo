extends RefCounted

# 可交互物件的「立绘 / 入口点 / 障碍 / 通道」都存进数据编辑器的表行,, 建筑表（buildings.json）按 variant 映射世界物件 .

# 常量: 冒险模型定义 .
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

# 常量: buildings路径 .
const BUILDINGS_PATH := "res://Assets/Config/data/buildings.json"
# 常量: resources路径 .
const RESOURCES_PATH := "res://Assets/Config/data/resources.json"
# 常量: 场景物件路径 .
const SCENE_OBJECTS_PATH := "res://Assets/Config/data/scene_objects.json"
# 常量: version .
const VERSION := 1
# 交互触发方式,进入自动 / 按键 / 鼠标点击 .
const TRIGGERS := ["enter", "key", "mouse"]
# 常量: triggerdefault .
const TRIGGER_DEFAULT := "mouse"
# 可交互半径（外圈）与交互/点击半径（内圈），单位=格（1 格 = TILE.y/2 = 44 像素），, 以立绘上的交互点为圆心按画面像素圆判定，不再用格空间欧氏距离 .
const INTERACT_RANGE_DEFAULT := 3.0
# 常量: click范围default .
const CLICK_RANGE_DEFAULT := 2.0
# 交互点坐标是格空间浮点（格子中心为整数） .
const POINT_PRECISION := 0.001


# 城堡按 owner 分两套形状,蓝城(town_blue 立绘) / 金城(town_gold 等其余 owner) .
const TOWN_ART_BLUE := "art/world/towns/townBlue.webp"
# 常量: 城镇artgold .
const TOWN_ART_GOLD := "art/world/towns/townGold.webp"


# 城镇键用于owner .
static func TownKeyForOwner(owner: String) -> String:
	return "town:blue" if owner == "blue" else "town:gold"


# 山石四档的默认立绘与游戏内显示尺寸（像素）+ 落影尺寸 .
const MASS_ART := {
	"mountain:big": {"art": "art/world/mountains/mountainBig.webp",
		"size": Vector2(360, 285), "shadow": Vector2(170, 32)},
	"mountain:small": {"art": "art/world/mountains/hillSmall.webp",
		"size": Vector2(260, 167), "shadow": Vector2(130, 24)},
	"rock:group": {"art": "art/world/mountains/rockGroup.webp",
		"size": Vector2(140, 89), "shadow": Vector2(80, 18)},
	"rock:one": {"art": "art/world/mountains/rockOne.webp",
		"size": Vector2(98, 71), "shadow": Vector2(50, 14)},
}


# 山/石物件 -> 场景物体键,与运行时出规格时用的键同一口径（生成器写的是, mountain 的 big/hill,rock 的 group/one，运行时认 big/group，其余归小档） .
static func MassKey(type: String, variant: String) -> String:
	if type == "mountain":
		return "mountain:big" if variant == "big" else "mountain:small"
	if type == "rock":
		return "rock:group" if variant == "group" else "rock:one"
	return type


# 这一档山石有没有手画过占地用的默认尺寸 .
static func MassArt(key: String) -> Dictionary:
	var _entry: Variant = MASS_ART.get(key, {})
	return _entry if _entry is Dictionary else {}

# 贴图底部透明行占整张图高度的比例 .
static var bottomPadCache: Dictionary = {}

# 可见底ratio .
static func VisibleBottomRatio(texture: Texture2D) -> float:
	if texture == null:
		return 0.0
	var _key := texture.get_instance_id()
	var _cached: Variant = bottomPadCache.get(_key)
	if _cached != null:
		return float(_cached)
	var _ratio := 0.0
	var _image: Image = texture.get_image()
	if _image != null and not _image.is_empty() and _image.get_height() > 0:
		if _image.is_compressed():
			_image = _image.duplicate()
			_image.decompress()
		var _used := _image.get_used_rect()
		if _used.size.y > 0:
			_ratio = float(_image.get_height() - _used.end.y) / float(_image.get_height())
	bottomPadCache[_key] = _ratio
	return _ratio


# 建筑行属于哪座城,优先看 variant=town .
static func TownRowKey(row: Dictionary) -> String:
	var _sprite := str(row.get("sprite", ""))
	if _sprite.ends_with("town_blue.webp"):
		return "town:blue"
	return "town:gold"


# 数据行 -> 世界物件 key（与 interaction_service / object_stream_layer 的查找口径一致） .
static func WorldKeyForRow(tableId: String, row: Dictionary) -> String:
	if tableId == "buildings":
		var _variant := str(row.get("variant", ""))
		var _sprite := str(row.get("sprite", ""))
		if _variant == "town" or (_variant.is_empty()
				and (_sprite.ends_with("town_blue.webp") or _sprite.ends_with("town_gold.webp"))):
			return TownRowKey(row)
		return "prop:%s" % _variant
	if tableId == "resources":
		if str(row.get("kind", "prop")) == "mine":
			return "mine"
		return "prop:%s" % str(row.get("variant", ""))
	if tableId == "sceneObjects":
		# 场景物体行直接写世界键（mountain:big 等），不再从 type/variant 推。
		return str(row.get("worldKey", "")).strip_edges()
	return ""


# 运行时物件 -> key .
static func KeyOf(obj: Dictionary) -> String:
	var _type := str(obj.get("type", ""))
	if _type == "prop":
		return "prop:%s" % str(obj.get("variant", ""))
	if _type == "resource":
		return "resource"
	if _type == "town":
		return TownKeyForOwner(str(obj.get("owner", "")))
	if _type == "mountain":
		# 大山/小丘、石堆/单石的画面差好几倍，共用一个键会画一个改两个（用户 11-05 要求拆开）。
		# 缺省值与运行时出规格同一口径：山缺省按大山，石缺省按单石。
		return MassKey(_type, str(obj.get("variant", "big")))
	if _type == "rock":
		return MassKey(_type, str(obj.get("variant", "one")))
	return _type


# 没在行里选立绘时的默认图（art/... 内容相对键） .
static func DefaultArt(key: String) -> String:
	if key == "town" or key == "town:gold":
		return TOWN_ART_GOLD
	if key == "town:blue":
		return TOWN_ART_BLUE
	if key == "mine":
		return "art/world/towns/mine.webp"
	if MASS_ART.has(key):
		return str((MASS_ART[key] as Dictionary).get("art", ""))
	if key.begins_with("prop:"):
		return "art/world/props/%s.webp" % key.trim_prefix("prop:")
	return ""


# 画布预览规格,与运行时 ObjectSpec 的尺寸口径一致 .
static func CanvasEntry(key: String) -> Dictionary:
	if key == "town" or key.begins_with("town:"):
		return {"key": key, "kind": "town", "height": 380.0, "scale": 1.4,
			"widthCap": 560.0, "iconSize": 0.0}
	if key == "mine":
		return {"key": key, "kind": "mine", "height": 260.0,
			"scale": ADVENTURE_MODEL_DEFINE.BUILDING_ART_SCALE,
			"widthCap": 0.0, "iconSize": 0.0}
	if MASS_ART.has(key):
		# 画布按运行时同一只框出图：高=默认显示高，宽上限=默认显示宽，
		# 这样刷出来的红格与游戏里山石盖住的格完全对齐。
		var _massSize: Vector2 = (MASS_ART[key] as Dictionary).get("size", Vector2(200, 200))
		return {"key": key, "kind": "mass", "height": _massSize.y, "scale": 1.0,
			"widthCap": _massSize.x, "iconSize": 0.0}
	if key.begins_with("prop:"):
		var _variant := key.trim_prefix("prop:")
		return {"key": key, "kind": "prop",
			"height": float(ADVENTURE_MODEL_DEFINE.PROP_HEIGHTS.get(_variant, 180.0)),
			"scale": (ADVENTURE_MODEL_DEFINE.BUILDING_ART_SCALE
				if ADVENTURE_MODEL_DEFINE.BUILDING_ART_PROPS.has(_variant) else 1.0),
			"widthCap": 430.0, "iconSize": 0.0}
	return {"key": key, "kind": "icon", "height": 64.0, "scale": 1.0,
		"widthCap": 0.0, "iconSize": 48.0}


# 从表行建运行时形状表,{"version":1,"shapes":{key: {...}},"buildings":{key: true}} .
static func LoadShapes(buildingsPath := BUILDINGS_PATH, resourcesPath := RESOURCES_PATH,
		sceneObjectsPath := SCENE_OBJECTS_PATH) -> Dictionary:
	var _shapes: Dictionary = {}
	var _buildingKeys: Dictionary = {}
	for _entry in Tables(buildingsPath, resourcesPath, sceneObjectsPath):
		var _tableId := str(_entry[0])
		for _raw in LoadRows(str(_entry[1])):
			if not (_raw is Dictionary):
				continue
			var _row: Dictionary = _raw
			var _key := WorldKeyForRow(_tableId, _row)
			if _key.is_empty():
				continue
			if _tableId == "buildings":
				_buildingKeys[_key] = true
			var _rawShape: Variant = _row.get("interact", {})
			if not (_rawShape is Dictionary):
				continue
			var _shape := NormalizeShape(_rawShape as Dictionary)
			# 顶层参数优先：数据编辑器表单里直接改的触发方式/双半径覆盖 interact 里的旧值。
			var _rowTrigger := str(_row.get("trigger", ""))
			if not _rowTrigger.is_empty():
				_shape["trigger"] = _rowTrigger
			if _row.has("InteractRange"):
				_shape["InteractRange"] = maxf(0.0, float(_row["InteractRange"]))
			if _row.has("ClickRange"):
				_shape["ClickRange"] = maxf(0.0, float(_row["ClickRange"]))
			if not _shape.is_empty():
				_shapes[_key] = _shape
	# 旧表只有一行 "town"（或只配了蓝/金其中一行）时补齐另一座城：
	# 运行时按 owner 找 town:blue / town:gold，缺一边会退回自动占地。
	if _shapes.has("town"):
		var _base: Dictionary = _shapes["town"]
		for _alt in ["town:blue", "town:gold"]:
			if not _shapes.has(_alt):
				_shapes[_alt] = _base.duplicate(true)
	if _shapes.has("town:blue") and not _shapes.has("town:gold"):
		_shapes["town:gold"] = (_shapes["town:blue"] as Dictionary).duplicate(true)
	elif _shapes.has("town:gold") and not _shapes.has("town:blue"):
		_shapes["town:blue"] = (_shapes["town:gold"] as Dictionary).duplicate(true)
	return {"version": VERSION, "shapes": _shapes, "buildings": _buildingKeys}


# 这个 key 是不是建筑（建筑表里的一行） .
static func IsBuildingKey(shapes: Dictionary, key: String) -> bool:
	var _keys: Variant = shapes.get("buildings", {})
	return _keys is Dictionary and (_keys as Dictionary).has(key)


# 行里选了立绘才覆盖默认图,{key: "art/..."} .
static func LoadSprites(buildingsPath := BUILDINGS_PATH, resourcesPath := RESOURCES_PATH,
		sceneObjectsPath := SCENE_OBJECTS_PATH) -> Dictionary:
	var _sprites: Dictionary = {}
	for _entry in Tables(buildingsPath, resourcesPath, sceneObjectsPath):
		var _tableId := str(_entry[0])
		for _raw in LoadRows(str(_entry[1])):
			if not (_raw is Dictionary):
				continue
			var _row: Dictionary = _raw
			var _key := WorldKeyForRow(_tableId, _row)
			var _sprite := str(_row.get("sprite", ""))
			if _key.is_empty() or _sprite.is_empty():
				continue
			if _sprite == DefaultArt(_key):
				continue
			_sprites[_key] = _sprite
	return _sprites


# 行里的显示名,key -> name .
static func LoadNames(buildingsPath := BUILDINGS_PATH, resourcesPath := RESOURCES_PATH,
		sceneObjectsPath := SCENE_OBJECTS_PATH) -> Dictionary:
	var _names: Dictionary = {}
	for _entry in Tables(buildingsPath, resourcesPath, sceneObjectsPath):
		var _tableId := str(_entry[0])
		for _raw in LoadRows(str(_entry[1])):
			if not (_raw is Dictionary):
				continue
			var _row: Dictionary = _raw
			var _key := WorldKeyForRow(_tableId, _row)
			var _display := str(_row.get("name", "")).strip_edges()
			if not _key.is_empty() and not _display.is_empty():
				_names[_key] = _display
	return _names


# 建筑表原始行,运行时的场景入口在没有地图 interactables 时用行里的 scene_mode/scene_id 兜底 .
static func LoadBuildingRows(path := BUILDINGS_PATH) -> Array:
	return LoadRows(path)


# 行里手填的立绘尺寸,key -> Vector2(宽, 高) .
static func LoadArtSizes(buildingsPath := BUILDINGS_PATH, resourcesPath := RESOURCES_PATH,
		sceneObjectsPath := SCENE_OBJECTS_PATH) -> Dictionary:
	var _sizes: Dictionary = {}
	for _entry in Tables(buildingsPath, resourcesPath, sceneObjectsPath):
		var _tableId := str(_entry[0])
		for _raw in LoadRows(str(_entry[1])):
			if not (_raw is Dictionary):
				continue
			var _row: Dictionary = _raw
			var _key := WorldKeyForRow(_tableId, _row)
			if _key.is_empty():
				continue
			var _w := float(_row.get("artWidth", 0.0))
			var _h := float(_row.get("artHeight", 0.0))
			if _w > 0.0 and _h > 0.0:
				_sizes[_key] = Vector2(_w, _h)
	return _sizes


# 行里手填的立绘偏移,key -> Vector2(右移, 下移)，像素 .
static func LoadArtOffsets(buildingsPath := BUILDINGS_PATH, resourcesPath := RESOURCES_PATH,
		sceneObjectsPath := SCENE_OBJECTS_PATH) -> Dictionary:
	var _offsets: Dictionary = {}
	for _entry in Tables(buildingsPath, resourcesPath, sceneObjectsPath):
		var _tableId := str(_entry[0])
		for _raw in LoadRows(str(_entry[1])):
			if not (_raw is Dictionary):
				continue
			var _row: Dictionary = _raw
			var _key := WorldKeyForRow(_tableId, _row)
			if _key.is_empty():
				continue
			var _dx := float(_row.get("artOffsetX", 0.0))
			var _dy := float(_row.get("artOffsetY", 0.0))
			if not (is_zero_approx(_dx) and is_zero_approx(_dy)):
				_offsets[_key] = Vector2(_dx, _dy)
	return _offsets


# tables .
static func Tables(buildingsPath: String, resourcesPath: String,
		sceneObjectsPath: String) -> Array:
	return [["buildings", buildingsPath], ["resources", resourcesPath],
		["sceneObjects", sceneObjectsPath]]


# 加载rows .
static func LoadRows(path: String) -> Array:
	if not FileAccess.file_exists(path):
		return []
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return _parsed if _parsed is Array else []


# 形状的 .
static func ShapeOf(shapes: Dictionary, key: String) -> Dictionary:
	var _rows: Variant = shapes.get("shapes", {})
	if not (_rows is Dictionary):
		return {}
	var _row: Variant = (_rows as Dictionary).get(key, {})
	return _row if _row is Dictionary else {}


# 有没有为这个物件存过数据（存过空障碍也算"手动"） .
static func HasShape(shapes: Dictionary, key: String) -> bool:
	var _rows: Variant = shapes.get("shapes", {})
	return _rows is Dictionary and (_rows as Dictionary).has(key)


# 交互点,Vector2（格空间浮点坐标，可落在格子内任意位置） .
static func PointOf(shape: Dictionary) -> Variant:
	var _raw: Variant = shape.get("point", null)
	if _raw is Array and (_raw as Array).size() >= 2:
		return Vector2(float((_raw as Array)[0]), float((_raw as Array)[1]))
	return null


# 门（寻路点）,点击这栋建筑时人走到这一格再触发 .
static func DoorOf(shape: Dictionary) -> Variant:
	var _raw: Variant = shape.get("door", null)
	if _raw is Array and (_raw as Array).size() >= 2:
		return Vector2(float((_raw as Array)[0]), float((_raw as Array)[1]))
	return null


# 交互点（内圈圆心）,可以和可交互点分开摆 .
static func ClickPointOf(shape: Dictionary) -> Variant:
	var _raw: Variant = shape.get("clickPoint", null)
	if _raw is Array and (_raw as Array).size() >= 2:
		return Vector2(float((_raw as Array)[0]), float((_raw as Array)[1]))
	return PointOf(shape)


# 交互点的立绘 UV（0..1，相对于运行时显示立绘矩形，左上=0,0） .
static func PointUvOf(shape: Dictionary) -> Variant:
	var _raw: Variant = shape.get("pointUv", null)
	if _raw is Array and (_raw as Array).size() >= 2:
		return Vector2(float((_raw as Array)[0]), float((_raw as Array)[1]))
	return null


# 点击/内圈点的立绘 UV .
static func ClickUvOf(shape: Dictionary) -> Variant:
	var _raw: Variant = shape.get("clickUv", null)
	if _raw is Array and (_raw as Array).size() >= 2:
		return Vector2(float((_raw as Array)[0]), float((_raw as Array)[1]))
	return PointUvOf(shape)


# 两个点是否重合（重合时只存 point，省一份冗余数据） .
static func PointsEqual(a: Variant, b: Variant) -> bool:
	if not (a is Vector2) or not (b is Vector2):
		return false
	return (a as Vector2).is_equal_approx(b as Vector2)


# 点落在哪一格（障碍互斥 / 覆盖登记用） .
static func PointCell(point: Variant) -> Vector2i:
	if point is Vector2:
		return Vector2i(roundi((point as Vector2).x), roundi((point as Vector2).y))
	if point is Vector2i:
		return point
	return Vector2i(100000, 100000)


# 有没有手画障碍 .
static func HasBlocked(shape: Dictionary) -> bool:
	return shape.has("blocked")


# 有没有手画通道 .
static func HasPassage(shape: Dictionary) -> bool:
	return shape.has("passage")


# 触发方式,enter=进入内圈自动 .
static func TriggerOf(shape: Dictionary) -> String:
	var _value := str(shape.get("trigger", TRIGGER_DEFAULT))
	return _value if TRIGGERS.has(_value) else TRIGGER_DEFAULT


# 可交互半径（外圈），单位=格（1 格 = 44 像素） .
static func InteractRangeOf(shape: Dictionary) -> float:
	return maxf(0.0, float(shape.get("InteractRange", INTERACT_RANGE_DEFAULT)))


# 交互/点击半径（内圈），单位=格（1 格 = 44 像素） .
static func ClickRangeOf(shape: Dictionary) -> float:
	return maxf(0.0, float(shape.get("ClickRange", CLICK_RANGE_DEFAULT)))


# 障碍格,Array[Vector2i]（相对锚点格） .
static func BlockedOf(shape: Dictionary) -> Array:
	return CellsOf(shape, "blocked")


# 通道格,Array[Vector2i]（相对锚点格） .
static func PassageOf(shape: Dictionary) -> Array:
	return CellsOf(shape, "passage")


# 整块占地,手画障碍 ∪ 手画通道（相对锚点格） .
static func FootprintOf(shape: Dictionary) -> Array:
	var _out: Array = []
	var _seen: Dictionary = {}
	for _key in ["blocked", "passage"]:
		for _raw in CellsOf(shape, _key):
			var _cell: Vector2i = _raw
			if _seen.has(_cell):
				continue
			_seen[_cell] = true
			_out.append(_cell)
	return _out


# 格的 .
static func CellsOf(shape: Dictionary, key: String) -> Array:
	var _out: Array = []
	var _raw: Variant = shape.get(key, [])
	if not (_raw is Array):
		return _out
	for _item in _raw:
		if _item is Array and (_item as Array).size() >= 2:
			_out.append(Vector2i(int((_item as Array)[0]), int((_item as Array)[1])))
		elif _item is Vector2i:
			_out.append(_item)
	return _out


# make形状 .
static func MakeShape(point: Variant, blockedCells: Array, passageCells: Array = [],
		includeBlocked := true, includePassage := false,
		trigger := "", interactRange := -1.0, clickRange := -1.0,
		clickPoint: Variant = null, pointUv: Variant = null, clickUv: Variant = null,
		door: Variant = null) -> Dictionary:
	var _raw := {}
	if point is Vector2:
		_raw["point"] = [snappedf((point as Vector2).x, POINT_PRECISION), snappedf((point as Vector2).y, POINT_PRECISION)]
	elif point is Vector2i:
		_raw["point"] = [point.x, point.y]
	if clickPoint is Vector2:
		_raw["clickPoint"] = [snappedf((clickPoint as Vector2).x, POINT_PRECISION), snappedf((clickPoint as Vector2).y, POINT_PRECISION)]
	elif clickPoint is Vector2i:
		_raw["clickPoint"] = [clickPoint.x, clickPoint.y]
	if pointUv is Vector2:
		_raw["pointUv"] = [snappedf((pointUv as Vector2).x, 0.0001), snappedf((pointUv as Vector2).y, 0.0001)]
	if clickUv is Vector2:
		_raw["clickUv"] = [snappedf((clickUv as Vector2).x, 0.0001), snappedf((clickUv as Vector2).y, 0.0001)]
	if door is Vector2:
		_raw["door"] = [snappedf((door as Vector2).x, POINT_PRECISION), snappedf((door as Vector2).y, POINT_PRECISION)]
	elif door is Vector2i:
		_raw["door"] = [door.x, door.y]
	if includeBlocked:
		var _blocked: Array = []
		for _item in blockedCells:
			if _item is Vector2i:
				_blocked.append([_item.x, _item.y])
		_raw["blocked"] = _blocked
	if includePassage:
		var _passage: Array = []
		for _item in passageCells:
			if _item is Vector2i:
				_passage.append([_item.x, _item.y])
		_raw["passage"] = _passage
	if not trigger.is_empty():
		_raw["trigger"] = trigger
	if interactRange >= 0.0:
		_raw["InteractRange"] = interactRange
	if clickRange >= 0.0:
		_raw["ClickRange"] = clickRange
	return NormalizeShape(_raw)


# 统一清洗一条记录,保留有点/有手画障碍/有通道/触发参数的键，空条目返回空字典 .
static func NormalizeShape(shape: Dictionary) -> Dictionary:
	var _point: Variant = PointOf(shape)
	var _clickPoint: Variant = ClickPointOf(shape)
	var _passage: Array = PassageOf(shape)
	var _passageSet := {}
	for _raw in _passage:
		_passageSet[_raw] = true
	var _door: Variant = DoorOf(shape)
	var _out := {}
	if _point is Vector2:
		_out["point"] = [snappedf((_point as Vector2).x, POINT_PRECISION), snappedf((_point as Vector2).y, POINT_PRECISION)]
	var _pointUv: Variant = PointUvOf(shape)
	var _clickUv: Variant = ClickUvOf(shape)
	if _pointUv is Vector2:
		_out["pointUv"] = [snappedf((_pointUv as Vector2).x, 0.0001), snappedf((_pointUv as Vector2).y, 0.0001)]
	if _clickUv is Vector2 and _pointUv is Vector2 and not PointsEqual(_clickUv, _pointUv):
		_out["clickUv"] = [snappedf((_clickUv as Vector2).x, 0.0001), snappedf((_clickUv as Vector2).y, 0.0001)]
	# 两个点重合时只留 point，避免多存一份冗余坐标。
	if _clickPoint is Vector2 and not PointsEqual(_point, _clickPoint):
		_out["clickPoint"] = [snappedf((_clickPoint as Vector2).x, POINT_PRECISION), snappedf((_clickPoint as Vector2).y, POINT_PRECISION)]
	if _door is Vector2:
		_out["door"] = [snappedf((_door as Vector2).x, POINT_PRECISION), snappedf((_door as Vector2).y, POINT_PRECISION)]
	if shape.has("passage"):
		var _passageOut: Array = []
		for _raw in _passage:
			_passageOut.append([_raw.x, _raw.y])
		_out["passage"] = _passageOut
	if shape.has("blocked"):
		var _blocked: Array = []
		for _raw in BlockedOf(shape):
			var _cell: Vector2i = _raw
			if _passageSet.has(_cell):
				continue
			_blocked.append([_cell.x, _cell.y])
		_out["blocked"] = _blocked
	var _triggerValue := str(shape.get("trigger", ""))
	if TRIGGERS.has(_triggerValue):
		_out["trigger"] = _triggerValue
	if shape.has("InteractRange"):
		_out["InteractRange"] = maxf(0.0, float(shape.get("InteractRange", 0.0)))
	if shape.has("ClickRange"):
		_out["ClickRange"] = maxf(0.0, float(shape.get("ClickRange", 0.0)))
	return _out
