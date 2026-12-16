extends Node2D

# 飞鸟的表现层,三张图(翅膀上举,平展,下垂)加扇翅节奏,高度,近大远小,迷雾和停歇.

# 翅膀上举那张贴图的资源路径.
const TEX_UP := "art/world/props/birdFlapUp.webp"
# 翅膀平展那张贴图的资源路径.
const TEX_SPREAD := "art/world/props/birdFlapSpread.webp"
# 翅膀下垂那张贴图的资源路径.
const TEX_DOWN := "art/world/props/birdFlapDown.webp"

# 鸟的显示缩放倍率,把 40 像素的图缩到约 78 地图像素,比地面树小一圈才不像巨鹰.
const BIRD_SCALE := 1.89
# 一个完整扇翅来回需要多少秒.
const FLAP_PERIOD := 0.34
# 扇翅不是一路扇到底,连着扇这么多下(随机下限)就收翅滑行.
const FLAP_BURST_MIN := 2
# 连续扇翅下数的随机上限.
const FLAP_BURST_MAX := 4
# 滑行至少多久再接着扇翅(秒).
const GLIDE_MIN := 3.0
# 滑行最长多久再接着扇翅(秒).
const GLIDE_MAX := 4.5
# 扇翅的时候向上爬,滑行的时候向下沉.
const CLIMB_PX := 14.0
# 滑行时每帧下沉的幅度(地图像素).
const SINK_PX := 8.0
# 扇翅和滑行攒出的起伏只允许在这个幅度内,防止扇久了看着像在飘走.
const ALT_LIMIT := 14.0
# 高度升降速率(地图像素每秒),从巡航高度压到落点或从地面爬回巡航都用它.
const ALT_RATE := 110.0
# 扇翅时身体跟着抖的幅度(地图像素).
const BOB_PX := 5.0
# 起伏换算成俯仰角度,压翅那一下头略低,举翅那一下头略抬.
const TILT_DEG := 5.0
# 出生时用这么久淡入(秒),免得凭空冒出来.
const FADE := 0.45
# 实测一个周期里各姿势占多长(加起来为 1).
const POSE_UP := 7.0 / 14.0
# 平展姿势在扇翅周期里占的比例.
const POSE_SPREAD_A := 1.0 / 14.0
# 下垂姿势在扇翅周期里占的比例.
const POSE_DOWN := 5.0 / 14.0
# 近大远小,大小看脚点离焦点多远,焦点最大,往四个屏幕边一路缩小,贴边和四角最小.
const DEPTH_NEAR := 1.25
# 离焦点最远时的缩放倍率.
const DEPTH_FAR := 0.60
# 离地这么高以上才吃满中心与贴边两档缩放,起飞和降落那一段按高度平滑收回.
const DEPTH_FULL_ALT := 60.0
# 停歇时鸟身比脚点抬高这么多,原点在鸟身,直接坐在脚点上会陷进地里.
const PERCH_LIFT := 24.0
# 定航线时判朝向的死区,看这一步的世界 X 分量占多大比例,不是看屏幕 x 减 y.
const FACE_MIN_SIN := 0.03
# 回翻的滞回,已经在朝的那一侧,世界 X 比例要超过这个数才认.
const FACE_HOLD_SIN := 0.06
# 两次翻转至少隔这么久(秒),再宽的死区也挡不住目标点在鸟两侧跳,这里直接限频,最坏约每 0.35 秒翻一下,不会连成闪烁.
const FACE_FLIP_GAP := 0.35
# 太短的一步没有方向可言(临近落点时目标点就在脚边),这一步不参与判朝向,和原来的像素门槛同一个意思.
const FACE_MIN_LEG := 8.0

