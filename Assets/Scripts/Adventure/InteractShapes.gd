extends RefCounted

# 可交互物件的立绘, 入口点, 障碍和通道都存进数据编辑器的表行, 建筑表 buildings.json 按 variant 映射世界物件 .

# 冒险模型定义脚本, 查建筑和道具的缩放尺寸 .
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

# 建筑表文件 buildings.json 的路径 .
const BUILDINGS_PATH := "res://Assets/Config/data/buildings.json"
# 副本表文件 caves.json 的路径 .
const CAVES_PATH := "res://Assets/Config/data/caves.json"
# 资源表文件 resources.json 的路径 .
const RESOURCES_PATH := "res://Assets/Config/data/resources.json"
# 场景物件表文件 sceneObjects.json 的路径 .
const SCENE_OBJECTS_PATH := "res://Assets/Config/data/sceneObjects.json"
# 形状表结构的版本号 .
const VERSION := 1
# 交互触发方式, enter 表示进入自动触发, key 表示按键, mouse 表示鼠标点击 .
const TRIGGERS := ["enter", "key", "mouse"]
# 没写触发方式时的默认值, 默认鼠标点击 .
const TRIGGER_DEFAULT := "mouse"
# 可交互半径(外圈)与交互和点击半径(内圈), 单位是格, 1 格为 TILE.y/2 即 44 像素, 以立绘上的交互点为圆心按画面像素圆判定, 不再用格空间欧氏距离 .
const INTERACT_RANGE_DEFAULT := 3.0
# 没写点击半径时的默认值, 单位是格 .
const CLICK_RANGE_DEFAULT := 2.0
# 交互点坐标是格空间浮点, 格子中心为整数 .
const POINT_PRECISION := 0.001


# 城堡按 owner 分两套形状, 蓝城用 townBlue 立绘, 金城用 townGold 等其余 owner 的立绘 .
const TOWN_ART_BLUE := "art/world/towns/townBlue.webp"
# 金城默认立绘路径 .
const TOWN_ART_GOLD := "art/world/towns/townGold.webp"


# 按 owner 取城镇键, blue 用蓝城, 其余用金城 .
static func TownKeyForOwner(owner: String) -> String:
	return "town:blue" if owner == "blue" else "town:gold"


# 山石四档的默认立绘, 游戏内显示尺寸和落影尺寸 .
const MASS_ART := {
	"mountain:big": {"art": "art/world/mountains/mountainBig.webp",
		"size": Vector2(360, 285), "shadow": Vector2(170, 32)},
	# 小丘这一档的立绘, 显示尺寸和落影尺寸 .
	"mountain:small": {"art": "art/world/mountains/hillSmall.webp",
		"size": Vector2(260, 167), "shadow": Vector2(130, 24)},
	"rock:group": {"art": "art/world/mountains/rockGroup.webp",
		"size": Vector2(140, 89), "shadow": Vector2(80, 18)},
	"rock:one": {"art": "art/world/mountains/rockOne.webp",
		"size": Vector2(98, 71), "shadow": Vector2(50, 14)},
}


# 山石物件转成场景物体键, 和运行时出规格用的键保持一致, 生成器写 mountain 的 big/hill 和 rock 的 group/one, 运行时认 big 和 group, 其余归小档 .
static func MassKey(type: String, variant: String) -> String:
	if type == "mountain":
		return "mountain:big" if variant == "big" else "mountain:small"
	if type == "rock":
		return "rock:group" if variant == "group" else "rock:one"
	return type


# 取这一档山石的默认立绘和尺寸配置 .
static func MassArt(key: String) -> Dictionary:
	# 从默认立绘表里取这一档的配置 .
	var _entry: Variant = MASS_ART.get(key, {})
	return _entry if _entry is Dictionary else {}

# 缓存每张贴图底部透明行占整张图高度的比例 .
static var bottomPadCache: Dictionary = {}

