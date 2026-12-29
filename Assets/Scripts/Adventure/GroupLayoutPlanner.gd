extends RefCounted

## 独立布置组（fixedLayout = true）的解析/外接边界/锚点合法性/刚性落位纯规则 .
## 编辑器布置窗口与地图生成器共用这一份规则 , 组内局部坐标一律为整数格偏移 .
## 组没有预设尺寸 , 边界取所有部件实际占地格的最小/最大 X 与 Y 外接矩形（贴边 , 不加固定外圈） .
## 碰撞不变量 : 任意两个部件的占地集合（红格 + 蓝格 + 交互点 + 锚点格）两两不交 ,
## 保证 WorldObjectStore 一格一物不覆盖 , 收尾 ClearInteractPassages 不误删组内物件 .

const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const CONST_DEFINE := preload("res://Assets/Scripts/Core/define/ConstDefine.gd")

const BUILDINGS_PATH := "res://Assets/Config/data/buildings.json"
const SCENE_OBJECTS_PATH := "res://Assets/Config/data/sceneObjects.json"
const RESOURCES_PATH := "res://Assets/Config/data/resources.json"
const NPCS_PATH := "res://Assets/Config/data/npcs.json"
const ENEMIES_PATH := "res://Assets/Config/data/enemies.json"
const HEROES_PATH := "res://Assets/Config/data/heroes.json"

## 独立布置组边界在生成期外扩的缓冲格数 , 防止后续副本入口与挖掘点贴脸插入 .
const LAYOUT_BUFFER_CELLS := 2

# 地图格位掩码标记（仅落组规划内部使用） :
# 1 = 已有占用或预留格（固定位置清场后解除） ; 2 = 水/山岩/岩浆不可走 ;
# 4 = 森林自动树格（部件锚点避开） ; 8 = 道路（非人物部件占地避开） ; 16 = 已有山石立绘覆盖 .
const MASK_RESERVED := 1
const MASK_BAD_TERRAIN := 2
const MASK_FOREST_TREE := 4
const MASK_PATH := 8
const MASK_ROCK := 16


#region 数据读取与缓存

static var cachedTables: Dictionary = {}


## 清空表缓存（编辑器每次打开布置窗口时调用 , 吃到数据编辑器刚保存的数据） .
static func ClearCache() -> void:
	cachedTables.clear()


static func ReadJsonArray(path: String) -> Array:
	if cachedTables.has(path):
		return cachedTables[path]
	var _rows: Array = []
	if FileAccess.file_exists(path):
		var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if _parsed is Array:
			_rows = _parsed
	cachedTables[path] = _rows
	return _rows


static func IsFixedLayout(def: Dictionary) -> bool:
	return bool(def.get("fixedLayout", false))


## 角色身份键：DataService.Enemy 按 tag（空则 name）建索引 , 不能存数字行号 id .
static func HeroIdentity(row: Dictionary) -> String:
	var _key := str(row.get("tag", "")).strip_edges()
	if _key.is_empty():
		_key = str(row.get("name", "")).strip_edges()
	return _key


static func RowMatches(row: Dictionary, key: String) -> bool:
	if key.is_empty():
		return false
	for _field in ["worldKey", "variant", "tag", "name", "id"]:
		if row.has(_field) and CONST_DEFINE.IdText(row.get(_field)) == key:
			return true
	return false


static func FindRow(rows: Array, key: String) -> Dictionary:
	for _raw in rows:
		if _raw is Dictionary and RowMatches(_raw, key):
			return _raw
	return {}


static func FindEnemyTeam(key: String) -> Dictionary:
	if key.is_empty():
		return {}
	for _raw in ReadJsonArray(ENEMIES_PATH):
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		for _field in ["tag", "name", "id"]:
			if str(_row.get(_field, "")).strip_edges() == key:
				return _row
	return {}


static func TownOwnerOfBuilding(row: Dictionary) -> String:
	if row.is_empty():
		return ""
	var _key := INTERACT_SHAPES.WorldKeyForRow("buildings", row)
	if _key == "town:blue":
		return "blue"
	if _key == "town:gold":
		return "gold"
	return ""


static func WorldKeyToTypeVariant(worldKey: String) -> Dictionary:
	match worldKey:
		"mountain:big":
			return {"type": "mountain", "variant": "big"}
		"mountain:small":
			return {"type": "mountain", "variant": "hill"}
		"rock:group":
			return {"type": "rock", "variant": "group"}
		"rock:one":
			return {"type": "rock", "variant": "one"}
		_:
			if worldKey.begins_with("prop:"):
				return {"type": "prop", "variant": worldKey.trim_prefix("prop:")}
			return {"type": "prop", "variant": worldKey}

#endregion


#region 部件描述与占地偏移

static func PropDefOf(variant: String) -> Variant:
	for _raw in ADVENTURE_MODEL_DEFINE.PROPS:
		if _raw is Dictionary and str((_raw as Dictionary).get("key", "")) == variant:
			return _raw
	return null


static func IsPathTerrain(terrain: int) -> bool:
	return terrain >= ADVENTURE_MODEL_DEFINE.ROAD and terrain <= ADVENTURE_MODEL_DEFINE.BRIDGE


static func TerrainSolidLand(terrain: int) -> bool:
	return terrain != ADVENTURE_MODEL_DEFINE.WATER \
		and terrain != ADVENTURE_MODEL_DEFINE.ROCK \
		and terrain != ADVENTURE_MODEL_DEFINE.LAVA


static func DefaultArtOfShapeKey(shapeKey: String) -> String:
	var _direct := INTERACT_SHAPES.DefaultArt(shapeKey)
	if not _direct.is_empty():
		return _direct
	if shapeKey.begins_with("prop:"):
		return "art/world/props/%s.webp" % shapeKey.trim_prefix("prop:")
	return ""


