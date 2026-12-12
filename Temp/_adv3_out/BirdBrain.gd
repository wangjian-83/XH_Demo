extends RefCounted

## 飞鸟执行器：一只鸟一个，每帧向 AI 服务要一次意图，再把动作字典翻译成飞行节点上的操作。
##
## 决策（什么时候巡飞 / 盘旋 / 降落 / 躲人 / 避雨）全在 Assets/Config/ai/bird_flight_bt.json 里，
## 这里只负责"怎么飞"和落地判定：不自己选状态，AI 不给结果就退回巡飞，让鸟照样活着。
##
## 动作里的 [min, max] 只在进入状态那一次抽值（每帧抽会让鸟抖），之后整段都用这份。
## 状态 id 由 AI 返回；state_time 从 id 变化那一刻重新计时。

## 整段轨迹的几何（九种曲线）都在这里，执行器只负责沿着点列走。
const BIRD_PATH := preload("res://Assets/Scripts/Adventure/BirdPath.gd")
## 通用寻路任务：起终点 -> 路径 -> 沿路取样。鸟只是它的第一个使用者。
const PATH_TASK := preload("res://Assets/Scripts/Adventure/PathTask.gd")

## 让 AI 读哪棵树（2026-11-17 定案：运行时只认行为树）。
const AI_TREE := "birdFlightBt"
## AI 没有结果（模块没装 / 树没读到）时的保底状态：照旧巡飞，别停在半空。
const FALLBACK_STATE := "cruise"
## 动作缺省值：行为树里没写这个属性时按这些范围抽。
const CRUISE_SEC := Vector2(8.0, 14.0)
## 速度是地图像素/秒。一格 176 像素宽，一个屏幕约 3840 像素。
## 原 320~520 用户实测偏快（11-01"像蝴蝶"），收一档到 260~400：横穿一屏约 10~15 秒。11-02 用户仍嫌快，再收一档到 150~230。
const CRUISE_SPEED := Vector2(150.0, 230.0)
const CRUISE_ALT := Vector2(120.0, 190.0)
## 盘旋的速度（世界像素/秒）。半径和圈数已经由轨迹自己定，这里只管飞多快。
const CIRCLE_SPEED := Vector2(90.0, 130.0)
const LAND_MAX_DIST := 12
const PERCH_SEC := Vector2(4.0, 12.0)
const TAKEOFF_ALT := Vector2(120.0, 190.0)
const FLEE_SEC := Vector2(3.0, 6.0)
const FLEE_SPEED := Vector2(420.0, 600.0)
## 调试开关：打开后每次状态切换、每次朝向翻转都打一行日志（只在变化的那一帧打，不刷屏）。
## 默认关。查"鸟左右闪"时打开，游戏里看输出窗口。
const DEBUG_STATE := false
## 一段滑行的世界长度（像素）：一格约 98 像素，所以是 9~18 格。
const LEG_LENGTH := Vector2(900.0, 1800.0)
## 出生时给这只鸟抽一个速度倍率：同一批鸟快慢略不同，不会像复制粘贴（11-02 用户要求）。
const SPEED_VARY := Vector2(0.88, 1.12)
## 沿轨迹走时“往前看”多远（世界像素）：看太近会贴着点列一抖一抖，看太远会切弯。
const PATH_LOOKAHEAD := 26.0
## 离轨迹终点这么近就算这一趟飞完了。
const PATH_ARRIVE := 16.0
## 轨迹被地图边界截断时重抽几次，取最长的那条。
const PATH_TRIES := 8
## 一段轨迹最少要有这么长（世界像素，约 12 个采样点）：太短的一段切线没法定，
## 一帧就能甩出三十度，看着就是"抖一下头"。
const MIN_PATH_LEN := 110.0
## 离地图边不到这么远（世界像素）就当作“贴边”：下一段改走平滑掉头，转回图内。
const EDGE_MARGIN := 600.0
## 降落时的进场速度 / 进场高度（动作里不带这两个属性）。进场速度随巡航一档收慢。
const LAND_SPEED := 150.0
const LAND_ALT := 120.0
## 起飞阶段一边爬一边往前压一点，不然像直升机原地上升。
const TAKEOFF_SPEED := 130.0
## 从停歇里被惊飞时先爬到这个高度，再听行为树的。
const FLEE_ALT := 150.0
## 悬在天上却被要求"栖息"时，按降落执行（找这么近的落点）。
const PERCH_LAND_DIST := 8
## 高度低于这个就算贴到落点了，可以切栖息。
const LAND_TOUCH_ALT := 6.0
## 落点扫描半径（格）：比行为树的 perch_near 阈值大一点，够它判断"附近能不能落"。
const PERCH_SCAN := 12
## 隔这么久才重算一次"最近的落点"（只喂 ctx）。
const PERCH_REFRESH := 0.5
## 追鸟档位（面板 bird.chase，鸟件读 JSON，执行器向它问一次）：
## flee=现状；flee_fast=惊飞那一段提速；repeat=完全不理角色；vanish=贴到跟前立刻收。
const CHASE_FAST_MUL := 1.8
## vanish 档的距离门槛（格）与行为树里 actor_near=12 同一条判据：
## 用户 11-03 点的"消失"就是"角色已经贴到会被惊飞的距离"，不是更远。
const CHASE_VANISH_CELLS := 12.0
## vanish 档问角色距离的节拍（秒）：和落点缓存同一档，不按帧问。
const CHASE_ASK := 0.5
## 四种合法落点类型。
const LAND_KINDS := ["tree", "rock", "mountain", "ground"]
## 已经贴到落点就算到了（地图像素）。
const LAND_ARRIVE_PX := 10.0
## 一只鸟一趟航线最长飞这么久（秒）：到点发一次收工请求。
## 大盘旋取到最大尺寸 + 3 圈时整条路线接近 100 秒，所以上限给到 120 秒。
## 收工请求是唯一判定时机（用户 11-03 口径）：那一刻问一次”出画面两格了没”，
## 出了就回池，还在画面里就以当前点为新起点重摇一条航线当场起飞。
const MAX_LIFETIME := 120.0

