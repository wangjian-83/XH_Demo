extends RefCounted

# 怪物行为执行器,一只怪对应一个实例,每帧向 AI 服务询问意图并把动作字典落成走格移动 .

@warning_ignore("shadowed_global_identifier")
# 世界逻辑脚本的预加载引用,提供朝向和选点等公共函数 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

# 没有动作 / 动作不认识时按待机处理 .
const FALLBACK_KIND := "wait"
# 八方邻格,追踪的落脚点,贴上的判定都用这一圈 .
const AROUND := [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]
# 正交邻格,共享一条边的四格,交战贴边与落脚点用这一圈 .
const EDGE := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
# 英雄格未知时的距离,当作无限远,视野条件自然落空,怪不会追 .
const HERO_UNKNOWN_DIST := 9999.0
# 动作缺省值,行为树没写对应属性时按这些来 .
const WANDER_RADIUS_DEFAULT := 3.0
# 闲逛到点后的停顿缺省秒数 .
const WANDER_PAUSE_DEFAULT := WALK_LOGIC.WANDER_PAUSE_DEFAULT
# 闲逛动作缺省速度,格每秒 .
const WANDER_SPEED_DEFAULT := 90.0
# 追逐动作缺省速度,格每秒 .
const CHASE_SPEED_DEFAULT := 130.0
# 追逐时重新算路的间隔缺省,秒 .
const CHASE_REPATH_DEFAULT := 0.5
# 追到离英雄这么近就收脚,交给行为树切到交战,单位格按欧氏距离 .
const CHASE_STOP_DEFAULT := 1.6
# 出圈回传时在追逐起点周围找空格的搜索半径,按切比雪夫环外扩 .
const RECALL_SEARCH_RADIUS := 8
# 回家动作缺省速度,格每秒 .
const HOME_SPEED_DEFAULT := 110.0
# goto 动作缺省值,到达半径按欧氏距离算,另含缺省速度 .
const GOTO_ARRIVE_DEFAULT := 1.0
# goto 动作缺省速度,格每秒 .
const GOTO_SPEED_DEFAULT := 110.0
# 逃离动作缺省速度,格每秒 .
const FLEE_SPEED_DEFAULT := 140.0
# 逃离落点搜索的最小半径,单位格 .
const FLEE_RADIUS_MIN := 8.0
# 逃离落点搜索的最大半径,单位格 .
const FLEE_RADIUS_MAX := 12.0
# 逃离落点的随机抽样次数 .
const FLEE_ATTEMPTS := 24
# follow 动作缺省值,贴身距离按欧氏距离算,另含重算节拍与速度 .
const FOLLOW_STOP_DEFAULT := 2.0
# 跟随时重新算路的间隔缺省,秒 .
const FOLLOW_REPATH_DEFAULT := 0.5
# 跟随动作缺省速度,格每秒 .
const FOLLOW_SPEED_DEFAULT := 130.0
# 生活动作缺省值,巡逻点停留时长,驻点警戒半径,定时动作时长与交谈距离 .
const PATROL_WAIT_DEFAULT := Vector2(1.0, 3.0)
# 驻点警戒半径缺省,目标进入这个范围就转身面向它 .
const GUARD_ALERT_DEFAULT := 6.0
# 生活动作缺省时长,统一取自 AI 模型定义的生活时长表,这里只起别名,不重复写数值 .
const SIT_DURATION_DEFAULT := AIModelDefine.LIFE_DURATIONS["sit"]
# 睡觉动作缺省时长,取自生活时长表 .
const SLEEP_DURATION_DEFAULT := AIModelDefine.LIFE_DURATIONS["sleep"]
# 工作动作缺省时长,取自生活时长表 .
const WORK_DURATION_DEFAULT := AIModelDefine.LIFE_DURATIONS["work"]
# 进食动作缺省时长,取自生活时长表 .
const EAT_DURATION_DEFAULT := AIModelDefine.LIFE_DURATIONS["eat"]
# 使用物件动作缺省时长,取自生活时长表 .
const OBJECT_DURATION_DEFAULT := AIModelDefine.LIFE_DURATIONS["useObject"]
# 交谈距离缺省,单位格 .
const TALK_DIST_DEFAULT := 2.0
# goto 没给目标格时上下文里的点距离兜底,当作无限远,让点附近条件自然落空 .
const POINT_UNKNOWN_DIST := 9999.0
# 世界侧没接时钟时的安全缺省,取正午,让白天判断都落进白天分支 .
const DEFAULT_HOUR := 12.0
# 挑不到目标或路被占时的重试间隔,秒 .
const RETRY_SECONDS := WALK_LOGIC.RETRY_SECONDS
# 贴上按曼哈顿距离 1 格算,只有共享一条边才算,斜角不算 .
const ENGAGE_RADIUS := 1
# 视野半径缺省,单位格,世界侧会用 aiSettings 里的 perceiveRadiusCells 覆盖 .
const SIGHT_RADIUS_DEFAULT := 8.0
# 离开视野的滞回格数,避免站在边界上反复唤醒和休眠 .
const SIGHT_EXIT_MARGIN := 1.0

# AI 远近分档的缺省开关,aiSettings.json 缺文件或缺字段时用 .
const LOD_ENABLED_DEFAULT := true
# 近档决策间隔缺省,0 表示每帧都问 AI .
const LOD_NEAR_INTERVAL_DEFAULT := 0.0
# 远档决策间隔缺省,秒 .
const LOD_FAR_INTERVAL_DEFAULT := 1.0
# 情绪调制缺省值,aiSettings.json 里 modulation 段缺失时用 .
const MOD_ANGER_SPEED_DEFAULT := 0.5
# 恐惧对走速的调制缺省,负值表示减速 .
const MOD_FEAR_SPEED_DEFAULT := -0.2
# 怒气对闲逛半径的加成缺省,单位格 .
const MOD_ANGER_RADIUS_DEFAULT := 1.0
# 情绪调制后的走速乘数下限,恐惧减速叠满也不许倒着走或卡死 .
const EMOTION_SPEED_FLOOR := 0.3

# 怪物世界接口对象,由外部注入 .
var world = null
# 测试注入的 AI 服务,不给就退回 AIMgr.Instance .
var service = null
# 仓库里这件怪的数据,本执行器只读 id 和 enemy id 与 name,位置以格子坐标为准 .
var obj: Dictionary = {}
# AI 行为树 id,由角色数据或 aiSettings 兜底提供 .
var ai := ""
# 行为树进度按 uid 保存,和鸟使用同一套约定,键由 monster 前缀加世界和物件 id 组成 .
const WALK_LOGIC := preload("res://Assets/Scripts/Adventure/WalkLogic.gd")

# 这只怪的唯一标识,用于播种随机数和保存行为树进度 .
var uid := ""
# 这只怪专属的随机数生成器 .
var rng := RandomNumberGenerator.new()