static func MountainFallbackOffsets(variant: String) -> Array:
	if variant == "big":
		return [Vector2i(0, 0), Vector2i(-3, -3), Vector2i(-2, -3), Vector2i(-3, -2),
			Vector2i(-2, -2), Vector2i(-1, -2), Vector2i(-2, -1), Vector2i(-1, -1), Vector2i(0, -1)]
	return [Vector2i(0, 0), Vector2i(-1, -1)]


static func PassageAndPointOffsets(shape: Dictionary) -> Array:
	var _out: Array = []
	for _raw in INTERACT_SHAPES.PassageOf(shape):
		if not _out.has(_raw):
			_out.append(_raw)
	for _rawP in [INTERACT_SHAPES.PointOf(shape), INTERACT_SHAPES.ClickPointOf(shape)]:
		if _rawP is Vector2:
			var _c := INTERACT_SHAPES.PointCell(_rawP)
			if not _out.has(_c):
				_out.append(_c)
	return _out


static func MergeOffsets(a: Array, b: Array) -> Array:
	var _out: Array = a.duplicate()
	for _raw in b:
		if not _out.has(_raw):
			_out.append(_raw)
	return _out


## 解析元素字典为独立布置部件描述（窗口预览 / 边界计算 / 落位共用） .
static func DescribePart(element: Dictionary, shapes: Dictionary) -> Dictionary:
	var _worldKey := str(element.get("worldKey", "")).strip_edges()
	var _kind := str(element.get("kind", "building"))
	var _type := "prop"
	var _variant := ""
	var _ownerSide := ""
	var _shapeKey := ""
	var _enemyId := ""
	var _name := ""
	var _artPath := ""
	var _level := maxi(1, int(element.get("level", 1)))
	var _valid := false

	if not _worldKey.is_empty():
		var _soRow := FindRow(ReadJsonArray(SCENE_OBJECTS_PATH), _worldKey)
		var _soKey := str(_soRow.get("worldKey", _worldKey)) if not _soRow.is_empty() else _worldKey
		var _tv := WorldKeyToTypeVariant(_soKey)
		_type = str(_tv["type"])
		_variant = str(_tv["variant"])
		_shapeKey = _soKey
		if not _soRow.is_empty():
			_valid = true
			_name = str(_soRow.get("name", _variant))
			_artPath = str(_soRow.get("sprite", ""))
	elif _kind == "npc":
		var _npcKey := str(element.get("npc", "")).strip_edges()
		if _npcKey.is_empty():
			_npcKey = str(element.get("variant", "")).strip_edges()
		var _npcRow := FindRow(ReadJsonArray(NPCS_PATH), _npcKey)
		_type = "npc"
		_shapeKey = "npc"
		if not _npcRow.is_empty():
			_valid = true
			_variant = CONST_DEFINE.IdText(_npcRow.get("id", ""))
			_name = str(_npcRow.get("name", "人物"))
			_artPath = str(_npcRow.get("portrait", ""))
	elif _kind == "monster":
		var _enemyKey := str(element.get("enemy", "")).strip_edges()
		if _enemyKey.is_empty():
			_enemyKey = str(element.get("variant", "")).strip_edges()
		_type = "monster"
		_shapeKey = "monster"
		var _explicitTeam := bool(element.get("heroSingle", false)) or element.has("teamKind") or element.has("teamId") \
			or bool(element.get("teamLeader", false))
		var _teamRow := {} if _explicitTeam else FindEnemyTeam(_enemyKey)
		if not _teamRow.is_empty():
			# 敌人队伍表：只落队长一个世界物件 , 队员在战斗时展开（与普通组一致） .
			var _leader := str(_teamRow.get("leader", "")).strip_edges()
			var _leaderRow := FindRow(ReadJsonArray(HEROES_PATH), _leader)
			_enemyId = _leader
			_variant = _leader
			_name = str(_teamRow.get("name", _leader))
			_artPath = str(_leaderRow.get("sprite", ""))
			_valid = not _enemyId.is_empty() and not _leaderRow.is_empty()
		else:
			# 角色表单角色：按单体野怪刷 , enemyId 存角色 tag 或 name .
			var _heroRow := FindRow(ReadJsonArray(HEROES_PATH), _enemyKey)
			if not _heroRow.is_empty():
				_valid = true
				_enemyId = HeroIdentity(_heroRow)
				_variant = _enemyId
				_name = str(_heroRow.get("name", "怪物"))
				_artPath = str(_heroRow.get("sprite", ""))
				if not element.has("level") and _heroRow.has("level"):
					_level = maxi(1, int(_heroRow.get("level", 1)))
	else:
		# 建筑：先查建筑表（含府衙/城堡/路灯/牌坊/石龛） , 再查资源表矿洞与景物表（树/灌木/山石景） .
		var _variantIn := str(element.get("variant", "")).strip_edges()
		var _bRow := FindRow(ReadJsonArray(BUILDINGS_PATH), _variantIn)
		if not _bRow.is_empty():
			var _bVariant := str(_bRow.get("variant", ""))
			_ownerSide = TownOwnerOfBuilding(_bRow)
			_name = str(_bRow.get("name", _bVariant))
			_artPath = str(_bRow.get("sprite", ""))
			if not _ownerSide.is_empty():
				_type = "town"
				_variant = ""
				_shapeKey = INTERACT_SHAPES.TownKeyForOwner(_ownerSide)
				_valid = true
			elif not _bVariant.is_empty():
				_type = "prop"
				_variant = _bVariant
				_shapeKey = "prop:%s" % _variant
				_valid = true
		else:
			_variant = _variantIn
			_type = "prop"
			_shapeKey = "prop:%s" % _variant
			var _rRow := FindRow(ReadJsonArray(RESOURCES_PATH), _variantIn)
			if not _rRow.is_empty() and str(_rRow.get("kind", "")) == "mine":
				_type = "mine"
				_shapeKey = "mine"
				_name = str(_rRow.get("name", "矿洞"))
				_valid = true
			elif not _variantIn.is_empty():
				if not _rRow.is_empty() and str(_rRow.get("kind", "prop")) == "prop":
					_name = str(_rRow.get("name", _variant))
					_valid = true
				var _pDef: Variant = PropDefOf(_variantIn)
				if _pDef is Dictionary:
					if _name.is_empty():
						_name = str((_pDef as Dictionary).get("name", _variantIn))
					_valid = true

	if _artPath.is_empty() and (_type == "prop" or _type == "mountain" or _type == "rock"):
		_artPath = DefaultArtOfShapeKey(_shapeKey)

	var _blockedOff: Array = []
	var _walkOff: Array = []
	var _footOff: Array = [Vector2i.ZERO]
	if _type != "npc" and _type != "monster":
		if _type == "mountain" or _type == "rock":
			var _mShape := INTERACT_SHAPES.ShapeOf(shapes, _shapeKey)
			_blockedOff = INTERACT_SHAPES.BlockedOf(_mShape) if INTERACT_SHAPES.HasBlocked(_mShape) else MountainFallbackOffsets(_variant)
			_footOff = MergeOffsets(_blockedOff, [Vector2i.ZERO])
		else:
			var _shape := INTERACT_SHAPES.ShapeOf(shapes, _shapeKey)
			_walkOff = PassageAndPointOffsets(_shape)
			_blockedOff = INTERACT_SHAPES.BlockedOf(_shape) if INTERACT_SHAPES.HasBlocked(_shape) else [Vector2i.ZERO]
			_footOff = MergeOffsets(MergeOffsets(_blockedOff, _walkOff), [Vector2i.ZERO])

	return {
		"valid": _valid, "type": _type, "variant": _variant, "owner": _ownerSide,
		"shapeKey": _shapeKey, "name": _name, "art": _artPath,
		"blocked": _blockedOff, "walk": _walkOff, "foot": _footOff,
		"level": _level, "enemyId": _enemyId,
	}

