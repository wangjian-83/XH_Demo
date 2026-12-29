
# 存档仓库 , 负责读档，默认字段合并，版本迁移，防抖上传与冲突处理 .
class_name SaveStore
extends Node


# 存档装载或重置后广播 , 携带当前存档 .
signal Loaded(saveData: Dictionary)

# 远端上传成功后广播 , 携带写入路径 .
signal Written(path: String)

# 上传结算后广播 , 携带 ok / uploaded / saveRev 等结果字段 .
signal UploadSettled(result: Dictionary)


# 当前存档结构版本号 .
const SAVE_VERSION := 5


# 远端存档逻辑路径 .
const REMOTE_PATH := "remote://save"


# 允许上传的顶层字段白名单 .
const UPLOAD_KEYS := ["profile", "inventory", "board", "cube", "meta", "flags", "statistics", "settings", "version"]

# 上传遇到后必须停止自动重试的终态错误码（防覆写云端或死循环刷接口）.
const TERMINAL_UPLOAD_ERRORS := [
	"tooLarge",
	"sessionReplaced",
	"revConflict",
	"accountSwitched",
	"accountBanned",
	"accountDeleted",
	"minorRestricted",
	"realnameRequired",
	"invalidToken",
]


# 默认远端后端脚本 .
const REMOTE_BACKEND := preload("res://Assets/Scripts/Core/save/RemoteBackend.gd")

# 本地待上传快照目录与格式版本 .
const PENDING_DIR := "user://pendingSaves"
const PENDING_VERSION := 2

# 单个待上传快照文件上限 , 信封里正文再转义一层 , 留足余量 .
const PENDING_FILE_LIMIT := 1048576


# 内存中的存档数据 .
var Data: Dictionary = {}

# 存档槽标识 .
var SlotId := "slot0"

# 是否有未上传的改动 .
var Dirty := false

# 服务器确认的存档版本号 .
var SaveRev := 0

# 远端后端实例 , 负责读写远端存档 .
var Backend: RefCounted

# 外部变更回调 , 标脏时通知调用方 .
var ChangeSink: Callable


# 普通改动后的上传防抖秒数 .
var DebounceSeconds := 20.0

# 关键事件后的紧急上传防抖秒数 .
var UrgentDebounceSeconds := 0.5

# 两次上传之间的最小间隔秒数 .
var MinPutInterval := 5.0


# 防抖定时器 .
var debounce: Timer

# 上次上传开始的时间戳毫秒 .
var lastPutMsec := -1000000

# 上传流程是否进行中 .
var uploading := false

# 改动序号 , 用来判断上传期间是否又有新改动 .
var changeSeq := 0

# 上传结算次数 .
var settleCount := 0

# 最近一次上传结算结果 .
var lastSettle: Dictionary = {}

# 是否已经拿到有效存档 .
var hydrated := false

# 是否处于离线测试模式 .
var offline := false

# 上次上传是否成功 , 用于避免重复弹失败提示 .
var uploadWasOk := true

# 当前在途的幂等请求号 , 重试同一份改动时复用 .
var pendingRequestId := ""

# 当前幂等请求号对应的改动序号 .
var pendingChangeSeq := -1

# 幂等请求号自增序号 , 避免同微秒重号 .
var requestSeq := 0

# 当前存档绑定的账号 uid , 用于换号防串档 .
var boundUid := 0

# 调试与离线单元测试覆盖羽毛权威模式（正式包代码层忽略）。
var FeatherAuthorityOverride := ""

# 上一个已发出但尚未被 200/409 回显确认的 requestId .
var lastUnsettledRequestId := ""

# 每次启动生成的随机会话 nonce（替代进程时钟）.
var sessionNonce := ""

# 他机冲突时保留的本地未上传存档备份 .
var conflictBackupData: Dictionary = {}

# 当前会话是否已被其他设备顶掉（409 sessionReplaced）.
var sessionReplaced := false

# 活体场景遇到真正他机版本冲突后冻结自动上传，防止旧存档静默覆写云端新档 .
var revConflictFrozen := false

# 本帧是否已经排入一次本地待上传快照落盘 .
var pendingSnapshotQueued := false



# 建远端后端与防抖定时器 , 并订阅关键存档事件 .
func _ready() -> void:
	Backend = REMOTE_BACKEND.new()
	debounce = Timer.new()
	debounce.one_shot = true
	debounce.timeout.connect(OnDebounceTimeout)
	add_child(debounce)
	SubscribeKeyEvents()



# 返回远端存档路径 .
func SavePath() -> String:
	return REMOTE_PATH


# 当前账号的本地待上传快照路径 .
func PendingSnapshotPath(uid: int) -> String:
	return "%s/%d.json" % [PENDING_DIR, uid]


# 删除指定账号的本地待上传快照 , uid 缺省用当前登录账号 .
func ClearPendingSnapshot(uid: int = 0) -> void:
	var _uid: int = uid if uid != 0 else ResolveCurrentUid()
	if _uid <= 0:
		return
	var _path := PendingSnapshotPath(_uid)
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	var _tmp := _path + ".tmp"
	if FileAccess.file_exists(_tmp):
		DirAccess.remove_absolute(_tmp)


# 指定账号是否存在本地待上传快照 .
func HasPendingSnapshot(uid: int = 0) -> bool:
	var _uid: int = uid if uid != 0 else ResolveCurrentUid()
	if _uid <= 0:
		return false
	return FileAccess.file_exists(PendingSnapshotPath(_uid))