# 当前所在格坐标 .
var cell := Vector2i(-1, -1)
# 出生格,闲逛路线的圆心 .
var home := Vector2i(-1, -1)
# 本次追逐开始前的位置,出圈回收时的回传目标,和出生格分开记 .
var chaseOrigin := Vector2i(-1, -1)
# 当前路径是按哪个目标格算出来的,追人途中目标换格就作废剩余路径 .
var chaseTarget := Vector2i(-1, -1)
# 当前对外状态名,来自 AI 回复 .
var state := ""
# 当前状态已经持续的秒数 .
var stateTime := 0.0
# 思考相位累计,移动每帧都跑,思考被分帧调度时把没轮到的帧攒起来,下次轮到思考时一次交给分档询问 .
var thinkDelta := 0.0
# 当前动作类别,来自动作字典的 action 字段 .
var kind := ""
# 当前动作字典,进入状态时保存 .
var action: Dictionary = {}
# 闲逛到点后的停顿计时,秒 .
var idle := 0.0
# 追逐与回家时重新算路的倒计时,秒 .
var repath := 0.0
# 当前行走路线,首元素是脚下这格,路径下标指向脚下那格 .
var path: Array = []
# 路径下标,指向路线中脚下那格的位置 .
var pathI := 0
# 正在迈的那一步,包含目标格,已走秒数和整步时长 .
var stepTo := Vector2i(-1, -1)
# 当前这一步已经走过的秒数 .
var stepT := 0.0
# 当前这一步走完需要的总秒数 .
var stepDur := 0.0
# goto 的目标格,进入状态时按动作属性定死,换状态或换动作时清空 .
var gotoTarget := Vector2i(-1, -1)
# 生活动作运行时数据,含巡逻点列和下标,驻点或转向点,定时动作剩余时长 .
var patrolPoints: Array = []
# 当前巡逻点下标 .
var patrolI := 0
# 驻点或转向点或定时动作的目标格 .
var actPoint := Vector2i(-1, -1)
# 定时生活动作剩余秒数 .
var actLeft := 0.0
# 本次工作是否已经结算过资源消耗,防止重复扣 .
var workDone := false
# 工作表现挂载的棋子节点 .
var workToken: Control = null
# 工作表现挂载的精灵节点 .
var workSprite: TextureRect = null
# 工作表现挂载的工字标记节点 .
var workMark: Label = null
# 工作摆动前精灵的基础旋转角 .
var workBaseRotation := 0.0
# 工作摆动前精灵的基础位置 .
var workBasePosition := Vector2.ZERO
# 本次状态摇一次的随机值,随机选择和随机概率共用 .
var stateRoll := 0.0
# 当前是否把英雄纳入了自己的视野,只用于进出视野事件,不参与 AI 决策 .
var watchingHero := false
# 视野半径缓存,按 AI 图只算一次 .
var sightRadiusCached := -1.0
# 当前朝向,保存左右翻转方向,正数朝右,负数朝左,0 表示还没翻过 .
var facing := 0

# 分档和情绪调制参数,世界侧加载 aiSettings.json 后经 ApplySettings 灌入 .
var lod: Dictionary = {
	"enabled": LOD_ENABLED_DEFAULT,
	"nearDecisionInterval": LOD_NEAR_INTERVAL_DEFAULT,
	"farDecisionInterval": LOD_FAR_INTERVAL_DEFAULT,
	# 情绪调制缺省段,含怒气走速加成,恐惧走速调制和怒气闲逛半径加成 .
	"modulation": {
		"angerSpeedBonus": MOD_ANGER_SPEED_DEFAULT,
		"fearSpeedBonus": MOD_FEAR_SPEED_DEFAULT,
		"angerWanderRadiusBonus": MOD_ANGER_RADIUS_DEFAULT,
	},
}
# 分档决策节拍累计,远档按远档间隔控制询问频率 .
var askAcc := 0.0
# 上一拍的视野档位,滞回判定由视图侧做,这里只带上一拍结果进来 .
var viewNear := false


# 世界接口对象,即怪物世界脚本的实例 .
func Setup(world, obj: Dictionary, aiId: String, uid: String, homeCell: Vector2i,
		service = null) -> void:
	self.world = world
	self.obj = obj
	ai = aiId
	self.uid = uid
	self.service = service
	# 每只怪按自己的 uid 散列播种,同一帧创建也不会撞种子,randomize 实测会同种子导致同步走位 .
	rng.seed = hash(self.uid)
	cell = Vector2i(int(self.obj.get("x", -1)), int(self.obj.get("y", -1)))
	self.home = homeCell if homeCell.x >= 0 else cell
	chaseOrigin = Vector2i(-1, -1)
	# 清空状态动作与计时字段,让这只怪回到刚出生的初始态 .
	state = ""
	stateTime = 0.0
	thinkDelta = 0.0
	kind = ""
	action = {}
	idle = 0.0
	repath = 0.0
	path.clear()
	# 复位路径下标,迈步状态, goto 目标格和巡逻点列 .
	pathI = 0
	stepTo = Vector2i(-1, -1)
	stepT = 0.0
	stepDur = 0.0
	gotoTarget = Vector2i(-1, -1)
	patrolPoints.clear()
	patrolI = 0
	actPoint = Vector2i(-1, -1)
	# 清空生活动作计时与上次状态随机值,再复位视野和分档状态 .
	actLeft = 0.0
	stateRoll = 0.0
	watchingHero = false
	sightRadiusCached = -1.0
	facing = 0
	askAcc = 0.0
	viewNear = false


# 灌入分档和情绪调制参数,世界侧唯一加载点在 WorldNpcView.AISettings .
func ApplySettings(settings: Dictionary) -> void:
	if settings.has("enabled") and (settings["enabled"] is bool):
		lod["enabled"] = settings["enabled"]
	# 逐个读取近档和远档的决策间隔,类型合法才写入分档参数 .
	for _key in ["nearDecisionInterval", "farDecisionInterval"]:
		if settings.has(_key) and (settings[_key] is int or settings[_key] is float):
			lod[_key] = float(settings[_key])
	# 取出设置里的情绪调制段,可能不存在 .
	var _mod: Variant = settings.get("modulation", null)
	if _mod is Dictionary:
		# 指向本实例的分档调制字典,下面把合法数值写进去 .
		var _target: Dictionary = lod["modulation"]
		# 逐个读取怒气走速加成,恐惧走速调制和怒气闲逛半径加成 .
		for _key in ["angerSpeedBonus", "fearSpeedBonus", "angerWanderRadiusBonus"]:
			if (_mod as Dictionary).has(_key) \
					and ((_mod as Dictionary)[_key] is int or (_mod as Dictionary)[_key] is float):
				_target[_key] = float((_mod as Dictionary)[_key])


# 兼容旧调用和测试的入口，移动和思考各跑一次。
func Tick(delta: float) -> void:
	TickMotion(delta)
	TickThink()


# 移动相位,每帧都跑,迈完这一步,推进状态时间和重算与站桩计时 .
func TickMotion(delta: float) -> void:
	if world == null or cell.x < 0:
		return
	stateTime += delta
	thinkDelta += delta
	TickHeroSight()
	# 战斗中或眩晕中不迈步也不跑计时,直接等下一帧 .
	if BattleRunning() or IsStunned():
		return
	AdvanceStep(delta)
	UpdateWorkVisual()
	repath -= delta
	idle -= delta
	actLeft -= delta


