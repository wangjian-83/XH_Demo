extends Node

# 跑局快照模块, 属于 WorldView 模块化重构第一块, 负责持有快照相关状态 .

@warning_ignore("shadowed_global_identifier")
# 预加载世界逻辑脚本, 用于边界判断和森林树哈希 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
# 预加载跑局快照脚本, 用于快照读写和迷雾打包 .
const RUN_SNAPSHOT := preload("res://Assets/Scripts/Adventure/RunSnapshot.gd")
const exitResumeStore := preload("res://Assets/Scripts/Adventure/ExitResumeStore.gd")
# 全局常量脚本, 读取地图索引路径 .
const CONST_DEFINE := preload("res://Assets/Scripts/Core/define/ConstDefine.gd")

# 宿主回调字典, 里面是各个取状态用的可调用对象 .
var host: Dictionary = {}
# 快照存储对象, 为空时在 Setup 里新建跑局快照对象 .
var store = null
# 快照总开关, 关闭时不读也不写 .
var snapshotEnabled := false
# 本次装载是否从快照恢复过 .
var restored := false
# 本局是否已经结束 .
var runEnded := false
# 只在主动返回主页时写入可从营地恢复的记录。
var homeSaved := false
var restoredFromExit := false


# 构造阶段, 只建状态并登记宿主, 需要时新建快照存储 .
func Setup(host: Dictionary, store: Variant = null, probeEnabled := false) -> void:
	self.host = host
	self.store = store
	if not probeEnabled and SnapshotDisabled():
		return
	if self.store == null:
		self.store = RUN_SNAPSHOT.forCurrentCharacter(true)
	snapshotEnabled = true


# 保留模块生命周期入口，普通退树和切后台不创建主页记录。
func Activate() -> void:
	pass


func Teardown() -> void:
	store = null
	host = {}


# 是否已经通过快照恢复了状态 .
func IsRestored() -> bool:
	return restored


# 当前地图模板签名: 索引指向的模板路径/保存时刻/文件修改时间与大小, 读不到时为空串 .
static func TemplateSignature() -> String:
	if not FileAccess.file_exists(CONST_DEFINE.MAP_INDEX_PATH):
		return ""
	var _indexParsed: Variant = JSON.parse_string(
		FileAccess.get_file_as_string(CONST_DEFINE.MAP_INDEX_PATH))
	if not (_indexParsed is Dictionary):
		return ""
	var _path := str((_indexParsed as Dictionary).get("path", ""))
	if _path.is_empty() or not FileAccess.file_exists(_path):
		return ""
	var _file := FileAccess.open(_path, FileAccess.READ)
	var _size := _file.get_length() if _file != null else 0
	if _file != null:
		_file.close()
	return "%s|%s|%d|%d" % [
		_path, str((_indexParsed as Dictionary).get("savedAt", "")),
		FileAccess.get_modified_time(_path), _size]


# 装载开头取快照, 版本, 账号或地图形状任一不符都按空快照处理, 账号不符时清掉旧文件 .
func Take(keepSaved := false, fromExit := false) -> Dictionary:
	if not keepSaved or not snapshotEnabled or store == null or not ownsCurrentCharacter():
		return {}
	# 从存储对象读出快照字典 .
	var record = RUN_SNAPSHOT.forCurrentCharacter(false) if fromExit else store
	var _snap: Dictionary = record.Load()
	var valid := RUN_SNAPSHOT.isExitRecord(_snap, AccountUid(), characterId()) if fromExit else RUN_SNAPSHOT.isHomeRecord(_snap, AccountUid(), characterId())
	if not valid:
		return {}
	# 取出地图字段, 不是字典时按空快照处理 .
	var _savedMap: Variant = _snap.get("map", null)
	if not (_savedMap is Dictionary) or (_savedMap as Dictionary).is_empty():
		return {}
	var tiles: Variant = (_savedMap as Dictionary).get("tiles", [])
	if not (tiles is Array):
		return {}
	if keepSaved:
		var hero: Variant = _snap.get("hero", [])
		if (tiles as Array).is_empty() or not (hero is Array) or (hero as Array).size() < 2:
			return {}
		if int((_savedMap as Dictionary).get("width", 0)) <= 0 or int((_savedMap as Dictionary).get("height", 0)) <= 0:
			return {}
	restored = true
	restoredFromExit = fromExit
	return _snap