## 世界侧数据源：bird_layer 实例，setup 注入（去视图化，结构优化清单 10.2"逻辑类
## 不许拿视图"）。bird_* 数据 API 都在它身上；动态调用，脚本没有 class_name 不能静态写。
var w = null
## bird_fly_fx 节点。
var bird = null
## 这只鸟在 AI 那边叫什么：行为树的进度按 uid 存，一只鸟一份。
var uid := ""
## AI 当前给的状态 id、这个状态停了多久、正在执行的动作类型。
var state := ""
var stateTime := 0.0
var kind := FALLBACK_STATE
## 本次状态抽出来的参数。
var dur := CRUISE_SEC.x
var left := 0.0
var speed := 60.0
var alt := CRUISE_ALT.x
var target := Vector2.ZERO
## 整段轨迹、走到第几个点、航向，全在通用寻路任务身上（path_task.gd）。
var task = PATH_TASK.new()
## 这一段允许抽哪几种形状：由行为树动作里的 shape 决定，飞完重算时沿用。
var shapes: Array = []
## 手画路线（行为树里配了 routes 才有）：飞完按它重算，不是只生效一次。
## 空字典 = 没配，照旧用随机形状。
var preset: Dictionary = {}
## 兼容探针的只读读取口：旧的 _path / _path_idx / _leg_dir 现在都住在 _task 里。
var path: PackedVector2Array:
	get:
		return task.Points
var pathIdx: int:
	get:
		return task.Idx
var legDir: Vector2:
	get:
		return task.LegDir
## 出生时由世界侧指定的第一段：朝向屏幕中心、航程够进场。只走一趟。
var entryDir := Vector2.ZERO
var entryLen := 0.0
## 进场飞完、到屏幕中心后的第一次盘旋：飞完整整一条轨迹才交回 AI。
var entryCircle := false
## 这一趟航线飞了多久（秒）：到 MAX_LIFETIME 发一次收工请求；重摇航线时清零。
var lifetime := 0.0
## 进场段 A→mid（触发时取定）：空表示没有指定，走原来的随机轨迹。
var segA := Vector2.ZERO
var segB := Vector2.ZERO
## 盘旋结束后的出场点（另一侧视野外）；空表示盘旋完交回 AI。
var exitB := Vector2.ZERO
## 五段式环线的整条点列（A→P2→环→P4→B），出生时由世界侧生成、一次飞完。
var route := PackedVector2Array()
var routePending := false
var routeMode := false
var segKind := -1
var segBow := 0.0
var segActive := false
## Editor 可调：全局航速倍率（world_events.bird.speed，由鸟件 configure_flight 注入）。
static var SpeedScale := 1.0
## 全局只增的鸟身份序号：对象池会复用节点，_bird_seq 在新视图里又会从 0 开始，
## 只靠实例 id + seq 会在重载地图后撞上上一只鸟的 AI 状态。
static var uidSeq := 0
## 出生时抽的速度倍率：同一批鸟快慢略不同。
var speedScale := 1.0
var kinds: Array = LAND_KINDS.duplicate()
var maxDist := LAND_MAX_DIST
var spot: Dictionary = {}
var retry := 0.0
var threat := "threat"
## 没有明确威胁方向时（比如雨区圆心正好在脚下）用的逃向。
var fleeDir := Vector2(1.0, -0.35)
## 落点距离的缓存。
var perchCache := 0.0
var perchCacheT := 0.0
## vanish 档：下一次问角色距离还要等多久（秒）。
var chaseCheck := 0.0
## 调试用：上一次看到的朝向，用来只打变化的那一帧。
var dbgHeading := 1.0
var despawn := false
## 测试面板刷出来的鸟：豁免夜间规则（用户 11-02：测试鸟不受夜晚影响）。
var testBird := false


## world 是世界侧数据提供方（bird_layer，setup 参数注入，不再收整个视图），
## 负责地图/落点/雨区/层序；node 是飞行表现层。seq 只用来给每只鸟一个不同的 uid。
func Setup(world, node, seq: int) -> void:
	w = world
	bird = node
	uidSeq += 1
	if bird != null and is_instance_valid(bird):
		uid = "bird:%d:%d:%d" % [int(bird.get_instance_id()), seq, uidSeq]
	else:
		uid = "bird:%d:%d" % [seq, uidSeq]
	despawn = false
	task.Reset()
	shapes = BIRD_PATH.CRUISE_KINDS.duplicate()
	entryDir = Vector2.ZERO
	entryLen = 0.0
	exitB = Vector2.ZERO
	route = PackedVector2Array()
	routePending = false
	routeMode = false
	entryCircle = false
	lifetime = 0.0
	speedScale = randf_range(SPEED_VARY.x, SPEED_VARY.y)