# 思考相位,可分帧调用,组上下文,问 AI,再按动作推进 .
func TickThink() -> void:
	if world == null or cell.x < 0:
		return
	if BattleRunning() or IsStunned():
		thinkDelta = 0.0
		return
	# 取走这一拍攒下的思考时长,并立刻清零累计 .
	var _thinkDt := thinkDelta
	thinkDelta = 0.0
	# 默认不询问 AI,只有到了当前档位的决策节拍才问 .
	var _reply := {}
	if ShouldAsk(_thinkDt):
		_reply = Ask()
	if not _reply.is_empty():
		# 取出 AI 回复的状态名,空串表示不切换状态 .
		var _state := str(_reply.get("state", ""))
		# 取出 AI 回复的动作字典,不是字典时保持空动作 .
		var _action: Dictionary = {}
		if _reply.get("action") is Dictionary:
			_action = _reply.get("action")
		# 只有状态名或动作类别真的变了才进入新状态（动作名按小写归一后比较，和 kind 同口径）.
		if not _state.is_empty() and (_state != state \
				or str(_action.get("action", "")).to_lower().strip_edges() != kind):
			Enter(_state, _action)
	if state.is_empty():
		StopWalk()
		return
	# 按动作类别分派到对应的每帧执行函数,先处理移动和追踪类 .
	match kind:
		"wander":
			TickWander()
		"chase":
			TickChase()
		"engage":
			TickEngage()
		"home":
			TickHome()
		# 定点,逃离和跟随动作各自推进 .
		"goto":
			TickGoto()
		"flee":
			TickFlee()
		"follow":
			TickFollow()
		# 巡逻与驻点动作 .
		"patrolroute":
			TickPatrol()
		"guardpoint":
			TickGuard()
		"face":
			TickFace()
		# 转向和定时生活动作,坐睡工作吃用物件共用定时逻辑 .
		"sit":
			TickTimed(SIT_DURATION_DEFAULT)
		"sleep":
			TickTimed(SLEEP_DURATION_DEFAULT)
		"work":
			TickTimed(WORK_DURATION_DEFAULT)
		# 进食,用物件与对话动作 .
		"eat":
			TickTimed(EAT_DURATION_DEFAULT)
		"useobject":
			TickTimed(OBJECT_DURATION_DEFAULT)
		"talk":
		# 怪没有对话对象,转向主角站住, NPC 的 talk 在 WorldView 里发对话请求 .
			TickFace()
		_:
		# wait / skip / pass / none 或不认识的动作,剩下的路不走了,这一格迈完就站住 .
			StopWalk()


# ---- LOD 决策节拍 ----

# 近档每帧都问,间隔为 0,远档按远档间隔问 .
func ShouldAsk(delta: float) -> bool:
	# 先算当前视野档位对应的决策间隔 .
	var _interval := DecisionInterval()
	if _interval <= 0.0:
		return true
	askAcc += delta
	if askAcc < _interval:
		return false
	askAcc = 0.0
	return true


# 返回当前档位的决策间隔,单位秒 .
func DecisionInterval() -> float:
	# 先判定当前离英雄是近档还是远档 .
	var _near := ViewTierNear()
	if not bool(lod.get("enabled", LOD_ENABLED_DEFAULT)):
		return 0.0
	if _near:
		return maxf(float(lod.get("nearDecisionInterval", LOD_NEAR_INTERVAL_DEFAULT)), 0.0)
	return maxf(float(lod.get("farDecisionInterval", LOD_FAR_INTERVAL_DEFAULT)), 0.0)


# 视野档位,0 表示近档,在视野内或滞回内,1 表示远档 .
func ViewTierNear() -> bool:
	# 看世界接口有没有提供视野档位回调 .
	var _raw: Variant = world.get("ViewTier") if world != null else null
	if not (_raw is Callable) or not (_raw as Callable).is_valid():
		return true
	# 把当前格和上一拍档位交给视图侧判定,0 表示近档 .
	var _tier := int((_raw as Callable).call(cell, viewNear))
	viewNear = _tier == 0
	return viewNear


# 出图或死亡或离开活跃窗,把迈到一半的脚收回格心,别让棋子停在两格之间 .
func Dispose() -> void:
	WorkVisualExit()
	ResetHeroSight()
	if world != null:
		SnapToken()
	# 清空路线和迈步进度,结束本实例对世界对象的引用 .
	path.clear()
	pathI = 0
	stepTo = Vector2i(-1, -1)
	stepT = 0.0
	stepDur = 0.0
	thinkDelta = 0.0
	world = null


# 是否正在迈步移动 .
func IsMoving() -> bool:
	return stepTo.x >= 0


# 返回当前所在格 .
func Cell() -> Vector2i:
	return cell


# 返回当前对外状态名 .
func State() -> String:
	return state


# 返回当前动作类别 .
func Kind() -> String:
	return kind


# ---- 动作执行 ----

# 闲逛,在出生格半径内挑一格走过去,到了歇一下再挑下一格 .
func TickWander() -> void:
	if IsMoving() or idle > 0.0:
		return
	# 按锚点挑一个闲逛落点,锚点缺省是出生格 .
	var _target := PickWanderCell(str(action.get("anchor", "home")))
	if _target.x < 0:
		idle = RETRY_SECONDS
		return
	# 校验到闲逛落点的路线是否可走 .
	var _walk := ValidPath(_target)
	if _walk.is_empty():
		idle = RETRY_SECONDS
		return
	StartPath(_walk)


# 追踪,按节拍重算到目标贴身圈的路线 .
func TickChase() -> void:
	TickApproach(CHASE_STOP_DEFAULT)


# 跟随,跟目标保持 stop 距离,不顶上去开战,开战只有 engage 会发起 .
func TickFollow() -> void:
	TickApproach(FOLLOW_STOP_DEFAULT)


# 追踪和跟随共用实现,朝目标贴身圈走,够近就收脚 .
func TickApproach(stopDefault: float) -> void:
	if IsMoving():
		return
	# 取当前要靠近的目标格 .
	var _targetCell := TargetCell()
	if _targetCell.x < 0:
		StopWalk()
		return
	# 已经进入停步距离就收脚,没到重算节拍就等一等 .
	if Vector2(_targetCell - cell).length() <= Param("stop", stopDefault):
		StopWalk()
		return
	if repath > 0.0:
		return
	repath = maxf(Param("repath", CHASE_REPATH_DEFAULT), 0.05)
	# 在目标贴身一圈里挑离自己最近的空地 .
	var _target := PickApproachCell(_targetCell)
	if _target.x < 0:
		return
	# 校验到贴身落点的路线是否可走 .
	var _walk := ValidPath(_target)
	if not _walk.is_empty():
		chaseTarget = _targetCell
		StartPath(_walk)


# 清掉正在看英雄的状态,新玩家角色挂上来时先让下一次视野检查重发进入事件 .
func ResetHeroSight() -> void:
	if watchingHero and world != null and world.SightChanged.is_valid():
		world.SightChanged.call(obj, false, self)
	watchingHero = false


# 英雄进出视野,只发消息不驱动 AI,玩家角色的遭遇模块据此唤醒或休眠 .
func TickHeroSight() -> void:
	if world == null or cell.x < 0:
		return
	# 取英雄所在格,拿不到就跳过这次视野检查 .
	var _hero := HeroCell()
	if _hero.x < 0:
		return
	# 取这件怪的视野半径 .
	var _radius := SightRadius()
	# 算英雄到自己的欧氏距离 .
	var _distance := Vector2(_hero - cell).length()
	if not watchingHero:
		if _distance <= _radius:
			watchingHero = true
			if world.SightChanged.is_valid():
				world.SightChanged.call(obj, true, self)
	# 已在看时超出半径加滞回才发离开事件 .
	elif _distance > _radius + SIGHT_EXIT_MARGIN:
		watchingHero = false
		if world.SightChanged.is_valid():
			world.SightChanged.call(obj, false, self)