# 计算贴图底部透明行占整张图高度的比例, 用来把立绘底部对齐到格子 .
static func VisibleBottomRatio(texture: Texture2D) -> float:
	if texture == null:
		return 0.0
	# 用贴图实例编号做缓存键 .
	var _key := texture.get_instance_id()
	# 先查缓存, 命中就直接返回 .
	var _cached: Variant = bottomPadCache.get(_key)
	if _cached != null:
		return float(_cached)
	# 默认认为底部没有透明行 .
	var _ratio := 0.0
	# 取贴图图像用来扫描有效像素范围 .
	var _image: Image = texture.get_image()
	if _image != null and not _image.is_empty() and _image.get_height() > 0:
		if _image.is_compressed():
			_image = _image.duplicate()
			_image.decompress()
		# 取有效像素的包围矩形 .
		var _used := _image.get_used_rect()
		if _used.size.y > 0:
			_ratio = float(_image.get_height() - _used.end.y) / float(_image.get_height())
	bottomPadCache[_key] = _ratio
	return _ratio


# 建筑行属于哪座城, 优先看 variant 是否为 town .
static func TownRowKey(row: Dictionary) -> String:
	# 取行里配置的立绘路径 .
	var _sprite := str(row.get("sprite", ""))
	if _sprite.ends_with("townBlue.webp"):
		return "town:blue"
	return "town:gold"


# 数据行转成世界物件键, 和 InteractionService 与 ObjectStreamLayer 的查找方式保持一致 .
static func WorldKeyForRow(tableId: String, row: Dictionary) -> String:
	if tableId == "buildings":
		# 取建筑行的 variant .
		var _variant := str(row.get("variant", ""))
		# 取建筑行配置的立绘路径 .
		var _sprite := str(row.get("sprite", ""))
		if _variant == "town" or (_variant.is_empty()
				and (_sprite.ends_with("townBlue.webp") or _sprite.ends_with("townGold.webp"))):
			return TownRowKey(row)
		return "prop:%s" % _variant
	if tableId == "caves":
		# 取副本行的变体名作世界键, 空时退回 ID(整数浮点收敛成整数字面量)
		var _caveVariant := str(row.get("variant", "")).strip_edges()
		if _caveVariant.is_empty():
			var _idRaw: Variant = row.get("id", "")
			if _idRaw is float and is_equal_approx(float(_idRaw), roundf(float(_idRaw))):
				_caveVariant = str(int(_idRaw))
			else:
				_caveVariant = str(_idRaw).strip_edges()
		if _caveVariant.is_empty():
			_caveVariant = str(row.get("name", "")).strip_edges()
		return "cave:%s" % _caveVariant
	# 资源表的矿洞统一用 mine 键 .
	if tableId == "resources":
		if str(row.get("kind", "prop")) == "mine":
			return "mine"
		return "prop:%s" % str(row.get("variant", ""))
	if tableId == "sceneObjects":
		# 场景物体行直接写世界键, 比如 mountain 的 big 档, 不再从 type 和 variant 推 .
		return str(row.get("worldKey", "")).strip_edges()
	return ""


# 运行时物件转成世界物件键 .
static func KeyOf(obj: Dictionary) -> String:
	# 取物件类型 .
	var _type := str(obj.get("type", ""))
	if _type == "prop":
		return "prop:%s" % str(obj.get("variant", ""))
	if _type == "cave":
		return "cave:%s" % str(obj.get("variant", ""))
	if _type == "resource":
		return "resource"
	if _type == "town":
		return TownKeyForOwner(str(obj.get("owner", "")))
	if _type == "mountain":
		# 大山和小丘, 石堆和单石的画面尺寸差好几倍, 共用一个键会画一个改两个, 所以按键拆开 .
		# 缺省值和运行时出规格保持一致, 山缺省按大山, 石缺省按单石 .
		return MassKey(_type, str(obj.get("variant", "big")))
	if _type == "rock":
		return MassKey(_type, str(obj.get("variant", "one")))
	return _type