# 恢复快照里的迷雾, 树, 压暗格, 制作能力和挖掘状态, 返回迷雾是否导入成功 .
func Apply(snap: Dictionary) -> bool:
	# 取地图尺寸用于校验迷雾尺寸 .
	var _size := MapSize()
	# 记录迷雾是否导入成功 .
	var _fogOk := false
	# 读出快照里的迷雾宽度 .
	var _fogW := int(snap.get("fogW", 0))
	# 读出快照里的迷雾高度 .
	var _fogH := int(snap.get("fogH", 0))
	# 取迷雾层, 为空时跳过迷雾恢复 .
	var _fog = Call("fogLayer")
	if _fog != null and _fogW == _size.x and _fogH == _size.y:
		# 取出打包好的迷雾位图 .
		var _packed := str(snap.get("fog", ""))
		if not _packed.is_empty():
			_fog.ImportExplored(RUN_SNAPSHOT.UnpackFog(_packed, _fogW, _fogH))
			_fogOk = true
	# 取物件流, 用于把已被移除的树补删回去 .
	var _stream = Call("objectStream")
	if _stream != null and is_instance_valid(_stream):
		# 逐个处理快照里已移除的树格 .
		for _raw in snap.get("trees", []):
			# 把原始数据解析成格子 .
			var _treeCell := SnapshotCell(_raw)
			if _treeCell.x >= 0 and WORLD_LOGIC.InBounds(_treeCell, _size.x, _size.y):
				_stream.RemoveTreeAt(_treeCell)
	# 取天灾层, 为空时跳过压暗格恢复 .
	var _disaster = Call("disasterLayer")
	if _disaster != null:
		# 压暗表在装载期被 ResetForMap 清过, 这里灌回去, 后续挂 token 时按格压色 .
		# 逐个处理快照里的压暗格 .
		for _raw in snap.get("scorched", []):
			# 把原始数据解析成格子 .
			var _cell := SnapshotCell(_raw)
			if _cell.x >= 0 and WORLD_LOGIC.InBounds(_cell, _size.x, _size.y):
				_disaster.MarkScorchedCell(_cell)
	if snap.has("craftCapabilities"):
		RestoreCraftCapabilities(snap.get("craftCapabilities", []))
	if snap.has("dig"):
		RestoreDigState(snap.get("dig", []))
	# 各 AI 库的运行时数值: 有就灌回去, 没有就保持刚装载的初始状态
	if snap.has("aiLibraries"):
		RestoreAiLibraries(snap.get("aiLibraries", {}))
	return _fogOk


# 结束本局, 标记本局结束并清掉快照文件 .
func EndRun() -> void:
	runEnded = true
	if snapshotEnabled and store != null and ownsCurrentCharacter():
		store.Clear()


# 读出的快照不可用, 例如地图自检失败时调用, 删掉旧图并退回没有快照, 让本局重新生成 .
func Invalidate() -> void:
	if snapshotEnabled and store != null:
		store.Clear()
	restored = false


# 判断快照是否禁用, 房间迷你世界, 试玩地图和带 seed 启动参数的临时测试都不读不写 .
func SnapshotDisabled() -> bool:
	if RoomMode():
		return true
	# 逐个检查命令行参数 .
	for _rawArg in OS.get_cmdline_args():
		# 测试直接跑 tests/ 下的场景，不吃玩家的跑局快照，保证每次测试状态都能复现。
		if str(_rawArg).begins_with("res://tests/"):
			return true
	# 逐个检查用户命令行参数 .
	for _rawArg in OS.get_cmdline_user_args():
		if str(_rawArg).begins_with("--seed="):
			return true
	# 取宿主提供的待开地图路径回调 .
	var _takePending: Variant = host.get("takePendingMapPath", null)
	if not (_takePending is Callable) or not (_takePending as Callable).is_valid():
		return false
	# 调用回调拿到当前待开地图路径 .
	var _pending := str((_takePending as Callable).call())
	if _pending.is_empty():
		return false
	# 取宿主提供的恢复待开地图回调 .
	var _restore: Variant = host.get("restorePendingMapPath", null)
	if _restore is Callable and (_restore as Callable).is_valid():
		(_restore as Callable).call(_pending)
	# 运行时场景配置放在 user 目录的 scenes 子目录下, 属于正式跑局, 照常记快照 .
	# res 目录下的待开地图是编辑器试玩图, 不算跑局 .
	return not _pending.begins_with("user://scenes/")


# 当前世界绑定的角色必须与名册中的唯一编号一致。
func ownsCurrentCharacter() -> bool:
	if store == null or Kernel.Roster == null or not Kernel.Roster.isUniqueId(characterId()):
		return false
	return bool(store.homeOnly) and str(store.characterId) == characterId() and int(store.accountUid) == AccountUid() and AccountUid() != 0


