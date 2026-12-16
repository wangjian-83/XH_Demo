extends RefCounted

# 飞鸟执行器,一只鸟一个,每帧向 AI 服务要一次意图,再把动作字典翻译成飞行节点上的操作.

# 整段轨迹的几何(九种曲线)都在这里,执行器只负责沿着点列走.
const BIRD_PATH := preload("res://Assets/Scripts/Adventure/BirdPath.gd")
# 通用寻路任务,起终点到路径再到沿路取样.
const PATH_TASK := preload("res://Assets/Scripts/Adventure/PathTask.gd")

# 让 AI 读取的行为树名称,运行时只认这棵行为树,其他脚本不再参与决策.
const AI_TREE := "birdFlightBt"
# AI 没有结果(模块没装或树没读到)时的保底状态,照旧巡飞,别停在半空.
const FALLBACK_STATE := "cruise"
# 动作缺省值,行为树里没写这个属性时按这些范围抽.
const CRUISE_SEC := Vector2(8.0, 14.0)
# 巡飞速度范围,地图像素每秒.
const CRUISE_SPEED := Vector2(150.0, 230.0)
# 巡飞高度范围(动作未指定高度时使用),单位地图像素.
const CRUISE_ALT := Vector2(120.0, 190.0)
# 盘旋速度范围(世界像素每秒).
const CIRCLE_SPEED := Vector2(90.0, 130.0)
# 降落时允许搜索落点的最大格距,动作未给 maxDist 时使用.
const LAND_MAX_DIST := 12
# 栖息时长范围(秒),动作未指定 duration 时使用.
const PERCH_SEC := Vector2(4.0, 12.0)
# 起飞后爬升到的目标高度范围(地图像素).
const TAKEOFF_ALT := Vector2(120.0, 190.0)
# 惊慌逃跑持续时长范围(秒).
const FLEE_SEC := Vector2(3.0, 6.0)
# 惊慌逃跑速度范围(世界像素每秒).
const FLEE_SPEED := Vector2(420.0, 600.0)
# 调试开关,打开后每次状态切换和每次朝向翻转都打一行日志,只在变化的那一帧打,不刷屏.
const DEBUG_STATE := false
# 一段滑行的世界长度范围(像素),一格约 98 像素,所以对应 9 到 18 格.
const LEG_LENGTH := Vector2(900.0, 1800.0)
# 出生时给这只鸟抽一个速度倍率,同一批鸟快慢略有差别,避免看起来像复制粘贴.
const SPEED_VARY := Vector2(0.88, 1.12)
# 沿轨迹走时向前看多远(世界像素),看太近会贴着点列一抖一抖,看太远会切弯.
const PATH_LOOKAHEAD := 26.0
# 离轨迹终点这么近就算这一趟飞完了.
const PATH_ARRIVE := 16.0
# 轨迹被地图边界截断时重抽几次,取最长的那条.
const PATH_TRIES := 8
# 一段轨迹最少要有这么长(世界像素,约 12 个采样点),太短的一段切线没法定,一帧就能甩出三十度,看着就像抖一下头.
const MIN_PATH_LEN := 110.0
# 离地图边不到这么远(世界像素)就当作贴边,下一段改走平滑掉头,转回图内.
const EDGE_MARGIN := 600.0
# 降落时的进场速度与进场高度(动作里不带这两个属性).
const LAND_SPEED := 150.0
# 降落阶段保持的进场高度(地图像素).
const LAND_ALT := 120.0
# 起飞阶段一边爬升一边向前压一点,不然像直升机原地上升.
const TAKEOFF_SPEED := 130.0
# 从停歇里被惊飞时先爬到这个高度,再听行为树的.
const FLEE_ALT := 150.0
# 悬在天上却被要求栖息时,按降落执行,找这么近的落点.
const PERCH_LAND_DIST := 8
# 高度低于这个就算贴到落点了,可以切栖息.
const LAND_TOUCH_ALT := 6.0
# 落点扫描半径(格),比行为树的 perchNear 阈值大一点,够它判断附近能不能落.
const PERCH_SCAN := 12
# 隔这么久才重算一次最近的落点(只用来喂 ctx).
const PERCH_REFRESH := 0.5
# 角色追鸟档为 fleeFast 时的速度倍数,其他档位保持原速.
const CHASE_FAST_MUL := 1.8
# vanish 档用来判断角色贴近的距离门槛(格),和行为树里的 actorNear 判据一致,贴到这么近鸟就当场消失.
const CHASE_VANISH_CELLS := 12.0
# vanish 档询问角色距离的间隔(秒),和落点缓存同一档,不按帧问.
const CHASE_ASK := 0.5
# 四种合法落点类型.
const LAND_KINDS := ["tree", "rock", "mountain", "ground"]
# 已经贴到落点就算到了(地图像素).
const LAND_ARRIVE_PX := 10.0
# 一只鸟一趟航线最长飞这么久(秒),到点发一次收工请求.
const MAX_LIFETIME := 120.0

