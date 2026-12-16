extends RefCounted

# 怪物世界执行器,一只怪一个，每帧向 AI 服务要一次意图，把动作字典翻译成走格移动 .

@warning_ignore("shadowed_global_identifier")
# 常量: 世界逻辑 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

# 没有动作 / 动作不认识时按待机处理 .
const FALLBACK_KIND := "wait"
# 八方邻格,追踪的落脚点,贴上的判定都用这一圈 .
const AROUND := [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]
# 正交邻格（共享一条边）,交战贴边与它的落脚点用这一圈 .
const EDGE := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
# 英雄格未知时的距离,当"无限远"，视野条件自然落空，怪不追 .
const HERO_UNKNOWN_DIST := 9999.0
# 动作缺省值,行为树没写对应属性时按这些来 .
const WANDER_RADIUS_DEFAULT := 3.0
# 常量: wanderpausedefault .
const WANDER_PAUSE_DEFAULT := WALK_LOGIC.WANDER_PAUSE_DEFAULT
# 常量: wander速度default .
const WANDER_SPEED_DEFAULT := 90.0
# 常量: chase速度default .
const CHASE_SPEED_DEFAULT := 130.0
# 常量: chaserepathdefault .
const CHASE_REPATH_DEFAULT := 0.5
# 追到离英雄这么近（格，欧氏）就收脚，交给行为树切"交战" .
const CHASE_STOP_DEFAULT := 1.6
# 出圈回传时在追逐起点周围找空格的搜索半径（切比雪夫环） .
const RECALL_SEARCH_RADIUS := 8
# 常量: home速度default .
const HOME_SPEED_DEFAULT := 110.0
# goto 缺省,到达半径（格，欧氏）与速度 .
const GOTO_ARRIVE_DEFAULT := 1.0
# 常量: goto速度default .
const GOTO_SPEED_DEFAULT := 110.0
# flee 缺省,速度 .
const FLEE_SPEED_DEFAULT := 140.0
# 常量: fleeradiusmin .
const FLEE_RADIUS_MIN := 8.0
# 常量: fleeradius最大 .
const FLEE_RADIUS_MAX := 12.0
# 常量: fleeattempts .
const FLEE_ATTEMPTS := 24
# follow 缺省,贴身距离（格，欧氏）,重算节拍,速度 .
const FOLLOW_STOP_DEFAULT := 2.0
# 常量: followrepathdefault .
const FOLLOW_REPATH_DEFAULT := 0.5
# 常量: follow速度default .
const FOLLOW_SPEED_DEFAULT := 130.0
# 生活动作缺省,巡逻点间停留,驻点警戒半径,定时动作时长,交谈距离 .
const PATROL_WAIT_DEFAULT := Vector2(1.0, 3.0)
# 常量: guardalertdefault .
const GUARD_ALERT_DEFAULT := 6.0
# 生活动作缺省时长,单源取 AIModelDefine.LIFE_DURATIONS，这里只起别名，数值不许重复写 .
const SIT_DURATION_DEFAULT := AIModelDefine.LIFE_DURATIONS["sit"]
# 常量: sleepdurationdefault .
const SLEEP_DURATION_DEFAULT := AIModelDefine.LIFE_DURATIONS["sleep"]
# 常量: workdurationdefault .
const WORK_DURATION_DEFAULT := AIModelDefine.LIFE_DURATIONS["work"]
# 常量: eatdurationdefault .
const EAT_DURATION_DEFAULT := AIModelDefine.LIFE_DURATIONS["eat"]
# 常量: 物件durationdefault .
const OBJECT_DURATION_DEFAULT := AIModelDefine.LIFE_DURATIONS["useObject"]
# 常量: talkdistdefault .
const TALK_DIST_DEFAULT := 2.0
# goto 没给目标格时 ctx.pointDist 的兜底,当成"无限远"，pointNear 自然落空 .
const POINT_UNKNOWN_DIST := 9999.0
# 世界侧没接时钟时的安全缺省,正午,白天（hour_gt/hour_lt/isDay 都落进白天分支） .
const DEFAULT_HOUR := 12.0
# 挑不到目标 / 路被占时的重试间隔（秒） .
const RETRY_SECONDS := WALK_LOGIC.RETRY_SECONDS
# "贴上"按曼哈顿 1 格算（共享一条边才算，斜角不算） .
const ENGAGE_RADIUS := 1
# 视野半径缺省（格，欧氏）；世界侧会灌 aiSettings 的 perceiveRadiusCells .
const SIGHT_RADIUS_DEFAULT := 8.0
# 离开视野的滞回格数，避免边界抖动反复唤醒/休眠 .
const SIGHT_EXIT_MARGIN := 1.0

# AI LOD 缺省（aiSettings.json 缺文件/缺字段时的同值代码默认 .
const LOD_ENABLED_DEFAULT := true
# 常量: lodnearintervaldefault .
const LOD_NEAR_INTERVAL_DEFAULT := 0.0
# 常量: lodfarintervaldefault .
const LOD_FAR_INTERVAL_DEFAULT := 1.0
# 情绪调制缺省（aiSettings.json modulation 段同值默认 .
const MOD_ANGER_SPEED_DEFAULT := 0.5
# 常量: modfear速度default .
const MOD_FEAR_SPEED_DEFAULT := -0.2
# 常量: modangerradiusdefault .
const MOD_ANGER_RADIUS_DEFAULT := 1.0
# 调制后走速乘数下限,惧怕减成叠满也不许倒着走/卡死 .
const EMOTION_SPEED_FLOOR := 0.3

# 世界门面（monster_world.gd） .
var world = null
# 测试注入,不给就用 AIMgr.Instance .
var service = null
# 仓库里这件怪的数据（本执行器只读 id/enemy_id/name，位置以 _cell 为准） .
var obj: Dictionary = {}
# AI 树 id（物件 world_ai 字段 .
var ai := ""
# 行为树进度按 uid 存,和鸟同一套约定（"monster:<世界>:<物件 id>"） .
const WALK_LOGIC := preload("res://Assets/Scripts/Adventure/WalkLogic.gd")

