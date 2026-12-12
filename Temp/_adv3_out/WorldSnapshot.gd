extends Node

## 跑局快照模块（world_view 模块化重构第一块）：持有快照状态；
## 装载前取回、装载后激活、切后台/关窗/退树时写盘。游戏进行中不写盘。
## host 是窄接口：只读世界状态 + 快照读写，不引用 world_view 本体。

@warning_ignore("shadowed_global_identifier")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const RUN_SNAPSHOT := preload("res://Assets/Scripts/Adventure/RunSnapshot.gd")

var host: Dictionary = {}
var store = null
var snapshotEnabled := false
var restored := false
var runEnded := false
## 关窗通知已经落过一次盘：随后的退树不再重复写。
var closeWritten := false
## 激活时存住切后台订阅源：退树已离树，不能再走绝对路径取节点。
var tt = null


## 构造阶段：只建状态、登记自己。probe_enabled 仅模块探针用，跳过测试场景装载门。
func Setup(host: Dictionary, store: Variant = null, probeEnabled := false) -> void:
	self.host = host
	self.store = store
	if not probeEnabled and SnapshotDisabled():
		return
	if self.store == null:
		self.store = RUN_SNAPSHOT.new()
	snapshotEnabled = true


## 就绪阶段：装载完成后订阅切后台；不写盘，首次落盘等切后台/关窗/退树。
func Activate() -> void:
	if not snapshotEnabled:
		return
	tt = get_node_or_null("/root/tt")
	if tt != null and tt.has_signal("on_hide") and not tt.is_connected("on_hide", OnAppHide):
		tt.connect("on_hide", OnAppHide)


## 退树：补写一次盘（此时物件/雾/树还能取到），再断订阅。
func Teardown() -> void:
	if not runEnded and not closeWritten:
		WriteSnapshot()
	if tt != null and is_instance_valid(tt) and tt.has_signal("on_hide") \
			and tt.is_connected("on_hide", OnAppHide):
		tt.disconnect("on_hide", OnAppHide)
	tt = null
	store = null
	host = {}


func IsRestored() -> bool:
	return restored


## 装载开头取快照：版本/账号/地图形状任一不符都按空快照处理，不留旧文件。
func Take() -> Dictionary:
	if not snapshotEnabled or store == null:
		return {}
	var _snap: Dictionary = store.load()
	if _snap.is_empty() or int(_snap.get("v", 0)) != RUN_SNAPSHOT.VERSION:
		return {}
	if int(_snap.get("uid", 0)) != AccountUid():
		store.clear()
		return {}
	var _savedMap: Variant = _snap.get("map", null)
	if not (_savedMap is Dictionary) or (_savedMap as Dictionary).is_empty():
		return {}
	if not ((_savedMap as Dictionary).get("tiles", []) is Array):
		return {}
	restored = true
	return _snap


## 快照恢复的雾/树/压暗：在揭雾与首轮流式之前灌回。返回迷雾是否真的恢复。
func Apply(snap: Dictionary) -> bool:
	var _size := MapSize()
	var _fogOk := false
	var _fogW := int(snap.get("fogW", 0))
	var _fogH := int(snap.get("fogH", 0))
	var _fog = Call("FogLayer")
	if _fog != null and _fogW == _size.x and _fogH == _size.y:
		var _packed := str(snap.get("fog", ""))
		if not _packed.is_empty():
			_fog.ImportExplored(RUN_SNAPSHOT.UnpackFog(_packed, _fogW, _fogH))
			_fogOk = true
	var _stream = Call("ObjectStream")
	if _stream != null and is_instance_valid(_stream):
		for _raw in snap.get("trees", []):
			var _treeCell := SnapshotCell(_raw)
			if _treeCell.x >= 0 and WORLD_LOGIC.InBounds(_treeCell, _size.x, _size.y):
				_stream.RemoveTreeAt(_treeCell)
	var _disaster = Call("DisasterLayer")
	if _disaster != null:
		# 压暗表在装载期被 reset_for_map 清过；这里灌回，之后挂 token 时按格压色。
		var _scorched: Dictionary = _disaster._scorched()
		for _raw in snap.get("scorched", []):
			var _cell := SnapshotCell(_raw)
			if _cell.x >= 0 and WORLD_LOGIC.InBounds(_cell, _size.x, _size.y):
				_scorched[_cell] = true
	if snap.has("CraftCapabilities"):
		RestoreCraftCapabilities(snap.get("CraftCapabilities", []))
	if snap.has("dig"):
		RestoreDigState(snap.get("dig", []))
	return _fogOk


## 结束本局：作废快照；退树与事件写盘都不再落盘。
func EndRun() -> void:
	runEnded = true
	if snapshotEnabled and store != null:
		store.clear()


## 读出的快照不可用（地图自检失败）：删掉旧图、退回“没有快照”，让本局重新生成；
## 不置 _run_ended，新生成的这一局仍照常写盘。
func Invalidate() -> void:
	if snapshotEnabled and store != null:
		store.clear()
	restored = false


## 装载门：房间迷你世界/试玩图（pending map）/固定种子（--seed 临时测试）不读不写。
func SnapshotDisabled() -> bool:
	if RoomMode():
		return true
	for _rawArg in OS.get_cmdline_args():
		# 探针直接跑 tests/ 下的场景：不吃玩家的跑局快照，探针状态可复现。
		if str(_rawArg).begins_with("res://tests/"):
			return true
	for _rawArg in OS.get_cmdline_user_args():
		if str(_rawArg).begins_with("--seed="):
			return true
	var _takePending: Variant = host.get("TakePendingMapPath", null)
	if not (_takePending is Callable) or not (_takePending as Callable).is_valid():
		return false
	var _pending := str((_takePending as Callable).call())
	if _pending.is_empty():
		return false
	var _restore: Variant = host.get("restorePendingMapPath", null)
	if _restore is Callable and (_restore as Callable).is_valid():
		(_restore as Callable).call(_pending)
	# 运行时场景配置（user://scenes/ 下）是正式跑局，照常记快照；
	# res:// 待开地图是编辑器试玩图，不算跑局。
	return not _pending.begins_with("user://scenes/")


