extends Node2D

## 飞鸟的表现层：三张图（翅膀上举 / 平展 / 下垂）+ 扇翅节奏 + 高度 + 近大远小 + 迷雾 + 停歇。
##
## 扇翅的节拍照用户给的 14 帧原图实测：上举 7 帧、平展 1 帧、下垂 5 帧、再平展 2 帧，
## 所以一个周期是"举—展—垂—展"，上举那一段最长（翅膀收回来的行程慢），
## 往下压的那一段次长，两张平展只是过门、各占一两帧。
##
## 这里不再自己决定去哪、飞多久——鸟飞成什么样由 bird_brain 每帧驱动：
##   start_at(脚下点, 朝向) 起飞，之后每帧 move_toward_point() / hold_altitude()；
##   落地用 perch_at(脚下点)，再起飞用 take_off()，栖息时 set_flap_enabled(false)。
## 因此没有 finished 信号：一趟飞行的结束由外面的执行器说了算。
##
## 节点 position 是鸟身，ground_point() 是它脚下那一点，两者差一个 altitude()。

const TEX_UP := "art/world/props/birdFlapUp.webp"
const TEX_SPREAD := "art/world/props/birdFlapSpread.webp"
const TEX_DOWN := "art/world/props/birdFlapDown.webp"

## 40 像素的图放到 78 地图像素（原来 104，降了 25%，11-01 再缩 1/10 → 1.89）：
## 鸟在天上，比地面的树小一圈才不像一只巨鹰。
## 这一档 = 画面正中间那只鸟的大小；贴下沿放大到 ×DEPTH_NEAR、贴上沿缩到 ×DEPTH_FAR。
const BIRD_SCALE := 1.89
## 一个扇翅来回多少秒。
const FLAP_PERIOD := 0.34
## 扇翅不是一路扇到底：连着扇这么多下（随机）就收翅滑行。
## 11-01 起少扇几下、滑得更久：滑行占比约七成，是大鸟的飞法，不像蝴蝶扑腾。
const FLAP_BURST_MIN := 2
const FLAP_BURST_MAX := 4
## 滑行多久再接着扇。
const GLIDE_MIN := 3.0
const GLIDE_MAX := 4.5
## 扇的时候往上爬、滑行的时候往下沉；整体高度听 AI 的 alt，这点起伏只是"活着"的感觉。
const CLIMB_PX := 14.0
const SINK_PX := 8.0
## 起伏只在这点幅度里，防止扇久了看着像在飘走。
const ALT_LIMIT := 14.0
## 升降高度（地图像素/秒）：从巡航高度压到落点、从地面爬回巡航都用它，不会突兀。
const ALT_RATE := 110.0
## 扇翅时身体跟着抖的幅度（地图像素）。
const BOB_PX := 5.0
## 起伏换算成俯仰：压翅那一下头略低，举翅那一下头略抬。
const TILT_DEG := 5.0
## 出生时用这么久淡入，免得凭空冒出来。
const FADE := 0.45
## 实测一个周期里各姿势占多长（加起来 1.0）。
const POSE_UP := 7.0 / 14.0
const POSE_SPREAD_A := 1.0 / 14.0
const POSE_DOWN := 5.0 / 14.0
## 近大远小：大小看脚点离焦点多远——焦点最大，往四个屏幕边一路缩小，贴边（含四角）最小。
## 焦点在画面正中偏下，换算在 bird_layer（BIRD_FOCUS_Y_RATIO）；四个方向各自归一到
## "焦点到那一侧屏幕边"，所以四条边同档（11-03 定档：约 97 / 72 / 47 地图像素高）。
const DEPTH_NEAR := 1.25
const DEPTH_FAR := 0.60
## 离地这么高以上才吃满中心/贴边那两档：起飞与降落那一段按高度平滑收回。
## 停在树上的鸟永远是固定大小——它站的那棵树不缩，鸟也不能缩（11-03 定档）。
const DEPTH_FULL_ALT := 60.0
## 停歇时鸟身比脚点抬这么高：原点在鸟身，收着翅膀下半身还占地方，直接坐在脚点上会陷进地里。
const PERCH_LIFT := 24.0
## 定航线时判朝向的死区：看"这一步的世界 X 分量占多大比例"，不是看屏幕 x−y。
## 用户 11-03 的口径：X 开始减小（X--）鸟就该朝左，哪怕等距屏幕横向还没换边。
## 比例小于它就维持原朝向——正上/正下飞（世界 X≈0）的时候左右都合理，翻哪边都是错。
## 用比例而不是像素：瞄准点常在两三千像素外，8 像素的横向差只有 0.2°，鸟自己抖一格
## 就够翻一次；盘旋过 X=0 那一段如果按像素判，会一帧翻一次、看着像两个头（11-02）。
const FACE_MIN_SIN := 0.03
## 回翻的滞回：已经在朝的那一侧，世界 X 比例要超过这个数才认。
## 比死区宽一倍，X 在 0 附近来回跳时不会被读成"要换边"。
const FACE_HOLD_SIN := 0.06
## 两次翻转至少隔这么久（秒）：再宽的死区也挡不住目标点真的在鸟两侧跳，
## 这里直接限频，最坏也就是每 0.35 秒翻一下，不会连成闪烁。
const FACE_FLIP_GAP := 0.35
## 太短的一步没有方向可言（临近落点时目标点就在脚边）：这一步不参与判朝向，
## 和原来的像素门槛同一个意思。
const FACE_MIN_LEG := 8.0