# 没在行里选立绘时用的默认图, 路径相对 art 目录 .
static func DefaultArt(key: String) -> String:
	if key == "town" or key == "town:gold":
		return TOWN_ART_GOLD
	if key == "town:blue":
		return TOWN_ART_BLUE
	if key == "mine":
		return "art/world/towns/mine.webp"
	# 山石档位用默认立绘表里的路径 .
	if MASS_ART.has(key):
		return str((MASS_ART[key] as Dictionary).get("art", ""))
	if key.begins_with("cave:"):
		return "art/world/caves/%s.webp" % key.trim_prefix("cave:")
	if key.begins_with("prop:"):
		return "art/world/props/%s.webp" % key.trim_prefix("prop:")
	return ""


# 画布预览规格, 和运行时 ObjectSpec 的尺寸保持一致 .
static func CanvasEntry(key: String) -> Dictionary:
	if key == "town" or key.begins_with("town:"):
		return {"key": key, "kind": "town", "height": 380.0, "scale": 1.4,
			"widthCap": 560.0, "iconSize": 0.0}
	if key == "mine":
		return {"key": key, "kind": "mine", "height": 260.0,
			"scale": ADVENTURE_MODEL_DEFINE.BUILDING_ART_SCALE,
			"widthCap": 0.0, "iconSize": 0.0}
	if MASS_ART.has(key):
		# 画布按运行时同一个框出图, 高取默认显示高, 宽上限取默认显示宽, 
		# 这样刷出来的红格和游戏里山石盖住的格完全对齐 .
		var _massSize: Vector2 = (MASS_ART[key] as Dictionary).get("size", Vector2(200, 200))
		return {"key": key, "kind": "mass", "height": _massSize.y, "scale": 1.0,
			"widthCap": _massSize.x, "iconSize": 0.0}
	if key.begins_with("cave:"):
		return {"key": key, "kind": "cave", "height": 260.0,
			"scale": ADVENTURE_MODEL_DEFINE.BUILDING_ART_SCALE,
			"widthCap": 430.0, "iconSize": 0.0}
	if key.begins_with("prop:"):
		# 去掉 prop 前缀得到道具变体名 .
		var _variant := key.trim_prefix("prop:")
		return {"key": key, "kind": "prop",
			"height": float(ADVENTURE_MODEL_DEFINE.PROP_HEIGHTS.get(_variant, 180.0)),
			"scale": (ADVENTURE_MODEL_DEFINE.BUILDING_ART_SCALE
				if ADVENTURE_MODEL_DEFINE.BUILDING_ART_PROPS.has(_variant) else 1.0),
			"widthCap": 430.0, "iconSize": 0.0}
	return {"key": key, "kind": "icon", "height": 64.0, "scale": 1.0,
		"widthCap": 0.0, "iconSize": 48.0}


# 从表行建运行时形状表, 返回 version, shapes 和 buildings 三个键的字典 .
static func LoadShapes(buildingsPath := BUILDINGS_PATH, resourcesPath := RESOURCES_PATH,
		sceneObjectsPath := SCENE_OBJECTS_PATH) -> Dictionary:
	# 按世界键存放的形状表 .
	var _shapes: Dictionary = {}
	# 记录哪些世界键是建筑 .
	var _buildingKeys: Dictionary = {}
	# 遍历建筑表, 资源表和场景物件表 .
	for _entry in Tables(buildingsPath, resourcesPath, sceneObjectsPath):
		# 当前表名 .
		var _tableId := str(_entry[0])
		# 遍历当前表的所有数据行 .
		for _raw in LoadRows(str(_entry[1])):
			if not (_raw is Dictionary):
				continue
			# 当前数据行 .
			var _row: Dictionary = _raw
			# 算这一行对应的世界物件键 .
			var _key := WorldKeyForRow(_tableId, _row)
			if _key.is_empty():
				continue
			if _tableId == "buildings":
				_buildingKeys[_key] = true
			# 取行里的 interact 形状配置 .
			var _rawShape: Variant = _row.get("interact", {})
			if not (_rawShape is Dictionary):
				continue
			# 清洗成标准形状记录 .
			var _shape := NormalizeShape(_rawShape as Dictionary)
			# 顶层参数优先, 数据编辑器表单里直接改的触发方式和双半径会覆盖 interact 里的旧值 .
			var _rowTrigger := str(_row.get("trigger", ""))
			if not _rowTrigger.is_empty():
				_shape["trigger"] = _rowTrigger
			if _row.has("interactRange"):
				_shape["interactRange"] = maxf(0.0, float(_row["interactRange"]))
			if _row.has("clickRange"):
				_shape["clickRange"] = maxf(0.0, float(_row["clickRange"]))
			if not _shape.is_empty():
				_shapes[_key] = _shape
	# 旧表只有一行 town 或只配了蓝城和金城其中一行时补齐另一座城, 
	# 运行时按 owner 找蓝城和金城两个键, 缺一边会退回自动占地 .
	if _shapes.has("town"):
		# 旧表里通用的城镇形状 .
		var _base: Dictionary = _shapes["town"]
		# 蓝城和金城两个键都补齐 .
		for _alt in ["town:blue", "town:gold"]:
			if not _shapes.has(_alt):
				_shapes[_alt] = _base.duplicate(true)
	if _shapes.has("town:blue") and not _shapes.has("town:gold"):
		_shapes["town:gold"] = (_shapes["town:blue"] as Dictionary).duplicate(true)
	elif _shapes.has("town:gold") and not _shapes.has("town:blue"):
		_shapes["town:blue"] = (_shapes["town:gold"] as Dictionary).duplicate(true)
	return {"version": VERSION, "shapes": _shapes, "buildings": _buildingKeys}