# 世界侧数据源,即 bird layer 实例,由 setup 注入,逻辑类不直接依赖视图.
var w = null
# bird fly fx 节点,也就是这只鸟的表现层节点.
var bird = null
# 这只鸟在 AI 那边叫什么,行为树的进度按 uid 保存,一只鸟一份.
var uid := ""
# AI 当前给的状态 id.
var state := ""
# 当前状态已经持续了多久(秒).
var stateTime := 0.0
# 当前动作类型名,例如 cruise 或 land.
var kind := FALLBACK_STATE
# 本次状态抽出来的持续时长上限(秒).
var dur := CRUISE_SEC.x
# 当前动作剩余的计时秒数,栖息时倒计时结束就起飞.
var left := 0.0
# 当前动作的移动速度(地图像素每秒).
var speed := 60.0
# 当前动作要保持的飞行高度(地图像素).
var alt := CRUISE_ALT.x
# 当前动作要飞向的目标点(世界坐标).
var target := Vector2.ZERO
# 轨迹任务对象,整段轨迹,当前走到第几个点,航向都存在通用寻路任务里.
var task = PATH_TASK.new()
# 这一段允许抽哪几种形状,由行为树动作里的 shape 决定,飞完重算时沿用.
var shapes: Array = []
# 手画路线配置(行为树里配了 routes 才有),飞完后按它重算,不是只生效一次.
var preset: Dictionary = {}
# 给旧调用和测试留的只读入口。旧的 path，pathIdx，legDir 现在都存在 task 里。
var path: PackedVector2Array:
	get:
		return task.Points
# 当前路径走到第几个点,只读转发给 task.Idx.
var pathIdx: int:
	get:
		return task.Idx
# 当前这一段的最后航向,只读转发给 task.LegDir.
var legDir: Vector2:
	get:
		return task.LegDir
# 出生时由世界侧指定的第一段进场方向,朝向屏幕中心.
var entryDir := Vector2.ZERO
# 出生时指定的第一段进场航程(世界像素).
var entryLen := 0.0
# 进场飞完后是否还在中心做第一次盘旋,盘旋飞完整条轨迹才交回 AI.
var entryCircle := false
# 这一趟航线已经飞了多久(秒),到达寿命上限就发一次收工请求.
var lifetime := 0.0
# 进场段的起点 A(触发时取定),零向量表示没有指定,走原来的随机轨迹.
var segA := Vector2.ZERO
# 进场段的终点 B,通常取屏幕中心.
var segB := Vector2.ZERO
# 盘旋结束后的出场点,位于另一侧视野外.
var exitB := Vector2.ZERO
# 五段式环线的整条点列(A 到 P2 到环到 P4 到 B),出生时由世界侧生成,一次飞完.
var route := PackedVector2Array()
# 五段式环线是否还没装进寻路任务,为真时下一帧先开始进场段.
var routePending := false
# 当前是否正在飞五段式环线,用来决定进场飞完后直接收工还是继续盘旋.
var routeMode := false
# 进场段使用的轨迹形状编号,小于 0 表示没有指定进场段.
var segKind := -1
# 进场段允许的最大横向弯曲量(世界像素).
var segBow := 0.0
# 进场阶段的激活标记，测试和调试会读它看现在是不是在进场。
var segActive := false
# 全局航速倍率,由鸟件通过 configure flight 注入,编辑器可调.
static var SpeedScale := 1.0
# 全局只增的鸟身份序号,对象池复用节点且新视图序号会从 0 开始,靠它避免重载地图后撞上旧鸟的 AI 状态.
static var uidSeq := 0
# 出生时抽的速度倍率,同一批鸟快慢略有差别.
var speedScale := 1.0
# 当前动作允许落脚的落点类型白名单.
var kinds: Array = LAND_KINDS.duplicate()
# 当前动作允许搜索落点的最大格距.
var maxDist := LAND_MAX_DIST
# 当前降落的落点信息,包含位置等字段,空字典表示还没有找到落点.
var spot: Dictionary = {}
# 下一次重新搜索落点前还要等多久(秒).
var retry := 0.0
# 当前惊吓来源,rain 表示雨区,其他值表示角色或敌人.
var threat := "threat"
# 没有明确威胁方向时(比如雨区圆心正好在脚下)使用的默认逃向.
var fleeDir := Vector2(1.0, -0.35)
# 最近的落点距离缓存(格),0 表示附近没有落点.
var perchCache := 0.0
# 距离下一次刷新最近落点缓存还有多久(秒).
var perchCacheT := 0.0
# vanish 档下距离下一次询问角色距离还要等多久(秒).
var chaseCheck := 0.0
# 调试用,记录上一次看到的朝向,用来只打变化的那一帧.
var dbgHeading := 1.0
# 是否已经被标记为回池,为真时下一帧直接丢弃.
var despawn := false
# 测试面板刷出来的鸟,豁免夜间规则,测试鸟不受夜晚影响.
var testBird := false


# 世界侧数据提供方,即 bird layer 实例,由 setup 参数注入,不再收整个视图,负责地图,落点,雨区,层序.
func Setup(world, node, seq: int) -> void:
	w = world
	bird = node
	uidSeq += 1
	# 节点有效时用实例 id 加序号拼出唯一 uid,否则只用序号和全局序号.
	if bird != null and is_instance_valid(bird):
		uid = "bird:%d:%d:%d" % [int(bird.get_instance_id()), seq, uidSeq]
	else:
		uid = "bird:%d:%d" % [seq, uidSeq]
	despawn = false
	task.Reset()
	shapes = BIRD_PATH.CRUISE_KINDS.duplicate()
	entryDir = Vector2.ZERO
	# 清空进场航程和出场点,再把环线,路线标志,盘旋标志和寿命全部复位.
	entryLen = 0.0
	exitB = Vector2.ZERO
	route = PackedVector2Array()
	routePending = false
	routeMode = false
	entryCircle = false
	lifetime = 0.0
	speedScale = randf_range(SPEED_VARY.x, SPEED_VARY.y)


# 测试面板刷的鸟,不参与入夜收工.
func SetTestBird(on: bool) -> void:
	testBird = on


# 是否是测试面板刷出来的鸟.
func IsTestBird() -> bool:
	return testBird