## 是否在飞（或停歇）。池子回收、迷雾都看这个。
var active := false
## 朝向：+1 向右、-1 向左。只影响翻转和俯仰符号。
var heading := 1.0
## 距离下一次允许翻转还剩多久（秒）；由 _process 走表。
var flipCd := 0.0
## 脚下那一点（地图像素，和立绘同一套世界坐标）。
var ground := Vector2.ZERO
## 离脚点多高（地图像素）；由 hold_altitude 缓动。
var alt := 0.0
## 扇翅/滑行攒出来的小起伏，以及停歇时那点抬高（起飞后缓动归零）。
var lift := 0.0
var perchOff := 0.0
## 扇翅状态：这一串还剩几下、这一下扇到几成、滑行还剩多久。
var flapsLeft := 0
var flapPhase := 0.0
var glideLeft := 0.0
var gliding := false
var perched := false
var flapEnabled := true
var fade := 0.0
## 迷雾：鸟在没探索过的格子上必须整个藏起来，不然会像能穿透迷雾一样飘在黑雾上。
## 由 world_view 每帧按它脚下那一格写这个开关。
var FogOn := true
## 近大远小：脚点离焦点有多远，0 = 焦点（最大）、1 = 屏幕边或已出画面（最小）。
## 由 bird_layer 每帧写，和 fog_on 同一套；四个方向各按"到那一侧屏幕边"归一后取直线距离。
var DepthT := 0.5
var fogA := 1.0
var sprite: Sprite2D
var texUp: Texture2D
var texSpread: Texture2D
var texDown: Texture2D


func _ready() -> void:
	texUp = Kernel.Assets.LoadTexture(TEX_UP)
	texSpread = Kernel.Assets.LoadTexture(TEX_SPREAD)
	texDown = Kernel.Assets.LoadTexture(TEX_DOWN)
	sprite = Sprite2D.new()
	sprite.name = "Wings"
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# 三张图都是 28x41 的画布、鸟身在画布横向正中。centered 已经把画布对到节点原点上，
	# 这里只能给纵向偏移（脚差一点到底边），横向必须是 0：
	# flip_h 是绕节点原点镜像的，横向偏多少，翻一下整只鸟就平移多少——
	# 原来写 -14 等于把鸟身放在原点左边，左右朝向差出 28x1.89≈53 像素，
	# 翻转那几帧就像凭空多出一个头（11-02）。
	sprite.offset = Vector2(0.0, -20.0)
	add_child(sprite)
	scale = Vector2(BIRD_SCALE, BIRD_SCALE)
	visible = false


## 起飞：把脚点钉在 ground，从地面附近开始飞。dir = +1 向右、-1 向左。
func StartAt(ground: Vector2, dir: float) -> void:
	self.ground = ground
	heading = 1.0 if dir >= 0.0 else -1.0
	alt = 0.0
	lift = 0.0
	perchOff = 0.0
	perched = false
	flapEnabled = true
	fade = 0.0
	gliding = false
	glideLeft = 0.0
	flapsLeft = 0
	# 出生时的朝向只按"从画面哪一侧飞进来"给个初值，允许第一段航线把它改对。
	flipCd = 0.0
	BeginBurst()
	active = true
	position = self.ground
	visible = true