# 取视野半径,优先物件自带值,再问 AI 服务,再问世界,最后用缺省 .
func SightRadius() -> float:
	if sightRadiusCached > 0.0:
		return sightRadiusCached
	# 先准备一个零值半径作为候选 .
	var _radius := 0.0
	# 优先读取物件数据里自带的视野半径 .
	var _explicit := float(obj.get("sightRadius", 0.0))
	if _explicit > 0.0:
		_radius = _explicit
	elif service != null and service.has_method("SightRadius"):
		_radius = float(service.SightRadius(ai))
	# 服务和物件都没给半径时再问世界接口,仍没有就用缺省 .
	if _radius <= 0.0 and world != null and world.SightRadius.is_valid():
		_radius = maxf(0.0, float(world.SightRadius.call()))
	if _radius <= 0.0:
		_radius = SIGHT_RADIUS_DEFAULT
	sightRadiusCached = _radius
	return _radius


# 交战,还没贴上就继续追到共享一条边 .
func TickEngage() -> void:
	# 取交战目标当前所在格 .
	var _targetCell := TargetCell()
	if _targetCell.x < 0:
		return
	if absi(_targetCell.x - cell.x) + absi(_targetCell.y - cell.y) > ENGAGE_RADIUS:
		TickEngageApproach(_targetCell)
		return
	StopWalk()
	if BattleRunning():
		return
	# AI 只追到贴身圈停步,开战由玩家角色身上的遭遇模块判定,AI 既不判也不发起战斗 .
	return


# 回家,走回本次追逐起点,没有追过就回出生格 .
func TickHome() -> void:
	# 取回家目标,优先回本次追逐起点 .
	var _target := HomeTarget()
	if cell == _target:
		StopWalk()
		return
	if IsMoving() or repath > 0.0:
		return
	repath = RETRY_SECONDS
	# 校验回家路线是否可走 .
	var _walk := ValidPath(_target)
	if not _walk.is_empty():
		StartPath(_walk)


# 回家目标,本次追逐有起点就回起点,没有才回出生格 .
func HomeTarget() -> Vector2i:
	return chaseOrigin if chaseOrigin.x >= 0 else home


# 出圈回收前回传,本次追逐有起点且还没回到起点时,瞬移到起点或最近的空格 .
func RecallBeforeDrop() -> bool:
	if world == null or chaseOrigin.x < 0 or cell == chaseOrigin:
		return false
	# 在追逐起点附近找一块可站的空格作为回传落点 .
	var _target := NearestFreeNear(chaseOrigin)
	if _target.x < 0:
		return false
	# 中途迈到一半的脚先收回格心,瞬移后棋子不会停在两格之间 .
	path.clear()
	pathI = 0
	stepTo = Vector2i(-1, -1)
	stepT = 0.0
	stepDur = 0.0
	# 让世界接口把棋子挪到落点,失败了就保留原位并返回假 .
	if not world.move.is_valid() or not bool(world.move.call(obj, cell, _target)):
		return false
	cell = _target
	SnapToken()
	idle = 0.0
	repath = 0.0
	return true


# 找起点周围最近的可站格,先查起点本身,再按切比雪夫环逐圈外扩 .
func NearestFreeNear(origin: Vector2i) -> Vector2i:
	if not world.CellFree.is_valid():
		return Vector2i(-1, -1)
	# 按切比雪夫半径从 0 开始逐圈向外搜索 .
	for _radius in range(RECALL_SEARCH_RADIUS + 1):
		# 记录当前这圈找到的最近空格 .
		var _best := Vector2i(-1, -1)
		# 记录最近空格到当前格的距离,初值取无穷大 .
		var _bestDist := INF
		# 纵向遍历这一圈包围盒的每一行 .
		for _dy in range(-_radius, _radius + 1):
			# 横向遍历这一圈包围盒的每一列 .
			for _dx in range(-_radius, _radius + 1):
				if maxi(absi(_dx), absi(_dy)) != _radius:
					continue
				# 算出候选格坐标 .
				var _cell := origin + Vector2i(_dx, _dy)
				if not bool(world.CellFree.call(_cell)):
					continue
				# 优先选离自己当前位置更近的空格 .
				var _dist := Vector2(_cell - cell).length()
				if _dist < _bestDist:
					_best = _cell
					_bestDist = _dist
		if _best.x >= 0:
			return _best
	return Vector2i(-1, -1)


# 多点巡逻,按点列循环走,每到一个点歇 wait 秒 .
func TickPatrol() -> void:
	if patrolPoints.is_empty():
		StopWalk()
		return
	if idle > 0.0:
		return
	# 取当前巡逻点作为这一趟的目标 .
	var _target: Vector2i = patrolPoints[patrolI]
	if Vector2(_target - cell).length() <= Param("arrive", 1.0):
		idle = Duration("wait", PATROL_WAIT_DEFAULT)
		patrolI = (patrolI + 1) % patrolPoints.size()
		return
	if IsMoving() or repath > 0.0:
		return
	repath = RETRY_SECONDS
	WalkToTarget(_target)


# 驻点,先走到点位站住,再警戒附近目标 .
func TickGuard() -> void:
	if actPoint.x < 0:
		StopWalk()
		return
	# 还没到驻点就按重试节拍走过去,到了就站住准备警戒 .
	if Vector2(actPoint - cell).length() > Param("arrive", 1.0):
		if IsMoving() or repath > 0.0:
			return
		repath = RETRY_SECONDS
		WalkToTarget(actPoint)
		return
	StopWalk()
	# 取当前目标格,用于驻点警戒朝向 .
	var _targetCell := TargetCell()
	if _targetCell.x >= 0 and Vector2(_targetCell - actPoint).length() <= Param("alert", GUARD_ALERT_DEFAULT):
		# 取当前格的棋子节点,没有就不转向 .
		var _token := Token()
		if _token != null:
			FaceToken(_token, _targetCell - cell)


# 转向,面向目标点或当前目标 .
func TickFace() -> void:
	StopWalk()
	# 先默认转向动作指定的点位 .
	var _target := actPoint
	if str(action.get("target", "actor")) == "actor" or _target.x < 0:
		_target = TargetCell()
	if _target.x < 0:
		return
	# 取当前格的棋子节点,没有就不转向 .
	var _token := Token()
	if _token != null:
		FaceToken(_token, _target - cell)