# 出生时指定第一段进场的走向和航程(世界像素).
func SetEntry(dir: Vector2, length: float) -> void:
	if dir.length() < 0.001:
		entryDir = Vector2.ZERO
		entryLen = 0.0
		return
	entryDir = dir.normalized()
	entryLen = maxf(length, 0.0)


# 进场段配置,起点 A 和终点 mid(屏幕中心)在触发那一刻取定,形状是九种轨迹之一.
func SetSegment(a: Vector2, b: Vector2, kindValue: int, maxBow: float,
		exitPoint: Vector2 = Vector2.ZERO) -> void:
	segA = a
	segB = b
	segKind = kindValue
	segBow = maxf(maxBow, 0.0)
	# 记录出场点,同时清掉旧的环线路线和进场飞行标志.
	self.exitB = exitPoint
	route = PackedVector2Array()
	routePending = false
	routeMode = false
	entryCircle = false


# 世界侧给一条已经算好的整段路线(A 到 P2 到环到 P4 到 B),出生后一次飞完,不在中间停.
func SetRoute(points: PackedVector2Array) -> void:
	route = points
	routePending = points.size() >= 2
	routeMode = false
	segKind = -1


# 该不该被收回对象池,由收工请求那一刻问出来的结论决定.
func WantsRelease() -> bool:
	return despawn


# 收工请求,视野判定的唯一时机,不再每帧轮询.
func RequestRelease() -> void:
	if despawn:
		return
	# 当前脚点坐标,用来判断鸟是否已经飞出视野.
	var _ground: Vector2 = bird.GroundPoint()
	if bool(w.BirdOutOfView(_ground)):
		despawn = true
		return
	Relaunch(_ground)


# 以当前点为 A 重新摇一条完整航线(B 仍取另一侧视野外两格),当场起飞.
func Relaunch(ground: Vector2) -> void:
	lifetime = 0.0
	entryCircle = false
	target = Vector2.ZERO
	segKind = -1
	exitB = Vector2.ZERO
	task.Clear()
	if bird != null and is_instance_valid(bird) and bool(bird.IsPerched()):
		LiftOff()
	# 向世界侧要一份重新起飞方案,里面可能带整条续飞路线.
	var _plan: Dictionary = w.BirdRelaunchPlan(ground)
	# 取出方案里的路线点列,少于两个点时退回重新进场.
	var _route: PackedVector2Array = _plan.get("route", PackedVector2Array())
	if _route.size() >= 2:
		# A 用鸟当前真正站住的点,续飞路线的起点和画面上的位置严格重合.
		_route[0] = ground
		SetRoute(_route)
		return
	StartEntry()


# 当前对外的状态 id，测试和调试用。
func StateId() -> String:
	return state


# 面板上角色追鸟时的档位,执行器直接向世界侧数据源询问当前配置.
func ChaseMode() -> String:
	if w == null or not w.has_method("ChaseMode"):
		return "flee"
	return str(w.ChaseMode())


# vanish 档的检查逻辑,角色距离按 0.5 秒一次的节拍问,贴进 12 格就当场收掉.
func CheckVanish(delta: float, ground: Vector2) -> void:
	if ChaseMode() != "vanish":
		return
	chaseCheck -= delta
	if chaseCheck > 0.0:
		return
	chaseCheck = CHASE_ASK
	if float(w.BirdActorDist(ground)) <= CHASE_VANISH_CELLS:
		despawn = true


# 每帧入口,算格子与高度,组 ctx,问 AI,再按动作推进一帧.
func Tick(delta: float) -> void:
	if bird == null or not is_instance_valid(bird):
		despawn = true
		return
	stateTime += delta
	# 当前脚点坐标,后面的落点,雨区,敌人距离都按它算.
	var _ground: Vector2 = bird.GroundPoint()
	# 每帧只累寿命,视野一次都不问,到点才发收工请求.
	TrackRelease(delta)
	if despawn:
		return
	# 面板角色追鸟时选了消失档,贴到跟前就当场收掉,这是 11 月 3 日定下的规则.
	# 画面里不许突然消失是总原则,这一档是唯一例外,另外三档走不到这里.
	CheckVanish(delta, _ground)
	if despawn:
		return
	# 出生时世界侧给了整条五段式环线,先把它装进寻路任务,一次飞完.
	if routePending:
		StartEntry()
		RunCruise(delta)
		return
	# 进场这一趟(触发那一刻定死的 A 到 mid)飞完之前绝不问 AI.
	# 问了的后果是行为树一接管就把这一段丢掉(实测 kind 为 flee,seg 为 5),鸟掉头飞出画面.
	# 玩家看到的就是点了按钮没鸟,所以用户要求生成鸟后按路径巡航.
	if segKind >= 0:
		StartEntry()
		RunCruise(delta)
		return
	# 进场飞完,五段式环线整条已经飞到 B,此刻发一次收工请求,旧三段式才起中心盘旋.
	if state == "entry":
		if PathBusy():
			Execute(delta)
			return
		if routeMode:
			RequestRelease()
			return
		# 旧三段式进场结束后开始中心盘旋,盘旋期间不交给 AI.
		StartEntryCircle()
		if entryCircle:
			RunEntryCircle(delta)
		return
	if state == "entryCircle":
		RunEntryCircle(delta)
		return
	# 中心盘旋完的出场段,飞向另一侧 B,到 B 同样只发一次收工请求.
	if state == "entryExit":
		if PathBusy():
			Execute(delta)
			return
		RequestRelease()
		return
	if DEBUG_STATE:
		DebugWatch()
	# 整段轨迹没飞完就不问 AI,也不换目标,一段轨迹要飞到底.
	# 这不是永远不问,飞完的那一刻照旧回到行为树,由它决定下一段.
	if PathBusy():
		Execute(delta)
		return
	# repeat 档把角色距离报成一个不可能近的数,行为树里 actorNear 永远不成立,
	# 鸟就完全不理角色把这一段飞完,敌人和雨照旧能把它惊走.
	var _actorDist := float(w.BirdActorDist(_ground))
	if ChaseMode() == "repeat":
		_actorDist = 999999.0
	# 组装行为树要看的上下文,包含角色距离,敌人距离,雨区,落点,状态等.
	var _ctx := {
		"round": 0,
		"actorDist": _actorDist,
		"enemyDist": float(w.BirdEnemyDist(_ground)),
		"inRain": bool(w.BirdInRain(_ground)),
		"perchNear": PerchNear(delta),
		"mode": "perched" if bool(bird.IsPerched()) else "airborne",
		"stateTime": stateTime,
		# 当前对外状态名(只读镜像),纯守卫树用它区分我在哪个阶段以及这个阶段持续多久.
		"selfState": state,
		"enemies": [],
		"allies": [],
		"data": null,
	}
	# 向 AI 服务要一次当前意图.
	var _reply := Ask(_ctx)
	# 解析 AI 返回的下一状态名,空串表示没有给出状态.
	var _nextState := str(_reply.get("state", "")).strip_edges()
	# 解析出来的动作字典,先准备一个空字典.
	var _action: Dictionary = {}
	# 读取 AI 返回的原始动作字段,只有字典类型才采用.
	var _rawAction: Variant = _reply.get("action", null)
	if _rawAction is Dictionary:
		_action = _rawAction
	if _nextState.is_empty():
		# AI 没返回结果（模块没装或行为树读不到）时就当巡飞处理，鸟照常飞。
		_nextState = FALLBACK_STATE
		if _action.is_empty():
			_action = {"action": FALLBACK_STATE}
	if _nextState != state:
		Enter(_nextState, _action)
	Execute(delta)