# 这个键是不是建筑, 也就是建筑表里的一行 .
static func IsBuildingKey(shapes: Dictionary, key: String) -> bool:
	# 取形状表里记录的建筑键集合 .
	var _keys: Variant = shapes.get("buildings", {})
	return _keys is Dictionary and (_keys as Dictionary).has(key)


# 行里选了立绘才覆盖默认图, 返回从键到立绘路径的字典 .
static func LoadSprites(buildingsPath := BUILDINGS_PATH, resourcesPath := RESOURCES_PATH,
		sceneObjectsPath := SCENE_OBJECTS_PATH) -> Dictionary:
	# 按世界键存放的自定义立绘路径 .
	var _sprites: Dictionary = {}
	# 遍历建筑表, 资源表和场景物件表 .
	for _entry in Tables(buildingsPath, resourcesPath, sceneObjectsPath):
		# 当前表名 .
		var _tableId := str(_entry[0])
		# 遍历当前表的所有数据行 .
		for _raw in LoadRows(str(_entry[1])):
			if not (_raw is Dictionary):
				continue
			# 当前数据行 .
			var _row: Dictionary = _raw
			# 算这一行对应的世界物件键 .
			var _key := WorldKeyForRow(_tableId, _row)
			# 取行里配置的立绘路径 .
			var _sprite := str(_row.get("sprite", ""))
			if _key.is_empty() or _sprite.is_empty():
				continue
			if _sprite == DefaultArt(_key):
				continue
			_sprites[_key] = _sprite
	return _sprites


# 行里的显示名, 返回从键到名字的字典 .
static func LoadNames(buildingsPath := BUILDINGS_PATH, resourcesPath := RESOURCES_PATH,
		sceneObjectsPath := SCENE_OBJECTS_PATH) -> Dictionary:
	# 按世界键存放的显示名 .
	var _names: Dictionary = {}
	# 遍历建筑表, 资源表和场景物件表 .
	for _entry in Tables(buildingsPath, resourcesPath, sceneObjectsPath):
		# 当前表名 .
		var _tableId := str(_entry[0])
		# 遍历当前表的所有数据行 .
		for _raw in LoadRows(str(_entry[1])):
			if not (_raw is Dictionary):
				continue
			# 当前数据行 .
			var _row: Dictionary = _raw
			# 算这一行对应的世界物件键 .
			var _key := WorldKeyForRow(_tableId, _row)
			# 取行里的显示名 .
			var _display := str(_row.get("name", "")).strip_edges()
			if not _key.is_empty() and not _display.is_empty():
				_names[_key] = _display
	return _names