# 定时生活动作,坐或睡或工作或吃或用物件,可选点位先走过去,然后站住计时 .
func TickTimed(fallback: Vector2) -> void:
	if kind == "work" and actPoint.x < 0 and IsEliteMonster() \
			and world.WorkPoint.is_valid():
		# 向世界接口要这件怪的工作点位 .
		var _rawPoint: Variant = world.WorkPoint.call(obj)
		if _rawPoint is Vector2i:
			actPoint = _rawPoint
	if actPoint.x >= 0 and Vector2(actPoint - cell).length() > Param("arrive", 1.0):
		if IsMoving() or repath > 0.0:
			return
		repath = RETRY_SECONDS
		WalkToTarget(actPoint)
		return
	# 到达点位或无需移动后站住,继续走剩余的定时动作时长 .
	StopWalk()
	if actLeft <= 0.0:
		if kind == "work" and not workDone:
			workDone = true
			if world.ConsumeResource.is_valid():
				world.ConsumeResource.call(obj)
		actLeft = Duration("duration", fallback)


# 走到目标格并开始行走,返回是否成功 .
func WalkToTarget(target: Vector2i) -> bool:
	if target.x < 0:
		return false
	# 校验到目标格的路线是否可走 .
	var _walk := ValidPath(target)
	if _walk.is_empty():
		return false
	StartPath(_walk)
	return true


# 从动作属性里取格子坐标,x 和 y 必须是写死的数字 .
func PointOf(action: Dictionary) -> Vector2i:
	# 读取动作属性里的横坐标原始值 .
	var _rawX: Variant = action.get("x", null)
	# 读取动作属性里的纵坐标原始值 .
	var _rawY: Variant = action.get("y", null)
	if (_rawX is int or _rawX is float) and (_rawY is int or _rawY is float):
		return Vector2i(roundi(float(_rawX)), roundi(float(_rawY)))
	return Vector2i(-1, -1)


# 从动作属性里取点列,支持坐标数组或带 x y 的字典数组 .
func PointsFromProps(action: Dictionary) -> Array:
	# 收集解析出来的所有点 .
	var _out: Array = []
	# 读取点列属性原始值,缺省是空数组 .
	var _raw: Variant = action.get("points", [])
	if not (_raw is Array):
		return _out
	# 逐个解析点列里的每一项 .
	for _item in _raw:
		if _item is Array and (_item as Array).size() >= 2:
			# 这一项是坐标数组,按前两个数字解析 .
			var _pair: Array = _item
			if (_pair[0] is int or _pair[0] is float) and (_pair[1] is int or _pair[1] is float):
				_out.append(Vector2i(roundi(float(_pair[0])), roundi(float(_pair[1]))))
		elif _item is Dictionary:
			# 这一项是字典,复用单点解析取坐标 .
			var _point := PointOf(_item)
			if _point.x >= 0:
				_out.append(_point)
	return _out


# goto 动作,走到属性指定的格子,进入到达半径就站住,路不通时原地按节拍重试 .
func TickGoto() -> void:
	if gotoTarget.x < 0:
		StopWalk()
		return
	# 进入到达半径就站住,否则按重试节拍重新寻路 .
	if Vector2(gotoTarget - cell).length() <= Param("arrive", GOTO_ARRIVE_DEFAULT):
		StopWalk()
		return
	if IsMoving() or repath > 0.0:
		return
	repath = RETRY_SECONDS
	# 校验到 goto 目标格的路线是否可走 .
	var _walk := ValidPath(gotoTarget)
	if not _walk.is_empty():
		StartPath(_walk)


# 逃离,没在走时挑一个离威胁更远,图内可站,离自己 8 到 12 格的格子走过去 .
func TickFlee() -> void:
	if IsMoving():
		return
	# 取威胁所在格作为逃离参照 .
	var _threat := TargetCell()
	if _threat.x < 0:
		return
	# 挑一个比当前位置更远离威胁的落点 .
	var _target := PickFleeCell(_threat)
	if _target.x < 0:
		repath = RETRY_SECONDS
		return
	# 校验到逃离落点的路线是否可走 .
	var _walk := ValidPath(_target)
	if _walk.is_empty():
		repath = RETRY_SECONDS
		return
	StartPath(_walk)


# 挑选逃离落点,在 8 到 12 格的圆环里随机抽一批候选,取离威胁比现在更远里最远的那个 .
func PickFleeCell(threat: Vector2i) -> Vector2i:
	if not world.CellFree.is_valid():
		return Vector2i(-1, -1)
	# 记录目前最远的候选格 .
	var _best := Vector2i(-1, -1)
	# 记录当前格到威胁的距离作为基准 .
	var _bestFar := Vector2(threat - cell).length()
	# 在圆环里随机抽这么多次候选 .
	for _attempt in range(FLEE_ATTEMPTS):
		# 随机抽一个方向角 .
		var _angle := rng.randf_range(0.0, TAU)
		# 随机抽一个逃离距离 .
		var _radius := rng.randf_range(FLEE_RADIUS_MIN, FLEE_RADIUS_MAX)
		# 按极坐标算出候选落点格 .
		var _cell := cell + Vector2i(roundi(cos(_angle) * _radius), roundi(sin(_angle) * _radius))
		if not bool(world.CellFree.call(_cell)):
			continue
		# 比较候选格到威胁的距离是否更远 .
		var _far := Vector2(_cell - threat).length()
		if _far > _bestFar:
			_best = _cell
			_bestFar = _far
	return _best


# ---- 迈步 ----

# 进入新状态,切动作类别,重置计时和本次随机值,准备生活动作参数 .
func Enter(state: String, action: Dictionary) -> void:
	WorkVisualExit()
	self.state = state
	stateTime = 0.0
	# 记住切换前的动作类别,给追逐起点判定用 .
	var _previousKind := kind
	kind = str(action.get("action", FALLBACK_KIND)).to_lower().strip_edges()
	if kind.is_empty():
		kind = FALLBACK_KIND
	UpdateChaseOrigin(_previousKind)
	self.action = action
	idle = 0.0
	repath = 0.0
	# goto 的目标格跟着动作走,换状态或换动作一律清掉,新动作进状态时再定 .
	gotoTarget = Vector2i(-1, -1)
	if kind == "goto":
		gotoTarget = GotoCellFromProps()
	# 生活动作的进状态参数,巡逻点列,驻点,转向点,定时动作和本次随机值 .
	patrolPoints.clear()
	patrolI = 0
	actPoint = Vector2i(-1, -1)
	actLeft = 0.0
	# 摇一次本次状态的随机值,再按动作类别准备生活参数 .
	stateRoll = rng.randf()
	match kind:
		"patrolroute":
			patrolPoints = PointsFromProps(self.action)
		"guardpoint":
			actPoint = PointOf(self.action)
		"face":
			actPoint = PointOf(self.action)
		"sit":
			# 坐下,睡觉和工作都先记下目标点与时长,工作额外清掉已结算标记 .
			actPoint = PointOf(self.action)
			actLeft = Duration("duration", SIT_DURATION_DEFAULT)
		"sleep":
			actPoint = PointOf(self.action)
			actLeft = Duration("duration", SLEEP_DURATION_DEFAULT)
		"work":
			actPoint = PointOf(self.action)
			actLeft = Duration("duration", WORK_DURATION_DEFAULT)
			workDone = false
		# 进食和使用物件同样记下目标点与对应时长 .
		"eat":
			actPoint = PointOf(self.action)
			actLeft = Duration("duration", EAT_DURATION_DEFAULT)
		"useobject":
			actPoint = PointOf(self.action)
			actLeft = Duration("duration", OBJECT_DURATION_DEFAULT)
	# 剩下的旧路作废,已经迈出去的那一步不硬收,走完这格再听新状态的 .
	path.clear()
	pathI = 0