# ------------------------------------------------------------------ AI

# 进场段的执行档,五段式路线整条已经在世界侧算好,这里只补速度与高度.
func StartEntry() -> void:
	state = "entry"
	stateTime = 0.0
	kind = "cruise"
	speed = DrawSpeed(null, CRUISE_SPEED)
	alt = Range(CRUISE_ALT, CRUISE_ALT)
	left = 1.0e9
	spot = {}
	# 如果世界侧已经给了整条环线,就把它装进寻路任务,没有才临时重建随机轨迹.
	if routePending and route.size() >= 2:
		routePending = false
		routeMode = true
		# 用路线前两个点算起点航向,装进寻路任务时作为起始方向.
		var _dir := (route[1] - route[0]).normalized()
		task.SetPoints(route, _dir, PATH_TASK.SOURCE_RUNTIME, -1)
		route = PackedVector2Array()
		return
	routeMode = false
	RebuildPath(BIRD_PATH.CRUISE_KINDS, LegLen())


# 进场结束,鸟站在屏幕中心,立刻开始第一次盘旋.
func StartEntryCircle() -> void:
	state = "entryCircle"
	stateTime = 0.0
	kind = "circle"
	speed = DrawSpeed(null, CIRCLE_SPEED)
	alt = Range(CRUISE_ALT, CRUISE_ALT)
	shapes = BIRD_PATH.CIRCLE_KINDS.duplicate()
	entryCircle = true
	# 按盘旋形状算一条整圈轨迹,算不出来就直接结束这次盘旋.
	RebuildPath(shapes, LegLen())
	if task.Size() < 2:
		FinishEntryCircle()


# 中心这一圈飞完,飞向另一侧 B 出屏,这是两点之间的进场,盘旋,出场流程,出屏两格立刻回池.
func FinishEntryCircle() -> void:
	entryCircle = false
	stateTime = 0.0
	if exitB != Vector2.ZERO:
		state = "entryExit"
		kind = "cruise"
		speed = DrawSpeed(null, CRUISE_SPEED)
		alt = Range(CRUISE_ALT, CRUISE_ALT)
		# 从滑行段形状里随机抽一种,用来连当前点到出场点.
		var _kind: int = BIRD_PATH.CRUISE_KINDS[randi() % BIRD_PATH.CRUISE_KINDS.size()]
		if task.BuildBetween(_kind, bird.GroundPoint(), exitB, segBow):
			return
	# 没有出场点或出场段建不出来时退回 AI.
	state = ""
	kind = "cruise"
	task.Clear()


# 中心盘旋的执行档,和普通 circle 一样沿整条轨迹飞,区别只在飞完不续圈,直接交回 AI.
func RunEntryCircle(delta: float) -> void:
	if bool(bird.IsPerched()):
		LiftOff()
	if FollowPath(delta):
		FinishEntryCircle()
		return
	bird.HoldAltitude(alt, delta)

# 把这只鸟打包成 AI 服务需要的角色信息字典.
func Actor() -> Dictionary:
	# 行为树的进度按 uid 存,树名放在 ai 字段里,和战斗那边同一套约定.
	return {
		"uid": uid,
		"name": "bird",
		"side": "",
		"ai": AI_TREE,
		"hp": 1.0,
		"maxHp": 1.0,
	}


# 只在朝向变了的那一帧打一行日志,包含时刻,状态,航线,脚点.
func DebugWatch() -> void:
	# 读取当前朝向,和上次记录比较,变了才打日志.
	var _h: float = bird.Heading()
	if absf(_h - dbgHeading) < 0.01:
		return
	print("[bird %s] t=%.2f  heading %.0f -> %.0f  state=%s kind=%s target=%s ground=%s" % [
		uid, stateTime, dbgHeading, _h, state, kind,
		str(target.round()), str(bird.GroundPoint().round())])
	dbgHeading = _h