## 测试面板刷的鸟：不参与入夜收工。产品路径不调用。
func SetTestBird(on: bool) -> void:
	testBird = on


func IsTestBird() -> bool:
	return testBird


## 出生时指定第一段进场的走向、航程与目标高度（世界坐标 y）。只作用于第一次 _rebuild_path。
func SetEntry(dir: Vector2, length: float) -> void:
	if dir.length() < 0.001:
		entryDir = Vector2.ZERO
		entryLen = 0.0
		return
	entryDir = dir.normalized()
	entryLen = maxf(length, 0.0)


## 进场段：A、mid 两个点（mid = 屏幕中心）在触发那一刻取定，形状是九种轨迹之一。
## 只作用于下一次 _rebuild_path；两端严格落在 A/mid 上，中途不会折返。
## exit_b 是盘旋结束后的出场点（另一侧视野外），盘旋完就飞过去出屏。
func SetSegment(a: Vector2, b: Vector2, kind: int, maxBow: float,
		exitB: Vector2 = Vector2.ZERO) -> void:
	segA = a
	segB = b
	segKind = kind
	segBow = maxf(maxBow, 0.0)
	self.exitB = exitB
	route = PackedVector2Array()
	routePending = false
	routeMode = false
	entryCircle = false


## 世界侧给一条已经算好的整段路线（A→P2→环→P4→B）：出生后一次飞完，不在中间停。
func SetRoute(points: PackedVector2Array) -> void:
	route = points
	routePending = points.size() >= 2
	routeMode = false
	segKind = -1


## 该不该被收回对象池（收工请求那一刻问出来的结论）。
func WantsRelease() -> bool:
	return despawn


## 收工请求：视野判定的唯一时机（用户 11-03 口径，不再每帧轮询）。
## 只在三个时刻被调一次——航线飞到 B、活到 MAX_LIFETIME、入夜边沿：
##   · 已经越过视野边界外两格：回池；
##   · 还在画面里：绝不当场消失，以当前点为新起点重摇一条航线，在此起飞。
func RequestRelease() -> void:
	if despawn:
		return
	var _ground: Vector2 = bird.GroundPoint()
	if bool(w.BirdOutOfView(_ground)):
		despawn = true
		return
	Relaunch(_ground)


## 以当前点为 A 重摇一条完整航线（B 仍取另一侧视野外两格），当场起飞。
## 摇不出航线（没装配视野、两侧都被图边夹死）就退回随机巡航段继续飞：
## 宁可多飞一会儿，也不在画面里消失。
func Relaunch(ground: Vector2) -> void:
	lifetime = 0.0
	entryCircle = false
	target = Vector2.ZERO
	segKind = -1
	exitB = Vector2.ZERO
	task.Clear()
	if bird != null and is_instance_valid(bird) and bool(bird.IsPerched()):
		LiftOff()
	var _plan: Dictionary = w.BirdRelaunchPlan(ground)
	var _route: PackedVector2Array = _plan.get("route", PackedVector2Array())
	if _route.size() >= 2:
		# A 用鸟当前真正站住的点：续飞路线的起点和画面上的位置严格重合。
		_route[0] = ground
		SetRoute(_route)
		return
	StartEntry()


func StateId() -> String:
	return state


## 面板上"角色追鸟时"那一档（鸟件读 world_events.bird.chase，执行器向它问）。
## 世界侧没给这个方法（旧地图/探针桩件）就按 flee = 现状行为。
func ChaseMode() -> String:
	if w == null or not w.has_method("ChaseMode"):
		return "flee"
	return str(w.ChaseMode())


## vanish 档：角色距离按 0.5 秒一次的节拍问（不是每帧），贴进 12 格就当场收掉。
## 门槛和行为树里 actor_near=12 是同一条，也就是"已经近到会被惊飞"那一步。
func CheckVanish(delta: float, ground: Vector2) -> void:
	if ChaseMode() != "vanish":
		return
	chaseCheck -= delta
	if chaseCheck > 0.0:
		return
	chaseCheck = CHASE_ASK
	if float(w.BirdActorDist(ground)) <= CHASE_VANISH_CELLS:
		despawn = true