# 读取指定账号的本地待上传快照 , 损坏或超限直接清理并返回空 .
func ReadPendingSnapshot(uid: int) -> Dictionary:
	if uid <= 0:
		return {}
	var _path := PendingSnapshotPath(uid)
	if not FileAccess.file_exists(_path):
		return {}
	var _file := FileAccess.open(_path, FileAccess.READ)
	if _file == null:
		return {}
	var _length := _file.get_length()
	if _length <= 0 or _length > PENDING_FILE_LIMIT:
		_file.close()
		ClearPendingSnapshot(uid)
		return {}
	var _text := _file.get_as_text()
	_file.close()
	var _parser := JSON.new()
	if _parser.parse(_text) != OK or not (_parser.data is Dictionary):
		ClearPendingSnapshot(uid)
		return {}
	var _record: Dictionary = _parser.data
	var _dataText: Variant = _record.get("data", null)
	var _md5 := str(_record.get("md5", ""))
	if int(_record.get("version", 0)) != PENDING_VERSION or int(_record.get("uid", 0)) != uid \
			or not (_dataText is String) or _md5.is_empty() \
			or str(_record.get("requestId", "")).is_empty() \
			or not _record.has("saveRev") or int(_record.get("saveRev", -1)) < 0:
		ClearPendingSnapshot(uid)
		return {}
	var _bodyText := str(_dataText)
	if _bodyText.md5_text() != _md5:
		ClearPendingSnapshot(uid)
		return {}
	if _bodyText.to_utf8_buffer().size() > ConstDefine.SAVE_BODY_LIMIT:
		ClearPendingSnapshot(uid)
		return {}
	var _bodyParser := JSON.new()
	if _bodyParser.parse(_bodyText) != OK or not (_bodyParser.data is Dictionary):
		ClearPendingSnapshot(uid)
		return {}
	return {
		"uid": uid,
		"saveRev": int(_record.get("saveRev", 0)),
		"requestId": str(_record.get("requestId", "")),
		"md5": _md5,
		"data": _bodyParser.data,
	}


# 把当前未上传数据同步写成本地待上传快照 , 不依赖网络 .
func PersistPendingSnapshot() -> bool:
	if offline or not hydrated or Data.is_empty() or not Dirty:
		return false
	if sessionReplaced or revConflictFrozen:
		return false
	var _uid := ResolveCurrentUid()
	if _uid <= 0:
		return false
	if boundUid != 0 and boundUid != _uid:
		return false
	var _body := UploadBody()
	if JSON.stringify(_body).to_utf8_buffer().size() > ConstDefine.SAVE_BODY_LIMIT:
		return false
	if pendingRequestId.is_empty() or pendingChangeSeq != changeSeq:
		pendingRequestId = NextSaveRequestId(_uid)
		pendingChangeSeq = changeSeq
	return WritePendingSnapshotFile(_uid, SaveRev, pendingRequestId, _body)


# 原子写入待上传快照和正文 MD5 码 , 先写临时文件再改名 .
func WritePendingSnapshotFile(uid: int, saveRev: int, requestId: String, body: Dictionary) -> bool:
	if uid <= 0 or requestId.is_empty():
		return false
	var _bodyText := JSON.stringify(body)
	var _text := JSON.stringify({
		"version": PENDING_VERSION,
		"uid": uid,
		"saveRev": saveRev,
		"requestId": requestId,
		"md5": _bodyText.md5_text(),
		"data": _bodyText,
	})
	if not DirAccess.dir_exists_absolute(PENDING_DIR):
		if DirAccess.make_dir_recursive_absolute(PENDING_DIR) != OK:
			return false
	var _path := PendingSnapshotPath(uid)
	var _tmp := _path + ".tmp"
	if FileAccess.file_exists(_tmp):
		DirAccess.remove_absolute(_tmp)
	var _file := FileAccess.open(_tmp, FileAccess.WRITE)
	if _file == null:
		return false
	_file.store_string(_text)
	_file.close()
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	if DirAccess.rename_absolute(_tmp, _path) != OK:
		var _fallback := FileAccess.open(_path, FileAccess.WRITE)
		if _fallback == null:
			DirAccess.remove_absolute(_tmp)
			return false
		_fallback.store_string(_text)
		_fallback.close()
		DirAccess.remove_absolute(_tmp)
	return FileAccess.file_exists(_path)


# 本帧有改动就排一次收尾落盘 , 同帧多次改动只写一次 .
func QueuePendingSnapshot() -> void:
	if pendingSnapshotQueued:
		return
	pendingSnapshotQueued = true
	call_deferred("FlushQueuedPendingSnapshot")


# 执行排队的本地待上传快照落盘 .
func FlushQueuedPendingSnapshot() -> void:
	pendingSnapshotQueued = false
	if Dirty:
		PersistPendingSnapshot()



# 是否已拿到有效存档 .
func IsHydrated() -> bool:
	return hydrated



# 取本地存档 , 空档时补默认档并广播 .
func LoadGame() -> Dictionary:
	if Data.is_empty():
		Data = DefaultData()
	Loaded.emit(Data)
	return Data