# uid .
var uid := ""
# rng .
var rng := RandomNumberGenerator.new()

# 格 .
var cell := Vector2i(-1, -1)
# 出生格,闲逛的圆心 .
var home := Vector2i(-1, -1)
# 本次追逐开始前的位置,出圈回收的回传目标，和出生格分开记 .
var chaseOrigin := Vector2i(-1, -1)
# 当前这条路径是按哪个目标格算出来的（追人途中目标换格就作废剩余路径） .
var chaseTarget := Vector2i(-1, -1)
# state .
var state := ""
# statetime .
var stateTime := 0.0
# 思考相位累计,移动每帧跑，思考被分帧调度时把没轮的帧的时间攒着，, 下一次轮到 tick_think 时一次性交给 LOD 询问节拍（不丢时间,不等同跳拍） .
var thinkDelta := 0.0
# kind .
var kind := ""
# action .
var action: Dictionary = {}
# 闲逛的站桩/pause 计时 .
var idle := 0.0
# 追踪/回家的重算节拍 .
var repath := 0.0
# 当前这条路线,path[0] == _cell，_path_i 是脚下那格的下标 .
var path: Array = []
# 路径i .
var pathI := 0
# 正在迈的那一步,目标格,已走秒数,整步时长 .
var stepTo := Vector2i(-1, -1)
# 步进t .
var stepT := 0.0
# 步进dur .
var stepDur := 0.0
# goto 的目标格,进状态时按 props 定死，换状态/换动作清空 .
var gotoTarget := Vector2i(-1, -1)
# 生活动作的运行时,巡逻点列/下标,驻点/转向点,定时动作剩余 .
var patrolPoints: Array = []
# patroli .
var patrolI := 0
# act点 .
var actPoint := Vector2i(-1, -1)
# actleft .
var actLeft := 0.0
# workdone .
var workDone := false
# work棋子 .
var workToken: Control = null
# work精灵 .
var workSprite: TextureRect = null
# workmark .
var workMark: Label = null
# work基础rotation .
var workBaseRotation := 0.0
# work基础position .
var workBasePosition := Vector2.ZERO
# 本次状态摇一次的随机值（randomSelector / randomChance 共用 .
var stateRoll := 0.0
# 当前是否把英雄纳入了自己的视野（只用于进出事件，不参与 AI 决策） .
var watchingHero := false
# 视野半径缓存：按 AI 图只算一次 .
var sightRadiusCached := -1.0
# 朝向 .
var facing := 0

# LOD/情绪调制参数（aiSettings.json）,世界侧加载后经 ApplySettings 灌入 .
var lod: Dictionary = {
	"enabled": LOD_ENABLED_DEFAULT,
	"nearDecisionInterval": LOD_NEAR_INTERVAL_DEFAULT,
	"farDecisionInterval": LOD_FAR_INTERVAL_DEFAULT,
	"modulation": {
		"angerSpeedBonus": MOD_ANGER_SPEED_DEFAULT,
		"fearSpeedBonus": MOD_FEAR_SPEED_DEFAULT,
		"angerWanderRadiusBonus": MOD_ANGER_RADIUS_DEFAULT,
	},
}
# LOD 决策节拍累计,远档按 far 间隔闸 _ask .
var askAcc := 0.0
# 上一拍的视野档位（滞回判定由视图侧做，这里只带上一拍档位进来） .
var viewNear := false


# world = monster_world.gd 门面 .
func Setup(world, obj: Dictionary, aiId: String, uid: String, home: Vector2i,
		service = null) -> void:
	self.world = world
	self.obj = obj
	ai = aiId
	self.uid = uid
	self.service = service
	# 每只怪按 self.uid 散列播种：同一帧创建也不会撞种子（randomize() 实测会同种子导致同步走位）。
	rng.seed = hash(self.uid)
	cell = Vector2i(int(self.obj.get("x", -1)), int(self.obj.get("y", -1)))
	self.home = self.home if self.home.x >= 0 else cell
	chaseOrigin = Vector2i(-1, -1)
	state = ""
	stateTime = 0.0
	thinkDelta = 0.0
	kind = ""
	action = {}
	idle = 0.0
	repath = 0.0
	path.clear()
	pathI = 0
	stepTo = Vector2i(-1, -1)
	stepT = 0.0
	stepDur = 0.0
	gotoTarget = Vector2i(-1, -1)
	patrolPoints.clear()
	patrolI = 0
	actPoint = Vector2i(-1, -1)
	actLeft = 0.0
	stateRoll = 0.0
	watchingHero = false
	sightRadiusCached = -1.0
	facing = 0
	askAcc = 0.0
	viewNear = false


# 灌 LOD/情绪调制参数（世界侧唯一加载点在 WorldNpcView.AISettings） .
func ApplySettings(settings: Dictionary) -> void:
	if settings.has("enabled") and (settings["enabled"] is bool):
		lod["enabled"] = settings["enabled"]
	for _key in ["nearDecisionInterval", "farDecisionInterval"]:
		if settings.has(_key) and (settings[_key] is int or settings[_key] is float):
			lod[_key] = float(settings[_key])
	var _mod: Variant = settings.get("modulation", null)
	if _mod is Dictionary:
		var _target: Dictionary = lod["modulation"]
		for _key in ["angerSpeedBonus", "fearSpeedBonus", "angerWanderRadiusBonus"]:
			if (_mod as Dictionary).has(_key) \
					and ((_mod as Dictionary)[_key] is int or (_mod as Dictionary)[_key] is float):
				_target[_key] = float((_mod as Dictionary)[_key])


# 兼容入口（单元探针/旧调用）,移动 + 思考各跑一次 .
func Tick(delta: float) -> void:
	TickMotion(delta)
	TickThink()