# 向 AI 服务请求一次当前意图,服务不可用时返回空字典.
func Ask(ctx: Dictionary) -> Dictionary:
	# 取出 AI 服务实例,准备请求意图.
	var _service = AIMgr.Instance
	if not AIMgr.IsLive() or not is_instance_valid(_service):
		return {}
	# 把角色信息和上下文交给 AI 服务选一个意图.
	var _reply = _service.ChooseIntent(Actor(), ctx)
	if _reply is Dictionary:
		return _reply
	return {}


# ------------------------------------------------------------------ 状态切换

# 进入一个新状态,重置计时,读取动作类型,丢掉旧轨迹并准备新一段.
func Enter(state: String, action: Dictionary) -> void:
	self.state = state if not state.is_empty() else FALLBACK_STATE
	stateTime = 0.0
	if DEBUG_STATE:
		print("[bird %s] self.state -> %s  action=%s" % [
			uid, self.state, str(action.get("action", ""))])
	# 读取动作类型名,空值时退回巡飞,再清空计时和落点.
	kind = str(action.get("action", FALLBACK_STATE)).to_lower().strip_edges()
	if kind.is_empty():
		kind = FALLBACK_STATE
	left = 0.0
	retry = 0.0
	spot = {}
	# 换状态就丢掉上一条轨迹(航向留着),巡飞,盘旋,寻路这几支会立刻算一条新的.
	task.Clear()
	preset = {}
	match kind:
		"path":
			# 通用寻路任务节点,起终点,形状,手画点列,平滑全在这份动作里.
			RunPathSpec(action)
		"circle":
			speed = DrawSpeed(action.get("speed"), CIRCLE_SPEED)
			alt = Range(action.get("alt"), CRUISE_ALT)
			shapes = BIRD_PATH.CIRCLE_KINDS.duplicate()
			# 盘旋也是一条整段轨迹(图 2 的椭圆盘绕或收拢螺旋),一次算完,
			# 不再每帧追环上的动点,那正是绕圈一顿一顿,频繁切目标的来源.
			RebuildPath(shapes, LegLen())
		"land":
			kinds = LandKinds(action.get("kinds"))
			maxDist = int(roundf(Range(action.get("maxDist"),
				Vector2(LAND_MAX_DIST, LAND_MAX_DIST))))
			# 降落参数取白名单类型和最大搜索格距,速度与高度固定用降落值.
			maxDist = clampi(maxDist, 1, PERCH_SCAN)
			speed = LAND_SPEED
			alt = LAND_ALT
		"perch":
			dur = Range(action.get("duration"), PERCH_SEC)
			left = dur
			if not bool(bird.IsPerched()):
				# 还悬在天上就被要求栖息时按降到最近落点执行,别原地悬停.
				kind = "land"
				kinds = LAND_KINDS.duplicate()
				maxDist = PERCH_LAND_DIST
				speed = LAND_SPEED
				alt = LAND_ALT
		# 起飞动作设定爬升高度和速度,沿短跳滑行段压出去,停着的先离地.
		"takeoff":
			alt = Range(action.get("alt"), TAKEOFF_ALT)
			speed = TAKEOFF_SPEED
			RebuildPath([BIRD_PATH.KIND_HOP], Range(Vector2(260.0, 420.0),
				Vector2(260.0, 420.0)))
			if bool(bird.IsPerched()):
				LiftOff()
		# 逃跑动作按速度与时长抽参数,记录惊吓来源并准备朝反方向飞.
		"flee":
			speed = DrawSpeed(action.get("speed"), FLEE_SPEED)
			dur = Range(action.get("duration"), FLEE_SEC)
			left = dur
			threat = str(action.get("from", "threat")).to_lower().strip_edges()
			# 没有明确威胁方向时随机抽一个逃跑角度,防止每次都走同一方向.
			var _angle := randf() * TAU
			fleeDir = Vector2(cos(_angle), sin(_angle))
			if bool(bird.IsPerched()):
				LiftOff()
				alt = FLEE_ALT
		_:
			# cruise 以及任何不认识的动作都按巡飞处理,别让鸟僵住.
			kind = "cruise"
			speed = DrawSpeed(action.get("speed"), CRUISE_SPEED)
			alt = Range(action.get("alt"), CRUISE_ALT)
			dur = Range(action.get("duration"), CRUISE_SEC)
			left = dur
			shapes = BIRD_PATH.CRUISE_KINDS.duplicate()
			RebuildPath(shapes, LegLen())


