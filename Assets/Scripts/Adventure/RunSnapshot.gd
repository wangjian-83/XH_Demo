extends RefCounted

# 跑局本地快照 B4, 整份跑局字典走 E 路单张加密缓存, 存到 user 目录下的 world.bin 文件 .

# 预加载世界缓存脚本 .
const WORLD_CACHE := preload("res://Assets/Scripts/Core/worldcache/WorldCache.gd")
const ROSTER_SCRIPT := preload("res://Assets/Scripts/Core/save/CharacterRoster.gd")

# 快照负载版本号, 格式不兼容时调用方按空快照处理并重新生成 .
const VERSION := 1

# 世界缓存实例, 负责快照文件的读写和删除 .
var cache = WORLD_CACHE.new()

# 角色快照与旧版共享快照的归属信息。
var characterId := ""
var accountUid := 0
var homeOnly := false


func _init(uid: int = 0, id: String = "", forHome := false) -> void:
	accountUid = uid
	characterId = id
	homeOnly = forHome
	if not id.is_empty():
		var cacheKey := ("%d:%s" % [uid, id]).sha256_text()
		if homeOnly:
			cacheKey = "home" + cacheKey
		cache = WORLD_CACHE.new(cacheKey)


# 按当前角色选择独立的本地快照。
static func forCurrentCharacter(forHome := false) -> Variant:
	var uid := Kernel.Account.AuthUid() if Kernel.Account != null else 0
	var id := Kernel.Roster.CurrentId() if Kernel.Roster != null else ""
	return load("res://Assets/Scripts/Adventure/RunSnapshot.gd").new(uid, id, forHome)


# 旧版共享快照仅交给对应账号和角色读取。
func legacySnapshot() -> Dictionary:
	if characterId.is_empty() or homeOnly:
		return {}
	var legacyCache = WORLD_CACHE.new()
	if not legacyCache.Exists():
		return {}
	var data: Dictionary = legacyCache.Read()
	if data.is_empty() or int(data.get("uid", 0)) != accountUid:
		return {}
	var ownerId := str(data.get("characterId", ""))
	return data if not ownerId.is_empty() and ownerId == characterId else {}


# 写入快照, 空字典, 超限或读写失败时返回 false, 旧快照保持不动 .
func Save(data: Dictionary) -> bool:
	if not characterId.is_empty() and not matchesOwner(data, accountUid, characterId):
		return false
	if homeOnly and not isHomeRecord(data, accountUid, characterId):
		return false
	var saved: bool = cache.Write(data)
	if saved and not legacySnapshot().is_empty():
		WORLD_CACHE.new().Delete()
	return saved


# 是否存在可恢复的跑局快照, 登录分流时用, 有就直接回到上次场景 .
func Exists() -> bool:
	return not Load().is_empty()


## 读快照, 不存在, 损坏或版本不符一律返回空字典, 不会崩溃
## 地图在负载里是嵌套的 map 字段, 缓存的 Normalize 只看顶层 tiles 和 counts,
## 这里按同样规则把 map.tiles 和 map.counts 转回整数, 因为 JSON 数字读回来是浮点数
@warning_ignore("shadowed_global_identifier")
# 读取快照并在需要时把地图里的数字转回整数 .
func Load() -> Dictionary:
	# 从缓存读取原始快照字典 .
	var _snap: Dictionary = cache.Read()
	if not _snap.is_empty() and not characterId.is_empty() and not matchesOwner(_snap, accountUid, characterId):
		return {}
	if _snap.is_empty():
		_snap = legacySnapshot()
	if homeOnly and not isHomeRecord(_snap, accountUid, characterId):
		return {}
	# 取出地图字段, 存在时修正其中的数字类型 .
	var _saved: Variant = _snap.get("map", null)
	if _saved is Dictionary:
		NormalizeMap(_saved)
	return _snap


# 作废快照, 回营地或开新局时调用, 确实删掉了已有快照才返回 true .
static func matchesOwner(data: Dictionary, uid: int, id: String) -> bool:
	if uid == 0 or id.is_empty() or not (data.get("characterId") is String):
		return false
	var accountMatches := str(data.get("accountId", "")) == str(uid) if data.has("accountId") else int(data.get("uid", 0)) == uid
	return accountMatches and data.get("characterId") == id


# 只有主动返回主页写入的记录可以从营地恢复。
static func isHomeRecord(data: Dictionary, uid: int, id: String) -> bool:
	return bool(data.get("returnHome", false)) and validResumeRecord(data, uid, id)


static func isExitRecord(data: Dictionary, uid: int, id: String) -> bool:
	return bool(data.get("exitResume", false)) and validResumeRecord(data, uid, id)


static func validResumeRecord(data: Dictionary, uid: int, id: String) -> bool:
	var state: Variant = data.get("characterState", {})
	return matchesOwner(data, uid, id) \
		and int(data.get("v", 0)) == VERSION and data.get("accountId") == str(uid) \
		and state is Dictionary and ROSTER_SCRIPT.validCharacterState(state) \
		and state.get("characterId") == id and state.get("accountId") == str(uid) \
		and validWorldRecord(data)