# 移动相位（每帧都跑）,迈完这一步,推进状态时间与重算/站桩计时 .
func TickMotion(delta: float) -> void:
	if world == null or cell.x < 0:
		return
	stateTime += delta
	thinkDelta += delta
	TickHeroSight()
	if BattleRunning() or IsStunned():
		return
	AdvanceStep(delta)
	UpdateWorkVisual()
	repath -= delta
	idle -= delta
	actLeft -= delta


# 思考相位（可分帧）,组 ctx -> 问 AI -> 按动作推进 .
func TickThink() -> void:
	if world == null or cell.x < 0:
		return
	if BattleRunning() or IsStunned():
		thinkDelta = 0.0
		return
	var _thinkDt := thinkDelta
	thinkDelta = 0.0
	var _reply := {}
	if ShouldAsk(_thinkDt):
		_reply = Ask()
	if not _reply.is_empty():
		var _state := str(_reply.get("state", ""))
		var _action: Dictionary = {}
		if _reply.get("action") is Dictionary:
			_action = _reply.get("action")
		if not _state.is_empty() and (_state != state or str(_action.get("action", "")) != kind):
			Enter(_state, _action)
	if state.is_empty():
		StopWalk()
		return
	match kind:
		"wander":
			TickWander()
		"chase":
			TickChase()
		"engage":
			TickEngage()
		"home":
			TickHome()
		"goto":
			TickGoto()
		"flee":
			TickFlee()
		"follow":
			TickFollow()
		"patrolRoute":
			TickPatrol()
		"guardPoint":
			TickGuard()
		"face":
			TickFace()
		"sit":
			TickTimed(SIT_DURATION_DEFAULT)
		"sleep":
			TickTimed(SLEEP_DURATION_DEFAULT)
		"work":
			TickTimed(WORK_DURATION_DEFAULT)
		"eat":
			TickTimed(EAT_DURATION_DEFAULT)
		"useObject":
			TickTimed(OBJECT_DURATION_DEFAULT)
		"talk":
			# 怪没有对话对象：转向主角站住；NPC 的 talk 在 WorldView 里发对话请求。
			TickFace()
		_:
			# wait / skip / pass / none / 不认识的动作：剩下的路不走了，这一格迈完就站住。
			StopWalk()


# ------------------------------------------------------------------ LOD 决策节拍（2026-11-14 定案）

# 近档每帧问（间隔 0），远档按 far 间隔问 .
func ShouldAsk(delta: float) -> bool:
	var _interval := DecisionInterval()
	if _interval <= 0.0:
		return true
	askAcc += delta
	if askAcc < _interval:
		return false
	askAcc = 0.0
	return true


# 当前档位的决策间隔 .
func DecisionInterval() -> float:
	var _near := ViewTierNear()
	if not bool(lod.get("enabled", LOD_ENABLED_DEFAULT)):
		return 0.0
	if _near:
		return maxf(float(lod.get("nearDecisionInterval", LOD_NEAR_INTERVAL_DEFAULT)), 0.0)
	return maxf(float(lod.get("farDecisionInterval", LOD_FAR_INTERVAL_DEFAULT)), 0.0)


# 视野档位,0=近（视野内/滞回内），1=远 .
func ViewTierNear() -> bool:
	var _raw: Variant = world.get("ViewTier") if world != null else null
	if not (_raw is Callable) or not (_raw as Callable).is_valid():
		return true
	var _tier := int((_raw as Callable).call(cell, viewNear))
	viewNear = _tier == 0
	return viewNear


# 出图/死亡/离开活跃窗,把迈到一半的脚收回格心，别让 token 停在两格之间 .
func Dispose() -> void:
	WorkVisualExit()
	ResetHeroSight()
	if world != null:
		SnapToken()
	path.clear()
	pathI = 0
	stepTo = Vector2i(-1, -1)
	stepT = 0.0
	stepDur = 0.0
	thinkDelta = 0.0
	world = null


# 是否移动中 .
func IsMoving() -> bool:
	return stepTo.x >= 0


# 格 .
func Cell() -> Vector2i:
	return cell


# state .
func State() -> String:
	return state


# kind .
func Kind() -> String:
	return kind


# ------------------------------------------------------------------ 动作执行

# 闲逛,在出生格半径内挑一格走过去，到了歇一下再挑下一格 .
func TickWander() -> void:
	if IsMoving() or idle > 0.0:
		return
	var _target := PickWanderCell(str(action.get("anchor", "home")))
	if _target.x < 0:
		idle = RETRY_SECONDS
		return
	var _walk := ValidPath(_target)
	if _walk.is_empty():
		idle = RETRY_SECONDS
		return
	StartPath(_walk)


# 追踪,按节拍重算到目标贴身圈的路线 .
func TickChase() -> void:
	TickApproach(CHASE_STOP_DEFAULT)


# 跟随,跟目标保持 stop 距离，不顶上去开战（开战只有 engage 会发） .
func TickFollow() -> void:
	TickApproach(FOLLOW_STOP_DEFAULT)


# 追踪/跟随共用段,朝目标贴身圈走，够近就收脚 .
func TickApproach(stopDefault: float) -> void:
	if IsMoving():
		return
	var _targetCell := TargetCell()
	if _targetCell.x < 0:
		StopWalk()
		return
	if Vector2(_targetCell - cell).length() <= Param("stop", stopDefault):
		StopWalk()
		return
	if repath > 0.0:
		return
	repath = maxf(Param("repath", CHASE_REPATH_DEFAULT), 0.05)
	var _target := PickApproachCell(_targetCell)
	if _target.x < 0:
		return
	var _walk := ValidPath(_target)
	if not _walk.is_empty():
		chaseTarget = _targetCell
		StartPath(_walk)


# 清掉"正在看英雄"的状态：新玩家角色挂上来时先让下一次 TickHeroSight 重发 enter .
func ResetHeroSight() -> void:
	if watchingHero and world != null and world.SightChanged.is_valid():
		world.SightChanged.call(obj, false, self)
	watchingHero = false