## 每帧：算格子/高度 -> 组 ctx -> 问 AI -> 按动作推进一帧。
func Tick(delta: float) -> void:
	if bird == null or not is_instance_valid(bird):
		despawn = true
		return
	stateTime += delta
	var _ground: Vector2 = bird.GroundPoint()
	# 每帧只累寿命；视野一次都不问，到点才发收工请求（下面三个 request_release）。
	TrackRelease(delta)
	if despawn:
		return
	# 面板"角色追鸟时=消失"那一档：贴到跟前当场收掉。这是 11-03 定的
	# "画面里不许突然消失"的唯一例外，另外三档走不到这里。
	CheckVanish(delta, _ground)
	if despawn:
		return
	# 出生时世界侧给了整条五段式环线：先把它装进寻路任务，一次飞完。
	if routePending:
		StartEntry()
		RunCruise(delta)
		return
	# 进场这一趟（触发那一刻定死的 A→P2）飞完之前绝不问 AI。
	# 问了会怎样：行为树一接管就把这一段丢了（实测 kind=flee seg=5），鸟掉头飞出画面，
	# 玩家看到的就是"点了按钮没鸟"。用户 11-02 的口径是"生成鸟，按路径巡航"。
	if segKind >= 0:
		StartEntry()
		RunCruise(delta)
		return
	# 进场飞完：五段式环线整条已经飞到 B，此刻发一次收工请求；旧三段式才起中心盘旋。
	if state == "entry":
		if PathBusy():
			Execute(delta)
			return
		if routeMode:
			RequestRelease()
			return
		StartEntryCircle()
		if entryCircle:
			RunEntryCircle(delta)
		return
	if state == "entryCircle":
		RunEntryCircle(delta)
		return
	# 中心盘旋完的出场段：飞向另一侧 B；到 B 同样只发一次收工请求。
	if state == "entryExit":
		if PathBusy():
			Execute(delta)
			return
		RequestRelease()
		return
	if DEBUG_STATE:
		DebugWatch()
	# 整段轨迹没飞完就不问 AI、不换目标：一段轨迹要飞到底。
	# 这不是“永远不问”——飞完的那一刻照旧回到行为树，由它决定下一段。
	if PathBusy():
		Execute(delta)
		return
	# repeat 档：把角色距离报成一个不可能"近"的数，行为树里 actor_near 永远不成立，
	# 鸟就完全不理角色把这一段飞完；敌人和雨照旧能把它惊走。
	var _actorDist := float(w.BirdActorDist(_ground))
	if ChaseMode() == "repeat":
		_actorDist = 999999.0
	var _ctx := {
		"round": 0,
		"actorDist": _actorDist,
		"enemyDist": float(w.BirdEnemyDist(_ground)),
		"InRain": bool(w.BirdInRain(_ground)),
		"PerchNear": PerchNear(delta),
		"mode": "perched" if bool(bird.IsPerched()) else "airborne",
		"stateTime": stateTime,
		# 当前对外状态名（只读镜像）：纯守卫树用它区分"我在哪个阶段 + 这个阶段持续多久"。
		"selfState": state,
		"enemies": [],
		"allies": [],
		"data": null,
	}
	var _reply := Ask(_ctx)
	var _nextState := str(_reply.get("state", "")).strip_edges()
	var _action: Dictionary = {}
	var _rawAction: Variant = _reply.get("action", null)
	if _rawAction is Dictionary:
		_action = _rawAction
	if _nextState.is_empty():
		# AI 没给结果（模块没装 / 树没读到）：按 contract 的兜底语义当"巡飞"，鸟照样飞。
		_nextState = FALLBACK_STATE
		if _action.is_empty():
			_action = {"action": FALLBACK_STATE}
	if _nextState != state:
		Enter(_nextState, _action)
	Execute(delta)


# ------------------------------------------------------------------ AI

## 进场段的执行档：五段式路线整条已经在世界侧算好，这里只补速度与高度；
## 没有路线时才退回旧的 A→mid 三段式。
## 状态写成 entry 而不是 cruise，探针才能区分"按指定轨迹飞进来"和"AI 自己选的巡飞"。
func StartEntry() -> void:
	state = "entry"
	stateTime = 0.0
	kind = "cruise"
	speed = DrawSpeed(null, CRUISE_SPEED)
	alt = Range(CRUISE_ALT, CRUISE_ALT)
	left = 1.0e9
	spot = {}
	if routePending and route.size() >= 2:
		routePending = false
		routeMode = true
		var _dir := (route[1] - route[0]).normalized()
		task.SetPoints(route, _dir, PATH_TASK.SOURCE_RUNTIME, -1)
		route = PackedVector2Array()
		return
	routeMode = false
	RebuildPath(BIRD_PATH.CRUISE_KINDS, LegLen())


## 进场结束、鸟站在屏幕中心：立刻开始第一次盘旋。
## 这里不再看 state_time——用户 11-03 的口径是"到达中心就盘旋"，不是等 10 秒。
func StartEntryCircle() -> void:
	state = "entryCircle"
	stateTime = 0.0
	kind = "circle"
	speed = DrawSpeed(null, CIRCLE_SPEED)
	alt = Range(CRUISE_ALT, CRUISE_ALT)
	shapes = BIRD_PATH.CIRCLE_KINDS.duplicate()
	entryCircle = true
	RebuildPath(shapes, LegLen())
	if task.Size() < 2:
		FinishEntryCircle()


## 中心这一圈飞完：飞向另一侧 B 出屏（用户 11-03 的"两点之间"进场-盘旋-出场），
## 出屏两格立刻回池。没有出场点时退回 AI，别让鸟僵住。
func FinishEntryCircle() -> void:
	entryCircle = false
	stateTime = 0.0
	if exitB != Vector2.ZERO:
		state = "entryExit"
		_kind = "cruise"
		speed = DrawSpeed(null, CRUISE_SPEED)
		alt = Range(CRUISE_ALT, CRUISE_ALT)
		var _kind: int = BIRD_PATH.CRUISE_KINDS[randi() % BIRD_PATH.CRUISE_KINDS.size()]
		if task.BuildBetween(_kind, bird.GroundPoint(), exitB, segBow):
			return
	# 没有出场点/出场段建不出来：退回 AI。
	state = ""
	_kind = "cruise"
	task.Clear()


