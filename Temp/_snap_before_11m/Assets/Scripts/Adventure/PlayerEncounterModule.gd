extends Node

# 玩家角色身上的遭遇触发件：怪“看见玩家”的消息把它从休眠唤醒，每 0.1 秒查一次
# 玩家和监视者是否贴上（同格或共享一条边）；贴上就开战，请求交战斗桥。只有玩家角色挂载，网络版每个玩家角色各挂一份。

const TOPICS := preload("res://Assets/Scripts/Core/events/Topics.gd")

# 监视节拍（秒） .
const ENCOUNTER_SCAN_INTERVAL := 0.1

# 窄 host：读玩家格/目标过滤/战斗闸门，发起战斗 .
var host: Dictionary = {}
# 本件归属的玩家角色 id（网络版按这个过滤发给某玩家的消息） .
var playerId := ""
# 正在监视本玩家的怪：id -> {object, brain, targetId} .
var watchers: Dictionary = {}
# 下一次扫描倒计时 .
var encounterTimer := 0.0

# 装配：订阅怪的视野消息，默认休眠 .
func Setup(player: String, callbacks: Dictionary) -> void:
	playerId = player
	host = callbacks
	if Kernel.Events != null:
		Kernel.Events.Subscribe(TOPICS.MONSTER_SIGHT_ENTER, OnSightEnter, 0, false, self)
		Kernel.Events.Subscribe(TOPICS.MONSTER_SIGHT_EXIT, OnSightExit, 0, false, self)
	set_process(false)


# call .
func Call(name: String) -> Variant:
	var _cb: Variant = host.get(name)
	return _cb.call() if _cb is Callable and (_cb as Callable).is_valid() else null


# callarg .
func CallArg(name: String, arg: Variant) -> Variant:
	var _cb: Variant = host.get(name)
	return _cb.call(arg) if _cb is Callable and (_cb as Callable).is_valid() else null


# 怪发现本玩家：收进监视表并唤醒监视 .
func OnSightEnter(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	var _entry: Dictionary = payload
	var _target := str(_entry.get("targetId", ""))
	if not _target.is_empty() and _target != playerId:
		return
	var _id := str(_entry.get("id", ""))
	if _id.is_empty():
		return
	watchers[_id] = _entry.duplicate()
	encounterTimer = 0.0
	set_process(true)


# 怪脱离监视：拿掉监视者；一只都不剩就休眠 .
func OnSightExit(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	var _id := str((payload as Dictionary).get("id", ""))
	if _id.is_empty():
		return
	watchers.erase(_id)
	if watchers.is_empty():
		set_process(false)


# 监视拍：醒着时每 0.1 秒扫一次 .
func _process(delta: float) -> void:
	if watchers.is_empty():
		set_process(false)
		return
	encounterTimer -= delta
	if encounterTimer > 0.0:
		return
	encounterTimer = ENCOUNTER_SCAN_INTERVAL
	TickScan()


# 贴上判定：监视者里谁和本玩家贴上了（同格或共享一条边），就向战斗桥请求开战 .
func TickScan() -> void:
	if bool(Call("gated")):
		return
	var _cellValue: Variant = Call("playerCell")
	if not (_cellValue is Vector2i):
		return
	var _playerCell: Vector2i = _cellValue
	for _rawId in watchers.keys():
		var _entry: Variant = watchers[_rawId]
		if not (_entry is Dictionary):
			watchers.erase(_rawId)
			continue
		var _brain: Variant = (_entry as Dictionary).get("brain")
		if _brain == null or not is_instance_valid(_brain) or not _brain.has_method("Cell"):
			watchers.erase(_rawId)
			continue
		var _obj: Variant = (_entry as Dictionary).get("object", {})
		if not (_obj is Dictionary):
			continue
		if not bool(CallArg("targetsPlayer", _obj)):
			continue
		var _monsterCell: Vector2i = _brain.Cell()
		# 贴边与同格都算接触；斜角（曼哈顿 2）不算 .
		if absi(_monsterCell.x - _playerCell.x) + absi(_monsterCell.y - _playerCell.y) <= 1:
			CallArg("requestBattle", _obj)
			return