# 仅由世界内的返回主页按钮调用。
func saveForHome() -> bool:
	var data := prepareHomeRecord()
	if data.is_empty():
		return false
	homeSaved = store.Save(data)
	return homeSaved


func prepareHomeRecord() -> Dictionary:
	if not snapshotEnabled or not IsLoaded() or RoomMode() or runEnded or not ownsCurrentCharacter():
		return {}
	var data := CaptureSnapshot()
	if data.is_empty():
		return {}
	data["uid"] = AccountUid()
	data["accountId"] = str(AccountUid())
	data["characterId"] = characterId()
	data["characterState"] = Kernel.Roster.captureCharacterState(characterId())
	data["returnHome"] = true
	data["atSceneSelect"] = true
	return data


func writeHomeRecord(data: Dictionary) -> bool:
	if data.is_empty() or not ownsCurrentCharacter():
		return false
	var worker := Thread.new()
	if worker.start(Callable(store, "Save").bind(data.duplicate(true))) != OK:
		homeSaved = store.Save(data)
		return homeSaved
	while worker.is_alive():
		await get_tree().process_frame
	homeSaved = bool(worker.wait_to_finish())
	return homeSaved


func saveForExit() -> bool:
	if not snapshotEnabled or not IsLoaded() or RoomMode() or runEnded or not ownsCurrentCharacter():
		return false
	var data := CaptureSnapshot()
	if data.is_empty():
		return false
	data["uid"] = AccountUid()
	data["accountId"] = str(AccountUid())
	data["characterId"] = characterId()
	data["characterState"] = Kernel.Roster.captureCharacterState(characterId())
	data["exitResume"] = true
	var _saveRev := int(DataMgr.Instance.Saves.SaveRev) if DataMgr.IsLive() and DataMgr.Instance.Saves != null else -1
	return exitResumeStore.Save(AccountUid(), characterId(), data, _saveRev)


func characterId() -> String:
	return Kernel.Roster.CurrentId() if Kernel.Roster != null else ""


# 切换失败时撤销本次主页记录。
func cancelHomeSave() -> void:
	if homeSaved and store != null:
		store.Clear()
	homeSaved = false


# 成功返回世界后消耗主页记录，下次需要再次点击返回主页。
func markPlaying() -> void:
	if restoredFromExit and ownsCurrentCharacter():
		exitResumeStore.clear(AccountUid(), characterId())
	elif snapshotEnabled and restored and ownsCurrentCharacter():
		store.Clear()


# 打包当前跑局, 包含地图, 主角格, 探雾位图, 时钟, 已移除树, 压暗格, 制作能力和挖掘状态 .
func CaptureSnapshot() -> Dictionary:
	# 先取地图字典, 为空时返回空字典 .
	var _map := Map()
	if _map.is_empty():
		return {}
	# 默认用地图里记录的物件列表 .
	var _liveObjects: Array = _map.get("objects", [])
	# 有物件仓库时改用仓库里的实时物件 .
	var _store = Call("objectStore")
	if _store != null:
		_liveObjects = _store.All()
	# 浅拷贝地图, 只替换物件字段 .
	var _mapCopy: Dictionary = _map.duplicate(false)
	_mapCopy["objects"] = _liveObjects
	# 探索格集合默认为空 .
	var _explored: Dictionary = {}
	# 取迷雾层, 有则导出探索格 .
	var _fog = Call("fogLayer")
	if _fog != null:
		# 导出当前已探索的格子集合 .
		var _exported: Variant = _fog.ExportExplored()
		if _exported is Dictionary:
			_explored = _exported
	# 时钟状态默认为空字典 .
	var _clockState: Dictionary = {}
	# 取时钟对象, 支持导出时读出状态 .
	var _clock = Call("clock")
	if _clock != null and _clock.has_method("ExportState"):
		_clockState = _clock.ExportState()
	# 取地图尺寸用于打包迷雾 .
	var _size := MapSize()
	# 取英雄当前所在格 .
	var _hero := HeroCell()
	return {
		"v": RUN_SNAPSHOT.VERSION,
		"templateSig": TemplateSignature(),
		"map": _mapCopy,
		"hero": [_hero.x, _hero.y],
		"fog": RUN_SNAPSHOT.PackFog(_explored, _size.x, _size.y),
		"fogW": _size.x,
		"fogH": _size.y,
		# 时钟状态和后续各项按字段依次写进快照 .
		"clock": _clockState,
		"craftCapabilities": Call("craftCapabilities", []),
		"dig": Call("digState", []),
		# 各 AI 库运行时数值（情绪/记忆/关系/需求）随跑局存
		"aiLibraries": Call("aiLibraries", {}),
		"trees": RemovedTreeCells(_explored, _map, _size),
		"debris": [],
		"scorched": ScorchedCells(),
	}