#endregion


#region 外接边界

## 计算组内已布置部件的贴边外接矩形（组内局部格坐标 , 允许负坐标） .
static func LayoutBounds(def: Dictionary, shapes: Dictionary) -> Dictionary:
	var _minX := 0
	var _minY := 0
	var _maxX := -1
	var _maxY := -1
	var _any := false
	var _validCount := 0
	var _elements: Variant = def.get("elements", [])
	if _elements is Array:
		for _raw in _elements:
			if not (_raw is Dictionary):
				continue
			var _element: Dictionary = _raw
			if not _element.has("x") or not _element.has("y"):
				continue
			var _part := DescribePart(_element, shapes)
			if not bool(_part["valid"]):
				continue
			_validCount += 1
			var _base := Vector2i(int(_element.get("x", 0)), int(_element.get("y", 0)))
			var _cells: Array = [_base]
			for _rawOff in (_part["foot"] as Array):
				_cells.append(_base + (_rawOff as Vector2i))
			if not str(_element.get("npc", "")).is_empty() and _element.has("npcX") and _element.has("npcY"):
				_cells.append(Vector2i(int(_element.get("npcX", 0)), int(_element.get("npcY", 0))))
			for _rawC in _cells:
				var _at: Vector2i = _rawC
				if not _any:
					_minX = _at.x
					_minY = _at.y
					_maxX = _at.x
					_maxY = _at.y
					_any = true
				else:
					_minX = mini(_minX, _at.x)
					_minY = mini(_minY, _at.y)
					_maxX = maxi(_maxX, _at.x)
					_maxY = maxi(_maxY, _at.y)
	if not _any or _validCount == 0:
		return {"rect": Rect2i(Vector2i.ZERO, Vector2i.ZERO), "originOffset": Vector2i.ZERO, "count": 0}
	var _rect := Rect2i(Vector2i(_minX, _minY), Vector2i(_maxX - _minX + 1, _maxY - _minY + 1))
	return {"rect": _rect, "originOffset": Vector2i(-_minX, -_minY), "count": _validCount}


static func LayoutBoxSize(def: Dictionary, shapes: Dictionary) -> Vector2i:
	return (LayoutBounds(def, shapes)["rect"] as Rect2i).size

#endregion


#region 快速规划

