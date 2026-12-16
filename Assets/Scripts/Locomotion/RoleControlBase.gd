extends RefCounted

## 角色移动控制器的公共父类 -- 位置, 脚下格, 移动/暂停状态, 速度, 介质档位,
## 到格/走完/被挡/起步信号都在这里, 点击与摇杆两个业务实现只写各自不同的部分.
## 中控(HeroController)持有一个具体实现, 按移动方式切换; 这里不认识节点, 相机, 输入或地图.
##
## 介质(地面/空中/水面/地下)是父类的一档, 不是第三套移动控制器 --
## 两种实现都从 SetMode()/CanEnterCell()/Speed() 取同一份数据, 飞行, 游泳, 遁地
## 接入时只补介质数据, 不用复制点击或摇杆的移动代码.

signal StepReached(cell: Vector2i)
## 本次移动完成, 参数为终点格.
signal Finished(cell: Vector2i)
## 移动被挡, 参数说明是介质还是格子不可进.
signal Blocked(reason: String)
## 摇杆推进一步产生位移, 参数为实际位移量.
signal Moved(actual: Vector2)
## 角色开始移动时发出.
signal Started()

## 移动模型脚本引用.
const MODEL := preload("res://Assets/Scripts/Locomotion/LocomotionModel.gd")

# 移动状态枚举 .
enum State { IDLE, MOVING, PAUSED }

# 解析后的移动模型.
var model: Dictionary = {}
# 介质标识到介质实现实例的映射.
var mediums: Dictionary = {}
# 当前介质对应的实现实例.
var medium = null
# 角色当前脚下格.
var cell := Vector2i.ZERO
# 角色当前像素位置.
var position := Vector2.ZERO
# 当前移动状态.
var state := State.IDLE
# 格坐标到屏幕像素的投影回调.
var cellToPx: Callable = Callable()
# 屏幕像素到格的换算回调.
var posToCell: Callable = Callable()


## 旧调用方只传四个参数时, startPos 默认取脚下格的投影位置;
## 主角需要"token 左上角 加 脚下偏移 算出 格"时, 由调用方再传 posToCell.
func Setup(model: Dictionary, mediums: Dictionary, startCell: Vector2i,
		cellToPx: Callable, startPos: Variant = null,
		posToCell := Callable()) -> void:
	# 记下模型, 介质表, 起始格与坐标换算回调.
	self.model = model
	self.mediums = mediums
	cell = startCell
	self.cellToPx = cellToPx
	self.posToCell = posToCell
	position = cellToPx.call(startCell) if startPos == null else startPos
	state = State.IDLE
	RefreshMedium()
	SetupImpl()


## 子类可覆写 -- 初始化自己的路径/位移器.
func SetupImpl() -> void:
	pass


## 每帧由中控调用; 只有 MOVING 才往下走.
func Tick(delta: float) -> void:
	if state != State.MOVING:
		return
	TickImpl(delta)


## 子类覆写 -- 在这里推进各自每帧的移动逻辑.
func TickImpl(_delta: float) -> void:
	pass


## 是否处于移动状态.
func IsMoving() -> bool:
	return state == State.MOVING


## 是否处于移动或暂停状态.
func IsActive() -> bool:
	return state == State.MOVING or state == State.PAUSED


## 是否处于暂停状态.
func IsPaused() -> bool:
	return state == State.PAUSED


## 返回当前像素位置.
func Position() -> Vector2:
	return position


## 返回当前脚下格.
func CurrentCell() -> Vector2i:
	return cell


## 直接设置脚下格, 不改动位置与状态.
func SetCell(cell: Vector2i) -> void:
	self.cell = cell


## 直接设置像素位置, 不改动脚下格与状态.
func SetPosition(pos: Vector2) -> void:
	position = pos


## 换控制器/传送时接管当前位置与脚下格, 不重置成长途路径.
func Adopt(pos: Vector2, cell: Vector2i) -> void:
	position = pos
	self.cell = cell
	state = State.IDLE
	OnAdopt()


## 子类覆写 -- 被接管位置后清理自己的临时状态.
func OnAdopt() -> void:
	pass