# 从远端拉档并按默认结构补齐 , 无档或离线测试时落默认档 .
func LoadRemote() -> Dictionary:
	# 离线测试开关打开时使用默认存档 , 不连接服务器 .
	if OfflineTestEnabled():
		if offline:
			Loaded.emit(Data)
			return {"ok": true, "created": false, "saveRev": SaveRev, "data": Data, "offline": true}
		# 首次进入离线模式时生成默认存档并广播玩家装载 .
		Data = DefaultData()
		Dirty = false
		SaveRev = 0
		pendingRequestId = ""
		pendingChangeSeq = -1
		hydrated = true
		offline = true
		print("[OFFLINE] default save")
		Loaded.emit(Data)
		DispatchPlayerLoaded(true)
		return {"ok": true, "created": true, "saveRev": 0, "data": Data, "offline": true}
	# 测试模式关闭但后端不可用时返回离线错误 .
	if Backend == null:
		return {"ok": false, "error": "offline"}
	# 换号防串档：若 uid 发生变化，严禁用新账号 token 去 Flush 旧账号的脏档 .
	var _curUid := ResolveCurrentUid()
	if boundUid != 0 and _curUid != 0 and _curUid != boundUid:
		ResetForAccountSwitch(_curUid)
	# 本机上次没传完的待上传快照先恢复进内存 , 由下面的 FlushAsync 补传后再拉云端终态 .
	if _curUid > 0 and not hydrated:
		var _pending := ReadPendingSnapshot(_curUid)
		if not _pending.is_empty():
			var _pendingData: Dictionary = _pending.get("data", {})
			Data = MergeDefaults(DefaultData(), _pendingData)
			var _pendingVersion := int(Data.get("version", 0))
			SaveRev = int(_pending.get("saveRev", 0))
			boundUid = _curUid
			sessionReplaced = false
			revConflictFrozen = false
			conflictBackupData = {}
			hydrated = true
			changeSeq = 0
			Dirty = false
			pendingRequestId = ""
			pendingChangeSeq = -1
			lastUnsettledRequestId = ""
			Migrate()
			var _reqId := str(_pending.get("requestId", ""))
			if int(Data.get("version", 0)) != _pendingVersion:
				_reqId = ""
			Touch()
			pendingRequestId = _reqId if not _reqId.is_empty() else NextSaveRequestId(_curUid)
			pendingChangeSeq = changeSeq
			lastUnsettledRequestId = pendingRequestId
	if Dirty and hydrated:
		# 推档结果 .
		var _pushed: Dictionary = await FlushAsync()
		if not bool(_pushed.get("ok", false)):
			return {"ok": false, "error": str(_pushed.get("error", "uploadFailed"))}
		if not Dirty:
			ClearPendingSnapshot(_curUid)
	debounce.stop()
	# 拉档响应 .
	var _resp: Dictionary = await Backend.LoadRemote()
	if bool(_resp.get("ok", false)):
		# 响应里的存档原始值 .
		var _raw: Variant = _resp.get("data", {})
		# 云端存档字典 .
		var _cloud: Dictionary = {}
		if _raw is Dictionary:
			_cloud = _raw as Dictionary
		# 把云端存档合并进默认结构后转为已就绪 .
		Data = MergeDefaults(DefaultData(), _cloud)
		Dirty = false
		SaveRev = int(_resp.get("saveRev", 0))
		pendingRequestId = ""
		pendingChangeSeq = -1
		lastUnsettledRequestId = ""
		sessionReplaced = false
		revConflictFrozen = false
		if _curUid != 0:
			boundUid = _curUid
		hydrated = true
		Migrate()
		var _walletSyncOk: Dictionary = await SyncFeatherWalletIfActive()
		if not bool(_walletSyncOk.get("ok", true)):
			return {"ok": false, "error": str(_walletSyncOk.get("error", "walletSyncFailed"))}
		Loaded.emit(Data)
		DispatchPlayerLoaded(false)
		return {"ok": true, "created": false, "saveRev": SaveRev, "data": Data}
	# 拉档错误码 .
	var _error := str(_resp.get("error", "unknown"))
	# 没有云端存档时创建默认存档并广播 .
	if _error == "noSave":
		Data = DefaultData()
		Dirty = false
		SaveRev = 0
		pendingRequestId = ""
		pendingChangeSeq = -1
		lastUnsettledRequestId = ""
		sessionReplaced = false
		revConflictFrozen = false
		if _curUid != 0:
			boundUid = _curUid
		hydrated = true
		var _walletSyncNew: Dictionary = await SyncFeatherWalletIfActive()
		if not bool(_walletSyncNew.get("ok", true)):
			return {"ok": false, "error": str(_walletSyncNew.get("error", "walletSyncFailed"))}
		Loaded.emit(Data)
		DispatchPlayerLoaded(true)
		return {"ok": true, "created": true, "saveRev": 0, "data": Data}
	return {"ok": false, "error": _error}



# 标记改动 , 通知外部并排一次普通防抖上传 .
func MarkDirty() -> void:
	if ChangeSink.is_valid():
		ChangeSink.call()
	Touch()
	Schedule(DebounceSeconds)



# 立即发起同步上传 , 存档超限时阻止并提示 .
func Flush() -> bool:
	if offline:
		return true
	if not Dirty:
		return true
	# 序列化后的存档文本 .
	var _encoded := JSON.stringify(UploadBody())
	# 检查序列化后的存档大小是否超过上限 .
	if _encoded.to_utf8_buffer().size() > ConstDefine.SAVE_BODY_LIMIT:
		debounce.stop()
		push_error("存档超过 256KB，已阻止上传")
		Toast("存档过大，无法上传，请清理背包", "error")
		return false
	if Backend == null or not Backend.Available():
		return false
	debounce.stop()
	StartUpload()
	return true



# 等待当前改动全部上传落地 , 最多循环 8 轮 .
func FlushAsync() -> Dictionary:
	# 激活角色以顶层 Data 为准 , 不在此处写入 meta.characters 重复快照 .
	if offline:
		return {"ok": true, "uploaded": false, "saveRev": SaveRev}
	debounce.stop()
	# 最多重试 8 轮 .
	for _i in range(8):
		if not Dirty and not uploading:
			return {"ok": true, "uploaded": false, "saveRev": SaveRev}
		# 单次结算结果 .
		var _result: Dictionary = await SettleOnce()
		if bool(_result.get("ok", false)) and not Dirty:
			return _result
		if not bool(_result.get("ok", false)) and not bool(_result.get("queued", false)):
			return _result
	return {"ok": not Dirty, "saveRev": SaveRev}



# 触发一次上传并等待结算 .
func SettleOnce() -> Dictionary:
	# 当前结算次数快照 .
	var _before := settleCount
	# 当前没有上传任务时按需启动一次上传 .
	if not uploading:
		if not Dirty:
			return {"ok": true, "uploaded": false, "saveRev": SaveRev}
		StartUpload()
		if settleCount > _before:
			return lastSettle
		if not uploading:
			return {"ok": false, "error": "offline", "saveRev": SaveRev}
	return await UploadSettled



# 重置为默认存档并立刻上传 .
func Reset() -> void:
	Data = DefaultData()
	Dirty = true
	changeSeq += 1
	pendingRequestId = ""
	pendingChangeSeq = -1
	revConflictFrozen = false
	hydrated = true
	Flush()
	Loaded.emit(Data)



# 按斜杠路径读值 , 缺失时返回 fallback .
func GetValue(path: String, fallback: Variant = null) -> Variant:
	# 拆分后的路径段 .
	var _parts := path.split("/", false)
	# 当前游标值 .
	var _cursor: Variant = Data
	# 逐段下钻 .
	for _part in _parts:
		if _cursor is Dictionary and (_cursor as Dictionary).has(_part):
			_cursor = (_cursor as Dictionary)[_part]
		else:
			return fallback
	return _cursor