## 中心盘旋的执行档：和普通 circle 一样沿整条轨迹飞，区别只在飞完不续圈、直接交回 AI。
func RunEntryCircle(delta: float) -> void:
	if bool(bird.IsPerched()):
		LiftOff()
	if FollowPath(delta):
		FinishEntryCircle()
		return
	bird.HoldAltitude(alt, delta)

func Actor() -> Dictionary:
	# 行为树的进度按 uid 存；树名放在 ai 字段里，和战斗那边同一套约定。
	return {
		"uid": uid,
		"name": "bird",
		"side": "",
		"ai": AI_TREE,
		"hp": 1.0,
		"MaxHp": 1.0,
	}


## 只在朝向变了的那一帧打一行：时刻、状态、航线、脚点。够判断闪是状态引起的还是姿势引起的。
func DebugWatch() -> void:
	var _h: float = bird.heading()
	if absf(_h - dbgHeading) < 0.01:
		return
	print("[bird %s] t=%.2f  heading %.0f -> %.0f  state=%s kind=%s target=%s ground=%s" % [
		uid, stateTime, dbgHeading, _h, state, kind,
		str(target.round()), str(bird.GroundPoint().round())])
	dbgHeading = _h


func Ask(ctx: Dictionary) -> Dictionary:
	var _service = AIMgr.Instance
	if not AIMgr.IsLive() or not is_instance_valid(_service):
		return {}
	var _reply = _service.ChooseIntent(Actor(), ctx)
	if _reply is Dictionary:
		return _reply
	return {}


# ------------------------------------------------------------------ 状态切换

func Enter(state: String, action: Dictionary) -> void:
	self.state = state if not state.is_empty() else FALLBACK_STATE
	stateTime = 0.0
	if DEBUG_STATE:
		print("[bird %s] state -> %s  action=%s" % [
			uid, self.state, str(action.get("action", ""))])
	kind = str(action.get("action", FALLBACK_STATE)).to_lower().strip_edges()
	if kind.is_empty():
		kind = FALLBACK_STATE
	left = 0.0
	retry = 0.0
	spot = {}
	# 换状态就丢掉上一条轨迹（航向留着）；巡飞/盘旋/寻路这几支会立刻算一条新的。
	task.Clear()
	preset = {}
	match kind:
		"path":
			# 通用寻路任务节点：起终点、形状、手画点列、平滑全在这份动作里。
			RunPathSpec(action)
		"circle":
			speed = DrawSpeed(action.get("speed"), CIRCLE_SPEED)
			alt = Range(action.get("alt"), CRUISE_ALT)
			shapes = BIRD_PATH.CIRCLE_KINDS.duplicate()
			# 盘旋也是一条整段轨迹（图 2 的椭圆盘绕 / 收拢螺旋），一次算完；
			# 不再每帧追环上的动点——那正是“绕圈一顿一顿、频繁切目标”的来源。
			RebuildPath(shapes, LegLen())
		"land":
			kinds = LandKinds(action.get("kinds"))
			maxDist = int(roundf(Range(action.get("maxDist"),
				Vector2(LAND_MAX_DIST, LAND_MAX_DIST))))
			maxDist = clampi(maxDist, 1, PERCH_SCAN)
			speed = LAND_SPEED
			alt = LAND_ALT
		"perch":
			dur = Range(action.get("duration"), PERCH_SEC)
			left = dur
			if not bool(bird.IsPerched()):
				# 还悬在天上就被要求栖息：按"降到最近的落点"执行，别原地悬停。
				kind = "land"
				kinds = LAND_KINDS.duplicate()
				maxDist = PERCH_LAND_DIST
				speed = LAND_SPEED
				alt = LAND_ALT
		"takeoff":
			alt = Range(action.get("alt"), TAKEOFF_ALT)
			speed = TAKEOFF_SPEED
			RebuildPath([BIRD_PATH.KIND_HOP], Range(Vector2(260.0, 420.0),
				Vector2(260.0, 420.0)))
			if bool(bird.IsPerched()):
				LiftOff()
		"flee":
			speed = DrawSpeed(action.get("speed"), FLEE_SPEED)
			dur = Range(action.get("duration"), FLEE_SEC)
			left = dur
			threat = str(action.get("from", "threat")).to_lower().strip_edges()
			var _angle := randf() * TAU
			fleeDir = Vector2(cos(_angle), sin(_angle))
			if bool(bird.IsPerched()):
				LiftOff()
				alt = FLEE_ALT
		_:
			# cruise（以及任何不认识的动作都按巡飞处理，别让鸟僵住）
			kind = "cruise"
			speed = DrawSpeed(action.get("speed"), CRUISE_SPEED)
			alt = Range(action.get("alt"), CRUISE_ALT)
			dur = Range(action.get("duration"), CRUISE_SEC)
			left = dur
			shapes = BIRD_PATH.CRUISE_KINDS.duplicate()
			RebuildPath(shapes, LegLen())