## 从移动状态切入暂停并回调子类.
func Pause() -> void:
	if state == State.MOVING:
		state = State.PAUSED
		OnPause()


## 从暂停状态恢复移动并回调子类.
func Resume() -> void:
	if state == State.PAUSED:
		state = State.MOVING
		OnResume()


## 回到空闲状态并回调子类清理.
func Abort() -> void:
	state = State.IDLE
	OnAbort()


## 子类覆写 -- 暂停时的额外处理.
func OnPause() -> void:
	pass


## 子类覆写 -- 恢复时的额外处理.
func OnResume() -> void:
	pass


## 子类覆写 -- 中止时的额外处理.
func OnAbort() -> void:
	pass


## 把状态切到移动中.
func SetMoving() -> void:
	state = State.MOVING


## 把状态切到空闲.
func SetIdle() -> void:
	state = State.IDLE


## 返回当前生效的介质标识.
func ModeId() -> String:
	return MODEL.ActiveMode(model)


## 当前介质存在且已就绪才允许移动.
func CanMove() -> bool:
	return medium != null and medium.Ready()


## 切换介质到目标值, 目标没声明或介质未就绪时返回 false.
func SetMode(ModeId: String) -> bool:
	if not MODEL.HasMode(model, ModeId):
		return false
	# 取出目标介质对应的实现实例.
	var _medium = mediums.get(ModeId)
	if _medium == null or not _medium.Ready():
		return false
	if not MODEL.SetActive(model, ModeId):
		return false
	RefreshMedium()
	OnModeChanged()
	return true


## 子类覆写 -- 介质切换后的额外处理.
func OnModeChanged() -> void:
	pass


## 当前介质就绪且目标格可通行时才能进入.
func CanEnterCell(cell: Vector2i) -> bool:
	return medium != null and medium.Ready() and medium.AllowsCell(cell)


## tierName 留空表示当前介质的默认档.
func Tier(tierName := "") -> Dictionary:
	return MODEL.Tier(model, ModeId(), tierName)


## 返回指定档位的屏幕速度, 留空时用当前介质默认档.
func Speed(tierName := "") -> float:
	return float(Tier(tierName).get("speed", 300.0))


## 改当前介质某一档的走路速度(增益生效/到期用). 只写模型, 不动状态 --
## 正在走的那一段要不要立刻改速由子类决定, 见 ApplyLiveSpeed.
func SetTierSpeed(pxPerSecond: float, tierName := "") -> void:
	# 记下当前介质标识, 后面几次查询都用它.
	var _modeIdNow := ModeId()
	# 算出实际要改的档名.
	var _name := MODEL.ResolvedTierName(model, _modeIdNow, tierName)
	# 当前介质的参数块.
	var _block: Dictionary = MODEL.ModeBlock(model, _modeIdNow)
	# 当前介质的档位表.
	var _tiers: Dictionary = _block.get("tiers", {})
	# 取这一档的参数, 没写时用缺省合并结果.
	var _entry: Dictionary = _tiers.get(_name, MODEL.MergedTier(_name, {}))
	_entry = _entry.duplicate()
	_entry["speed"] = maxf(pxPerSecond, 1.0)
	_tiers[_name] = _entry
	_block["tiers"] = _tiers
	ApplyLiveSpeed(_entry["speed"])


## 子类覆写 -- 把新速度推给正在推进的位移器. 默认什么都不做.
func ApplyLiveSpeed(_pxPerSecond: float) -> void:
	pass


## 把格投影成屏幕像素, 没注入回调时返回原点.
func ProjectCell(_cell: Vector2i) -> Vector2:
	if cellToPx.is_valid():
		return cellToPx.call(_cell)
	return Vector2.ZERO


## 位置 到 格 -- 主角看脚下点, 棋子看格心, 由调用方注入.
func CellAtPosition(pos: Vector2) -> Vector2i:
	if posToCell.is_valid():
		return posToCell.call(pos)
	return cell


## 按模型当前介质名刷新持有的介质实例.
func RefreshMedium() -> void:
	medium = mediums.get(MODEL.ActiveMode(model))