# 建筑表原始行, 运行时的场景入口在没有地图 interactables 时用行里的 sceneMode 和 sceneId 兜底 .
static func LoadBuildingRows(path := BUILDINGS_PATH) -> Array:
	return LoadRows(path)


# 副本表原始行, 运行时副本入口按它查 sceneMode 和 sceneId .
static func LoadCaveRows(path := CAVES_PATH) -> Array:
	return LoadRows(path)


# 行里手填的立绘尺寸, 返回从键到宽高向量的字典 .
static func LoadArtSizes(buildingsPath := BUILDINGS_PATH, resourcesPath := RESOURCES_PATH,
		sceneObjectsPath := SCENE_OBJECTS_PATH) -> Dictionary:
	# 按世界键存放的手填立绘尺寸 .
	var _sizes: Dictionary = {}
	# 遍历建筑表, 资源表和场景物件表 .
	for _entry in Tables(buildingsPath, resourcesPath, sceneObjectsPath):
		# 当前表名 .
		var _tableId := str(_entry[0])
		# 遍历当前表的所有数据行 .
		for _raw in LoadRows(str(_entry[1])):
			if not (_raw is Dictionary):
				continue
			# 当前数据行 .
			var _row: Dictionary = _raw
			# 算这一行对应的世界物件键 .
			var _key := WorldKeyForRow(_tableId, _row)
			if _key.is_empty():
				continue
			# 取行里手填的立绘宽度 .
			var _w := float(_row.get("artWidth", 0.0))
			# 取行里手填的立绘高度 .
			var _h := float(_row.get("artHeight", 0.0))
			if _w > 0.0 and _h > 0.0:
				_sizes[_key] = Vector2(_w, _h)
	return _sizes


# 行里手填的立绘偏移, 返回从键到偏移向量的字典, 单位像素 .
static func LoadArtOffsets(buildingsPath := BUILDINGS_PATH, resourcesPath := RESOURCES_PATH,
		sceneObjectsPath := SCENE_OBJECTS_PATH) -> Dictionary:
	# 按世界键存放的手填立绘偏移 .
	var _offsets: Dictionary = {}
	# 遍历建筑表, 资源表和场景物件表 .
	for _entry in Tables(buildingsPath, resourcesPath, sceneObjectsPath):
		# 当前表名 .
		var _tableId := str(_entry[0])
		# 遍历当前表的所有数据行 .
		for _raw in LoadRows(str(_entry[1])):
			if not (_raw is Dictionary):
				continue
			# 当前数据行 .
			var _row: Dictionary = _raw
			# 算这一行对应的世界物件键 .
			var _key := WorldKeyForRow(_tableId, _row)
			if _key.is_empty():
				continue
			# 取行里手填的横向偏移 .
			var _dx := float(_row.get("artOffsetX", 0.0))
			# 取行里手填的纵向偏移 .
			var _dy := float(_row.get("artOffsetY", 0.0))
			if not (is_zero_approx(_dx) and is_zero_approx(_dy)):
				_offsets[_key] = Vector2(_dx, _dy)
	return _offsets


# 四张表的表名和路径, 供加载循环遍历 .
static func Tables(buildingsPath: String, resourcesPath: String,
		sceneObjectsPath: String, cavesPath := CAVES_PATH) -> Array:
	return [["buildings", buildingsPath], ["caves", cavesPath], ["resources", resourcesPath],
		["sceneObjects", sceneObjectsPath]]


# 读入一张表的 JSON 行数组, 文件不存在或格式不对时返回空数组 .
static func LoadRows(path: String) -> Array:
	if not FileAccess.file_exists(path):
		return []
	# 解析 JSON 文本 .
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return _parsed if _parsed is Array else []


# 按世界键取这个物件的形状记录 .
static func ShapeOf(shapes: Dictionary, key: String) -> Dictionary:
	# 取形状表字典 .
	var _rows: Variant = shapes.get("shapes", {})
	if not (_rows is Dictionary):
		return {}
	# 取这个键对应的形状记录 .
	var _row: Variant = (_rows as Dictionary).get(key, {})
	return _row if _row is Dictionary else {}