## 预编译一组的占地相对偏移（相对外接框左上角 (0,0) , 以 width 为行宽编码成整数） , 供全图锚点扫描复用 .
static func CompileGroup(def: Dictionary, shapes: Dictionary, width: int) -> Dictionary:
	var _boundsInfo := LayoutBounds(def, shapes)
	var _bounds: Rect2i = _boundsInfo["rect"]
	if int(_boundsInfo["count"]) <= 0 or _bounds.size.x <= 0 or _bounds.size.y <= 0:
		return {"ok": false, "reason": "组内没有已布置的部件", "size": _bounds.size}

	# 部件坐标先减去外接框 min , 换算成「相对外接框左上角」的格偏移 dx/dy（落图时 rectPos + (dx,dy) ） .
	var _minX := _bounds.position.x
	var _minY := _bounds.position.y
	# 编码行宽取 max(width, _bounds.end.x + abs(_minX) + 64) , 确保相对偏移和余数不串行 .
	var _stride := maxi(width, _bounds.size.x + absi(_minX) + absi(_minY) + 64)
	var _allRel := PackedInt32Array()
	var _nonActorRel := PackedInt32Array()
	var _anchorRel := PackedInt32Array()
	var _allSet: Dictionary = {}
	var _nonActorSet: Dictionary = {}
	var _anchorSet: Dictionary = {}
	var _parts: Array = []

	var _elements: Array = def.get("elements", []) if def.get("elements", []) is Array else []
	for _idx in range(_elements.size()):
		var _raw: Variant = _elements[_idx]
		if not (_raw is Dictionary):
			continue
		var _el: Dictionary = _raw
		if not _el.has("x") or not _el.has("y"):
			return {"ok": false, "reason": "第 %d 个成员未设置组内坐标 , 请在布置窗口摆放" % (_idx + 1), "size": _bounds.size}
		var _part := DescribePart(_el, shapes)
		if not bool(_part["valid"]):
			return {"ok": false, "reason": "第 %d 个成员在数据表中不存在（可能被删）" % (_idx + 1), "size": _bounds.size}
		var _lx := int(_el.get("x", 0))
		var _ly := int(_el.get("y", 0))
		var _dx := _lx - _minX
		var _dy := _ly - _minY
		_parts.append({"element": _el, "part": _part, "dx": _dx, "dy": _dy, "lx": _lx, "ly": _ly})
		var _isActor := str(_part["type"]) == "npc" or str(_part["type"]) == "monster"
		# 每个部件的脚面格 = 锚点 + 整块占地偏移（含锚点本身） , 各部件之间两两不交（由 _allSet 查重） .
		var _ownCells: Dictionary = {}
		_ownCells[Vector2i(_lx, _ly)] = true
		for _rawOff in (_part["foot"] as Array):
			_ownCells[Vector2i(_lx, _ly) + (_rawOff as Vector2i)] = true
		for _rawCell in _ownCells.keys():
			var _cell: Vector2i = _rawCell
			var _rx := _cell.x - _minX
			var _ry := _cell.y - _minY
			var _key := _ry * _stride + _rx
			if _allSet.has(_key):
				return {"ok": false, "reason": "部件「%s」与其他部件占地重叠" % str(_part["name"]), "size": _bounds.size}
			_allSet[_key] = true
			_allRel.append(_key)
			if not _isActor:
				_nonActorRel.append(_key)
		var _anchorKey := (_ly - _minY) * _stride + (_lx - _minX)
		if not _anchorSet.has(_anchorKey):
			_anchorSet[_anchorKey] = true
			_anchorRel.append(_anchorKey)

	# 附加 NPC 显式定位偏移 : 与组内其它部件占地格不重叠才允许 .
	var _attachRel: Array = []
	var _attachList: Array = []
	for _pRaw in _parts:
		var _pItem: Dictionary = _pRaw
		var _elP: Dictionary = _pItem["element"]
		var _pType := str((_pItem["part"] as Dictionary)["type"])
		if (_pType == "prop" or _pType == "town") and not str(_elP.get("npc", "")).is_empty() \
				and _elP.has("npcX") and _elP.has("npcY"):
			var _ax := int(_elP.get("npcX", 0)) - _minX
			var _ay := int(_elP.get("npcY", 0)) - _minY
			var _akey := _ay * _stride + _ax
			if _allSet.has(_akey):
				return {"ok": false, "reason": "附加 NPC 定位与其他部件占地重叠", "size": _bounds.size}
			_attachRel.append(_akey)
			_attachList.append(Vector2i(_ax, _ay))

	return {
		"ok": true, "reason": "", "size": _bounds.size, "stride": _stride,
		"allRel": _allRel, "nonActorRel": _nonActorRel, "anchorRel": _anchorRel,
		"attachRel": _attachRel, "attachPosRel": _attachList, "parts": _parts,
	}


## 把外部字段转成行宽编码偏移：编码用的是 stride , 映射到地图格时按 stride 除余还原 x/y .
static func DecodeOffset(code: int, stride: int) -> Vector2i:
	return Vector2i(code % stride, int(code / stride))


## 单次构建地图位掩码（int 一维数组） , 供全图扫描 O(1) 查格 .
static func BuildMask(tiles: Array, width: int, height: int, occupied: Dictionary,
		reservedBlocked: Dictionary, reservedWalk: Dictionary, rockCover: Dictionary) -> PackedByteArray:
	var _mask := PackedByteArray()
	_mask.resize(width * height)
	for _y in range(height):
		var _row: Array = tiles[_y]
		var _base := _y * width
		for _x in range(width):
			var _t := int(_row[_x])
			var _m := 0
			if not TerrainSolidLand(_t):
				_m |= MASK_BAD_TERRAIN
			elif IsPathTerrain(_t):
				_m |= MASK_PATH
			if WORLD_LOGIC.ForestTreeHashOf(_t, Vector2i(_x, _y)) >= 0:
				_m |= MASK_FOREST_TREE
			_mask[_base + _x] = _m
	for _dict in [occupied, reservedBlocked, reservedWalk]:
		for _cellRaw in (_dict as Dictionary).keys():
			var _c: Vector2i = _cellRaw
			if _c.x >= 0 and _c.y >= 0 and _c.x < width and _c.y < height:
				_mask[_c.y * width + _c.x] |= MASK_RESERVED
	for _cellR in rockCover.keys():
		var _cr: Vector2i = _cellR
		if _cr.x >= 0 and _cr.y >= 0 and _cr.x < width and _cr.y < height:
			_mask[_cr.y * width + _cr.x] |= MASK_ROCK
	return _mask