# 通用寻路任务的动作,从动作字典里取起点,终点,形状,手画点列,平滑,航速.
func RunPathSpec(action: Dictionary) -> void:
	# 把行为树给的动作字典解析成寻路任务规格.
	var _spec: Dictionary = PATH_TASK.ParseSpec(action)
	speed = DrawSpeed(action.get("speed"), CRUISE_SPEED)
	alt = Range(action.get("alt"), CRUISE_ALT)
	dur = Range(action.get("duration"), CRUISE_SEC)
	left = dur
	shapes = (_spec["shape"] as Array).duplicate()
	kind = "circle" if OnlyCircle(shapes) else "cruise"
	if str(_spec["source"]) == PATH_TASK.SOURCE_PRESET:
		# 手画路线用格坐标加每段弯曲,anchor 为 view 时原点取当前视野中心,
		# 所以镜头怎么移,这条路线都还在屏幕上的同一位置.
		# 没 anchor 的是旧格式(直接给世界像素点列),照旧按像素处理.
		if _spec.has("anchor"):
			preset = _spec.duplicate(true)
			if RebuildFromPreset():
				return
			preset = {}
		elif task.BuildPreset(_spec["points"], float(_spec["smooth"])):
			return
		# 手画路线被地图边裁没了也不能让鸟僵住,退回滑行段.
		shapes = BIRD_PATH.CRUISE_KINDS.duplicate()
		kind = "cruise"
	# 当前脚点坐标,作为随机滑行段的起点.
	var _ground: Vector2 = bird.GroundPoint()
	# 规格里的终点字段,可能是二维数组,也可能表示随机滑行.
	var _to: Variant = _spec["to"]
	if _to is Array and (_to as Array).size() >= 2:
		# 确认终点是二维数组后,取出坐标对.
		var _pair: Array = _to
		# 把坐标对转成世界坐标目标点.
		var _target := Vector2(float(_pair[0]), float(_pair[1]))
		# 从允许的形状里随机抽一种.
		var _kind: int = shapes[randi() % shapes.size()]
		if task.BuildBetween(_kind, _ground, _target, float(_spec["maxBow"])):
			return
	# 起点航向优先沿用上一段末方向,接缝处才不会突然拐硬弯.
	var _head := legDir
	if _head == Vector2.ZERO:
		_head = Vector2(bird.Heading(), 0.0)
	# 随机滑行段的长度范围(世界像素).
	var _span: Vector2 = _spec["length"]
	if not task.BuildLeg(shapes, _ground, _head, randf_range(_span.x, _span.y),
			w.BirdMapBounds(), 0.0, PATH_TRIES, MIN_PATH_LEN, TrimToMap):
		# 整只鸟在图外(理论上不该发生),给了点列或点目标的都已经在上面算过了,
		# 走到这里说明连随机段都截不出来,只能收掉,别每帧重算.
		despawn = true


# 这条形状表是不是只含盘旋类,决定飞完之后按盘旋还是滑行接着算下一段.
func OnlyCircle(shapes: Array) -> bool:
	if shapes.is_empty():
		return false
	# 逐个检查形状表,只要混进一种滑行段就返回假.
	for _kind in shapes:
		if not BIRD_PATH.CIRCLE_KINDS.has(_kind):
			return false
	return true


# ------------------------------------------------------------------ 执行

# 按当前动作类型分派到对应的执行函数.
func Execute(delta: float) -> void:
	match kind:
		"circle":
			RunCircle(delta)
		# 降落动作交给 RunLand 每帧朝落点飞.
		"land":
			RunLand(delta)
		"perch":
			RunPerch(delta)
		# 起飞,栖息和逃跑各走自己的执行函数,不认识的动作默认巡飞.
		"takeoff":
			RunTakeoff(delta)
		"flee":
			RunFlee(delta)
		_:
			RunCruise(delta)


# 巡飞,沿出生或换段时算好的整条轨迹飞.
func RunCruise(delta: float) -> void:
	if bool(bird.IsPerched()):
		LiftOff()
	if FollowPath(delta):
		# 进场段到屏幕中心,出场段到 B 都停,不要在这里续随机段,交给 tick 的对应分支.
		if state == "entry" or state == "entryExit":
			return
		# 配了手画路线就一直按它飞,没有才重抽随机段.
		if not RebuildFromPreset():
			RebuildPath(shapes if not shapes.is_empty() else BIRD_PATH.CRUISE_KINDS,
				LegLen())
	bird.HoldAltitude(alt, delta)


# 盘旋,整圈轨迹同样一次算完(图 2 的椭圆或收拢螺旋),飞完再从当前位置接着算.
func RunCircle(delta: float) -> void:
	if bool(bird.IsPerched()):
		LiftOff()
	if FollowPath(delta):
		RebuildPath(shapes if not shapes.is_empty() else BIRD_PATH.CIRCLE_KINDS, LegLen())
	bird.HoldAltitude(alt, delta)


# 沿轨迹走一帧,返回真表示这条轨迹已经走完.
func FollowPath(delta: float) -> bool:
	# 当前脚点坐标,作为沿路径前进的起点.
	var _ground: Vector2 = bird.GroundPoint()
	# 向寻路任务要这一帧的目标点,方向,是否走完.
	var _step: Dictionary = task.Step(_ground, PATH_LOOKAHEAD, PATH_ARRIVE)
	if bool(_step["done"]):
		return true
	# face toward 要的是这一步的实际位移向量,step 里的 dir 是单位切向(长度 1),
	# 会被 face toward 的短步门槛当成太短的一步直接忽略,这正是盘旋时朝向一直不变的原因.
	# 传胡萝卜点减脚点,方向和实际飞行一致,长度也够.
	var _toTarget: Vector2 = _step["target"] - _ground
	if _toTarget.length() > 0.001:
		bird.FaceToward(_toTarget)
	bird.MoveTowardPoint(_step["target"], speed * speedScale * maxf(SpeedScale, 0.05), delta)
	return false


# 这一趟轨迹还剩没飞完.
func PathBusy() -> bool:
	return task.Busy(bird.GroundPoint(), PATH_ARRIVE)