# 按斜杠路径写值 , 缺失的中段自动补字典 , 写完标脏 .
func SetValue(path: String, value: Variant) -> void:
	# 拆分后的路径段 .
	var _parts := path.split("/", false)
	if _parts.is_empty():
		return
	# 当前游标字典 .
	var _cursor: Dictionary = Data
	# 逐段建中间字典 .
	for _i in range(_parts.size() - 1):
		# 当前路径段 .
		var _part := _parts[_i]
		if not _cursor.has(_part) or not (_cursor[_part] is Dictionary):
			_cursor[_part] = {}
		_cursor = _cursor[_part]
	_cursor[_parts[_parts.size() - 1]] = value
	MarkDirty()



# 当前有效上传键列表（经济权威切 remote 后自动排除 inventory，防与权威双写互盖）.
func ActiveUploadKeys() -> Array:
	var _mode := "local"
	if DataMgr.IsLive() and DataMgr.Instance.has_method("AuthorityMode"):
		_mode = str(DataMgr.Instance.AuthorityMode())
	if _mode != "remote":
		return UPLOAD_KEYS
	var _keys: Array = []
	for _k in UPLOAD_KEYS:
		if str(_k) != "inventory":
			_keys.append(_k)
	return _keys


# 按上传白名单裁出存档体（纯序列化，无副作用）.
func UploadBody() -> Dictionary:
	# 按白名单裁出的存档体 .
	var _body: Dictionary = {}
	var _activeKeys: Array = ActiveUploadKeys()
	# 收集允许上传的字段 .
	for _key in _activeKeys:
		if Data.has(_key):
			_body[_key] = Data[_key]
	var _result: Dictionary = _body.duplicate(true)
	# remote 经济权威模式下剔除副本中的 profile.currencies（不修改内存 Data）.
	if not _activeKeys.has("inventory") and _result.get("profile") is Dictionary:
		(_result["profile"] as Dictionary).erase("currencies")
	# 账号级羽毛权威为 remote 时剔除副本内全部位置的 feather , 防整包覆写或伪造 .
	if IsFeatherRemote():
		StripFeatherCopy(_result)
	# 兜底确保已绑定的激活角色不在上传体 meta.characters 中重复携带快照，并剔除已迁移完成的历史 legacyCharacterData .
	if _result.get("meta") is Dictionary:
		var _metaDict := _result["meta"] as Dictionary
		var _chars: Variant = _metaDict.get("characters", null)
		if _chars is Array and not (_chars as Array).is_empty():
			_metaDict.erase("legacyCharacterData")
		if Kernel.Roster != null and Kernel.Roster.saves == self:
			var _activeId: String = Kernel.Roster.boundCharacterId
			if not _activeId.is_empty() and _chars is Array:
				for _row in _chars:
					if _row is Dictionary and str((_row as Dictionary).get("id", "")) == _activeId:
						(_row as Dictionary).erase("characterState")
						(_row as Dictionary).erase("campState")
	return _result


# 统计上传体各顶层键的 UTF-8 字节数 , 供探针与诊断日志使用 .
func UploadBodyKeySizes(body: Dictionary = {}) -> Dictionary:
	var _target: Dictionary = body if not body.is_empty() else UploadBody()
	var _sizes: Dictionary = {}
	for _key in _target.keys():
		_sizes[str(_key)] = JSON.stringify(_target[_key]).to_utf8_buffer().size()
	return _sizes


# 当前是否启用服务端账号级羽毛钱包权威 .
func IsFeatherRemote() -> bool:
	if OS.is_debug_build() and not FeatherAuthorityOverride.is_empty():
		return FeatherAuthorityOverride == "remote"
	if not is_instance_valid(Kernel) or Kernel.Assets == null:
		return false
	var _raw: Variant = Kernel.Assets.LoadJson("data/featureFlags.json", {})
	if _raw is Dictionary:
		return str((_raw as Dictionary).get("featherAuthority", "local")) == "remote"
	return false


# 在上传体副本上剥离全部嵌套位置的 feather 字段（纯函数辅助，不修改内存 Data）.
func StripFeatherCopy(copyDict: Dictionary) -> void:
	if copyDict.get("profile") is Dictionary:
		var _prof := copyDict["profile"] as Dictionary
		if _prof.get("currencies") is Dictionary:
			(_prof["currencies"] as Dictionary).erase("feather")
	if copyDict.get("meta") is Dictionary:
		var _meta := copyDict["meta"] as Dictionary
		if _meta.get("sharedCurrencies") is Dictionary:
			(_meta["sharedCurrencies"] as Dictionary).erase("feather")
		if _meta.get("legacyCharacterData") is Dictionary:
			var _legacy := _meta["legacyCharacterData"] as Dictionary
			if _legacy.get("profile") is Dictionary:
				var _legacyProf := _legacy["profile"] as Dictionary
				if _legacyProf.get("currencies") is Dictionary:
					(_legacyProf["currencies"] as Dictionary).erase("feather")
		if _meta.get("characters") is Array:
			for _row in (_meta["characters"] as Array):
				if not (_row is Dictionary):
					continue
				for _snapKey in ["characterState", "campState"]:
					var _snap: Variant = (_row as Dictionary).get(_snapKey, null)
					if _snap is Dictionary and (_snap as Dictionary).get("profile") is Dictionary:
						var _snapProf := (_snap as Dictionary)["profile"] as Dictionary
						if _snapProf.get("currencies") is Dictionary:
							(_snapProf["currencies"] as Dictionary).erase("feather")


# 取带钱包接口且已登录的网络服务 , 否则返回 null .
func ResolveWalletNet() -> Variant:
	if not is_instance_valid(Kernel) or Kernel.Services == null:
		return null
	if not Kernel.Services.Has(ConstDefine.SERVICE_NET):
		return null
	var _net: Variant = Kernel.Services.Require(ConstDefine.SERVICE_NET)
	if _net == null or not _net.has_method("GetWallet") or not _net.has_method("IsAuthed"):
		return null
	return _net