## 飞行 / 停歇中。池子里的鸟是 false。
func IsBusy() -> bool:
	return active


func IsPerched() -> bool:
	return perched


## 当前朝向（+1 右 / -1 左）。调试朝向闪烁时给执行器读。
func Heading() -> float:
	return heading


## 脚下那一点：判定格子、算落点、刷迷雾都用它，别用 position（那是抬起来之后的鸟身）。
func GroundPoint() -> Vector2:
	return ground


## 离脚点的高度（地图像素）。
func Altitude() -> float:
	return alt


## 朝向。转弯时由 move_toward_point 按屏幕横向分量自己改，这里给外部一个显式入口。
func SetHeading(dir: float) -> void:
	heading = 1.0 if dir >= 0.0 else -1.0
	# 显式定过的朝向也算"刚翻过"，一小段时间内不许再被目标点推回去。
	flipCd = FACE_FLIP_GAP


## 定下这一段航线时把朝向改一次。不每帧算：朝向是"往哪飞"的结论，
## 结论没换就不该重算。
## 三道闸：世界 X=0 的死区（正上/正下不翻）、回翻滞回、最小间隔。
## 三者都只为对付"目标点在鸟两侧来回跳"，正常转弯照样一次翻到位。
func FaceToward(leg: Vector2) -> void:
	var _legLen := leg.length()
	if _legLen < FACE_MIN_LEG:
		return
	# 世界 X 比例 = sin(与世界中轴/竖直方向的夹角)，与航程远近无关。
	# 不用屏幕 x−y：那会让"X 已经减小、但 Y 更负"的盘旋段继续朝右。
	var _lateral := leg.x / _legLen
	# 正上/正下：世界 X≈0，这一步没有左右的结论，维持原朝向。
	if absf(_lateral) < FACE_MIN_SIN:
		return
	# 滞回：还在当前朝向这一侧（含中间带）就一律不动。
	if heading > 0.0:
		if _lateral > -FACE_HOLD_SIN:
			return
	elif _lateral < FACE_HOLD_SIN:
		return
	# 限频：刚翻过的这一小段里再怎么说都不翻。
	if flipCd > 0.0:
		return
	heading = 1.0 if _lateral > 0.0 else -1.0
	flipCd = FACE_FLIP_GAP


## 朝一个世界点飞。返回走完这一步之后还剩多远（地图像素），到点就是 0。
func MoveTowardPoint(target: Vector2, speed: float, delta: float) -> float:
	var _to := target - ground
	var _dist := _to.length()
	if _dist <= 0.001 or speed <= 0.0:
		return _dist
	var _step := minf(speed * delta, _dist)
	var _travel := _to / _dist * _step
	ground += _travel
	return _dist - _step


## 缓动到某个高度（地图像素）。
func HoldAltitude(alt: float, delta: float) -> void:
	self.alt = move_toward(self.alt, maxf(alt, 0.0), ALT_RATE * delta)


## 落到 pos（脚点）：收翅、静止不动，层序交给外部按脚点 Y 排。
## 抬高那一点在 _process 里缓动，不在这里瞬移——贴地那一下看着像"收翅坐下去"。
func PerchAt(pos: Vector2) -> void:
	ground = pos
	alt = 0.0
	lift = 0.0
	perched = true
	flapEnabled = false
	gliding = false
	glideLeft = 0.0
	flapsLeft = 0
	# 收翅那张图也可能被朝向翻过，走同一个入口。
	ApplyPose(texDown, 0.0)


## 从落点起飞：接回扇翅，抬高那一点缓动归零，高度由外部接着给。
func TakeOff() -> void:
	if not perched:
		return
	perched = false
	flapEnabled = true
	alt = 0.0
	BeginBurst()


## 栖息时把扇翅循环停掉（收翅的那张图由 perch_at 钉住）。
func SetFlapEnabled(on: bool) -> void:
	flapEnabled = on
	if on and not gliding and flapsLeft <= 0:
		BeginBurst()