## 通用寻路任务的动作：从动作字典里取"起点 / 终点 / 形状 / 手画点列 / 平滑 / 航速"。
## 手画点列优先：只要给了 points，就是一条钉死在世界坐标里的固定路线。
func RunPathSpec(action: Dictionary) -> void:
	var _spec: Dictionary = PATH_TASK.ParseSpec(action)
	speed = DrawSpeed(action.get("speed"), CRUISE_SPEED)
	alt = Range(action.get("alt"), CRUISE_ALT)
	dur = Range(action.get("duration"), CRUISE_SEC)
	left = dur
	shapes = (_spec["shape"] as Array).duplicate()
	_kind = "circle" if OnlyCircle(shapes) else "cruise"
	if str(_spec["source"]) == PATH_TASK.SOURCE_PRESET:
		# 手画路线：格坐标 + 每段弯曲。anchor = view 时原点取"当前视野中心"，
		# 所以镜头怎么移，这条路线都还在屏幕上的同一位置。
		# 没 anchor 的是旧格式（直接给世界像素点列），照旧按像素处理。
		if _spec.has("anchor"):
			preset = _spec.duplicate(true)
			if RebuildFromPreset():
				return
			preset = {}
		elif task.BuildPreset(_spec["points"], float(_spec["smooth"])):
			return
		# 手画路线被地图边裁没了也不能让鸟僵住：退回滑行段。
		shapes = BIRD_PATH.CRUISE_KINDS.duplicate()
		_kind = "cruise"
	var _ground: Vector2 = bird.GroundPoint()
	var _to: Variant = _spec["to"]
	if _to is Array and (_to as Array).size() >= 2:
		var _pair: Array = _to
		var _target := Vector2(float(_pair[0]), float(_pair[1]))
		var _kind: int = shapes[randi() % shapes.size()]
		if task.BuildBetween(_kind, _ground, _target, float(_spec["maxBow"])):
			return
	var _head := legDir
	if _head == Vector2.ZERO:
		_head = Vector2(bird.heading(), 0.0)
	var _span: Vector2 = _spec["length"]
	if not task.BuildLeg(shapes, _ground, _head, randf_range(_span.x, _span.y),
			w.BirdMapBounds(), 0.0, PATH_TRIES, MIN_PATH_LEN, TrimToMap):
		# 整只鸟在图外（理论上不该发生）：给了点列或点目标的都已经在上面算过了，
		# 走到这里说明连随机段都截不出来，只能收掉，别每帧重算。
		despawn = true


## 这条形状表是不是只含盘旋类：决定飞完之后按"盘旋"还是"滑行"接着算下一段。
func OnlyCircle(shapes: Array) -> bool:
	if shapes.is_empty():
		return false
	for _kind in shapes:
		if not BIRD_PATH.CIRCLE_KINDS.has(_kind):
			return false
	return true


# ------------------------------------------------------------------ 执行

func Execute(delta: float) -> void:
	match kind:
		"circle":
			RunCircle(delta)
		"land":
			RunLand(delta)
		"perch":
			RunPerch(delta)
		"takeoff":
			RunTakeoff(delta)
		"flee":
			RunFlee(delta)
		_:
			RunCruise(delta)


## 巡飞：沿出生/换段时算好的整条轨迹飞。飞完不删不藏，直接以当前坐标为起点算下一段
## （用户 11-02：到点之后玩家可能已经跟着走到别处，鸟不能凭空消失，要接着飞）。
func RunCruise(delta: float) -> void:
	if bool(bird.IsPerched()):
		LiftOff()
	if FollowPath(delta):
		# 进场段到屏幕中心、出场段到 B 都停：不要在这里续随机段，交给 tick 的对应分支。
		if state == "entry" or state == "entryExit":
			return
		# 配了手画路线就一直按它飞；没有才重抽随机段。
		if not RebuildFromPreset():
			RebuildPath(shapes if not shapes.is_empty() else BIRD_PATH.CRUISE_KINDS,
				LegLen())
	bird.HoldAltitude(alt, delta)


## 盘旋：整圈轨迹同样一次算完（图 2 的椭圆 / 收拢螺旋），飞完再从当前位置接着算。
func RunCircle(delta: float) -> void:
	if bool(bird.IsPerched()):
		LiftOff()
	if FollowPath(delta):
		RebuildPath(shapes if not shapes.is_empty() else BIRD_PATH.CIRCLE_KINDS, LegLen())
	bird.HoldAltitude(alt, delta)


## 沿轨迹走一帧；返回 true 表示这一趟飞完了。
## 往前看一小段、取胡萝卜点在通用寻路任务里；这里只管把鸟挪过去 + 压高度 +
## 按实际位移向量定朝向（不用单位切向，见下面 face_toward 的注释）。
func FollowPath(delta: float) -> bool:
	var _ground: Vector2 = bird.GroundPoint()
	var _step: Dictionary = task.Step(_ground, PATH_LOOKAHEAD, PATH_ARRIVE)
	if bool(_step["done"]):
		return true
	# face_toward 要的是"这一步的实际位移向量"。step["dir"] 是单位切向（长度 1），
	# 会被 face_toward 的 FACE_MIN_LEG=8 当成"太短的一步"直接忽略——这正是
	# 盘旋时朝向一直不变的原因。传胡萝卜点减脚点，方向和实际飞行一致，长度也够。
	var _toTarget: Vector2 = _step["target"] - _ground
	if _toTarget.length() > 0.001:
		bird.FaceToward(_toTarget)
	bird.MoveTowardPoint(_step["target"], speed * speedScale * maxf(SpeedScale, 0.05), delta)
	return false


## 这一趟轨迹还剩没飞完。
func PathBusy() -> bool:
	return task.Busy(bird.GroundPoint(), PATH_ARRIVE)


