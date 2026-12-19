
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
const UPLOAD_KEYS := ["profile", "inventory", "board", "cube", "meta", "flags", "statistics", "battlefield", "settings", "version"]


# 默认远端后端脚本 .
const REMOTE_BACKEND := preload("res://Assets/Scripts/Core/save/RemoteBackend.gd")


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
		hydrated = true
		offline = true
		print("[OFFLINE] default save")
		Loaded.emit(Data)
		DispatchPlayerLoaded(true)
		return {"ok": true, "created": true, "saveRev": 0, "data": Data, "offline": true}
	# 测试模式关闭但后端不可用时返回离线错误 .
	if Backend == null:
		return {"ok": false, "error": "offline"}
	if Dirty and hydrated:
		# 推档结果 .
		var _pushed: Dictionary = await FlushAsync()
		if not bool(_pushed.get("ok", false)):
			return {"ok": false, "error": str(_pushed.get("error", "uploadFailed"))}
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
		hydrated = true
		Migrate()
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
		hydrated = true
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
	if Kernel.Roster != null and Kernel.Roster.saves == self:
		Kernel.Roster.storeActiveCharacter()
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



# 按上传白名单裁出存档体 .
func UploadBody() -> Dictionary:
	if Kernel.Roster != null and Kernel.Roster.saves == self:
		Kernel.Roster.storeActiveCharacter()
	# 按白名单裁出的存档体 .
	var _body: Dictionary = {}
	# 收集允许上传的字段 .
	for _key in UPLOAD_KEYS:
		if Data.has(_key):
			_body[_key] = Data[_key]
	return _body.duplicate(true)



# 标记脏并递增改动序号 .
func Touch() -> void:
	Dirty = true
	changeSeq += 1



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



# 关键事件回调 , 标脏并排紧急上传 .
func OnKeyEvent(_payload: Variant) -> void:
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
	
	if str(_result.get("error", "")) == "tooLarge":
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
	# 待上传存档体 .
	var _seq := changeSeq
	var _body := UploadBody()
	# 序列化后的存档文本 .
	var _encoded := JSON.stringify(_body)
	if _encoded.to_utf8_buffer().size() > ConstDefine.SAVE_BODY_LIMIT:
		push_error("存档超过 256KB，已阻止上传")
		Toast("存档过大，无法上传，请清理背包", "error")
		return {"ok": false, "error": "tooLarge", "saveRev": SaveRev}
	if Backend == null or not Backend.Available():
		return {"ok": false, "error": "offline", "saveRev": SaveRev}
	# 需等待的节流毫秒数 .
	var _waitMsec := ThrottleRemainingMsec()
	if _waitMsec > 0:
		await WaitMsec(_waitMsec)
	# 上传开始时的改动序号 .
	lastPutMsec = Time.get_ticks_msec()
	# 上传响应 .
	var _resp: Dictionary = await Backend.Upload(SaveRev, _body)
	if bool(_resp.get("ok", false)):
		SaveRev = int(_resp.get("saveRev", SaveRev + 1))
		if changeSeq == _seq:
			Dirty = false
		Written.emit(REMOTE_PATH)
		return {"ok": true, "uploaded": true, "saveRev": SaveRev}
	# 上传错误码 .
	var _error := str(_resp.get("error", "unknown"))
	if _error == "revConflict":
		# 冲突后重拉结果 .
		var _pulled: Dictionary = await Backend.LoadRemote()
		if not bool(_pulled.get("ok", false)):
			return {"ok": false, "error": str(_pulled.get("error", "unknown")), "saveRev": SaveRev}
		# 响应里的存档原始值 .
		var _raw: Variant = _pulled.get("data", {})
		# 云端存档字典 .
		var _cloud: Dictionary = {}
		if _raw is Dictionary:
			_cloud = _raw as Dictionary
		# 用重新拉到的云端存档覆盖本地数据并标记冲突 .
		Data = MergeDefaults(DefaultData(), _cloud)
		Dirty = false
		SaveRev = int(_pulled.get("saveRev", 0))
		hydrated = true
		Migrate()
		# 重新整理存档并通知界面刷新 .
		Loaded.emit(Data)
		DispatchPlayerLoaded(false)
		return {"ok": true, "uploaded": false, "conflict": true, "saveRev": SaveRev}
	if _error == "rateLimited":
		return {"ok": false, "error": "rateLimited", "queued": true, "saveRev": SaveRev}
	if _error == "invalidToken" or _error == "notAuthed":
		# 重新登录是否成功 .
		var _relogged := await TryRelogin()
		if _relogged:
			# 重试上传响应 .
			var _retry: Dictionary = await Backend.Upload(SaveRev, _body)
			if bool(_retry.get("ok", false)):
				SaveRev = int(_retry.get("saveRev", SaveRev + 1))
				if changeSeq == _seq:
					Dirty = false
				Written.emit(REMOTE_PATH)
				return {"ok": true, "uploaded": true, "saveRev": SaveRev, "relogged": true}
			return {"ok": false, "error": str(_retry.get("error", "invalidToken")), "saveRev": SaveRev}
		return {"ok": false, "error": "invalidToken", "saveRev": SaveRev}
	
	if _error == "tooLarge":
		Toast("存档过大，无法上传，请清理背包", "error")
	return {"ok": false, "error": _error, "saveRev": SaveRev}



# 鉴权失效时经账号服务重新登录 .
func TryRelogin() -> bool:
	if not is_instance_valid(Kernel) or Kernel.Services == null:
		return false
	if not Kernel.Services.Has(ConstDefine.SERVICE_ACCOUNT):
		return false
	# 账号服务实例 .
	var _account: Variant = Kernel.Services.Require(ConstDefine.SERVICE_ACCOUNT)
	if _account == null or not _account.has_method("Login"):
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