# 英雄进出视野：只发消息，不驱动 AI；玩家角色的遭遇模块据此唤醒/休眠 .
func TickHeroSight() -> void:
	if world == null or cell.x < 0:
		return
	var _hero := HeroCell()
	if _hero.x < 0:
		return
	var _radius := SightRadius()
	var _distance := Vector2(_hero - cell).length()
	if not watchingHero:
		if _distance <= _radius:
			watchingHero = true
			if world.SightChanged.is_valid():
				world.SightChanged.call(obj, true, self)
	elif _distance > _radius + SIGHT_EXIT_MARGIN:
		watchingHero = false
		if world.SightChanged.is_valid():
			world.SightChanged.call(obj, false, self)


func SightRadius() -> float:
	if sightRadiusCached > 0.0:
		return sightRadiusCached
	var _radius := 0.0
	var _explicit := float(obj.get("sightRadius", 0.0))
	if _explicit > 0.0:
		_radius = _explicit
	elif service != null and service.has_method("SightRadius"):
		_radius = float(service.SightRadius(ai))
	if _radius <= 0.0 and world != null and world.SightRadius.is_valid():
		_radius = maxf(0.0, float(world.SightRadius.call()))
	if _radius <= 0.0:
		_radius = SIGHT_RADIUS_DEFAULT
	sightRadiusCached = _radius
	return _radius


# 交战,还没贴上（共享一条边）就继续追到贴边 .
func TickEngage() -> void:
	var _targetCell := TargetCell()
	if _targetCell.x < 0:
		return
	if absi(_targetCell.x - cell.x) + absi(_targetCell.y - cell.y) > ENGAGE_RADIUS:
		TickEngageApproach(_targetCell)
		return
	StopWalk()
	if BattleRunning():
		return
	# AI 只追到贴身圈停步；开战由玩家角色身上的遭遇模块判定（AI 不判、不发起战斗）。
	return


# 回家,走回本次追逐起点（没有追过就回出生格） .
func TickHome() -> void:
	var _target := HomeTarget()
	if cell == _target:
		StopWalk()
		return
	if IsMoving() or repath > 0.0:
		return
	repath = RETRY_SECONDS
	var _walk := ValidPath(_target)
	if not _walk.is_empty():
		StartPath(_walk)


# 回家目标,本次追逐有起点就回起点，没有才回出生格 .
func HomeTarget() -> Vector2i:
	return chaseOrigin if chaseOrigin.x >= 0 else home


# 出圈回收前回传,本次追逐有起点,且还没回到起点时，瞬移到起点或最近空格 .
func RecallBeforeDrop() -> bool:
	if world == null or chaseOrigin.x < 0 or cell == chaseOrigin:
		return false
	var _target := NearestFreeNear(chaseOrigin)
	if _target.x < 0:
		return false
	# 中途迈到一半的脚先收回格心，瞬移后 token 不会停在两格之间。
	path.clear()
	pathI = 0
	stepTo = Vector2i(-1, -1)
	stepT = 0.0
	stepDur = 0.0
	if not world.move.is_valid() or not bool(world.move.call(obj, cell, _target)):
		return false
	cell = _target
	SnapToken()
	idle = 0.0
	repath = 0.0
	return true


# 起点周围最近的可站格,先查起点本身，再按切比雪夫环外扩 .
func NearestFreeNear(origin: Vector2i) -> Vector2i:
	if not world.CellFree.is_valid():
		return Vector2i(-1, -1)
	for _radius in range(RECALL_SEARCH_RADIUS + 1):
		var _best := Vector2i(-1, -1)
		var _bestDist := INF
		for _dy in range(-_radius, _radius + 1):
			for _dx in range(-_radius, _radius + 1):
				if maxi(absi(_dx), absi(_dy)) != _radius:
					continue
				var _cell := origin + Vector2i(_dx, _dy)
				if not bool(world.CellFree.call(_cell)):
					continue
				var _dist := Vector2(_cell - cell).length()
				if _dist < _bestDist:
					_best = _cell
					_bestDist = _dist
		if _best.x >= 0:
			return _best
	return Vector2i(-1, -1)


# 多点巡逻,按点列循环走，每到一个点歇 wait 秒 .
func TickPatrol() -> void:
	if patrolPoints.is_empty():
		StopWalk()
		return
	if idle > 0.0:
		return
	var _target: Vector2i = patrolPoints[patrolI]
	if Vector2(_target - cell).length() <= Param("arrive", 1.0):
		idle = Duration("wait", PATROL_WAIT_DEFAULT)
		patrolI = (patrolI + 1) % patrolPoints.size()
		return
	if IsMoving() or repath > 0.0:
		return
	repath = RETRY_SECONDS
	WalkToTarget(_target)


# 驻点,走到点位站住 .
func TickGuard() -> void:
	if actPoint.x < 0:
		StopWalk()
		return
	if Vector2(actPoint - cell).length() > Param("arrive", 1.0):
		if IsMoving() or repath > 0.0:
			return
		repath = RETRY_SECONDS
		WalkToTarget(actPoint)
		return
	StopWalk()
	var _targetCell := TargetCell()
	if _targetCell.x >= 0 and Vector2(_targetCell - actPoint).length() <= Param("alert", GUARD_ALERT_DEFAULT):
		var _token := Token()
		if _token != null:
			FaceToken(_token, _targetCell - cell)


# 转向,目标点/当前目标 .
func TickFace() -> void:
	StopWalk()
	var _target := actPoint
	if str(action.get("target", "actor")) == "actor" or _target.x < 0:
		_target = TargetCell()
	if _target.x < 0:
		return
	var _token := Token()
	if _token != null:
		FaceToken(_token, _target - cell)