## 对象池回收：把飞行状态清干净，免得下次从池子里拿出来还带着上一趟的进度。
func OnPoolRelease() -> void:
	active = false
	perched = false
	flapEnabled = true
	gliding = false
	glideLeft = 0.0
	flapsLeft = 0
	alt = 0.0
	lift = 0.0
	perchOff = 0.0
	fade = 0.0
	fogA = 1.0
	flipCd = 0.0
	DepthT = 0.5
	visible = false


func BeginBurst() -> void:
	gliding = false
	glideLeft = 0.0
	flapPhase = randf() * 0.35
	flapsLeft = randi_range(FLAP_BURST_MIN, FLAP_BURST_MAX)


## 逐帧推进扇翅与高度的表现，没有可订阅的状态源；刻意保留每帧（阶段 2.6 登记）。
func _process(delta: float) -> void:
	if not active:
		return
	flipCd = maxf(flipCd - delta, 0.0)
	fade = move_toward(fade, 1.0, delta / FADE)
	fogA = move_toward(fogA, 1.0 if FogOn else 0.0, delta * 6.0)
	modulate.a = fade * fogA
	# 近大远小：大小只认脚点离焦点多远；离地不足 DEPTH_FULL_ALT 时收回固定大小，
	# 所以停在树上的鸟和它站的那棵树一样大（树不缩）。
	var _depth := lerpf(DEPTH_NEAR, DEPTH_FAR, clampf(DepthT, 0.0, 1.0))
	var _near := lerpf(1.0, _depth, clampf(alt / DEPTH_FULL_ALT, 0.0, 1.0))
	scale = Vector2(BIRD_SCALE * _near, BIRD_SCALE * _near)
	if perched:
		# 停在树上就彻底不动：收翅那张图当折翅，俯仰归零。
		perchOff = move_toward(perchOff, PERCH_LIFT, ALT_RATE * delta)
		ApplyPose(texDown, 0.0)
		position = ground - Vector2(0.0, perchOff)
		return
	perchOff = move_toward(perchOff, 0.0, ALT_RATE * delta)
	if not flapEnabled:
		ApplyPose(texSpread, 0.0)
	elif gliding:
		# 滑行：收着翅膀平展不动，慢慢往下沉。
		lift = clampf(lift - SINK_PX * delta, -ALT_LIMIT, ALT_LIMIT)
		glideLeft -= delta
		if glideLeft <= 0.0:
			BeginBurst()
		ApplyPose(texSpread, TILT_DEG * 0.35)
	else:
		# 扇：连着扇 3~5 下，每扇一下往上爬一点，身体跟着抖。
		flapPhase += delta / FLAP_PERIOD
		if flapPhase >= 1.0:
			flapPhase -= 1.0
			flapsLeft -= 1
			if flapsLeft <= 0:
				gliding = true
				glideLeft = randf_range(GLIDE_MIN, GLIDE_MAX)
		lift = clampf(lift + CLIMB_PX * delta, -ALT_LIMIT, ALT_LIMIT)
		ApplyPose(Pose(flapPhase), TILT_DEG * sin((flapPhase + 0.25) * TAU))
	var _bob := sin(flapPhase * TAU) * BOB_PX if (flapEnabled and not gliding) else 0.0
	position = ground - Vector2(0.0, alt + lift + perchOff + _bob)


## 鸟只有一层立绘（Wings 精灵），换姿势和翻转必须一起写：朝向只认 _heading 这一个状态，
## 俯仰的符号也乘它——flip_h 之后俯仰不反，身体和头才不会各朝一边。
## tilt_deg 是"朝右飞"时的俯仰角度，朝左时自动取反。
func ApplyPose(tex: Texture2D, tiltDeg: float) -> void:
	if sprite == null:
		return
	sprite.texture = tex
	sprite.flip_h = heading < 0.0
	sprite.rotation = deg_to_rad(tiltDeg) * heading


func Pose(f: float) -> Texture2D:
	if f < POSE_UP:
		return texUp
	if f < POSE_UP + POSE_SPREAD_A:
		return texSpread
	if f < POSE_UP + POSE_SPREAD_A + POSE_DOWN:
		return texDown
	return texSpread