# 将服务端权威羽毛余额及复活状态写入内存镜像（不标脏，避免反推存档）.
func ApplyServerFeatherState(balance: int, reviveCost: int = -1, lastReviveTsMs: int = -1) -> void:
	var _safeBalance := maxi(0, balance)
	var _meta: Dictionary = Data.get("meta", {}) if Data.get("meta") is Dictionary else {}
	var _shared: Dictionary = _meta.get("sharedCurrencies", {}) if _meta.get("sharedCurrencies") is Dictionary else {}
	_shared["feather"] = _safeBalance
	_meta["sharedCurrencies"] = _shared
	if reviveCost > 0:
		var _revive: Dictionary = _meta.get("revive", {}) if _meta.get("revive") is Dictionary else {}
		_revive["cost"] = reviveCost
		if lastReviveTsMs >= 0:
			_revive["lastReviveTs"] = int(lastReviveTsMs / 1000)
		_revive["pendingSince"] = 0
		_meta["revive"] = _revive
	Data["meta"] = _meta
	var _profile: Dictionary = Data.get("profile", {}) if Data.get("profile") is Dictionary else {}
	var _currencies: Dictionary = _profile.get("currencies", {}) if _profile.get("currencies") is Dictionary else {}
	_currencies["feather"] = _safeBalance
	_profile["currencies"] = _currencies
	Data["profile"] = _profile
	if is_instance_valid(Kernel) and Kernel.Events != null:
		Kernel.Events.Dispatch(Topics.CURRENCY_CHANGED, {"key": "feather", "value": _safeBalance, "source": "server"})


# 拉档后仅在启用远端羽毛且网络服务具备钱包接口时同步权威余额 .
func SyncFeatherWalletIfActive() -> Dictionary:
	if not IsFeatherRemote():
		return {"ok": true, "skipped": true}
	var _net: Variant = ResolveWalletNet()
	if _net == null or not bool(_net.call("IsAuthed")):
		return {"ok": true, "skipped": true}
	return await SyncFeatherWallet()


# 主动从服务端拉取账号级羽毛钱包并刷新本地镜像 .
func SyncFeatherWallet() -> Dictionary:
	var _net: Variant = ResolveWalletNet()
	if _net == null or not bool(_net.call("IsAuthed")):
		return {"ok": false, "error": "notAuthed"}
	var _res: Dictionary = await _net.call("GetWallet")
	if bool(_res.get("ok", false)):
		ApplyServerFeatherState(
			int(_res.get("balance", 0)),
			int(_res.get("reviveCost", -1)),
			int(_res.get("lastReviveTs", -1))
		)
	return _res


# 经服务端意图接口消费羽毛并同步最新权威余额 .
func SpendFeatherRemote(action: String, requestId: String, goodsId: String = "") -> Dictionary:
	var _net: Variant = ResolveWalletNet()
	if _net == null or not bool(_net.call("IsAuthed")):
		return {"ok": false, "error": "notAuthed"}
	var _res: Dictionary = await _net.call("SpendFeather", action, requestId, goodsId)
	if _res.has("balance"):
		ApplyServerFeatherState(
			int(_res.get("balance", 0)),
			int(_res.get("reviveCost", -1)),
			int(_res.get("lastReviveTs", -1))
		)
	return _res


# 经服务端领取激励视频羽毛奖励并同步最新权威余额 .
func ClaimFeatherAdRewardRemote(requestId: String) -> Dictionary:
	var _net: Variant = ResolveWalletNet()
	if _net == null or not bool(_net.call("IsAuthed")):
		return {"ok": false, "error": "notAuthed"}
	var _res: Dictionary = await _net.call("ClaimFeatherAdReward", requestId)
	if _res.has("balance"):
		ApplyServerFeatherState(int(_res.get("balance", 0)), -1, -1)
	return _res



# 标记脏并递增改动序号 , 同帧收尾时写一份本地待上传快照 .
func Touch() -> void:
	Dirty = true
	changeSeq += 1
	QueuePendingSnapshot()



# 订阅会改存档的关键事件 .
func SubscribeKeyEvents() -> void:
	if not is_instance_valid(Kernel) or Kernel.Events == null:
		return
	# 需订阅的关键事件 .
	var _topics: Array = [
		Topics.ITEM_OBTAINED,
		Topics.CURRENCY_CHANGED,
		Topics.PROFILE_CHANGED,
		Topics.BATTLE_FINISHED,
	]
	# 逐个订阅事件 .
	for _topic in _topics:
		Kernel.Events.Subscribe(_topic, OnKeyEvent, 0, false, self)



# 关键事件回调 , 标脏并排紧急上传（服务端同步的羽毛镜像变化不触发反推存档）.
func OnKeyEvent(payload: Variant) -> void:
	if payload is Dictionary:
		var _evt := payload as Dictionary
		if str(_evt.get("source", "")) == "server":
			return
		if str(_evt.get("key", "")) == "feather" and IsFeatherRemote():
			return
	Touch()
	Schedule(UrgentDebounceSeconds)



# 排一次防抖上传 , 上传中或定时器无效时忽略 .
func Schedule(seconds: float) -> void:
	if not is_instance_valid(debounce) or uploading:
		return
	debounce.start(maxf(0.01, seconds))



# 防抖到点后开始上传 .
func OnDebounceTimeout() -> void:
	StartUpload()



# 离线，上传中或无改动时返回 , 否则进入上传驱动 .
func StartUpload() -> void:
	if offline or uploading or not Dirty:
		return
	uploading = true
	UploadDriver()



# 执行一次上传，然后继续下一次重试或停下。
func UploadDriver() -> void:
	# 上传结算结果 .
	var _result: Dictionary = await UploadOnce()
	uploading = false
	lastSettle = _result
	settleCount += 1
	
	if bool(_result.get("ok", false)):
		uploadWasOk = true
	elif str(_result.get("error", "")) != "tooLarge" and uploadWasOk:
		uploadWasOk = false
		Toast("存档上传失败，正在重试", "warn")
	UploadSettled.emit(_result)
	if not Dirty:
		return
	
	if TERMINAL_UPLOAD_ERRORS.has(str(_result.get("error", ""))):
		return
	
	if bool(_result.get("queued", false)):
		Schedule(MinPutInterval)
		return
	Schedule(DebounceSeconds)