# 有没有为这个物件存过形状数据, 存过空障碍也算手动配置过 .
static func HasShape(shapes: Dictionary, key: String) -> bool:
	# 取形状表字典 .
	var _rows: Variant = shapes.get("shapes", {})
	return _rows is Dictionary and (_rows as Dictionary).has(key)


# 交互点, 返回 Vector2 或 null, 坐标是格空间浮点, 可落在格子内任意位置 .
static func PointOf(shape: Dictionary) -> Variant:
	# 取交互点坐标数组 .
	var _raw: Variant = shape.get("point", null)
	if _raw is Array and (_raw as Array).size() >= 2:
		return Vector2(float((_raw as Array)[0]), float((_raw as Array)[1]))
	return null


# 门, 也就是寻路点, 点击这栋建筑时人走到这一格再触发 .
static func DoorOf(shape: Dictionary) -> Variant:
	# 取门坐标数组 .
	var _raw: Variant = shape.get("door", null)
	if _raw is Array and (_raw as Array).size() >= 2:
		return Vector2(float((_raw as Array)[0]), float((_raw as Array)[1]))
	return null


# 内圈圆心, 也就是点击点, 可以和可交互点分开摆 .
static func ClickPointOf(shape: Dictionary) -> Variant:
	# 取点击点坐标数组 .
	var _raw: Variant = shape.get("clickPoint", null)
	if _raw is Array and (_raw as Array).size() >= 2:
		return Vector2(float((_raw as Array)[0]), float((_raw as Array)[1]))
	return PointOf(shape)


# 交互点的立绘 UV, 取值 0 到 1, 相对于运行时显示立绘矩形, 左上角为原点 .
static func PointUvOf(shape: Dictionary) -> Variant:
	# 取交互点的立绘 UV 数组 .
	var _raw: Variant = shape.get("pointUv", null)
	if _raw is Array and (_raw as Array).size() >= 2:
		return Vector2(float((_raw as Array)[0]), float((_raw as Array)[1]))
	return null


# 点击点和内圈点的立绘 UV .
static func ClickUvOf(shape: Dictionary) -> Variant:
	# 取点击点的立绘 UV 数组 .
	var _raw: Variant = shape.get("clickUv", null)
	if _raw is Array and (_raw as Array).size() >= 2:
		return Vector2(float((_raw as Array)[0]), float((_raw as Array)[1]))
	return PointUvOf(shape)


# 两个点是否重合, 重合时只存 point, 省一份冗余数据 .
static func PointsEqual(a: Variant, b: Variant) -> bool:
	if not (a is Vector2) or not (b is Vector2):
		return false
	return (a as Vector2).is_equal_approx(b as Vector2)


# 点落在哪一格, 障碍互斥和覆盖登记用 .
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


# 触发方式, enter 表示进入内圈自动触发 .
static func TriggerOf(shape: Dictionary) -> String:
	# 取 trigger 字段, 没写时用默认值 .
	var _value := str(shape.get("trigger", TRIGGER_DEFAULT))
	return _value if TRIGGERS.has(_value) else TRIGGER_DEFAULT


# 可交互半径(外圈), 单位是格, 1 格为 44 像素 .
static func InteractRangeOf(shape: Dictionary) -> float:
	return maxf(0.0, float(shape.get("interactRange", INTERACT_RANGE_DEFAULT)))


# 交互和点击半径(内圈), 单位是格, 1 格为 44 像素 .
static func ClickRangeOf(shape: Dictionary) -> float:
	return maxf(0.0, float(shape.get("clickRange", CLICK_RANGE_DEFAULT)))


# 障碍格列表, 元素是 Vector2i, 坐标相对锚点格 .
static func BlockedOf(shape: Dictionary) -> Array:
	return CellsOf(shape, "blocked")


# 通道格列表, 元素是 Vector2i, 坐标相对锚点格 .
static func PassageOf(shape: Dictionary) -> Array:
	return CellsOf(shape, "passage")