# 是否在飞或停歇.
var active := false
# 朝向,正 1 向右,负 1 向左.
var heading := 1.0
# 距离下一次允许翻转还剩多久(秒).
var flipCd := 0.0
# 脚下那一点(地图像素,和立绘同一套世界坐标).
var ground := Vector2.ZERO
# 离脚点有多高(地图像素).
var alt := 0.0
# 扇翅和滑行攒出来的小起伏,以及停歇时那点抬高,起飞后缓动归零.
var lift := 0.0
# 停歇时的抬高量,从 0 缓动到停歇抬升值,起飞后缓动回 0.
var perchOff := 0.0
# 扇翅状态,这一串还剩几下,这一下扇到几成,滑行还剩多久.
var flapsLeft := 0
# 当前扇翅周期内的相位,范围 0 到 1.
var flapPhase := 0.0
# 当前滑行还剩多久(秒).
var glideLeft := 0.0
# 是否正在滑行.
var gliding := false
# 是否正停在落点上.
var perched := false
# 是否允许扇翅,停歇时关闭.
var flapEnabled := true
# 出生淡入进度,0 完全透明,1 完全显示.
var fade := 0.0
# 迷雾开关,鸟在没探索过的格子上必须整个藏起来,不然会像能穿透迷雾一样飘在黑雾上.
var FogOn := true
# 近大远小参数,脚点离焦点有多远,0 为焦点(最大),1 为屏幕边或已出画面(最小).
var DepthT := 0.5
# 当前迷雾透明度,0 完全隐藏,1 完全显示.
var fogA := 1.0
# 鸟的立绘精灵节点,三张贴图轮换着换.
var sprite: Sprite2D
# 翅膀上举贴图的缓存.
var texUp: Texture2D
# 翅膀平展贴图的缓存.
var texSpread: Texture2D
# 翅膀下垂贴图的缓存.
var texDown: Texture2D


# 节点就绪时加载三张贴图,创建精灵并设置初始缩放与隐藏.
func _ready() -> void:
	texUp = Kernel.Assets.LoadTexture(TEX_UP)
	texSpread = Kernel.Assets.LoadTexture(TEX_SPREAD)
	texDown = Kernel.Assets.LoadTexture(TEX_DOWN)
	sprite = Sprite2D.new()
	sprite.name = "Wings"
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# 三张图都是 28x41 的画布,鸟身在画布横向正中,centered 已经把画布对到节点原点上.
	# 这里只能给纵向偏移(脚差一点到底边),横向必须是 0,
	# 因为 flip h 是绕节点原点镜像的,横向偏多少,翻一下整只鸟就平移多少.
	# 原来写负 14 等于把鸟身放在原点左边,左右朝向差出约 53 像素,
	# 翻转那几帧就像凭空多出一个头,后来把横向偏移改成 0.
	sprite.offset = Vector2(0.0, -20.0)
	add_child(sprite)
	scale = Vector2(BIRD_SCALE, BIRD_SCALE)
	visible = false


# 起飞,把脚点钉在 ground,从地面附近开始飞.
func StartAt(ground: Vector2, dir: float) -> void:
	self.ground = ground
	heading = 1.0 if dir >= 0.0 else -1.0
	alt = 0.0
	lift = 0.0
	perchOff = 0.0
	perched = false
	flapEnabled = true
	# 淡入进度和滑行,扇翅计数都清零,接着开始新一轮扇翅.
	fade = 0.0
	gliding = false
	glideLeft = 0.0
	flapsLeft = 0
	# 出生时的朝向只按从画面哪一侧飞进来给个初值,允许第一段航线把它改对.
	flipCd = 0.0
	BeginBurst()
	active = true
	position = self.ground
	visible = true


# 飞行或停歇中.
func IsBusy() -> bool:
	return active


# 是否正停在落点上.
func IsPerched() -> bool:
	return perched


# 当前朝向,正 1 表示向右,负 1 表示向左.
func Heading() -> float:
	return heading


# 脚下那一点,判定格子,算落点,刷迷雾都用它,别用 position(那是抬起来之后的鸟身).
func GroundPoint() -> Vector2:
	return ground