# 定时生活动作（坐/睡/工作/吃/用物件）,可选点位先走过去，然后站住计时 .
func TickTimed(fallback: Vector2) -> void:
	if kind == "work" and actPoint.x < 0 and str(obj.get("worldAi", "")) == "enemyHeroBt" \
			and world.WorkPoint.is_valid():
		var _rawPoint: Variant = world.WorkPoint.call(obj)
		if _rawPoint is Vector2i:
			actPoint = _rawPoint
	if actPoint.x >= 0 and Vector2(actPoint - cell).length() > Param("arrive", 1.0):
		if IsMoving() or repath > 0.0:
			return
		repath = RETRY_SECONDS
		WalkToTarget(actPoint)
		return
	StopWalk()
	if actLeft <= 0.0:
		if kind == "work" and not workDone:
			workDone = true
			if world.ConsumeResource.is_valid():
				world.ConsumeResource.call(obj)
		actLeft = Duration("duration", fallback)


# 走一条到目标格的路 .
func WalkToTarget(target: Vector2i) -> bool:
	if target.x < 0:
		return false
	var _walk := ValidPath(target)
	if _walk.is_empty():
		return false
	StartPath(_walk)
	return true


# props 里的格子坐标,x/y 必须是写死的数字 .
func PointOf(action: Dictionary) -> Vector2i:
	var _rawX: Variant = action.get("x", null)
	var _rawY: Variant = action.get("y", null)
	if (_rawX is int or _rawX is float) and (_rawY is int or _rawY is float):
		return Vector2i(roundi(float(_rawX)), roundi(float(_rawY)))
	return Vector2i(-1, -1)


# props 里的点列,[[x,y],...] 或 [{x,y},...] .
func PointsFromProps(action: Dictionary) -> Array:
	var _out: Array = []
	var _raw: Variant = action.get("points", [])
	if not (_raw is Array):
		return _out
	for _item in _raw:
		if _item is Array and (_item as Array).size() >= 2:
			var _pair: Array = _item
			if (_pair[0] is int or _pair[0] is float) and (_pair[1] is int or _pair[1] is float):
				_out.append(Vector2i(roundi(float(_pair[0])), roundi(float(_pair[1]))))
		elif _item is Dictionary:
			var _point := PointOf(_item)
			if _point.x >= 0:
				_out.append(_point)
	return _out


# goto,走到 props 指定的格子，进 arrive 半径就站住（路不通时原地按节拍重试） .
func TickGoto() -> void:
	if gotoTarget.x < 0:
		StopWalk()
		return
	if Vector2(gotoTarget - cell).length() <= Param("arrive", GOTO_ARRIVE_DEFAULT):
		StopWalk()
		return
	if IsMoving() or repath > 0.0:
		return
	repath = RETRY_SECONDS
	var _walk := ValidPath(gotoTarget)
	if not _walk.is_empty():
		StartPath(_walk)


# 逃离（地面）,没在走时挑一个离威胁更远,图内可站,离自己 8~12 格的格子走过去 .
func TickFlee() -> void:
	if IsMoving():
		return
	var _threat := TargetCell()
	if _threat.x < 0:
		return
	var _target := PickFleeCell(_threat)
	if _target.x < 0:
		repath = RETRY_SECONDS
		return
	var _walk := ValidPath(_target)
	if _walk.is_empty():
		repath = RETRY_SECONDS
		return
	StartPath(_walk)


# 逃离落点,8~12 格圆环里抽一批候选，取"离威胁比现在更远"里最远的那个 .
func PickFleeCell(threat: Vector2i) -> Vector2i:
	if not world.CellFree.is_valid():
		return Vector2i(-1, -1)
	var _best := Vector2i(-1, -1)
	var _bestFar := Vector2(threat - cell).length()
	for _attempt in range(FLEE_ATTEMPTS):
		var _angle := rng.randf_range(0.0, TAU)
		var _radius := rng.randf_range(FLEE_RADIUS_MIN, FLEE_RADIUS_MAX)
		var _cell := cell + Vector2i(roundi(cos(_angle) * _radius), roundi(sin(_angle) * _radius))
		if not bool(world.CellFree.call(_cell)):
			continue
		var _far := Vector2(_cell - threat).length()
		if _far > _bestFar:
			_best = _cell
			_bestFar = _far
	return _best


# ------------------------------------------------------------------ 迈步

# enter .
func Enter(state: String, action: Dictionary) -> void:
	WorkVisualExit()
	self.state = state
	stateTime = 0.0
	var _previousKind := kind
	kind = str(action.get("action", FALLBACK_KIND)).to_lower().strip_edges()
	if kind.is_empty():
		kind = FALLBACK_KIND
	UpdateChaseOrigin(_previousKind)
	self.action = action
	idle = 0.0
	repath = 0.0
	# goto 的目标格跟着动作走：换状态/换动作一律清掉，新动作进状态时再定。
	gotoTarget = Vector2i(-1, -1)
	if kind == "goto":
		gotoTarget = GotoCellFromProps()
	# 生活动作的进状态参数：巡逻点列 / 驻点 / 转向点 / 定时动作 / 本次随机值。
	patrolPoints.clear()
	patrolI = 0
	actPoint = Vector2i(-1, -1)
	actLeft = 0.0
	stateRoll = rng.randf()
	match kind:
		"patrolRoute":
			patrolPoints = PointsFromProps(self.action)
		"guardPoint":
			actPoint = PointOf(self.action)
		"face":
			actPoint = PointOf(self.action)
		"sit":
			actPoint = PointOf(self.action)
			actLeft = Duration("duration", SIT_DURATION_DEFAULT)
		"sleep":
			actPoint = PointOf(self.action)
			actLeft = Duration("duration", SLEEP_DURATION_DEFAULT)
		"work":
			actPoint = PointOf(self.action)
			actLeft = Duration("duration", WORK_DURATION_DEFAULT)
			workDone = false
		"eat":
			actPoint = PointOf(self.action)
			actLeft = Duration("duration", EAT_DURATION_DEFAULT)
		"useObject":
			actPoint = PointOf(self.action)
			actLeft = Duration("duration", OBJECT_DURATION_DEFAULT)
	# 剩下的旧路作废；已经迈出去的那一步不硬收（走完这格再听新状态的）。
	path.clear()
	pathI = 0