# 整块占地（红格/通道/交互点）是否避开一组临时预约格，同组落位规划用 .
static func FootprintFree(key: String, shapes: Dictionary, cell: Vector2i,
		blocked: Dictionary, walk: Dictionary) -> bool:
	# 取该物件的交互形状 .
	var _shape := ShapeOf(shapes, key)
	# 红格与通道合并后的整块占地 .
	var _offsets: Array = FootprintOf(_shape)
	# 逐个占地格检查 .
	for _rawOff in _offsets:
		var _at: Vector2i = cell + (_rawOff as Vector2i)
		if blocked.has(_at) or walk.has(_at):
			return false
	# 交互点和点击点也算可走格，不能压到别人的占地 .
	for _rawPoint in [PointOf(_shape), ClickPointOf(_shape)]:
		if _rawPoint is Vector2:
			var _ptCell := PointCell(_rawPoint)
			if blocked.has(cell + _ptCell) or walk.has(cell + _ptCell):
				return false
	return not blocked.has(cell) and not walk.has(cell)


# 整块占地, 手画障碍和手画通道合并后的格子, 坐标相对锚点格 .
static func FootprintOf(shape: Dictionary) -> Array:
	# 合并后的占地格列表 .
	var _out: Array = []
	# 记录已经加过的格子, 避免重复 .
	var _seen: Dictionary = {}
	# 依次合并手画障碍和手画通道 .
	for _key in ["blocked", "passage"]:
		# 遍历这一类格子的每个格子 .
		for _raw in CellsOf(shape, _key):
			# 当前格子 .
			var _cell: Vector2i = _raw
			if _seen.has(_cell):
				continue
			_seen[_cell] = true
			_out.append(_cell)
	return _out


# 取形状里某一类格子列表, 比如 blocked 或 passage .
static func CellsOf(shape: Dictionary, key: String) -> Array:
	# 解析出来的格子列表 .
	var _out: Array = []
	# 取原始格子数组 .
	var _raw: Variant = shape.get(key, [])
	if not (_raw is Array):
		return _out
	# 逐项转成 Vector2i .
	for _item in _raw:
		if _item is Array and (_item as Array).size() >= 2:
			_out.append(Vector2i(int((_item as Array)[0]), int((_item as Array)[1])))
		elif _item is Vector2i:
			_out.append(_item)
	return _out


# 组装一条形状记录并做统一清洗 .
static func MakeShape(point: Variant, blockedCells: Array, passageCells: Array = [],
		includeBlocked := true, includePassage := false,
		trigger := "", interactRange := -1.0, clickRange := -1.0,
		clickPoint: Variant = null, pointUv: Variant = null, clickUv: Variant = null,
		door: Variant = null) -> Dictionary:
	# 先攒一份原始字段字典 .
	var _raw := {}
	if point is Vector2:
		_raw["point"] = [snappedf((point as Vector2).x, POINT_PRECISION), snappedf((point as Vector2).y, POINT_PRECISION)]
	elif point is Vector2i:
		_raw["point"] = [point.x, point.y]
	# 点击点按 Vector2 存一份坐标 .
	if clickPoint is Vector2:
		_raw["clickPoint"] = [snappedf((clickPoint as Vector2).x, POINT_PRECISION), snappedf((clickPoint as Vector2).y, POINT_PRECISION)]
	elif clickPoint is Vector2i:
		_raw["clickPoint"] = [clickPoint.x, clickPoint.y]
	# 交互点的立绘 UV 按四位小数存一份 .
	if pointUv is Vector2:
		_raw["pointUv"] = [snappedf((pointUv as Vector2).x, 0.0001), snappedf((pointUv as Vector2).y, 0.0001)]
	if clickUv is Vector2:
		_raw["clickUv"] = [snappedf((clickUv as Vector2).x, 0.0001), snappedf((clickUv as Vector2).y, 0.0001)]
	# 门的位置按格坐标存一份 .
	if door is Vector2:
		_raw["door"] = [snappedf((door as Vector2).x, POINT_PRECISION), snappedf((door as Vector2).y, POINT_PRECISION)]
	elif door is Vector2i:
		_raw["door"] = [door.x, door.y]
	if includeBlocked:
		# 把障碍格转成坐标数组 .
		var _blocked: Array = []
		# 遍历每个障碍格 .
		for _item in blockedCells:
			if _item is Vector2i:
				_blocked.append([_item.x, _item.y])
		_raw["blocked"] = _blocked
	if includePassage:
		# 把通道格转成坐标数组 .
		var _passage: Array = []
		# 遍历每个通道格 .
		for _item in passageCells:
			if _item is Vector2i:
				_passage.append([_item.x, _item.y])
		_raw["passage"] = _passage
	# 没写 trigger 时默认不存触发方式 .
	if not trigger.is_empty():
		_raw["trigger"] = trigger
	if interactRange >= 0.0:
		_raw["interactRange"] = interactRange
	if clickRange >= 0.0:
		_raw["clickRange"] = clickRange
	return NormalizeShape(_raw)