## 在位掩码上判定某外接左上角锚点是否可放整组（纯计算 , 无字典分配） .
static func MaskAllows(compiled: Dictionary, mask: PackedByteArray, width: int, anchor: Vector2i, fixed: bool) -> bool:
	var _size: Vector2i = compiled["size"]
	var _height := int(mask.size() / maxi(width, 1))
	if _size.x <= 0 or _size.y <= 0 or anchor.x < 1 or anchor.y < 1 \
			or anchor.x + _size.x > width - 1 or anchor.y + _size.y > _height - 1:
		return false
	var _stride: int = compiled["stride"]
	# 非人物部件整格占地 : 避水/岩/路/山石覆盖 ; 随机模式还避开所有已占用/预留格（fixed 清场后只避山石覆盖） .
	var _nonActorMask := MASK_BAD_TERRAIN | MASK_PATH | MASK_ROCK | (0 if fixed else MASK_RESERVED)
	for _code in (compiled["nonActorRel"] as PackedInt32Array):
		var _o := DecodeOffset(_code, _stride)
		var _idx := (anchor.y + _o.y) * width + (anchor.x + _o.x)
		if (int(mask[_idx]) & _nonActorMask) != 0:
			return false
	# 人物/怪物整格占地 : 避水/岩/山石覆盖（人与怪可以站在建筑通道蓝格上 , 只要不压非人物占地） .
	var _actorMask := MASK_BAD_TERRAIN | MASK_ROCK | (0 if fixed else MASK_RESERVED)
	for _codeA in (compiled["allRel"] as PackedInt32Array):
		var _oa := DecodeOffset(_codeA, _stride)
		var _idxA := (anchor.y + _oa.y) * width + (anchor.x + _oa.x)
		if (int(mask[_idxA]) & _actorMask) != 0:
			return false
	# 各部件锚点格额外避开森林自动树格 , 保证摆在哪一格那里就不长自动树 .
	var _anchorMask := _actorMask | MASK_FOREST_TREE
	for _codeB in (compiled["anchorRel"] as PackedInt32Array):
		var _ob := DecodeOffset(_codeB, _stride)
		var _idxB := (anchor.y + _ob.y) * width + (anchor.x + _ob.x)
		if (int(mask[_idxB]) & _anchorMask) != 0:
			return false
	# 显式定位的附加 NPC 落点检查 .
	for _codeC in compiled["attachRel"]:
		var _oc := DecodeOffset(int(_codeC), _stride)
		var _idxC := (anchor.y + _oc.y) * width + (anchor.x + _oc.x)
		if (int(mask[_idxC]) & _actorMask) != 0:
			return false
	return true


## 外部调用接口：试算单个锚点是否能落整组（纯函数 , 不改地图） .
static func PlanAtAnchor(tiles: Array, width: int, height: int, occupied: Dictionary,
		reservedBlocked: Dictionary, reservedWalk: Dictionary, shapes: Dictionary,
		rockCover: Dictionary, def: Dictionary, anchor: Vector2i, fixed: bool) -> Dictionary:
	var _compiled := CompileGroup(def, shapes, width)
	var _size: Vector2i = _compiled["size"]
	if not bool(_compiled["ok"]):
		return {"ok": false, "reason": str(_compiled["reason"]), "items": [], "rect": Rect2i(anchor, _size)}
	var _mask := BuildMask(tiles, width, height, occupied, reservedBlocked, reservedWalk, rockCover)
	if not MaskAllows(_compiled, _mask, width, anchor, fixed):
		return {"ok": false, "reason": "锚点 (%d, %d) 处外接矩形压到水/路/山体/其他物件/森林树格" % [anchor.x, anchor.y], "items": [], "rect": Rect2i(anchor, _size)}
	return {"ok": true, "reason": "", "compiled": _compiled, "rect": Rect2i(anchor, _size)}


## 枚举全图合法锚点（供窗口「可放下性」统计） .
static func FindAllValidAnchors(tiles: Array, width: int, height: int, occupied: Dictionary,
		reservedBlocked: Dictionary, reservedWalk: Dictionary, shapes: Dictionary,
		rockCover: Dictionary, def: Dictionary) -> Array:
	var _compiled := CompileGroup(def, shapes, width)
	if not bool(_compiled["ok"]):
		return []
	var _mask := BuildMask(tiles, width, height, occupied, reservedBlocked, reservedWalk, rockCover)
	return ScanAnchors(_compiled, _mask, width, height)


static func ScanAnchors(compiled: Dictionary, mask: PackedByteArray, width: int, height: int) -> Array:
	var _out: Array = []
	var _size: Vector2i = compiled["size"]
	var _maxX := width - _size.x - 2
	var _maxY := height - _size.y - 2
	for _ay in range(1, maxi(1, _maxY + 1)):
		for _ax in range(1, maxi(1, _maxX + 1)):
			if MaskAllows(compiled, mask, width, Vector2i(_ax, _ay), false):
				_out.append(Vector2i(_ax, _ay))
	return _out

#endregion


#region 落子与整组入口

## 清场固定位置 : 只移除外接框内非（山脉/矿洞/城）物件 , 且只撤销属于被移除物件的预约格 .
static func ClearForFixed(tiles: Array, width: int, height: int, objects: Array,
		occupied: Dictionary, reservedBlocked: Dictionary, reservedWalk: Dictionary,
		rect: Rect2i) -> void:
	var _keepIds: Dictionary = {}
	var _keep: Array = []
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _t := str(_obj.get("type", ""))
		var _pos := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _t == "mountain" or _t == "mine" or _t == "town" or not rect.has_point(_pos):
			_keep.append(_obj)
			_keepIds[str(_obj.get("id", ""))] = true
	objects.clear()
	objects.append_array(_keep)
	for _y in range(maxi(rect.position.y, 0), mini(rect.end.y, height)):
		for _x in range(maxi(rect.position.x, 0), mini(rect.end.x, width)):
			var _c := Vector2i(_x, _y)
			if occupied.has(_c) and not _keepIds.has(str(occupied[_c])):
				occupied.erase(_c)
			if reservedBlocked.has(_c) and not _keepIds.has(str(reservedBlocked[_c])):
				reservedBlocked.erase(_c)
			if reservedWalk.has(_c) and not _keepIds.has(str(reservedWalk[_c])):
				reservedWalk.erase(_c)
	# 与原生固定位置组（PlaceFixedGroup）一致 : 清场外接框内的水域/岩石/森林 , 保证用户指定坐标必落（保留城/矿/山周围除外） .
	for _y in range(maxi(rect.position.y, 0), mini(rect.end.y, height)):
		for _x in range(maxi(rect.position.x, 0), mini(rect.end.x, width)):
			var _cell := Vector2i(_x, _y)
			if not _keepIds.has(str(occupied.get(_cell, ""))) and not reservedBlocked.has(_cell):
				tiles[_y][_x] = ADVENTURE_MODEL_DEFINE.GRASS