# 追逐起点只在"进入一条新的追逐"时快照 .
func UpdateChaseOrigin(previousKind: String) -> void:
	if kind == "chase":
		if chaseOrigin.x < 0 or (previousKind != "chase" and previousKind != "engage"):
			chaseOrigin = cell
		return
	if kind == "engage" or kind == "home":
		return
	chaseOrigin = Vector2i(-1, -1)


# props 里的 goto 目标格,x / y 必须是写死的数字（区间随机对点位没意义，按没给处理） .
func GotoCellFromProps() -> Vector2i:
	return PointOf(action)


# 开始一条路,path[0] 必须是脚下这格 .
func StartPath(walk: Array) -> void:
	if walk.size() < 2:
		return
	path = walk
	pathI = 0
	BeginStep(path[1])


# 开始步进 .
func BeginStep(toCell: Vector2i) -> void:
	stepTo = toCell
	stepT = 0.0
	var _dist := 98.0
	if world.StepPixels.is_valid():
		_dist = maxf(float(world.StepPixels.call(cell, toCell)), 1.0)
	stepDur = maxf(_dist / maxf(Speed(), 1.0), 0.04)


# 推进当前这一步,屏幕位置按 token 实际尺寸在两端插值，到点才落账 .
func AdvanceStep(delta: float) -> void:
	if stepTo.x < 0:
		return
	stepT += delta
	var _frac := clampf(stepT / maxf(stepDur, 0.001), 0.0, 1.0)
	var _token := Token()
	if _token != null:
		var _size: Vector2 = _token.size
		_token.position = Pos(cell, _size).lerp(Pos(stepTo, _size), _frac)
		FaceToken(_token, stepTo - cell)
	if stepT < stepDur:
		return
	if world.move.is_valid() and bool(world.move.call(obj, cell, stepTo)):
		cell = stepTo
		pathI += 1
	else:
		# 落脚点被别的物件/怪抢了：这一步作废，站一会儿再重算。
		StopWalk()
		stepTo = Vector2i(-1, -1)
		stepT = 0.0
		SnapToken()
		repath = RETRY_SECONDS
		return
	var _after := Token()
	if _after != null:
		_after.position = Pos(cell, _after.size)
	stepTo = Vector2i(-1, -1)
	stepT = 0.0
	if pathI + 1 < path.size():
		# 追人途中目标换格：这一步走完就作废剩余路径，下一步按新目标重算，
		# 不然会闷头把整条旧路走完，人早拐弯了它才反应过来。
		if (kind == "chase" or kind == "engage") and TargetCell() != chaseTarget:
			path.clear()
			pathI = 0
			return
		BeginStep(path[pathI + 1])
	else:
		path.clear()
		pathI = 0
		if kind == "wander":
			idle = WALK_LOGIC.PauseSeconds(rng, action, WANDER_PAUSE_DEFAULT)


# 不再迈新步 .
func StopWalk() -> void:
	path.clear()
	pathI = 0


# 把 token 收回脚下格心（只在不该继续插值时用,dispose / 换图） .
func SnapToken() -> void:
	var _token := Token()
	if _token != null:
		_token.position = Pos(cell, _token.size)


# ------------------------------------------------------------------ 选点 / 寻路

# 出生格半径内的空地 .
func PickWanderCell(anchor := "home") -> Vector2i:
	if not world.CellFree.is_valid():
		return Vector2i(-1, -1)
	var _radius := WanderRadius()
	var _origin := home if anchor != "current" else cell
	return WALK_LOGIC.PickWanderCell(rng, _origin, _radius, world.CellFree)


# 目标贴身一圈里离自己最近的空地 .
func PickApproachCell(hero: Vector2i) -> Vector2i:
	if not world.CellFree.is_valid():
		return Vector2i(-1, -1)
	var _best := Vector2i(-1, -1)
	var _bestDist := INF
	for _offset: Vector2i in AROUND:
		var _cell := hero + _offset
		if not bool(world.CellFree.call(_cell)):
			continue
		var _dist := Vector2(_cell - cell).length()
		if _dist < _bestDist:
			_best = _cell
			_bestDist = _dist
	return _best


# 交战未贴边：朝目标正交邻格（共享一条边的那一圈）里最近的空格走，不按追踪的停步圈收脚 .
func TickEngageApproach(targetCell: Vector2i) -> void:
	if IsMoving() or repath > 0.0:
		return
	repath = maxf(Param("repath", CHASE_REPATH_DEFAULT), 0.05)
	var _target := PickEdgeCell(targetCell)
	if _target.x < 0:
		return
	var _walk := ValidPath(_target)
	if not _walk.is_empty():
		chaseTarget = targetCell
		StartPath(_walk)


# 目标正交邻格里离自己最近的空地 .
func PickEdgeCell(target: Vector2i) -> Vector2i:
	if not world.CellFree.is_valid():
		return Vector2i(-1, -1)
	var _best := Vector2i(-1, -1)
	var _bestDist := INF
	for _offset: Vector2i in EDGE:
		var _cell := target + _offset
		if not bool(world.CellFree.call(_cell)):
			continue
		var _dist := Vector2(_cell - cell).length()
		if _dist < _bestDist:
			_best = _cell
			_bestDist = _dist
	return _best


# A* 结果再验一道,起点必须是脚下 .
func ValidPath(toCell: Vector2i) -> Array:
	if not world.path.is_valid() or not world.CellFree.is_valid():
		return []
	var _raw: Variant = world.path.call(cell, toCell)
	if not (_raw is Array):
		return []
	var _walk: Array = _raw
	if _walk.size() < 2 or _walk[0] != cell:
		return []
	for _i in range(1, _walk.size()):
		var _step: Vector2i = _walk[_i]
		if not bool(world.CellFree.call(_step)):
			return []
	return _walk