## 按手画路线重算：原点永远取"当前视野中心"，所以镜头动了路线也还在屏幕同一位置。
## 返回 false 表示没有路线 / 路线被地图边裁得没法飞（调用方退回随机段）。
func RebuildFromPreset() -> bool:
	if preset.is_empty():
		return false
	var _origin := Vector2.ZERO
	if str(preset.get("anchor", "view")) == "view" and w.has_method("BirdViewCenter"):
		_origin = w.BirdViewCenter()
	var _pts := PATH_TASK.RoutePoints(preset["points"], preset.get("bends", []) as Array,
		float(preset.get("smooth", 0.0)), _origin)
	var _trimmed := TrimToMap(_pts)
	if _trimmed.size() < 2:
		# 这条路线在这个位置画不出图内的线：别再每段都试，退回随机。
		preset = {}
		return false
	var _dir := (_trimmed[_trimmed.size() - 1] - _trimmed[_trimmed.size() - 2]).normalized()
	task.SetPoints(_trimmed, _dir, PATH_TASK.SOURCE_PRESET, -1)
	return true


## 从鸟此刻的位置和航向一次算完整条轨迹。
## 起点钉在当前位置、起始方向钉在当前航向——任何两次计算之间都接得上，
## 所以“飞到一半忽然折返”在结构上就不存在（用户 11-02 的两条硬要求）。
func RebuildPath(kinds: Array, length: float) -> void:
	var _ground: Vector2 = bird.GroundPoint()
	# 进场段：A、屏幕中心在触发时就已经定死，这里只按形状把 A→中心连成曲线。
	# 不走随机长度/随机朝向——那两个正是"鸟在视野外兜圈"的根源。
	if segKind >= 0 and segA != segB:
		# 形状在 A→中心的弦上加有界包络，算完再按地图裁。裁剩不到两个点就作废。
		if task.BuildBetween(segKind, segA, segB, segBow):
			var _segPts := TrimToMap(task.Points)
			if _segPts.size() >= 2:
				task.SetPoints(_segPts, task.LegDir, PATH_TASK.SOURCE_RUNTIME, segKind)
				segKind = -1
				# 进场方向在这条 A→中心段里已经用完：绝不许留到后面的重建里
				# （残留会让下一段变成朝出生点方向的 PLUMB，整只鸟掉头）。
				entryDir = Vector2.ZERO
				entryLen = 0.0
				return
		# A/中心被地图边界裁掉了大半（出生点在图的菱形边外）：退回随机轨迹，
		# 由收工请求（飞到头/寿命到点）兜底回收。
		segKind = -1
	var _head := legDir
	if _head == Vector2.ZERO:
		_head = Vector2(bird.heading(), 0.0)
	var _want := length
	# 这里只剩非进场的随机段；进场段已经在上面 return 了。
	var _use := kinds
	var _bounds: Rect2 = w.BirdMapBounds()
	var _side := 0.0
	if _bounds.size.x > 0.0 and _bounds.size.y > 0.0:
		var _inner := _bounds.grow(-EDGE_MARGIN)
		if not _inner.has_point(_ground):
			# 贴边：沿当前航向走一条大半径的 180° 弧转回图内。曲线本身是连续的，
			# 所以这不是“急折返”，只是慢慢地掉了个头。
			_use = [BIRD_PATH.KIND_TURN_BACK]
			var _toCenter := _bounds.get_center() - _ground
			_side = signf(_head.cross(_toCenter))
			if is_zero_approx(_side):
				_side = 1.0
	var _ok := task.BuildLeg(_use, _ground, _head, _want, _bounds, _side, PATH_TRIES,
		MIN_PATH_LEN, TrimToMap)
	if _ok:
		return
	# 兜底：鸟已经在图外（理论上不该发生）也别每帧重算，给它一条短轨迹。
	if not task.BuildLeg(_use, _ground, _head, 400.0):
		despawn = true


## 轨迹不许飞出地图：按格子判，第一个落在图外的点就截断。
func TrimToMap(pts: PackedVector2Array) -> PackedVector2Array:
	var _out := PackedVector2Array()
	for _pt in pts:
		if int(w.BirdCell(_pt).x) < 0:
			break
		_out.append(_pt)
	return _out


## 这一段的航程：一格约 98 像素，所以 900~1800 就是 9~18 格。
func LegLen() -> float:
	return Range(LEG_LENGTH, LEG_LENGTH)


## 动作里抽一个速度，再乘这只鸟自己的倍率（同批鸟快慢略不同）。
func DrawSpeed(value: Variant, fallback: Vector2) -> float:
	return Range(value, fallback) * speedScale * maxf(SpeedScale, 0.05)


## 降落：朝落点飞过去，最后一段同时把高度压到 0，贴到落点就切栖息并排层序。
func RunLand(delta: float) -> void:
	if bool(bird.IsPerched()):
		return
	retry -= delta
	if spot.is_empty() and retry <= 0.0:
		retry = 1.5
		spot = w.BirdLandingNear(bird.GroundPoint(), kinds, maxDist)
		if not spot.is_empty():
			target = spot["pos"]
			bird.FaceToward(target - bird.GroundPoint())
	if spot.is_empty():
		# 附近没有能落的地方：先在这一带低飞等机会，不自己换状态。
		Wander(delta)
		return
	var _spotPos: Vector2 = spot["pos"]
	var _dist: float = bird.MoveTowardPoint(_spotPos, LAND_SPEED, delta)
	# 进场下滑线：还远就保持进场高度，越近越低，到点正好贴地。
	var _want := minf(LAND_ALT, maxf(_dist * 1.6, 0.0))
	bird.HoldAltitude(_want, delta)
	if _dist <= LAND_ARRIVE_PX and float(bird.altitude()) <= LAND_TOUCH_ALT:
		bird.PerchAt(_spotPos)
		# 停下的鸟要能被树挡住：按脚点 Y 排进 prop 那套层序，不能再用天上的 z。
		bird.set("z_index", int(w.BirdZForY(_spotPos.y)))
		spot = {}