# 追逐起点只在进入一条新的追逐时快照,离开追逐和交战时清空 .
func UpdateChaseOrigin(previousKind: String) -> void:
	if kind == "chase":
		if chaseOrigin.x < 0 or (previousKind != "chase" and previousKind != "engage"):
			chaseOrigin = cell
		return
	if kind == "engage" or kind == "home":
		return
	chaseOrigin = Vector2i(-1, -1)


# 从动作属性里取 goto 目标格,x 和 y 必须是写死的数字,区间随机对点位没意义按没给处理 .
func GotoCellFromProps() -> Vector2i:
	return PointOf(action)


# 开始走一条路线,首元素必须是脚下这格 .
func StartPath(walk: Array) -> void:
	if walk.size() < 2:
		return
	path = walk
	pathI = 0
	BeginStep(path[1])


# 开始迈出一步,按格间像素距离和当前速度算出整步时长 .
func BeginStep(toCell: Vector2i) -> void:
	stepTo = toCell
	stepT = 0.0
	# 先给一个缺省格距,世界侧能算实际像素距离时再覆盖 .
	var _dist := 98.0
	if world.StepPixels.is_valid():
		_dist = maxf(float(world.StepPixels.call(cell, toCell)), 1.0)
	stepDur = maxf(_dist / maxf(Speed(), 1.0), 0.04)


# 推进当前这一步,屏幕位置按棋子实际尺寸在两端插值,到点才落账 .
func AdvanceStep(delta: float) -> void:
	if stepTo.x < 0:
		return
	stepT += delta
	# 算出这一步的插值进度,范围 0 到 1 .
	var _frac := clampf(stepT / maxf(stepDur, 0.001), 0.0, 1.0)
	# 取当前格的棋子节点,用来摆屏幕位置 .
	var _token := Token()
	if _token != null:
		# 取棋子尺寸,用于按格心换算屏幕坐标 .
		var _size: Vector2 = _token.size
		_token.position = Pos(cell, _size).lerp(Pos(stepTo, _size), _frac)
		FaceToken(_token, stepTo - cell)
	if stepT < stepDur:
		return
	if world.move.is_valid() and bool(world.move.call(obj, cell, stepTo)):
		cell = stepTo
		pathI += 1
	else:
		# 落脚点被别的物件或怪抢了,这一步作废,站一会儿再重算 .
		StopWalk()
		stepTo = Vector2i(-1, -1)
		stepT = 0.0
		SnapToken()
		repath = RETRY_SECONDS
		return
	# 落脚后重新取一次棋子,把它对齐到新格心 .
	var _after := Token()
	if _after != null:
		_after.position = Pos(cell, _after.size)
	stepTo = Vector2i(-1, -1)
	stepT = 0.0
	if pathI + 1 < path.size():
		# 追人途中目标换格,这一步走完就作废剩余路径,下一步按新目标重算,
		# 不然会闷头把整条旧路走完,人早拐弯了它才反应过来 .
		if (kind == "chase" or kind == "engage") and TargetCell() != chaseTarget:
			path.clear()
			pathI = 0
			return
		BeginStep(path[pathI + 1])
	# 走到路线尽头就清空路径,闲逛动作再按停顿规则歇一会儿 .
	else:
		path.clear()
		pathI = 0
		if kind == "wander":
			idle = WALK_LOGIC.PauseSeconds(rng, action, WANDER_PAUSE_DEFAULT)


# 不再迈新步,清空当前路线 .
func StopWalk() -> void:
	path.clear()
	pathI = 0


# 把棋子收回脚下格心,只在不该继续插值时用,比如销毁或换图 .
func SnapToken() -> void:
	# 取当前格的棋子节点 .
	var _token := Token()
	if _token != null:
		_token.position = Pos(cell, _token.size)


# ---- 选点与寻路 ----

# 在出生格半径内的空地里随机挑一个闲逛点 .
func PickWanderCell(anchor := "home") -> Vector2i:
	if not world.CellFree.is_valid():
		return Vector2i(-1, -1)
	# 取带怒气加成的闲逛半径 .
	var _radius := WanderRadius()
	# 锚点不是当前位置时以出生格为圆心 .
	var _origin := home if anchor != "current" else cell
	return WALK_LOGIC.PickWanderCell(rng, _origin, _radius, world.CellFree)


# 在目标周围八方邻格里找离自己最近的一块空地 .
func PickApproachCell(hero: Vector2i) -> Vector2i:
	if not world.CellFree.is_valid():
		return Vector2i(-1, -1)
	# 记录目前找到的最近空地 .
	var _best := Vector2i(-1, -1)
	# 记录最近空地的距离,初值取无穷大 .
	var _bestDist := INF
	# 遍历目标周围八方邻格 .
	for _offset: Vector2i in AROUND:
		# 算出邻格坐标 .
		var _cell := hero + _offset
		if not bool(world.CellFree.call(_cell)):
			continue
		# 选离自己当前位置更近的空地 .
		var _dist := Vector2(_cell - cell).length()
		if _dist < _bestDist:
			_best = _cell
			_bestDist = _dist
	return _best


# 交战未贴边,朝目标正交邻格里最近的空格走,不按追踪的停步圈收脚 .
func TickEngageApproach(targetCell: Vector2i) -> void:
	if IsMoving() or repath > 0.0:
		return
	repath = maxf(Param("repath", CHASE_REPATH_DEFAULT), 0.05)
	# 在目标正交邻格里挑离自己最近的空地 .
	var _target := PickEdgeCell(targetCell)
	if _target.x < 0:
		return
	# 校验到贴边落点的路线是否可走 .
	var _walk := ValidPath(_target)
	if not _walk.is_empty():
		chaseTarget = targetCell
		StartPath(_walk)


# 在目标正交邻格里找离自己最近的空地 .
func PickEdgeCell(target: Vector2i) -> Vector2i:
	if not world.CellFree.is_valid():
		return Vector2i(-1, -1)
	# 记录目前找到的最近空地 .
	var _best := Vector2i(-1, -1)
	# 记录最近空地的距离,初值取无穷大 .
	var _bestDist := INF
	# 遍历目标周围四个正交邻格 .
	for _offset: Vector2i in EDGE:
		# 算出邻格坐标 .
		var _cell := target + _offset
		if not bool(world.CellFree.call(_cell)):
			continue
		# 选离自己当前位置更近的空地 .
		var _dist := Vector2(_cell - cell).length()
		if _dist < _bestDist:
			_best = _cell
			_bestDist = _dist
	return _best


# 校验寻路结果,起点必须是脚下这格,沿途每格都必须可站 .
func ValidPath(toCell: Vector2i) -> Array:
	if not world.path.is_valid() or not world.CellFree.is_valid():
		return []
	# 向世界接口要一条从脚下到目标格的路线 .
	var _raw: Variant = world.path.call(cell, toCell)
	if not (_raw is Array):
		return []
	# 确认返回的是数组后再逐步检查 .
	var _walk: Array = _raw
	if _walk.size() < 2 or _walk[0] != cell:
		return []
	# 从第二格开始检查每一步是否可站 .
	for _i in range(1, _walk.size()):
		# 取出路线上的下一格 .
		var _step: Vector2i = _walk[_i]
		if not bool(world.CellFree.call(_step)):
			return []
	return _walk