# 地图和角色坐标完整时才允许显示返回游戏。
static func validWorldRecord(data: Dictionary) -> bool:
	var map: Variant = data.get("map", {})
	var hero: Variant = data.get("hero", [])
	if not (map is Dictionary) or not (hero is Array) or hero.size() < 2:
		return false
	var width := int(map.get("width", 0))
	var height := int(map.get("height", 0))
	var tiles: Variant = map.get("tiles", [])
	if width <= 0 or height <= 0 or not (tiles is Array) or tiles.size() != height:
		return false
	for row in tiles:
		if not (row is Array) or row.size() != width:
			return false
	return int(hero[0]) >= 0 and int(hero[0]) < width and int(hero[1]) >= 0 and int(hero[1]) < height


# 仅清理指定账号与角色的地图快照，保留其他角色和共享场景配置。
static func removeCharacterRecords(uid: int, id: String) -> bool:
	if uid == 0 or id.is_empty():
		return false
	var snapshotScript = load("res://Assets/Scripts/Adventure/RunSnapshot.gd")
	var cleaned := true
	for homeOnly in [true, false]:
		var record = snapshotScript.new(uid, id, homeOnly)
		record.Clear()
		if record.cache.Exists() or not record.legacySnapshot().is_empty():
			cleaned = false
	return cleaned


func Clear() -> bool:
	if homeOnly and characterId.is_empty():
		return false
	var removed: bool = cache.Delete()
	if not legacySnapshot().is_empty():
		removed = WORLD_CACHE.new().Delete() or removed
	return removed


# 是否有可恢复的跑局快照, 与 Exists 行为一致 .
func Has() -> bool:
	return not Load().is_empty()


# 探索字典转成 base64 位图字符串, 行优先, 每格 1 bit .
static func PackFog(explored: Dictionary, width: int, height: int) -> String:
	if width <= 0 or height <= 0:
		return ""
	# 新建字节数组作为位图缓冲 .
	var _bytes := PackedByteArray()
	@warning_ignore("integer_division")
	_bytes.resize((width * height + 7) / 8)
	# 记录已标记的格子数量 .
	var _marked := 0
	# 逐个处理探索字典的键 .
	for _raw in explored.keys():
		# 把键解析成格子 .
		var _cell := CellOf(_raw)
		if _cell.x < 0 or _cell.y < 0 or _cell.x >= width or _cell.y >= height:
			continue
		# 算出该格在行优先位图里的下标 .
		var _index := _cell.y * width + _cell.x
		_bytes[_index >> 3] = _bytes[_index >> 3] | (1 << (_index & 7))
		_marked += 1
	if _marked == 0:
		return ""
	return Marshalls.raw_to_base64(_bytes)


# base64 位图还原成探索字典, 键是 Vector2i, 值是 true .
static func UnpackFog(packed: String, width: int, height: int) -> Dictionary:
	# 新建输出字典 .
	var _out := {}
	if packed.is_empty() or width <= 0 or height <= 0:
		return _out
	# 把 base64 字符串解成字节数组 .
	var _bytes := Marshalls.base64_to_raw(packed)
	@warning_ignore("integer_division")
	if _bytes.size() < (width * height + 7) / 8:
		return _out
	# 按行遍历位图 .
	for _y in range(height):
		# 计算这一行在位图里的起始下标 .
		var _base := _y * width
		# 按列遍历这一行的每个格子 .
		for _x in range(width):
			# 算出该格在位图里的下标 .
			var _index := _base + _x
			if _bytes[_index >> 3] & (1 << (_index & 7)) != 0:
				_out[Vector2i(_x, _y)] = true
	return _out


# 把 Vector2i 或两元素数组转成格子, 其他输入返回非法格 .
static func CellOf(value: Variant) -> Vector2i:
	if value is Vector2i:
		return value
	if value is Array and (value as Array).size() >= 2:
		# 取出数组后读前两个元素作为坐标 .
		var _arr: Array = value
		return Vector2i(int(_arr[0]), int(_arr[1]))
	return Vector2i(-1, -1)


# 与 WorldCache.Normalize 规则一致, 把二维数组 tiles 和一维数组 counts 全部转成整数 .
static func NormalizeMap(map: Dictionary) -> void:
	# 取出地图的二维瓦片数组 .
	var _tiles: Variant = map.get("tiles", [])
	if _tiles is Array:
		# 逐个处理每一行 .
		for _rowRaw in _tiles:
			if _rowRaw is Array:
				# 取出这一行并逐项转成整数 .
				var _row: Array = _rowRaw
				# 遍历这一行的每个元素 .
				for _x in range(_row.size()):
					_row[_x] = int(_row[_x])
	# 取出地图的一维计数数组 .
	var _counts: Variant = map.get("counts", [])
	if _counts is Array:
		# 取出计数列表并逐项转成整数 .
		var _list: Array = _counts
		# 遍历列表的每个元素 .
		for _i in range(_list.size()):
			_list[_i] = int(_list[_i])