# ------------------------------------------------------------------ 取数

# 问 AI 要这一刻的意图 .
func Ask() -> Dictionary:
	var _service = self.service
	if _service == null:
		if not AIMgr.IsLive():
			return {}
		_service = AIMgr.Instance
	if _service == null or not _service.has_method("ChooseIntent"):
		return {}
	var _reply = _service.ChooseIntent(Actor(), Ctx())
	return _reply if _reply is Dictionary else {}


# actor .
func Actor() -> Dictionary:
	return {
		"uid": uid,
		"name": str(obj.get("name", "monster")),
		"side": "enemy",
		"ai": ai,
		"hp": 1.0,
		"maxHp": 1.0,
	}


# 只喂行为树用得到的口径,距离一律按格（欧氏），和鸟的 actorDist 同一算法 .
func Ctx() -> Dictionary:
	var _targetCell := TargetCell()
	var _actorDist := HERO_UNKNOWN_DIST
	if _targetCell.x >= 0 and cell.x >= 0:
		_actorDist = Vector2(_targetCell - cell).length()
	# 追逐范围按"本次追逐起点到目标"算；没有起点按 0，chaseFar 自然落空。
	var _chaseDist := 0.0
	if chaseOrigin.x >= 0 and _targetCell.x >= 0:
		_chaseDist = Vector2(_targetCell - chaseOrigin).length()
	# 回家途中按本次追逐起点算：行为树的 homeNear 要能在起点落地，不能一直按出生格。
	var _homeAnchor := HomeTarget() if kind == "home" else home
	var _homeDist := HERO_UNKNOWN_DIST
	if _homeAnchor.x >= 0 and cell.x >= 0:
		_homeDist = Vector2(_homeAnchor - cell).length()
	var _pointDist := POINT_UNKNOWN_DIST
	if gotoTarget.x >= 0 and cell.x >= 0:
		_pointDist = Vector2(gotoTarget - cell).length()
	return {
		"round": 0,
		"inRain": bool(world.InRain.call(cell)) if world != null and world.InRain.is_valid() else false,
		"actorDist": _actorDist,
		"chaseDist": _chaseDist,
		"homeDist": _homeDist,
		"pointDist": _pointDist,
		"stateTime": stateTime,
		# 当前对外状态名（只读镜像）：守卫式 BT 用它记录阶段过渡。
		"selfState": state,
		"hour": CtxHour(),
		"isDay": CtxIsDay(),
		"roll": stateRoll,
		"gold": WorldGold(),
		"items": WorldItems(),
		"quests": WorldQuests(),
		"enemies": [],
		"allies": [],
		"data": null,
	}


# ctx.hour,顶部时钟的小数小时（0–24） .
func CtxHour() -> float:
	if not world.NowHour.is_valid():
		return DEFAULT_HOUR
	var _raw: Variant = world.NowHour.call()
	if _raw is int or _raw is float:
		var _hour := float(_raw)
		if _hour >= 0.0 and _hour <= 24.0:
			return _hour
	return DEFAULT_HOUR


# ctx.isDay,顶部时钟同一条昼夜判定 .
func CtxIsDay() -> bool:
	if not world.IsDay.is_valid():
		return true
	return bool(world.IsDay.call())


# ctx.gold,走门面 gold（视图灌 DataMgr 金币） .
func WorldGold() -> int:
	if world == null or not world.gold.is_valid():
		return 0
	return int(world.gold.call())


# ctx.items / ctx.quests,世界侧每拍缓存的背包与任务状态 .
func WorldItems() -> Dictionary:
	if world != null and world.items.is_valid():
		var _raw: Variant = world.items.call()
		if _raw is Dictionary:
			return _raw
	return {}


# 世界quests .
func WorldQuests() -> Dictionary:
	if world != null and world.quests.is_valid():
		var _raw: Variant = world.quests.call()
		if _raw is Dictionary:
			return _raw
	return {}


# 动作参数,数字直接用 .
func Param(name: String, fallback: float) -> float:
	var _raw: Variant = action.get(name, null)
	if _raw is Array and (_raw as Array).size() >= 2:
		return rng.randf_range(float((_raw as Array)[0]), float((_raw as Array)[1]))
	if _raw is int or _raw is float:
		return float(_raw)
	return fallback


# 时长类参数（pause 等）,缺省值本身是 [min,max] 区间 .
func Duration(name: String, fallback: Vector2) -> float:
	var _raw: Variant = action.get(name, null)
	if _raw is Array and (_raw as Array).size() >= 2:
		return rng.randf_range(float((_raw as Array)[0]), float((_raw as Array)[1]))
	if _raw is int or _raw is float:
		return float(_raw)
	return rng.randf_range(fallback.x, fallback.y)


# 迈步速度,动作 speed × 情绪调制乘数（连续量 .
func Speed() -> float:
	return SpeedBase() * EmotionSpeedMult(Actor())


# 迈步速度的动作取值段,行为树 speed 参数优先，没写按动作类缺省 .
func SpeedBase() -> float:
	match kind:
		"wander":
			return Param("speed", WANDER_SPEED_DEFAULT)
		"chase", "engage":
			return Param("speed", CHASE_SPEED_DEFAULT)
		"goto":
			return Param("speed", GOTO_SPEED_DEFAULT)
		"flee":
			return Param("speed", FLEE_SPEED_DEFAULT)
		"follow":
			return Param("speed", FOLLOW_SPEED_DEFAULT)
		"home":
			return Param("speed", HOME_SPEED_DEFAULT)
		_:
			return CHASE_SPEED_DEFAULT