# 离脚点的高度(地图像素).
func Altitude() -> float:
	return alt


# 设置朝向,并立刻加上翻转冷却,防止马上被目标点推回去.
func SetHeading(dir: float) -> void:
	heading = 1.0 if dir >= 0.0 else -1.0
	# 显式定过的朝向也算刚翻过,一小段时间内不许再被目标点推回去.
	flipCd = FACE_FLIP_GAP


# 定下这一段航线时把朝向改一次,同时带滞回和限频.
func FaceToward(leg: Vector2) -> void:
	# 这一步的长度,太短就没有方向可言,直接忽略.
	var _legLen := leg.length()
	if _legLen < FACE_MIN_LEG:
		return
	# 世界 X 比例等于 sin(与世界中轴或竖直方向的夹角),与航程远近无关.
	# 不用屏幕 x 减 y,那会让 X 已经减小但 Y 更负的盘旋段继续朝右.
	var _lateral := leg.x / _legLen
	# 正上或正下时世界 X 接近 0,这一步没有左右的结论,维持原朝向.
	if absf(_lateral) < FACE_MIN_SIN:
		return
	# 滞回,还在当前朝向这一侧(含中间带)就一律不动.
	if heading > 0.0:
		if _lateral > -FACE_HOLD_SIN:
			return
	elif _lateral < FACE_HOLD_SIN:
		return
	# 限频,刚翻过的这一小段里再怎么说都不翻.
	if flipCd > 0.0:
		return
	heading = 1.0 if _lateral > 0.0 else -1.0
	flipCd = FACE_FLIP_GAP


# 朝一个世界点飞,返回移动之后还差多远.
func MoveTowardPoint(target: Vector2, speed: float, delta: float) -> float:
	# 从当前脚点指向目标点的向量.
	var _to := target - ground
	# 到目标点的剩余距离.
	var _dist := _to.length()
	if _dist <= 0.001 or speed <= 0.0:
		return _dist
	# 这一帧实际能走的距离,不会越过目标点.
	var _step := minf(speed * delta, _dist)
	# 把移动距离换算成位移向量.
	var _travel := _to / _dist * _step
	ground += _travel
	return _dist - _step


# 缓动到某个高度(地图像素).
func HoldAltitude(alt: float, delta: float) -> void:
	self.alt = move_toward(self.alt, maxf(alt, 0.0), ALT_RATE * delta)


# 落到 pos(脚点),收翅,静止不动,层序交给外部按脚点 Y 排.
func PerchAt(pos: Vector2) -> void:
	ground = pos
	alt = 0.0
	lift = 0.0
	perched = true
	flapEnabled = false
	gliding = false
	glideLeft = 0.0
	flapsLeft = 0
	# 收翅那张图也可能被朝向翻过,走同一个入口.
	ApplyPose(texDown, 0.0)


# 从落点起飞,接回扇翅,抬高那一点缓动归零,高度由外部接着给.
func TakeOff() -> void:
	if not perched:
		return
	perched = false
	flapEnabled = true
	alt = 0.0
	BeginBurst()


# 栖息时把扇翅循环停掉,收翅的那张图由落地调用钉住.
func SetFlapEnabled(on: bool) -> void:
	flapEnabled = on
	if on and not gliding and flapsLeft <= 0:
		BeginBurst()


# 对象池回收,把飞行状态清干净,免得下次从池子里拿出来还带着上一趟的进度.
func OnPoolRelease() -> void:
	active = false
	perched = false
	flapEnabled = true
	# 停掉滑行与扇翅计数,高度和起伏也一并归零.
	gliding = false
	glideLeft = 0.0
	flapsLeft = 0
	alt = 0.0
	lift = 0.0
	# 复位停歇抬高,淡入,迷雾透明度和翻转冷却,最后隐藏节点.
	perchOff = 0.0
	fade = 0.0
	fogA = 1.0
	flipCd = 0.0
	DepthT = 0.5
	visible = false