## 切后台（tt.on_hide）：不等别的信号，直接落一次盘。
func OnAppHide() -> void:
	WriteSnapshot()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		WriteSnapshot()
		closeWritten = true


func WriteSnapshot() -> void:
	if not snapshotEnabled or store == null or not IsLoaded():
		return
	var _map := Map()
	if runEnded or RoomMode() or _map.is_empty():
		return
	var _data := CaptureSnapshot()
	if _data.is_empty():
		return
	# 快照绑定账号：恢复时校验 uid，防多账号串进度。
	_data["uid"] = AccountUid()
	store.save(_data)


## 打包当前跑局：map（活物件替换进 objects 引用）+ 主角格 + 探雾位图 + 时间 + 树/灾害状态 + 本场能力。
## map 只做顶层浅拷贝：tiles 等大数组不复制，objects 换成仓库活数组（正式路径同一引用）。
func CaptureSnapshot() -> Dictionary:
	var _map := Map()
	if _map.is_empty():
		return {}
	var _liveObjects: Array = _map.get("objects", [])
	var _store = Call("ObjectStore")
	if _store != null:
		_liveObjects = _store.All()
	var _mapCopy: Dictionary = _map.duplicate(false)
	_mapCopy["objects"] = _liveObjects
	var _explored: Dictionary = {}
	var _fog = Call("FogLayer")
	if _fog != null:
		var _exported: Variant = _fog.ExportExplored()
		if _exported is Dictionary:
			_explored = _exported
	var _clockState: Dictionary = {}
	var _clock = Call("clock")
	if _clock != null and _clock.has_method("ExportState"):
		_clockState = _clock.ExportState()
	var _size := MapSize()
	var _hero := HeroCell()
	return {
		"v": RUN_SNAPSHOT.VERSION,
		"map": _mapCopy,
		"hero": [_hero.x, _hero.y],
		"fog": RUN_SNAPSHOT.PackFog(_explored, _size.x, _size.y),
		"fogW": _size.x,
		"fogH": _size.y,
		"clock": _clockState,
		"CraftCapabilities": Call("CraftCapabilities", []),
		"dig": Call("digState", []),
		"trees": RemovedTreeCells(_explored, _map, _size),
		"debris": [],
		"scorched": ScorchedCells(),
	}


## 树不进球仓库：被采/被台风卷走的树格 = 森林树哈希命中但当前没树。
## 只扫已探索格：没探过的树玩家看不见，不扫省成本；漏掉的部分见 B4 报告"已知差异"。
func RemovedTreeCells(explored: Dictionary, map: Dictionary, size: Vector2i) -> Array:
	var _out: Array = []
	var _stream = Call("ObjectStream")
	if _stream == null or not is_instance_valid(_stream):
		return _out
	for _rawCell in explored.keys():
		if not (_rawCell is Vector2i):
			continue
		var _cell: Vector2i = _rawCell
		if WORLD_LOGIC.ForestTreeHash(map, _cell) >= 0 and not _stream.HasTreeAt(_cell):
			_out.append([_cell.x, _cell.y])
	return _out


func ScorchedCells() -> Array:
	var _out: Array = []
	var _disaster = Call("DisasterLayer")
	if _disaster == null:
		return _out
	for _rawCell in _disaster.scorched().keys():
		if _rawCell is Vector2i:
			var _cell: Vector2i = _rawCell
			_out.append([_cell.x, _cell.y])
	return _out


func SnapshotCell(raw: Variant) -> Vector2i:
	if raw is Array and (raw as Array).size() >= 2:
		var _arr: Array = raw
		return Vector2i(int(_arr[0]), int(_arr[1]))
	return Vector2i(-1, -1)


func Call(name: String, fallback: Variant = null) -> Variant:
	var _fn: Variant = host.get(name, null)
	if _fn is Callable and (_fn as Callable).is_valid():
		return (_fn as Callable).call()
	return fallback


func RestoreCraftCapabilities(values: Variant) -> void:
	var _fn: Variant = host.get("RestoreCraftCapabilities", null)
	if _fn is Callable and (_fn as Callable).is_valid():
		(_fn as Callable).call(values)


func RestoreDigState(values: Variant) -> void:
	var _fn: Variant = host.get("RestoreDigState", null)
	if _fn is Callable and (_fn as Callable).is_valid():
		(_fn as Callable).call(values)


func RoomMode() -> bool:
	return bool(Call("RoomMode", false))


func IsLoaded() -> bool:
	return bool(Call("IsLoaded", false))


func Map() -> Dictionary:
	var _raw: Variant = Call("map", {})
	return _raw if _raw is Dictionary else {}


func MapSize() -> Vector2i:
	var _raw: Variant = Call("MapSize", Vector2i.ZERO)
	return _raw if _raw is Vector2i else Vector2i.ZERO


func HeroCell() -> Vector2i:
	var _raw: Variant = Call("HeroCell", Vector2i.ZERO)
	return _raw if _raw is Vector2i else Vector2i.ZERO


func AccountUid() -> int:
	return int(Call("AccountUid", 0))