## 栖息：蹲够时长就把 mode 交回 airborne（行为树会看到 airborne 转去 takeoff）。
func RunPerch(delta: float) -> void:
	if not bool(bird.IsPerched()):
		kind = "land"
		kinds = LAND_KINDS.duplicate()
		maxDist = PERCH_LAND_DIST
		left = 0.0
		retry = 0.0
		spot = {}
		RunLand(delta)
		return
	left -= delta
	if left <= 0.0:
		LiftOff()
		left = 1.0e9


## 起飞：一边爬回巡航高度，一边沿一小段弧线压出去，等 AI 转回巡飞。
func RunTakeoff(delta: float) -> void:
	if bool(bird.IsPerched()):
		LiftOff()
	bird.HoldAltitude(alt, delta)
	if FollowPath(delta):
		RebuildPath([BIRD_PATH.KIND_HOP], Range(Vector2(260.0, 420.0),
			Vector2(260.0, 420.0)))


## 逃：背对威胁（人或最近敌人）往外冲；from = "rain" 时背对雨区圆心。
func RunFlee(delta: float) -> void:
	if bool(bird.IsPerched()):
		LiftOff()
		alt = FLEE_ALT
	left -= delta
	var _away: Vector2
	if threat == "rain":
		_away = w.BirdRainAway(bird.GroundPoint())
	else:
		_away = w.BirdThreatAway(bird.GroundPoint())
	if _away == Vector2.ZERO:
		_away = fleeDir
	var _target: Vector2 = w.BirdAwayTarget(bird.GroundPoint(), _away, 10.0)
	# 加速逃离档：只在这段惊飞里提速（1.8 倍），航线算法、高度、回收都不动。
	var _speed := _speed
	if ChaseMode() == "fleeFast":
		_speed *= CHASE_FAST_MUL
	bird.MoveTowardPoint(_target, _speed, delta)
	bird.HoldAltitude(alt, delta)
	bird.FaceToward(_target - bird.GroundPoint())
	if left <= 0.0:
		left = dur


## 附近没落点时的低飞等机会：也沿一小段轨迹走，不再每帧重摇目标点。
func Wander(delta: float) -> void:
	if FollowPath(delta):
		RebuildPath(BIRD_PATH.CRUISE_KINDS, LegLen() * 0.6)
	bird.HoldAltitude(alt, delta)


func LiftOff() -> void:
	bird.TakeOff()
	# 起飞的鸟重新回到"压在所有立绘之上"的那一层。
	bird.set("z_index", int(w.BirdFlyZ()))


# ------------------------------------------------------------------ 数值

## [min,max] 抽一次；纯数字原样用；没给就按缺省范围抽。
func Range(value: Variant, fallback: Vector2) -> float:
	if value is Array:
		var _arr: Array = value
		if _arr.size() >= 2:
			var _lo := float(_arr[0])
			var _hi := float(_arr[1])
			return randf_range(minf(_lo, _hi), maxf(_lo, _hi))
		if _arr.size() == 1:
			return float(_arr[0])
	if value is int or value is float:
		return float(value)
	return randf_range(fallback.x, fallback.y)


## 落点类型白名单：只认 contract 里那四种，写错的不认。
func LandKinds(value: Variant) -> Array:
	var _result: Array = []
	if value is Array:
		for _raw in value:
			var _kind := str(_raw).to_lower().strip_edges()
			if LAND_KINDS.has(_kind) and not _result.has(_kind):
				_result.append(_kind)
	if _result.is_empty():
		_result = LAND_KINDS.duplicate()
	return _result


## 最近的落点距离（格，0 = 附近没有）。走一段缓存：这个值只喂 ctx，没必要每帧扫。
func PerchNear(delta: float) -> float:
	perchCacheT -= delta
	if perchCacheT > 0.0:
		return perchCache
	perchCacheT = PERCH_REFRESH
	var _near := float(w.BirdPerchDist(bird.GroundPoint(), PERCH_SCAN))
	# 0 在 contract 里表示"附近没有落点"，所以真找到了也得留一点正值。
	perchCache = maxf(_near, 0.05) if _near > 0.0 else 0.0
	return perchCache


# ------------------------------------------------------------------ 收尾

## 每帧只做一件事：累寿命。到 MAX_LIFETIME 那一刻发一次收工请求。
## 回不回池由 request_release 当场问一次视野决定；这里不再每帧构造视野矩形，
## 也不留"进过视野/离开多久"这两份每帧状态（用户 11-03：降计算频率，收工时才判）。
func TrackRelease(delta: float) -> void:
	if despawn:
		return
	lifetime += delta
	if lifetime >= MAX_LIFETIME:
		RequestRelease()