# 上传一次 , 处理超限，节流，冲突，限流与重新登录 .
func UploadOnce() -> Dictionary:
	if offline:
		return {"ok": true, "uploaded": false, "saveRev": SaveRev}
	if not Dirty:
		return {"ok": true, "uploaded": false, "saveRev": SaveRev}
	if sessionReplaced:
		return {"ok": false, "error": "sessionReplaced", "saveRev": SaveRev}
	if revConflictFrozen:
		return {"ok": false, "error": "revConflict", "conflict": true, "saveRev": SaveRev}
	var _curUid := ResolveCurrentUid()
	if boundUid != 0 and _curUid != 0 and _curUid != boundUid:
		return {"ok": false, "error": "accountSwitched", "saveRev": SaveRev}
	# 待上传存档体 .
	var _seq := changeSeq
	# 同一份改动重试复用同一 requestId , 新改动才重新生成（基于 Crypto 会话 nonce）.
	if pendingRequestId.is_empty() or pendingChangeSeq != _seq:
		pendingRequestId = NextSaveRequestId(_curUid)
		pendingChangeSeq = _seq
	var _body := UploadBody()
	# 序列化后的存档文本 .
	var _encoded := JSON.stringify(_body)
	if _encoded.to_utf8_buffer().size() > ConstDefine.SAVE_BODY_LIMIT:
		push_error("存档超过 256KB，已阻止上传")
		Toast("存档过大，无法上传，请清理背包", "error")
		return {"ok": false, "error": "tooLarge", "saveRev": SaveRev}
	# 发起网络前先落本地待传快照 , 上传途中被杀也能下次启动补传 .
	if _curUid > 0:
		WritePendingSnapshotFile(_curUid, SaveRev, pendingRequestId, _body)
	if Backend == null or not Backend.Available():
		return {"ok": false, "error": "offline", "saveRev": SaveRev}
	# 需等待的节流毫秒数 .
	var _waitMsec := ThrottleRemainingMsec()
	if _waitMsec > 0:
		await WaitMsec(_waitMsec)
	# 记录本次在途幂等号，供 409 回显判断是否是自己的旧写入 .
	lastUnsettledRequestId = pendingRequestId
	# 上传开始时的节流时间戳 .
	lastPutMsec = Time.get_ticks_msec()
	# 上传响应 .
	var _resp: Dictionary = await UploadWithRequestId(SaveRev, _body, pendingRequestId)
	if bool(_resp.get("ok", false)):
		SaveRev = int(_resp.get("saveRev", SaveRev + 1))
		if changeSeq == _seq:
			Dirty = false
			pendingRequestId = ""
			pendingChangeSeq = -1
			lastUnsettledRequestId = ""
			ClearPendingSnapshot(_curUid)
		else:
			# 上传期间又有新改动 , 用新版本号重写本地待传快照 .
			PersistPendingSnapshot()
		Written.emit(REMOTE_PATH)
		return {"ok": true, "uploaded": true, "saveRev": SaveRev}
	# 上传错误码 .
	var _error := str(_resp.get("error", "unknown"))
	if _error == "sessionReplaced":
		sessionReplaced = true
		debounce.stop()
		ClearPendingSnapshot(_curUid)
		Toast("账号已在其他设备登录，请重新登录", "error")
		if is_instance_valid(Kernel) and Kernel.Events != null:
			Kernel.Events.Dispatch(Topics.CHAT_SYSTEM_NOTICE, {
				"type": "system.kicked",
				"reason": "sessionReplaced",
				"payload": {"reason": "sessionReplaced"},
			})
		return {"ok": false, "error": "sessionReplaced", "saveRev": SaveRev}
	if _error == "revConflict":
		# 冲突后重拉结果 .
		var _pulled: Dictionary = await Backend.LoadRemote()
		if not bool(_pulled.get("ok", false)):
			return {"ok": false, "error": str(_pulled.get("error", "unknown")), "saveRev": SaveRev}
		var _remoteLastReqId := str(_pulled.get("lastRequestId", ""))
		# 若云端 lastRequestId 等于本地未结清的 requestId，说明是自己丢回包的旧写入：采纳 rev、保留本地数据继续重传 .
		if not lastUnsettledRequestId.is_empty() and _remoteLastReqId == lastUnsettledRequestId:
			SaveRev = int(_pulled.get("saveRev", SaveRev))
			lastUnsettledRequestId = ""
			pendingRequestId = ""
			pendingChangeSeq = -1
			Dirty = true
			return {"ok": false, "error": "revSyncedRetry", "queued": true, "saveRev": SaveRev}
		# 确系他机写入：保留本地未传备份并提醒，绝不在活体游戏场景中途静默重放 PLAYER_LOADED，也不偷推 SaveRev 覆写云端 .
		conflictBackupData = Data.duplicate(true)
		ClearPendingSnapshot(_curUid)
		Toast("云端存档已在其他设备更新", "warn")
		if IsInLiveGameScene():
			revConflictFrozen = true
			debounce.stop()
			lastUnsettledRequestId = ""
			pendingRequestId = ""
			pendingChangeSeq = -1
			return {"ok": false, "error": "revConflict", "conflict": true, "saveRev": SaveRev}
		# 非活体游戏场景（如启动/选角/单测）：同步云端存档但不重放 PLAYER_LOADED .
		var _raw: Variant = _pulled.get("data", {})
		var _cloud: Dictionary = {}
		if _raw is Dictionary:
			_cloud = _raw as Dictionary
		Data = MergeDefaults(DefaultData(), _cloud)
		Dirty = false
		SaveRev = int(_pulled.get("saveRev", 0))
		pendingRequestId = ""
		pendingChangeSeq = -1
		lastUnsettledRequestId = ""
		hydrated = true
		Migrate()
		await SyncFeatherWalletIfActive()
		Loaded.emit(Data)
		return {"ok": true, "uploaded": false, "conflict": true, "saveRev": SaveRev}
	if _error == "rateLimited":
		return {"ok": false, "error": "rateLimited", "queued": true, "saveRev": SaveRev}
	if _error == "invalidToken" or _error == "notAuthed":
		# 重新登录是否成功 .
		var _relogged := await TryRelogin()
		if _relogged:
			# 重试上传响应 , 重登后仍复用同一个 requestId .
			var _retry: Dictionary = await UploadWithRequestId(SaveRev, _body, pendingRequestId)
			if bool(_retry.get("ok", false)):
				SaveRev = int(_retry.get("saveRev", SaveRev + 1))
				if changeSeq == _seq:
					Dirty = false
					pendingRequestId = ""
					pendingChangeSeq = -1
					lastUnsettledRequestId = ""
					ClearPendingSnapshot(_curUid)
				else:
					PersistPendingSnapshot()
				Written.emit(REMOTE_PATH)
				return {"ok": true, "uploaded": true, "saveRev": SaveRev, "relogged": true}
			return {"ok": false, "error": str(_retry.get("error", "invalidToken")), "saveRev": SaveRev}
		return {"ok": false, "error": "invalidToken", "saveRev": SaveRev}

	if _error == "tooLarge":
		Toast("存档过大，无法上传，请清理背包", "error")
	return {"ok": false, "error": _error, "saveRev": SaveRev}