static func PlaceFixedLayoutGroup(tiles: Array, width: int, height: int, objects: Array,
		occupied: Dictionary, reservedBlocked: Dictionary, reservedWalk: Dictionary,
		shapes: Dictionary, rockCover: Dictionary, rng: RandomNumberGenerator, def: Dictionary,
		monsterRespawnDays: int) -> Dictionary:
	var _groupId := str(def.get("id", ""))
	var _compiled := CompileGroup(def, shapes, width)
	if not bool(_compiled["ok"]):
		return {"ok": false, "placed": 0, "anchor": Vector2i(-1, -1), "reason": str(_compiled["reason"])}

	var _size: Vector2i = _compiled["size"]
	var _isFixed := bool(def.get("fixed", false))
	var _chosen := Vector2i(-1, -1)

	if _isFixed:
		_chosen = Vector2i(int(def.get("x", -1)), int(def.get("y", -1)))
		if _chosen.x < 1 or _chosen.y < 1 or _chosen.x + _size.x > width - 1 or _chosen.y + _size.y > height - 1:
			return {"ok": false, "placed": 0, "anchor": _chosen, "reason": "固定坐标超出地图可用范围"}
		ClearForFixed(tiles, width, height, objects, occupied, reservedBlocked, reservedWalk, Rect2i(_chosen, _size))
		# 固定位置清场后重算山石覆盖（只统计保留的山石） , 校验外接框不与保留山脉/矿洞/城或水/路冲突 .
		var _freshRock := CollectRockCoverFrom(objects, shapes, width, height)
		var _mask := BuildMask(tiles, width, height, occupied, reservedBlocked, reservedWalk, _freshRock)
		if not MaskAllows(_compiled, _mask, width, _chosen, false):
			return {"ok": false, "placed": 0, "anchor": _chosen, "reason": "固定坐标处外接矩形与保留山脉/矿洞/城或水/路冲突"}
	else:
		var _mask2 := BuildMask(tiles, width, height, occupied, reservedBlocked, reservedWalk, rockCover)
		var _candidates := ScanAnchors(_compiled, _mask2, width, height)
		if _candidates.is_empty():
			return {"ok": false, "placed": 0, "anchor": Vector2i(-1, -1), "reason": "未找到能完整容纳整组（%d×%d）的空地锚点" % [_size.x, _size.y]}
		_chosen = _candidates[rng.randi_range(0, _candidates.size() - 1)]

	var _mapW := width
	var _mapH := height
	var _placed := CommitPlacement(objects, occupied, reservedBlocked, reservedWalk,
		_groupId, _compiled, _chosen, monsterRespawnDays, _mapW, _mapH)

	var _rect := Rect2i(_chosen, _size)
	var _outer := _rect.grow(LAYOUT_BUFFER_CELLS)
	var _tag := "layoutBuf:" + _groupId
	for _y in range(maxi(_outer.position.y, 0), mini(_outer.end.y, height)):
		for _x in range(maxi(_outer.position.x, 0), mini(_outer.end.x, width)):
			var _c := Vector2i(_x, _y)
			if _rect.has_point(_c) or occupied.has(_c) or reservedBlocked.has(_c) or reservedWalk.has(_c):
				continue
			reservedBlocked[_c] = _tag

	return {"ok": true, "placed": _placed, "anchor": _chosen, "reason": ""}


static func CollectRockCoverFrom(objects: Array, shapes: Dictionary, width: int, height: int) -> Dictionary:
	var _cover: Dictionary = {}
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		var _o: Dictionary = _raw
		var _type := str(_o.get("type", ""))
		if _type != "mountain" and _type != "rock":
			continue
		var _variant := str(_o.get("variant", "big" if _type == "mountain" else "one"))
		var _sKey := INTERACT_SHAPES.MassKey(_type, _variant)
		var _s := INTERACT_SHAPES.ShapeOf(shapes, _sKey)
		var _offs: Array = INTERACT_SHAPES.BlockedOf(_s) if INTERACT_SHAPES.HasBlocked(_s) else MountainFallbackOffsets(_variant)
		for _rawOff in _offs:
			var _c: Vector2i = Vector2i(int(_o.get("x", 0)), int(_o.get("y", 0))) + (_rawOff as Vector2i)
			if _c.x >= 0 and _c.y >= 0 and _c.x < width and _c.y < height:
				_cover[_c] = true
	return _cover