# 开始新一次扇翅，随机初始相位和这一次要扇几下。
func BeginBurst() -> void:
	gliding = false
	glideLeft = 0.0
	flapPhase = randf() * 0.35
	flapsLeft = randi_range(FLAP_BURST_MIN, FLAP_BURST_MAX)


# 逐帧推进扇翅与高度的表现,没有可订阅的状态源.
func _process(delta: float) -> void:
	if not active:
		return
	flipCd = maxf(flipCd - delta, 0.0)
	fade = move_toward(fade, 1.0, delta / FADE)
	fogA = move_toward(fogA, 1.0 if FogOn else 0.0, delta * 6.0)
	modulate.a = fade * fogA
	# 近大远小,大小只认脚点离焦点多远,离地不足 DEPTH FULL ALT 时收回固定大小,
	# 所以停在树上的鸟和它站的那棵树一样大,树不缩.
	var _depth := lerpf(DEPTH_NEAR, DEPTH_FAR, clampf(DepthT, 0.0, 1.0))
	# 按高度在固定大小和远景大小之间插值,低于满高度时保持固定.
	var _near := lerpf(1.0, _depth, clampf(alt / DEPTH_FULL_ALT, 0.0, 1.0))
	scale = Vector2(BIRD_SCALE * _near, BIRD_SCALE * _near)
	if perched:
		# 停在树上就彻底不动,收翅那张图当折翅,俯仰归零.
		perchOff = move_toward(perchOff, PERCH_LIFT, ALT_RATE * delta)
		ApplyPose(texDown, 0.0)
		position = ground - Vector2(0.0, perchOff)
		return
	perchOff = move_toward(perchOff, 0.0, ALT_RATE * delta)
	if not flapEnabled:
		ApplyPose(texSpread, 0.0)
	elif gliding:
		# 滑行,收着翅膀平展不动,慢慢向下沉.
		lift = clampf(lift - SINK_PX * delta, -ALT_LIMIT, ALT_LIMIT)
		glideLeft -= delta
		if glideLeft <= 0.0:
			BeginBurst()
		ApplyPose(texSpread, TILT_DEG * 0.35)
	else:
		# 扇翅,连着扇 3 到 5 下,每扇一下向上爬一点,身体跟着抖.
		flapPhase += delta / FLAP_PERIOD
		if flapPhase >= 1.0:
			flapPhase -= 1.0
			flapsLeft -= 1
			if flapsLeft <= 0:
				gliding = true
				glideLeft = randf_range(GLIDE_MIN, GLIDE_MAX)
		lift = clampf(lift + CLIMB_PX * delta, -ALT_LIMIT, ALT_LIMIT)
		ApplyPose(Pose(flapPhase), TILT_DEG * sin((flapPhase + 0.25) * TAU))
	# 扇翅时的上下抖动,滑行或停翅时归零.
	var _bob := sin(flapPhase * TAU) * BOB_PX if (flapEnabled and not gliding) else 0.0
	position = ground - Vector2(0.0, alt + lift + perchOff + _bob)


# 鸟只有一层立绘(Wings 精灵),换姿势和翻转必须一起写,朝向只认 heading 这一个状态,俯仰的符号也乘它,flip h 之后俯仰不反,身体和头才不会各朝一边.
func ApplyPose(tex: Texture2D, tiltDeg: float) -> void:
	if sprite == null:
		return
	sprite.texture = tex
	sprite.flip_h = heading < 0.0
	sprite.rotation = deg_to_rad(tiltDeg) * heading


# 按扇翅相位选择当前该显示哪张翅膀贴图.
func Pose(f: float) -> Texture2D:
	if f < POSE_UP:
		return texUp
	if f < POSE_UP + POSE_SPREAD_A:
		return texSpread
	if f < POSE_UP + POSE_SPREAD_A + POSE_DOWN:
		return texDown
	return texSpread