# 收集被采走或被台风卷走的树格, 条件是森林树哈希命中但当前位置没有树 .
func RemovedTreeCells(explored: Dictionary, map: Dictionary, _size: Vector2i) -> Array:
	# 新建输出数组 .
	var _out: Array = []
	# 取物件流, 取不到时直接返回空数组 .
	var _stream = Call("objectStream")
	if _stream == null or not is_instance_valid(_stream):
		return _out
	# 逐个检查已探索的格子 .
	for _rawCell in explored.keys():
		if not (_rawCell is Vector2i):
			continue
		# 取出格子类型的键 .
		var _cell: Vector2i = _rawCell
		if WORLD_LOGIC.ForestTreeHash(map, _cell) >= 0 and not _stream.HasTreeAt(_cell):
			_out.append([_cell.x, _cell.y])
	return _out


# 收集所有压暗格, 输出成两元素数组列表方便写进快照 .
func ScorchedCells() -> Array:
	# 新建输出数组 .
	var _out: Array = []
	# 取天灾层, 取不到时直接返回空数组 .
	var _disaster = Call("disasterLayer")
	if _disaster == null:
		return _out
	# 逐个处理压暗表里的格子 .
	for _rawCell in _disaster.Scorched().keys():
		if _rawCell is Vector2i:
			# 取出格子类型的键 .
			var _cell: Vector2i = _rawCell
			_out.append([_cell.x, _cell.y])
	return _out


# 把快照里的两元素数组还原成格子, 其他输入返回非法格 .
func SnapshotCell(raw: Variant) -> Vector2i:
	if raw is Array and (raw as Array).size() >= 2:
		# 取出数组后读前两个元素作为坐标 .
		var _arr: Array = raw
		return Vector2i(int(_arr[0]), int(_arr[1]))
	return Vector2i(-1, -1)


# 调用宿主字典里的回调, 不存在或无效时返回备用值 .
func Call(name: String, fallback: Variant = null) -> Variant:
	# 从宿主字典里取对应回调 .
	var _fn: Variant = host.get(name, null)
	if _fn is Callable and (_fn as Callable).is_valid():
		return (_fn as Callable).call()
	return fallback


# 把快照里的制作能力列表交给宿主恢复 .
func RestoreCraftCapabilities(values: Variant) -> void:
	# 从宿主字典里取制作能力恢复回调 .
	var _fn: Variant = host.get("restoreCraftCapabilities", null)
	if _fn is Callable and (_fn as Callable).is_valid():
		(_fn as Callable).call(values)


# 把快照里的挖掘状态交给宿主恢复 .
func RestoreDigState(values: Variant) -> void:
	# 从宿主字典里取挖掘状态恢复回调 .
	var _fn: Variant = host.get("restoreDigState", null)
	if _fn is Callable and (_fn as Callable).is_valid():
		(_fn as Callable).call(values)


# 把快照里的 AI 库运行时数值交给宿主恢复 .
func RestoreAiLibraries(values: Variant) -> void:
	# 从宿主字典里取 AI 库恢复回调 .
	var _fn: Variant = host.get("restoreAiLibraries", null)
	if _fn is Callable and (_fn as Callable).is_valid():
		(_fn as Callable).call(values)


# 是否处于房间迷你世界模式 .
func RoomMode() -> bool:
	return bool(Call("roomMode", false))


# 世界是否已经装载完成 .
func IsLoaded() -> bool:
	return bool(Call("isLoaded", false))


# 取当前地图字典, 不是字典时返回空字典 .
func Map() -> Dictionary:
	# 取地图回调结果, 不是字典时返回空字典 .
	var _raw: Variant = Call("map", {})
	return _raw if _raw is Dictionary else {}


# 取地图格子尺寸, 取不到时返回零向量 .
func MapSize() -> Vector2i:
	# 取地图尺寸回调结果, 不是向量时返回零向量 .
	var _raw: Variant = Call("mapSize", Vector2i.ZERO)
	return _raw if _raw is Vector2i else Vector2i.ZERO


# 取英雄当前所在格, 取不到时返回零向量 .
func HeroCell() -> Vector2i:
	# 取英雄格回调结果, 不是向量时返回零向量 .
	var _raw: Variant = Call("heroCell", Vector2i.ZERO)
	return _raw if _raw is Vector2i else Vector2i.ZERO


# 取当前账号 uid, 取不到时返回 0 .
func AccountUid() -> int:
	return int(Call("accountUid", 0))