static func CommitPlacement(objects: Array, occupied: Dictionary,
		reservedBlocked: Dictionary, reservedWalk: Dictionary,
		groupId: String, compiled: Dictionary, rectPos: Vector2i, monsterRespawnDays: int,
		width: int, height: int) -> int:
	var _placed := 0
	var _items: Array = (compiled["parts"] as Array).duplicate()
	_items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var _ta := str((a["part"] as Dictionary)["type"])
		var _tb := str((b["part"] as Dictionary)["type"])
		return (_ta != "npc" and _ta != "monster") and (_tb == "npc" or _tb == "monster"))

	for _rawItem in _items:
		var _it: Dictionary = _rawItem
		var _pos := rectPos + Vector2i(int(_it["dx"]), int(_it["dy"]))
		var _part: Dictionary = _it["part"]
		var _el: Dictionary = _it["element"]
		var _type := str(_part["type"])
		if _type == "npc":
			PlacedAppendNpc(objects, occupied, _pos, str(_part["variant"]), groupId, rectPos, _el)
			_placed += 1
		elif _type == "monster":
			PlacedAppendMonster(objects, occupied, _pos, _part, groupId, rectPos, _el, monsterRespawnDays)
			_placed += 1
		else:
			var _objId := UniqueId(objects, _type)
			var _obj := {
				"id": _objId,
				"type": _type,
				"x": _pos.x,
				"y": _pos.y,
				"name": str(_part["name"]),
				"group": groupId,
				"groupAnchor": [rectPos.x, rectPos.y],
			}
			if _type == "prop":
				_obj["variant"] = str(_part["variant"])
				_obj["block"] = PropBlocks(str(_part["variant"]))
			elif _type == "mountain" or _type == "rock":
				_obj["variant"] = str(_part["variant"])
			elif _type == "town":
				_obj["owner"] = str(_part["owner"])
				_obj["zone"] = -1
			var _sceneId := str(_el.get("sceneId", "")).strip_edges()
			if not _sceneId.is_empty():
				_obj["sceneId"] = _sceneId
			objects.append(_obj)
			occupied[_pos] = _objId
			ReservePartFootprint(reservedBlocked, reservedWalk, _pos, _part, _objId)
			_placed += 1

		# 建筑附加 NPC : 显式 npcX/npcY 时按外接框相对偏移直落 , 否则贴建筑旁挑最近空位 .
		var _attachKey := str(_el.get("npc", "")).strip_edges()
		var _attachRow := FindRow(ReadJsonArray(NPCS_PATH), _attachKey)
		if (_type == "prop" or _type == "town") and not _attachRow.is_empty():
			var _attachCell := Vector2i(-1, -1)
			if _el.has("npcX") and _el.has("npcY"):
				var _minOffset := Vector2i(int(_it["lx"]) - int(_it["dx"]), int(_it["ly"]) - int(_it["dy"]))
				_attachCell = rectPos + Vector2i(int(_el.get("npcX", 0)), int(_el.get("npcY", 0))) - _minOffset
			else:
				_attachCell = FindAttachNear(objects, occupied, _pos, _part, width, height)
			if _attachCell.x >= 0 and not occupied.has(_attachCell):
				PlacedAppendNpc(objects, occupied, _attachCell, CONST_DEFINE.IdText(_attachRow.get("id", "")), groupId, rectPos, {"npc": _attachKey}, _pos)
				_placed += 1

	return _placed


static func PropBlocks(variant: String) -> bool:
	var _def: Variant = PropDefOf(variant)
	if _def is Dictionary:
		return bool((_def as Dictionary).get("block", true))
	return not (variant.begins_with("bush") or variant == "shrubs" or variant == "bonfire")


static func ReservePartFootprint(reservedBlocked: Dictionary, reservedWalk: Dictionary,
		pos: Vector2i, part: Dictionary, objId: String) -> void:
	if str(part["type"]) == "npc" or str(part["type"]) == "monster":
		return
	for _rawW in (part["walk"] as Array):
		var _wc: Vector2i = pos + (_rawW as Vector2i)
		if not reservedWalk.has(_wc):
			reservedWalk[_wc] = objId
	for _rawB in (part["blocked"] as Array):
		var _bc: Vector2i = pos + (_rawB as Vector2i)
		if not reservedBlocked.has(_bc):
			reservedBlocked[_bc] = objId


static func UniqueId(objects: Array, prefix: String) -> String:
	var _used: Dictionary = {}
	for _raw in objects:
		if _raw is Dictionary:
			_used[str((_raw as Dictionary).get("id", ""))] = true
	var _i := objects.size()
	var _id := "%s_%d" % [prefix, _i]
	while _used.has(_id):
		_i += 1
		_id = "%s_%d" % [prefix, _i]
	return _id


static func PlacedAppendNpc(objects: Array, occupied: Dictionary, pos: Vector2i,
		npcVariant: String, groupId: String, anchor: Vector2i, el: Dictionary, homeBuilding: Vector2i = Vector2i(-1, -1)) -> void:
	var _row := FindRow(ReadJsonArray(NPCS_PATH), npcVariant)
	var _obj := {
		"id": UniqueId(objects, "npc"),
		"type": "npc",
		"x": pos.x,
		"y": pos.y,
		"variant": CONST_DEFINE.IdText(_row.get("id", npcVariant)),
		"name": str(_row.get("name", "人物")),
		"portrait": str(_row.get("portrait", "")),
		"group": groupId,
		"groupAnchor": [anchor.x, anchor.y],
	}
	var _ai := str(el.get("ai", "")).strip_edges()
	if not _ai.is_empty():
		_obj["ai"] = _ai
	var _dlg := str(el.get("dialogue", "")).strip_edges()
	if not _dlg.is_empty():
		_obj["dialogue"] = _dlg
	if homeBuilding.x >= 0:
		_obj["homeBuilding"] = [homeBuilding.x, homeBuilding.y]
	objects.append(_obj)
	occupied[pos] = str(_obj["id"])