# 生成基于 Crypto 会话 nonce 的存档上传幂等请求号（禁止使用进程时钟）.
func NextSaveRequestId(uidHint: int = 0) -> String:
	if sessionNonce.is_empty():
		var _crypto := Crypto.new()
		sessionNonce = _crypto.generate_random_bytes(8).hex_encode()
	var _uid := uidHint if uidHint != 0 else ResolveCurrentUid()
	requestSeq += 1
	return "save_%d_%s_%d" % [_uid, sessionNonce, requestSeq]


# 读取当前登录账号 uid（优先 Account，其次 Net）.
func ResolveCurrentUid() -> int:
	if not is_instance_valid(Kernel):
		return 0
	if Kernel.Account != null and Kernel.Account.has_method("AuthUid"):
		var _aUid := int(Kernel.Account.AuthUid())
		if _aUid != 0:
			return _aUid
	if Kernel.Net != null and Kernel.Net.has_method("AuthUid"):
		return int(Kernel.Net.AuthUid())
	return 0


# 切换账号时彻底清理旧账号内存档、幂等凭据与社交连接缓存（防串档）.
func ResetForAccountSwitch(nextUid: int) -> void:
	debounce.stop()
	pendingSnapshotQueued = false
	Data = {}
	Dirty = false
	SaveRev = 0
	pendingRequestId = ""
	pendingChangeSeq = -1
	lastUnsettledRequestId = ""
	conflictBackupData = {}
	sessionReplaced = false
	revConflictFrozen = false
	hydrated = false
	boundUid = nextUid
	if is_instance_valid(Kernel) and Kernel.Social != null:
		if Kernel.Social.has_method("DisconnectChat"):
			Kernel.Social.DisconnectChat("accountSwitch")
		var _hist: Variant = Kernel.Social.get("chatHistoryByChannel")
		if _hist is Dictionary:
			(_hist as Dictionary).clear()


# 当前是否处于活体世界或战斗场景（避免中途静默覆盖存档）.
func IsInLiveGameScene() -> bool:
	var _tree := get_tree()
	if _tree == null or _tree.current_scene == null:
		return false
	var _path := str(_tree.current_scene.scene_file_path)
	return _path.contains("World") or _path.contains("Battle") or _path.contains("Camp")



# 调后端上传（统一 3 参数签名，不再使用 get_method_list 反射）.
func UploadWithRequestId(rev: int, body: Dictionary, requestId: String) -> Dictionary:
	return await Backend.Upload(rev, body, requestId)



# 鉴权失效时经账号服务重新登录（非平台账号不盲目调用平台一键登录） .
func TryRelogin() -> bool:
	if not is_instance_valid(Kernel) or Kernel.Services == null:
		return false
	if not Kernel.Services.Has(ConstDefine.SERVICE_ACCOUNT):
		return false
	# 账号服务实例 .
	var _account: Variant = Kernel.Services.Require(ConstDefine.SERVICE_ACCOUNT)
	if _account == null or not _account.has_method("Login"):
		return false
	if _account.has_method("CanSilentRelogin") and not bool(_account.call("CanSilentRelogin")):
		if Kernel.Events != null:
			Kernel.Events.Dispatch(Topics.CHAT_SYSTEM_NOTICE, {
				"type": "auth.expired",
				"reason": "authExpired",
				"terminal": true,
				"payload": {"ok": false, "error": "authExpired"},
			})
		return false
	# 登录结果 .
	var _res: Dictionary = await _account.call("Login")
	return bool(_res.get("ok", false))



# 广播玩家装载事件 , 携带是否新建档与版本号 .
func DispatchPlayerLoaded(created: bool) -> void:
	if not is_instance_valid(Kernel) or Kernel.Events == null:
		return
	Kernel.Events.Dispatch(Topics.PLAYER_LOADED, {"created": created, "saveRev": SaveRev})



# 经事件总线发 UI 提示 .
func Toast(text: String, kind: String) -> void:
	if not is_instance_valid(Kernel) or Kernel.Events == null:
		return
	Kernel.Events.Dispatch(Topics.UI_TOAST, {"text": text, "kind": kind})



# 距上次上传还需等待的毫秒数 .
func ThrottleRemainingMsec() -> int:
	# 最小上传间隔毫秒数 .
	var _interval := int(round(MinPutInterval * 1000.0))
	if _interval <= 0:
		return 0
	# 距上次上传的毫秒数 .
	var _elapsed := Time.get_ticks_msec() - lastPutMsec
	return maxi(0, _interval - _elapsed)



# 等待指定毫秒 .
func WaitMsec(msec: int) -> void:
	await get_tree().create_timer(float(msec) / 1000.0).timeout



# 是否开启 debug.offlineTest 离线测试 .
func OfflineTestEnabled() -> bool:
	if not is_instance_valid(Kernel) or Kernel.Config == null:
		return false
	# 游戏配置 .
	var _cfg: Dictionary = Kernel.Config.Config()
	# 调试配置 .
	var _debugCfg: Variant = _cfg.get("debug", {})
	return _debugCfg is Dictionary and bool((_debugCfg as Dictionary).get("offlineTest", false))