# 按手画路线重算,原点永远取当前视野中心,所以镜头动了路线也还在屏幕同一位置.
func RebuildFromPreset() -> bool:
	if preset.is_empty():
		return false
	# 手画路线的坐标原点,默认是世界原点.
	var _origin := Vector2.ZERO
	if str(preset.get("anchor", "view")) == "view" and w.has_method("BirdViewCenter"):
		_origin = w.BirdViewCenter()
	# 把格子点列和每段弯曲转成世界坐标点列,再按平滑参数揉顺.
	var _pts := PATH_TASK.RoutePoints(preset["points"], preset.get("bends", []) as Array,
		float(preset.get("smooth", 0.0)), _origin)
	# 按地图边界裁掉图外的部分.
	var _trimmed := TrimToMap(_pts)
	if _trimmed.size() < 2:
		# 这条路线在这个位置画不出图内的线,别再每段都试,退回随机.
		preset = {}
		return false
	# 用最后两个点算末段航向,留给下一段接续.
	var _dir := (_trimmed[_trimmed.size() - 1] - _trimmed[_trimmed.size() - 2]).normalized()
	task.SetPoints(_trimmed, _dir, PATH_TASK.SOURCE_PRESET, -1)
	return true


# 从鸟此刻的位置和航向一次算完整条轨迹.
func RebuildPath(kinds: Array, length: float) -> void:
	# 当前脚点坐标,作为新轨迹的起点.
	var _ground: Vector2 = bird.GroundPoint()
	# 进场段,A 和屏幕中心在触发时就已经定死,这里只按形状把 A 到中心连成曲线.
	# 不走随机长度和随机朝向,那两个正是鸟在视野外兜圈的根源.
	if segKind >= 0 and segA != segB:
		# 形状在 A 到中心的弦上加有界包络,算完再按地图裁,裁剩不到两个点就作废.
		if task.BuildBetween(segKind, segA, segB, segBow):
			# 把刚生成的进场段按地图边界裁剪.
			var _segPts := TrimToMap(task.Points)
			if _segPts.size() >= 2:
				task.SetPoints(_segPts, task.LegDir, PATH_TASK.SOURCE_RUNTIME, segKind)
				segKind = -1
				# 进场方向在这条 A 到中心段里已经用完,绝不许留到后面的重建里.
				# 残留会让下一段变成朝出生点方向的直线,整只鸟掉头.
				entryDir = Vector2.ZERO
				entryLen = 0.0
				return
		# A 或中心被地图边界裁掉了大半(出生点在图的菱形边外),退回随机轨迹,
		# 由收工请求(飞到头或寿命到点)兜底回收.
		segKind = -1
	# 起点航向优先沿用上一段末方向,没有时用当前朝向代替.
	var _head := legDir
	if _head == Vector2.ZERO:
		_head = Vector2(bird.Heading(), 0.0)
	# 这一段的目标航程(世界像素).
	var _want := length
	# 这里只剩非进场的随机段,进场段已经在上面返回了.
	var _use := kinds
	# 地图边界矩形,用来判断是否贴边和裁剪轨迹.
	var _bounds: Rect2 = w.BirdMapBounds()
	# 贴边掉头时的弯曲方向,0 表示交给随机决定.
	var _side := 0.0
	if _bounds.size.x > 0.0 and _bounds.size.y > 0.0:
		# 把地图边界往里收一圈,得到安全区域用于判断贴边.
		var _inner := _bounds.grow(-EDGE_MARGIN)
		if not _inner.has_point(_ground):
			# 贴边时沿当前航向走一条大半径的 180 度弧转回图内,曲线本身是连续的,
			# 所以这不是急折返,只是慢慢地掉了个头.
			_use = [BIRD_PATH.KIND_TURN_BACK]
			# 从鸟指向地图中心的向量,用来决定掉头往哪边弯.
			var _toCenter := _bounds.get_center() - _ground
			_side = signf(_head.cross(_toCenter))
			if is_zero_approx(_side):
				_side = 1.0
	# 让寻路任务生成一条合法滑行段,失败时走下面的兜底.
	var _ok := task.BuildLeg(_use, _ground, _head, _want, _bounds, _side, PATH_TRIES,
		MIN_PATH_LEN, TrimToMap)
	if _ok:
		return
	# 兜底,鸟已经在图外(理论上不该发生)也别每帧重算,给它一条短轨迹.
	if not task.BuildLeg(_use, _ground, _head, 400.0):
		despawn = true


# 轨迹不许飞出地图,按格子判,第一个落在图外的点就截断.
func TrimToMap(pts: PackedVector2Array) -> PackedVector2Array:
	# 裁剪后的点列,顺序保留原路径.
	var _out := PackedVector2Array()
	# 逐点检查格子坐标,第一个出界的点就停止.
	for _pt in pts:
		if int(w.BirdCell(_pt).x) < 0:
			break
		_out.append(_pt)
	return _out


# 这一段的航程,一格约 98 像素,所以 900 到 1800 就是 9 到 18 格.
func LegLen() -> float:
	return Range(LEG_LENGTH, LEG_LENGTH)


# 动作里抽一个速度,再乘这只鸟自己的倍率(同批鸟快慢略不同).
func DrawSpeed(value: Variant, fallback: Vector2) -> float:
	return Range(value, fallback) * speedScale * maxf(SpeedScale, 0.05)


# 降落,朝落点飞过去,最后一段同时把高度压到 0,贴到落点就切栖息并排层序.
func RunLand(delta: float) -> void:
	if bool(bird.IsPerched()):
		return
	retry -= delta
	# 到了重搜时间就向世界侧找附近可落脚的落点,找到后朝它转身.
	if spot.is_empty() and retry <= 0.0:
		retry = 1.5
		spot = w.BirdLandingNear(bird.GroundPoint(), kinds, maxDist)
		if not spot.is_empty():
			target = spot["pos"]
			bird.FaceToward(target - bird.GroundPoint())
	if spot.is_empty():
		# 附近没有能落的地方时先在这一带低飞等机会,不自己换状态.
		Wander(delta)
		return
	# 从落点信息里取出世界坐标位置.
	var _spotPos: Vector2 = spot["pos"]
	# 朝落点飞一帧,返回还差多远.
	var _dist: float = bird.MoveTowardPoint(_spotPos, LAND_SPEED, delta)
	# 进场下滑线,还远就保持进场高度,越近越低,到点正好贴地.
	var _want := minf(LAND_ALT, maxf(_dist * 1.6, 0.0))
	bird.HoldAltitude(_want, delta)
	if _dist <= LAND_ARRIVE_PX and float(bird.Altitude()) <= LAND_TOUCH_ALT:
		bird.PerchAt(_spotPos)
		# 停下的鸟要能被树挡住,按脚点 Y 排进 prop 那套层序,不能再用天上的 z.
		bird.set("z_index", int(w.BirdZForY(_spotPos.y)))
		spot = {}