# ---- 取数 ----

# 向 AI 服务询问这一刻的意图,服务不可用时返回空字典 .
func Ask() -> Dictionary:
	# 优先用注入的 AI 服务,没有再用全局单例 .
	var _service = self.service
	if _service == null:
		if not AIMgr.IsLive():
			return {}
		_service = AIMgr.Instance
	if _service == null or not _service.has_method("ChooseIntent"):
		return {}
	# 把当前角色信息和上下文交给 AI 服务要意图 .
	var _reply = _service.ChooseIntent(Actor(), Ctx())
	return _reply if _reply is Dictionary else {}


# 组装喂给 AI 的当前角色信息 .
func Actor() -> Dictionary:
	return {
		"uid": uid,
		"name": str(obj.get("name", "monster")),
		"side": "enemy",
		"ai": ai,
		"hp": 1.0,
		"maxHp": 1.0,
	}


# 只喂行为树需要的字段,距离一律按格算欧氏距离,和鸟的 actorDist 算法一致 .
func Ctx() -> Dictionary:
	# 取当前目标格用来算距离 .
	var _targetCell := TargetCell()
	# 默认目标距离为未知的无限远 .
	var _actorDist := HERO_UNKNOWN_DIST
	if _targetCell.x >= 0 and cell.x >= 0:
		_actorDist = Vector2(_targetCell - cell).length()
	# 追逐范围按本次追逐起点到目标算,没有起点按 0,让 chaseFar 自然落空 .
	var _chaseDist := 0.0
	if chaseOrigin.x >= 0 and _targetCell.x >= 0:
		_chaseDist = Vector2(_targetCell - chaseOrigin).length()
	# 回家途中按本次追逐起点算,行为树的 homeNear 要能在起点落地,不能一直按出生格 .
	var _homeAnchor := HomeTarget() if kind == "home" else home
	# 默认回家距离为未知的无限远 .
	var _homeDist := HERO_UNKNOWN_DIST
	if _homeAnchor.x >= 0 and cell.x >= 0:
		_homeDist = Vector2(_homeAnchor - cell).length()
	# 默认 goto 点距离为未知的无限远 .
	var _pointDist := POINT_UNKNOWN_DIST
	if gotoTarget.x >= 0 and cell.x >= 0:
		_pointDist = Vector2(gotoTarget - cell).length()
	# 组装上下文,先放入目标,追逐,回家,定点距离,状态时间等数值 .
	return {
		"round": 0,
		"inRain": bool(world.InRain.call(cell)) if world != null and world.InRain.is_valid() else false,
		"actorDist": _actorDist,
		"chaseDist": _chaseDist,
		"homeDist": _homeDist,
		"pointDist": _pointDist,
		"stateTime": stateTime,
		# 当前对外状态名,只读镜像,守卫式行为树用它记录阶段过渡 .
		"selfState": state,
		"hour": CtxHour(),
		"isDay": CtxIsDay(),
		"roll": stateRoll,
		"gold": WorldGold(),
		# 再放入时钟,昼夜,随机值,金币,背包,任务和空的敌我列表 .
		"items": WorldItems(),
		"quests": WorldQuests(),
		"enemies": [],
		"allies": [],
		"data": null,
	}


# 上下文小时数,取顶部时钟的小数小时,范围 0 到 24 .
func CtxHour() -> float:
	if not world.NowHour.is_valid():
		return DEFAULT_HOUR
	# 向世界接口要当前小数小时 .
	var _raw: Variant = world.NowHour.call()
	if _raw is int or _raw is float:
		# 转成浮点数并检查是否落在合法范围 .
		var _hour := float(_raw)
		if _hour >= 0.0 and _hour <= 24.0:
			return _hour
	return DEFAULT_HOUR


# 上下文是否白天,和顶部时钟走同一条昼夜判定 .
func CtxIsDay() -> bool:
	if not world.IsDay.is_valid():
		return true
	return bool(world.IsDay.call())


# 上下文金币数,走世界接口的 gold,由视图灌入 DataMgr 的金币 .
func WorldGold() -> int:
	if world == null or not world.gold.is_valid():
		return 0
	return int(world.gold.call())


# 上下文背包和任务状态,由世界侧每拍缓存后提供 .
func WorldItems() -> Dictionary:
	if world != null and world.items.is_valid():
		# 向世界接口要当前背包字典 .
		var _raw: Variant = world.items.call()
		if _raw is Dictionary:
			return _raw
	return {}


# 世界侧缓存的当前任务状态字典 .
func WorldQuests() -> Dictionary:
	if world != null and world.quests.is_valid():
		# 向世界接口要当前任务字典 .
		var _raw: Variant = world.quests.call()
		if _raw is Dictionary:
			return _raw
	return {}


# 读取动作参数,数字直接用,区间数组就随机取一个值 .
func Param(name: String, fallback: float) -> float:
	# 读取动作里该参数名的原始值 .
	var _raw: Variant = action.get(name, null)
	if _raw is Array and (_raw as Array).size() >= 2:
		return rng.randf_range(float((_raw as Array)[0]), float((_raw as Array)[1]))
	if _raw is int or _raw is float:
		return float(_raw)
	return fallback


# 读取时长类参数,比如停顿时间,缺省值本身是 [min,max] 区间 .
func Duration(name: String, fallback: Vector2) -> float:
	# 读取动作里该时长参数的原始值 .
	var _raw: Variant = action.get(name, null)
	if _raw is Array and (_raw as Array).size() >= 2:
		return rng.randf_range(float((_raw as Array)[0]), float((_raw as Array)[1]))
	if _raw is int or _raw is float:
		return float(_raw)
	return rng.randf_range(fallback.x, fallback.y)


# 迈步速度,等于动作基础速度乘以情绪调制乘数 .
func Speed() -> float:
	return SpeedBase() * EmotionSpeedMult(Actor())


# 迈步速度的动作取值段,行为树 speed 参数优先,没写就按动作类别取缺省 .
func SpeedBase() -> float:
	match kind:
		"wander":
			return Param("speed", WANDER_SPEED_DEFAULT)
		"chase", "engage":
			return Param("speed", CHASE_SPEED_DEFAULT)
		"goto":
			return Param("speed", GOTO_SPEED_DEFAULT)
		# 逃离,跟随和回家各有缺省速度,其他未知动作按追逐速度兜底 .
		"flee":
			return Param("speed", FLEE_SPEED_DEFAULT)
		"follow":
			return Param("speed", FOLLOW_SPEED_DEFAULT)
		"home":
			return Param("speed", HOME_SPEED_DEFAULT)
		_:
			return CHASE_SPEED_DEFAULT


# 闲逛半径,动作 radius 缺省 3,怒气高时再加成,怒气按 0 到 100 换算成 0 到 1 的比例 .
func WanderRadius() -> int:
	# 取情绪调制参数字典 .
	var _mod: Dictionary = lod.get("modulation", {})
	# 取动作半径并四舍五入,至少保证 1 格 .
	var _radius := maxi(int(roundf(Param("radius", WANDER_RADIUS_DEFAULT))), 1)
	_radius += int(roundf(EmotionNorm(Actor(), "angry")
		* float(_mod.get("angerWanderRadiusBonus", MOD_ANGER_RADIUS_DEFAULT))))
	return maxi(_radius, 1)