# 生成完整默认存档 .
func DefaultData() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		# 角色档案默认值 .
		"profile": {
			"name": "领主",
			"level": 1,
			"exp": 0,
			"openid": "",
			"createdAt": Time.get_unix_time_from_system(),
			"currencies": {"gold": 120, "shard": 30, "energy": 99, "energyMax": 99, "enchantDust": 6},
		},
		# 背包，合成盒默认空数组 .
		"inventory": [],
		"board": [],
		"cube": [],
		# 养成数据默认结构 .
		"meta": {
			"team": ["剑客", "蚌精", "狐灵"],
			"heroes": {
				"剑客": {"level": 1, "exp": 0},
				"蚌精": {"level": 1, "exp": 0},
				"狐灵": {"level": 1, "exp": 0},
			},
			# 装备实例，心法和收藏默认空表 .
			"equipment": {},
			"heartMethods": {},
			"artifacts": [],
			"talents": [],
			"unlockedSkills": [],
			"equipped": DefaultEquipped(),
			"activeArtifact": "",
			"activeTalents": [],
			"heartProgress": {},
			# 配方学习与心法进度默认空表 .
			"craftLearned": [],
		},
		# 战场记录，标记，设置和统计默认值 .
		"battlefield": {
			"runs": {},
			"cleared": [],
		},
		"flags": {},
		"settings": {
			
			# 声音，战斗速度，自动战斗和移动模式默认设置 .
			"music": true,
			"sfx": true,
			"musicVolume": ConstDefine.AUDIO_MUSIC_DEFAULT,
			"sfxVolume": ConstDefine.AUDIO_SFX_DEFAULT,
			"battleSpeed": 1.0,
			"autoBattle": true,
			"skillConfirm": true,
			"moveMode": "click",
		},
		# 统计数据默认值 .
		"statistics": {
			"merges": 0,
			"battles": 0,
			"wins": 0,
			"scans": 0,
		},
	}



# 生成默认装备槽位表 .
func DefaultEquipped() -> Dictionary:
	# 默认装备槽模板 .
	var _entry := {
		"weapon": "", "weaponOff": "", "helmet": "", "shoulderL": "", "shoulderR": "",
		"armor": "", "gloveL": "", "gloveR": "", "belt": "", "legs": "", "boots": "",
		"necklace": "", "ring": "", "bracelet": "",
		"hearts": [],
	}
	# 每个角色的默认装备表 .
	var _result: Dictionary = {}
	# 按默认角色逐个复制 .
	for _heroId in ["剑客", "蚌精", "狐灵"]:
		_result[_heroId] = _entry.duplicate(true)
	return _result



# 把读到的存档逐层并进默认档 , 缺的字段由默认值补齐 .
func MergeDefaults(defaults: Dictionary, loadedData: Dictionary) -> Dictionary:
	# 合并后的字典 .
	var _result := defaults.duplicate(true)
	# 逐字段合并 .
	for _key in loadedData.keys():
		# 读到的字段值 .
		var _value: Variant = loadedData[_key]
		if _value is Dictionary and _result.has(_key) and _result[_key] is Dictionary:
			_result[_key] = MergeDefaults(_result[_key], _value)
		else:
			_result[_key] = _value
	return _result



# 按版本号逐级迁移旧存档 .
func Migrate() -> void:
	# 存档当前版本号 .
	var _version := int(Data.get("version", 0))
	# 逐级检查旧版本存档并执行对应迁移 .
	if _version < 1:
		Data["version"] = SAVE_VERSION
		MarkDirty()
	if _version < 2:
		# 版本 2 迁移背包槽位 .
		MigrateBagSlots()
		Data["version"] = SAVE_VERSION
		MarkDirty()
	if _version < 3:
		# 版本 3 合并棋盘堆叠 .
		MigrateStackBoard()
		Data["version"] = SAVE_VERSION
		MarkDirty()
	if Kernel.Roster != null and Kernel.Roster.saves == self:
		Kernel.Roster.prepareLoadedCharacters(_version < 5)
	if _version < 5:
		Data["version"] = SAVE_VERSION
		MarkDirty()



# 旧背包槽号迁到分段后的槽号 .
func MigrateBagSlots() -> void:
	# 背包堆叠列表 .
	var _stacks: Array = Data.get("board", [])
	# 遍历堆叠 .
	for _raw in _stacks:
		if not (_raw is Dictionary):
			continue
		# 当前堆叠字典 .
		var _stack := _raw as Dictionary
		# 原槽位号 .
		var _slot := int(_stack.get("slot", -1))
		if _slot < 0 or _slot >= 320:
			continue
		# 所属背包号 .
		var _bag := floori(float(_slot) / 40.0)
		_stack["slot"] = _bag * 45 + _slot % 40



# 旧棋盘按定义 id 合并堆叠 , 单格上限 99 .
func MigrateStackBoard() -> void:
	# 背包堆叠列表 .
	var _stacks: Array = Data.get("board", [])
	# 按定义 id 归并的首个堆叠 .
	var _byDef: Dictionary = {}
	# 合并后的堆叠列表 .
	var _merged: Array = []
	# 遍历堆叠 .
	for _raw in _stacks:
		if not (_raw is Dictionary):
			continue
		# 当前堆叠字典 .
		var _stack := _raw as Dictionary
		# 物品定义 id .
		var _defId := str(_stack.get("defId", ""))
		if _defId.is_empty():
			continue
		_stack["qty"] = clampi(int(_stack.get("qty", 1)), 1, 99)
		if not _byDef.has(_defId):
			_byDef[_defId] = _stack
			_merged.append(_stack)
			continue
		# 同定义的目标堆叠 .
		var _target: Dictionary = _byDef[_defId]
		# 目标堆叠剩余容量 .
		var _room := 99 - int(_target.get("qty", 0))
		# 本次可并入数量 .
		var _add := mini(int(_stack.get("qty", 0)), _room)
		if _add > 0:
			_target["qty"] = int(_target.get("qty", 0)) + _add
			_stack["qty"] = int(_stack.get("qty", 0)) - _add
		if int(_stack.get("qty", 0)) > 0:
			_byDef[_defId] = _stack
			_merged.append(_stack)
	Data["board"] = _merged