# 栖息,蹲够时长就把状态交回空中,行为树会看到空中再转去起飞.
func RunPerch(delta: float) -> void:
	if not bool(bird.IsPerched()):
		kind = "land"
		kinds = LAND_KINDS.duplicate()
		maxDist = PERCH_LAND_DIST
		# 还悬在天上时先转成降落,清空计时并立刻执行一帧降落.
		left = 0.0
		retry = 0.0
		spot = {}
		RunLand(delta)
		return
	left -= delta
	if left <= 0.0:
		LiftOff()
		left = 1.0e9


# 起飞,一边爬回巡航高度,一边沿一小段弧线压出去,等 AI 转回巡飞.
func RunTakeoff(delta: float) -> void:
	if bool(bird.IsPerched()):
		LiftOff()
	bird.HoldAltitude(alt, delta)
	if FollowPath(delta):
		RebuildPath([BIRD_PATH.KIND_HOP], Range(Vector2(260.0, 420.0),
			Vector2(260.0, 420.0)))


# 逃,背对威胁(人或最近敌人)往外冲.
func RunFlee(delta: float) -> void:
	if bool(bird.IsPerched()):
		LiftOff()
		alt = FLEE_ALT
	left -= delta
	# 计算出来的背离威胁方向,为零时再用默认逃向.
	var _away: Vector2
	if threat == "rain":
		_away = w.BirdRainAway(bird.GroundPoint())
	else:
		_away = w.BirdThreatAway(bird.GroundPoint())
	if _away == Vector2.ZERO:
		_away = fleeDir
	# 向世界侧要一个远离威胁的目标点,距离约 10 格.
	var _target: Vector2 = w.BirdAwayTarget(bird.GroundPoint(), _away, 10.0)
	# 加速逃离档只在这一段惊飞里提速到 1.8 倍,航线算法,高度,回收都不动.
	var _speed := speed
	if ChaseMode() == "fleeFast":
		_speed *= CHASE_FAST_MUL
	bird.MoveTowardPoint(_target, _speed, delta)
	bird.HoldAltitude(alt, delta)
	bird.FaceToward(_target - bird.GroundPoint())
	if left <= 0.0:
		left = dur


# 附近没落点时的低飞等机会,也沿一小段轨迹走,不再每帧重摇目标点.
func Wander(delta: float) -> void:
	if FollowPath(delta):
		RebuildPath(BIRD_PATH.CRUISE_KINDS, LegLen() * 0.6)
	bird.HoldAltitude(alt, delta)


# 让鸟离地起飞,并恢复飞行层级的 z 序.
func LiftOff() -> void:
	bird.TakeOff()
	# 起飞的鸟重新回到压在所有立绘之上的那一层.
	bird.set("z_index", int(w.BirdFlyZ()))


# ------------------------------------------------------------------ 数值

# 从 [min,max] 范围里抽一个数,也接受单个数值或数组.
func Range(value: Variant, fallback: Vector2) -> float:
	if value is Array:
		# 确认传入的是数组后,按数组取值.
		var _arr: Array = value
		if _arr.size() >= 2:
			# 范围下限.
			var _lo := float(_arr[0])
			# 范围上限.
			var _hi := float(_arr[1])
			return randf_range(minf(_lo, _hi), maxf(_lo, _hi))
		if _arr.size() == 1:
			return float(_arr[0])
	if value is int or value is float:
		return float(value)
	return randf_range(fallback.x, fallback.y)


# 落点类型白名单,只认配置里那四种,写错的不认.
func LandKinds(value: Variant) -> Array:
	# 过滤后的合法落点类型列表.
	var _result: Array = []
	if value is Array:
		# 逐个检查传入的落点类型,只保留白名单里的项.
		for _raw in value:
			# 统一转成小写并去掉首尾空白,再做白名单匹配.
			var _kind := str(_raw).to_lower().strip_edges()
			if LAND_KINDS.has(_kind) and not _result.has(_kind):
				_result.append(_kind)
	if _result.is_empty():
		_result = LAND_KINDS.duplicate()
	return _result


# 最近的落点距离(格),0 表示附近没有落点.
func PerchNear(delta: float) -> float:
	perchCacheT -= delta
	if perchCacheT > 0.0:
		return perchCache
	perchCacheT = PERCH_REFRESH
	# 向世界侧查询脚下附近最近的落点距离(格).
	var _near := float(w.BirdPerchDist(bird.GroundPoint(), PERCH_SCAN))
	# 0 表示附近没有落点,所以真找到了也得留一点正值.
	perchCache = maxf(_near, 0.05) if _near > 0.0 else 0.0
	return perchCache


# ------------------------------------------------------------------ 收尾

# 每帧只做一件事,累寿命.
func TrackRelease(delta: float) -> void:
	if despawn:
		return
	lifetime += delta
	if lifetime >= MAX_LIFETIME:
		RequestRelease()