# ---- 情绪调制 ----

# 把情绪值换算成 0 到 1 的比例,AIMgr 没装或无情绪层或无该情绪时返回 0,乘数恒为 1 行为不变 .
func EmotionNorm(actor: Dictionary, name: String) -> float:
	if not AIMgr.IsLive():
		return 0.0
	# 向 AI 单例要当前角色的情绪值字典 .
	var _values: Dictionary = AIMgr.Instance.EmotionValues(actor)
	return clampf(float(_values.get(name, 0.0)) / 100.0, 0.0, 1.0)


# 情绪调制后的走速乘数,1 加怒气乘加成 加恐惧乘减成,不低于速度底线防负 .
func EmotionSpeedMult(actor: Dictionary) -> float:
	# 取情绪调制参数字典 .
	var _mod: Dictionary = lod.get("modulation", {})
	# 走速乘数从 1 起算,再叠加怒气和恐惧的调制 .
	var _mult := 1.0 \
		+ EmotionNorm(actor, "angry") * float(_mod.get("angerSpeedBonus", MOD_ANGER_SPEED_DEFAULT)) \
		+ EmotionNorm(actor, "fear") * float(_mod.get("fearSpeedBonus", MOD_FEAR_SPEED_DEFAULT))
	return maxf(_mult, EMOTION_SPEED_FLOOR)


# 取英雄当前所在格,世界侧不可用时返回无效格 .
func HeroCell() -> Vector2i:
	if not world.HeroCell.is_valid():
		return Vector2i(-1, -1)
	# 向世界接口要英雄所在格 .
	var _raw: Variant = world.HeroCell.call()
	return _raw if _raw is Vector2i else Vector2i(-1, -1)


# 取当前目标格,优先问世界接口,按物件 target kind 解析,否则退回英雄格 .
func TargetCell() -> Vector2i:
	if world != null and world.TargetCell.is_valid():
		# 先问世界接口这件怪的目标格 .
		var _raw: Variant = world.TargetCell.call(obj)
		if _raw is Vector2i:
			return _raw
	return HeroCell()


# 判断目标是否为玩家,野怪默认打玩家 .
func IsPlayerTarget() -> bool:
	if world != null and world.TargetIsPlayer.is_valid():
		return bool(world.TargetIsPlayer.call(obj))
	# 世界接口没给结果时退回读物件的目标类别 .
	var _kind := str(obj.get("targetKind", "")).strip_edges()
	if _kind.is_empty() and IsEliteMonster():
		return false
	return _kind.is_empty() or _kind == "player"


# 精英怪按队伍类型识别（teamKind=elite），不按行为树名字判断。
func IsEliteMonster() -> bool:
	return str(obj.get("teamKind", "")).strip_edges() == "elite"


# 当前格是否被眩晕,是就暂停移动和思考 .
func IsStunned() -> bool:
	if not world.stunned.is_valid():
		return false
	return bool(world.stunned.call(cell))


# 当前是否有战斗在进行,战斗中暂停移动和思考 .
func BattleRunning() -> bool:
	if not world.BattleActive.is_valid():
		return false
	return bool(world.BattleActive.call())


# 更新工作表现,工作状态下让精灵摆动并挂上工字标记 .
func UpdateWorkVisual() -> void:
	if kind != "work":
		WorkVisualExit()
		return
	# 取当前格的棋子节点来挂工作标记 .
	var _token := Token()
	# 准备取棋子上的精灵节点做摆动 .
	var _sprite: TextureRect = null
	if _token != null:
		_sprite = _token.get_node_or_null("Sprite") as TextureRect
	if _token == null or _sprite == null:
		WorkVisualExit()
		return
	# 第一次挂到新棋子或新精灵时先清旧表现,记下精灵原始旋转和位置 .
	if workToken != _token or workSprite != _sprite:
		WorkVisualExit()
		workToken = _token
		workSprite = _sprite
		workBaseRotation = _sprite.rotation
		workBasePosition = _sprite.position
		# 先找有没有旧的工字标记,有就清掉重挂 .
		var _oldMark := _token.get_node_or_null("MonsterWorkMark") as Label
		if _oldMark != null:
			_oldMark.queue_free()
		# 新建工字标记标签,设置文字和描边后挂到棋子上 .
		var _mark := Label.new()
		_mark.name = "MonsterWorkMark"
		_mark.text = "工"
		_mark.add_theme_font_size_override("font_size", 12)
		# 设置工字标记的字号,颜色,描边,位置并忽略鼠标事件,再挂到棋子上 .
		_mark.add_theme_color_override("font_color", Color(1.0, 0.92, 0.6))
		_mark.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
		_mark.add_theme_constant_override("outline_size", 3)
		_mark.position = Vector2(_token.size.x * 0.5 - 12.0, -26.0)
		_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_token.add_child(_mark)
		workMark = _mark
	# 用状态时间算摆动相位,让工作动作左右轻摆 .
	var _phase := stateTime * 8.0
	_sprite.rotation = workBaseRotation + sin(_phase) * 0.035
	_sprite.position = workBasePosition + Vector2(0.0, absf(sin(_phase)) * 2.0)


# 退出工作表现,还原精灵旋转和位置并移除工字标记 .
func WorkVisualExit() -> void:
	if is_instance_valid(workSprite):
		workSprite.rotation = workBaseRotation
		workSprite.position = workBasePosition
	if is_instance_valid(workMark):
		workMark.queue_free()
	workToken = null
	workSprite = null
	workMark = null


# 取当前格上的棋子节点 .
func Token() -> Control:
	if not world.TokenAt.is_valid():
		return null
	# 向世界接口要这个格上的棋子节点 .
	var _raw: Variant = world.TokenAt.call(cell)
	return _raw as Control


# 把格坐标和棋子尺寸换算成屏幕位置 .
func Pos(cell: Vector2i, size: Vector2) -> Vector2:
	if not world.PosOf.is_valid():
		return Vector2.ZERO
	# 向世界接口要这个格心对应的屏幕坐标 .
	var _raw: Variant = world.PosOf.call(cell, size)
	return _raw if _raw is Vector2 else Vector2.ZERO


# 朝向和 NPC 同一套逻辑,只翻左右,同方向不重复写 .
func FaceToken(token: Control, step: Vector2i) -> void:
	# 按这一步的屏幕横向方向算朝向 .
	var _dir := WORLD_LOGIC.FacingDir(Vector2i.ZERO, step)
	if _dir == 0 or _dir == facing:
		return
	facing = _dir
	# 取棋子上的精灵节点来翻转左右 .
	var _sprite := token.get_node_or_null("Sprite") as TextureRect
	if _sprite != null:
		_sprite.flip_h = _dir > 0


# ---- 调试接口，测试用 ----

# 返回调试用的状态快照，测试读当前状态和路径进度。
func DebugState() -> Dictionary:
	return {
		"state": state,
		"kind": kind,
		"cell": cell,
		# 返回格子位置，追逐起点，移动路径和状态时间等调试字段。
		"home": home,
		"chaseOrigin": chaseOrigin,
		"moving": stepTo.x >= 0,
		"path": path.duplicate(),
		"pathI": pathI,
		"stateTime": stateTime,
	}