# 清洗一条形状记录, 保留有点, 有手画障碍, 有通道和有触发参数的键, 空条目返回空字典 .
static func NormalizeShape(shape: Dictionary) -> Dictionary:
	# 取交互点 .
	var _point: Variant = PointOf(shape)
	# 取点击点 .
	var _clickPoint: Variant = ClickPointOf(shape)
	# 取通道格列表 .
	var _passage: Array = PassageOf(shape)
	# 通道格集合, 清洗障碍时用来剔除重叠格 .
	var _passageSet := {}
	# 把通道格登记进集合 .
	for _raw in _passage:
		_passageSet[_raw] = true
	# 取门的位置 .
	var _door: Variant = DoorOf(shape)
	# 清洗后的形状记录 .
	var _out := {}
	if _point is Vector2:
		_out["point"] = [snappedf((_point as Vector2).x, POINT_PRECISION), snappedf((_point as Vector2).y, POINT_PRECISION)]
	# 取交互点的立绘 UV .
	var _pointUv: Variant = PointUvOf(shape)
	# 取点击点的立绘 UV .
	var _clickUv: Variant = ClickUvOf(shape)
	if _pointUv is Vector2:
		_out["pointUv"] = [snappedf((_pointUv as Vector2).x, 0.0001), snappedf((_pointUv as Vector2).y, 0.0001)]
	if _clickUv is Vector2 and _pointUv is Vector2 and not PointsEqual(_clickUv, _pointUv):
		_out["clickUv"] = [snappedf((_clickUv as Vector2).x, 0.0001), snappedf((_clickUv as Vector2).y, 0.0001)]
	# 两个点重合时只留 point, 避免多存一份冗余坐标 .
	if _clickPoint is Vector2 and not PointsEqual(_point, _clickPoint):
		_out["clickPoint"] = [snappedf((_clickPoint as Vector2).x, POINT_PRECISION), snappedf((_clickPoint as Vector2).y, POINT_PRECISION)]
	if _door is Vector2:
		_out["door"] = [snappedf((_door as Vector2).x, POINT_PRECISION), snappedf((_door as Vector2).y, POINT_PRECISION)]
	if shape.has("passage"):
		# 输出用的通道格坐标数组 .
		var _passageOut: Array = []
		# 把通道格转成坐标数组 .
		for _raw in _passage:
			_passageOut.append([_raw.x, _raw.y])
		_out["passage"] = _passageOut
	if shape.has("blocked"):
		# 输出用的障碍格坐标数组 .
		var _blocked: Array = []
		# 遍历障碍格 .
		for _raw in BlockedOf(shape):
			# 当前障碍格 .
			var _cell: Vector2i = _raw
			if _passageSet.has(_cell):
				continue
			_blocked.append([_cell.x, _cell.y])
		_out["blocked"] = _blocked
	# 取触发方式 .
	var _triggerValue := str(shape.get("trigger", ""))
	if TRIGGERS.has(_triggerValue):
		_out["trigger"] = _triggerValue
	if shape.has("interactRange"):
		_out["interactRange"] = maxf(0.0, float(shape.get("interactRange", 0.0)))
	if shape.has("clickRange"):
		_out["clickRange"] = maxf(0.0, float(shape.get("clickRange", 0.0)))
	return _out