# 闲逛半径,动作 radius（缺省 3）+ 怒气加成（连续量，angry 0–100 归一 0–1） .
func WanderRadius() -> int:
	var _mod: Dictionary = lod.get("modulation", {})
	var _radius := maxi(int(roundf(Param("radius", WANDER_RADIUS_DEFAULT))), 1)
	_radius += int(roundf(EmotionNorm(Actor(), "angry")
		* float(_mod.get("angerWanderRadiusBonus", MOD_ANGER_RADIUS_DEFAULT))))
	return maxi(_radius, 1)


# ------------------------------------------------------------------ 情绪调制（连续量，2026-11-14 定案）

# 情绪值归一（0–100 → 0–1）,AIMgr 没装/无情绪层/没这个情绪返回 0（乘数恒 1，行为不变） .
func EmotionNorm(actor: Dictionary, name: String) -> float:
	if not AIMgr.IsLive():
		return 0.0
	var _values: Dictionary = AIMgr.Instance.EmotionValues(actor)
	return clampf(float(_values.get(name, 0.0)) / 100.0, 0.0, 1.0)


# 情绪调制走速乘数,1 + 怒×加成 + 惧×减成，下限 EMOTION_SPEED_FLOOR 防负 .
func EmotionSpeedMult(actor: Dictionary) -> float:
	var _mod: Dictionary = lod.get("modulation", {})
	var _mult := 1.0 \
		+ EmotionNorm(actor, "angry") * float(_mod.get("angerSpeedBonus", MOD_ANGER_SPEED_DEFAULT)) \
		+ EmotionNorm(actor, "fear") * float(_mod.get("fearSpeedBonus", MOD_FEAR_SPEED_DEFAULT))
	return maxf(_mult, EMOTION_SPEED_FLOOR)


# 英雄格 .
func HeroCell() -> Vector2i:
	if not world.HeroCell.is_valid():
		return Vector2i(-1, -1)
	var _raw: Variant = world.HeroCell.call()
	return _raw if _raw is Vector2i else Vector2i(-1, -1)


# 当前目标格,优先问门面（物件 target_kind 解析） .
func TargetCell() -> Vector2i:
	if world != null and world.TargetCell.is_valid():
		var _raw: Variant = world.TargetCell.call(obj)
		if _raw is Vector2i:
			return _raw
	return HeroCell()


# 野怪默认打玩家 .
func IsPlayerTarget() -> bool:
	if world != null and world.TargetIsPlayer.is_valid():
		return bool(world.TargetIsPlayer.call(obj))
	var _kind := str(obj.get("targetKind", "")).strip_edges()
	if _kind.is_empty() and str(obj.get("worldAi", "")) == "enemyHeroBt":
		return false
	return _kind.is_empty() or _kind == "player"


# 是否stunned .
func IsStunned() -> bool:
	if not world.stunned.is_valid():
		return false
	return bool(world.stunned.call(cell))


# 战斗running .
func BattleRunning() -> bool:
	if not world.BattleActive.is_valid():
		return false
	return bool(world.BattleActive.call())


# 更新workvisual .
func UpdateWorkVisual() -> void:
	if kind != "work":
		WorkVisualExit()
		return
	var _token := Token()
	var _sprite: TextureRect = null
	if _token != null:
		_sprite = _token.get_node_or_null("Sprite") as TextureRect
	if _token == null or _sprite == null:
		WorkVisualExit()
		return
	if workToken != _token or workSprite != _sprite:
		WorkVisualExit()
		workToken = _token
		workSprite = _sprite
		workBaseRotation = _sprite.rotation
		workBasePosition = _sprite.position
		var _oldMark := _token.get_node_or_null("MonsterWorkMark") as Label
		if _oldMark != null:
			_oldMark.queue_free()
		var _mark := Label.new()
		_mark.name = "MonsterWorkMark"
		_mark.text = "工"
		_mark.add_theme_font_size_override("font_size", 12)
		_mark.add_theme_color_override("font_color", Color(1.0, 0.92, 0.6))
		_mark.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
		_mark.add_theme_constant_override("outline_size", 3)
		_mark.position = Vector2(_token.size.x * 0.5 - 12.0, -26.0)
		_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_token.add_child(_mark)
		workMark = _mark
	var _phase := stateTime * 8.0
	_sprite.rotation = workBaseRotation + sin(_phase) * 0.035
	_sprite.position = workBasePosition + Vector2(0.0, absf(sin(_phase)) * 2.0)


# workvisual退出 .
func WorkVisualExit() -> void:
	if is_instance_valid(workSprite):
		workSprite.rotation = workBaseRotation
		workSprite.position = workBasePosition
	if is_instance_valid(workMark):
		workMark.queue_free()
	workToken = null
	workSprite = null
	workMark = null


# 棋子 .
func Token() -> Control:
	if not world.TokenAt.is_valid():
		return null
	var _raw: Variant = world.TokenAt.call(cell)
	return _raw as Control


# 位置 .
func Pos(cell: Vector2i, size: Vector2) -> Vector2:
	if not world.PosOf.is_valid():
		return Vector2.ZERO
	var _raw: Variant = world.PosOf.call(cell, size)
	return _raw if _raw is Vector2 else Vector2.ZERO


# 朝向和 NPC 同一套,只翻左右，同方向不重复写 .
func FaceToken(token: Control, step: Vector2i) -> void:
	var _dir := WORLD_LOGIC.FacingDir(Vector2i.ZERO, step)
	if _dir == 0 or _dir == facing:
		return
	facing = _dir
	var _sprite := token.get_node_or_null("Sprite") as TextureRect
	if _sprite != null:
		_sprite.flip_h = _dir > 0


# ------------------------------------------------------------------ 调试接口（探针用）

# 调试state .
func DebugState() -> Dictionary:
	return {
		"state": state,
		"kind": kind,
		"cell": cell,
		"home": home,
		"chaseOrigin": chaseOrigin,
		"moving": stepTo.x >= 0,
		"path": path.duplicate(),
		"pathI": pathI,
		"stateTime": stateTime,
	}