static func PlacedAppendMonster(objects: Array, occupied: Dictionary, pos: Vector2i,
		part: Dictionary, groupId: String, anchor: Vector2i, el: Dictionary, respawnDays: int) -> void:
	var _key := str(part["enemyId"])
	var _explicitTeam := bool(el.get("heroSingle", false)) or el.has("teamKind") or el.has("teamId") or bool(el.get("teamLeader", false))
	var _teamRow := {} if _explicitTeam else FindEnemyTeam(str(el.get("enemy", "")))
	var _level := maxi(1, int(el.get("level", part.get("level", 1))))
	var _obj := {
		"id": UniqueId(objects, "monster"),
		"type": "monster",
		"x": pos.x,
		"y": pos.y,
		"name": str(part["name"]),
		"enemyId": _key,
		"level": _level,
		"respawnDays": maxi(0, int(el.get("respawnDays", respawnDays))),
		"group": groupId,
		"groupAnchor": [anchor.x, anchor.y],
		"teamKind": str(el.get("teamKind", "enemy")),
		"teamLeader": true,
		"teamId": "grp_layout_%s_%d_%d" % [groupId, pos.x, pos.y],
	}
	if not _teamRow.is_empty():
		_obj["team"] = {
			"id": str(_teamRow.get("tag", _teamRow.get("name", _teamRow.get("id", _key)))),
			"members": _teamRow.get("members", []),
			"mode": str(_teamRow.get("memberMode", "fixed")),
			"min": int(_teamRow.get("memberMin", 1)),
			"max": int(_teamRow.get("memberMax", 1)),
			"waves": _teamRow.get("waves", []),
		}
	for _metaKey in ADVENTURE_MODEL_DEFINE.MONSTER_META_KEYS:
		if el.has(_metaKey) and str(el.get(_metaKey, "")) != "":
			_obj[_metaKey] = el[_metaKey]
	objects.append(_obj)
	occupied[pos] = str(_obj["id"])


static func FindAttachNear(objects: Array, occupied: Dictionary, buildCell: Vector2i,
		part: Dictionary, width: int, height: int) -> Vector2i:
	for _ring in range(1, 10):
		for _dy in range(-_ring, _ring + 1):
			for _dx in range(-_ring, _ring + 1):
				if maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				var _cand := buildCell + Vector2i(_dx, _dy)
				if _cand.x < 1 or _cand.y < 1 or _cand.x >= width - 1 or _cand.y >= height - 1 or occupied.has(_cand):
					continue
				var _inFoot := false
				for _rawB in (part["foot"] as Array):
					if buildCell + (_rawB as Vector2i) == _cand:
						_inFoot = true
						break
				if not _inFoot:
					return _cand
	return Vector2i(-1, -1)

#endregion


#region 组阶段通用辅助（供 MapGenerator 与 MapGenJob 薄调用 , 避免历史大文件膨胀）

## 落组控制台日志：组物件坐标（1 基）打印 , 供进图 /m 传送 .
static func PrintGroupObjects(objects: Array) -> void:
	for _raw in objects:
		if _raw is Dictionary and not str((_raw as Dictionary).get("group", "")).is_empty():
			var _o: Dictionary = _raw
			print("GROUP_OBJ %s %s group=%s (%d,%d)" % [
				str(_o.get("type", "")), str(_o.get("variant", "")),
				str(_o.get("group", "")), int(_o.get("x", -1)) + 1, int(_o.get("y", -1)) + 1])


## 抽出指定批次组定义（wantFixed = true 取固定锚点组 , false 取随机锚点组 ; skipLayout 排除独立布置组） .
static func FilterGroupBatch(groups: Array, wantFixed: bool, skipLayout: bool) -> Array:
	var _out: Array = []
	for _raw in groups:
		if not (_raw is Dictionary):
			continue
		var _d: Dictionary = _raw
		if skipLayout and IsFixedLayout(_d):
			continue
		if bool(_d.get("fixed", false)) == wantFixed:
			_out.append(_d)
	return _out


## 独立布置组落位后 , 把各组外接矩形（含缓冲）写进村庄禁区表 , 后续副本入口与挖掘点自动避让 .
static func MarkLayoutReservedZones(objects: Array, groupDefs: Array, shapes: Dictionary,
		width: int, height: int, villageBlocked: Dictionary) -> void:
	var _layoutIds: Dictionary = {}
	for _rawD in groupDefs:
		if _rawD is Dictionary and IsFixedLayout(_rawD):
			_layoutIds[str((_rawD as Dictionary).get("id", ""))] = _rawD
	if _layoutIds.is_empty():
		return
	var _doneRect: Dictionary = {}
	for _rawObj in objects:
		if not (_rawObj is Dictionary):
			continue
		var _o: Dictionary = _rawObj
		var _gid := str(_o.get("group", ""))
		if _doneRect.has(_gid) or not _layoutIds.has(_gid):
			continue
		_doneRect[_gid] = true
		var _ar: Variant = _o.get("groupAnchor", null)
		if _ar is Array and (_ar as Array).size() >= 2:
			var _base := Vector2i(int((_ar as Array)[0]), int((_ar as Array)[1]))
			var _box := LayoutBoxSize(_layoutIds[_gid], shapes)
			var _r := Rect2i(_base, _box).grow(LAYOUT_BUFFER_CELLS)
			for _y in range(maxi(_r.position.y, 0), mini(_r.end.y, height)):
				for _x in range(maxi(_r.position.x, 0), mini(_r.end.x, width)):
					villageBlocked[Vector2i(_x, _y)] = true


## 判断物件是否属于独立布置组 .
static func IsObjInFixedLayout(obj: Dictionary, groupDefs: Array) -> bool:
	var _gid := str(obj.get("group", ""))
	if _gid.is_empty():
		return false
	for _rawD in groupDefs:
		if _rawD is Dictionary and str((_rawD as Dictionary).get("id", "")) == _gid:
			return IsFixedLayout(_rawD)
	return false


## 应用动态怪物等级覆盖到组定义副本（逻辑与原 MapGenJob.StepGroups 开头逐句一致） .
static func ApplyDynamicLevelsToGroups(groups: Array, rollCallable: Callable) -> Array:
	var _out := groups.duplicate(true)
	for _rawDef in _out:
		if not (_rawDef is Dictionary):
			continue
		for _rawElement in (_rawDef as Dictionary).get("elements", []):
			if not (_rawElement is Dictionary):
				continue
			var _el: Dictionary = _rawElement
			if str(_el.get("kind", "")) != "monster":
				continue
			_el["level"] = int(rollCallable.call(maxi(1, int(_el.get("level", 1))), maxi(1, int(_el.get("level", 1)))))
	return _out

#endregion
