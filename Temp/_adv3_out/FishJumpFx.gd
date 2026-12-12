extends Node2D

## 鱼跳出水面。鱼只有两张图（直姿 / 弯姿），水全部是 shader 算出来的，没用水花图。
##
## 时序照用户给的 16 帧原图实测：前 12 帧是鱼（约 11.4 fps 跑 1.05 秒），
## 后 4 帧是入水水花。转身角度实测从 -7.4 度一路扫到 171.9 度——头先翻过去、
## 尾巴最后跟进来，是个半空翻；身体在第 3~7 帧最弯、两头是直的，所以弯姿只在中段出现。
## 原图的水滴拖尾是画死在每一帧里的，这里整条换成 fish_splash.gdshader 的 mode 1。
##
## 用法：节点摆在水面线上（原点就是鱼出水的那一点），调 play(±1)。播完发 finished。

signal Finished

const SPLASH_SHADER := preload("res://Assets/Resources/Shaders/FishSplash.gdshader")
const BODY_SHADER := preload("res://Assets/Resources/Shaders/FishBody.gdshader")
const TEX_STRAIGHT := "art/world/props/fishLeapStraight.webp"
const TEX_BEND := "art/world/props/fishLeapBend.webp"

## 原图鱼身只有 24 像素长，先按 3 倍放大；再整体乘 FX_SCALE 定最终大小。
## 只放鱼、整条跳跃的坐标都是地图像素。
const FISH_SCALE := 3.0
## 整套效果（鱼 + 水花 + 水柱 + 跳跃高度 + 涟漪）统一缩放的总倍率。
## 1.0 时鱼 90 地图像素、英雄 176，差不多半个人高，太大；0.5 落到 45 像素。
## 放在节点上而不是逐个常量里，是为了让水花和鱼一起缩，不会出现"鱼小水花大"。
const FX_SCALE := 0.5
## 跳出水面多高（地图像素），差不多两个半身长。
const ARC_HEIGHT := 150.0
## 水花和拖尾各占一块这么大的方子，起爆点在方子里压着水面线。
const SPLASH_RECT := Vector2(240, 240)
const SPLASH_ORIGIN_Y := 168.0
## 起爆前水花先顶一下（原图没有独立的出场水花，是画在鱼帧里的拖尾，这里补回来）。
const PRE_SPLASH := 0.16
const FLIGHT := 1.05
## 入水之后水帘和涟漪还在淌的那一段。
const POST_SPLASH := 0.60
## 落回水面之后往外推的那串涟漪摊多少秒（要和 shader 里 ring_gap*2 + ring_span 对上）。
const RIPPLE_TIME := 1.10
## 鱼头起跳前先压在水下这么深，出水那一下是"滑"出来的、不是凭空出现的。
const EMERGE := 34.0
## 落回水面之后继续往下沉这么多秒、这么速（地图像素/秒），被水面线一寸寸吃掉。
const SINK_TIME := 0.28
const SINK_SPEED := 260.0
## 实测两张鱼姿各自的中身偏移（纹理像素，相对头尾连线）：直姿 -2.3、弯姿 +3.8。
## 换图时曲率会跳 6.1 像素，用顶点弯把这一步摊平，图还是只有两张。
const BEND_STRAIGHT := -2.3
const BEND_BEND := 3.8
const BEND_PEAK := 6.0
## 实测转身角（度）。原图第 6、7 帧量到 130.6 / 127.4，那是头尾判定翻面造成的抖动，
## 这里按单调改成 118 / 132；不改的话鱼在空中会倒一下再转回来。
const ROT_DEG := [-7.4, 23.2, 36.9, 62.2, 82.9, 118.0, 132.0, 143.1, 156.8, 159.4, 164.1, 171.9]
## 弯姿只在这段飞行进度里出现，照原图第 3~7 帧（u = 2/11 ~ 6/11）。
const BEND_FROM := 2.0 / 11.0
const BEND_TO := 6.0 / 11.0
## 两张图的共同锚点：鱼头在纹理 (11, 3)。
const HEAD_PX := Vector2(11, 3)

var t := -1.0
var dir := 1.0
var seed := 0.0
var splashMat: ShaderMaterial
var bodyMat: ShaderMaterial
var fish: Sprite2D
var exit: ColorRect
var trail: ColorRect
var entry: ColorRect
var ripples: ColorRect
var texStraight: Texture2D
var texBend: Texture2D


func _ready() -> void:
	texStraight = Kernel.Assets.LoadTexture(TEX_STRAIGHT)
	texBend = Kernel.Assets.LoadTexture(TEX_BEND)
	splashMat = ShaderMaterial.new()
	splashMat.shader = SPLASH_SHADER
	splashMat.set_shader_parameter("rectSize", SPLASH_RECT)
	bodyMat = ShaderMaterial.new()
	bodyMat.shader = BODY_SHADER
	# 整条鱼按父节点的 Y 层序走；组内只靠子节点顺序分前后，不用相对 z，
	# 否则负 z 会被地面盖掉，也会打乱整条鱼的深度。
	ripples = MakeSplash("Ripples")
	exit = MakeSplash("Exit")
	trail = MakeSplash("Trail")
	fish = Sprite2D.new()
	fish.name = "Fish"
	fish.z_index = 0
	fish.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	fish.scale = Vector2(FISH_SCALE, FISH_SCALE)
	# 把鱼头挪到节点原点上：空翻绕头转，两张图弦长不一样（25.2 / 19.3）的差别就全甩给尾巴。
	fish.offset = texStraight.get_size() * 0.5 - HEAD_PX
	fish.material = bodyMat
	fish.visible = false
	add_child(fish)
	entry = MakeSplash("Entry")


func MakeSplash(partName: String) -> ColorRect:
	var _rect := ColorRect.new()
	_rect.name = "Splash" + partName
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = splashMat
	_rect.size = SPLASH_RECT
	_rect.position = -Vector2(SPLASH_RECT.x * 0.5, SPLASH_ORIGIN_Y)
	_rect.visible = false
	add_child(_rect)
	return _rect


## 落回水面之后往外推的那串涟漪，从入水那一刻开始摊 RIPPLE_TIME 秒。
func UpdateRipples(entryStarted: bool, at: Vector2) -> void:
	if not entryStarted:
		ripples.visible = false
		return
	SetSplash(ripples, 2.0, (t - EntryTime()) / RIPPLE_TIME, 1.0, at, seed + 13.0)


## 入水水花和涟漪共同的起算时刻：鱼头快落回水面的前一刻。
func EntryTime() -> float:
	return PRE_SPLASH + FLIGHT * 0.90


## 这一跳还在不在演。外面铺了一堆鱼节点复用，靠这个判断能不能再派活。
func IsBusy() -> bool:
	return t >= 0.0


## 开始跳一次。dir = +1 往右翻、-1 往左翻：往左只把这两张图整个镜像，不用另画图。
func Play(dir := 1.0) -> void:
	self.dir = 1.0 if dir >= 0.0 else -1.0
	seed = randf() * 100.0
	t = 0.0
	# 池里回收的鱼节点在 release 时被藏起来；再派活必须自己翻回来，
	# 否则镜头一走一停，复用到的全是隐藏节点——画面一条鱼都没有。
	visible = true
	scale = Vector2(FX_SCALE, FX_SCALE)
	# 水柱：出场那根跟着鱼出水方向歪一点，入水那根更粗更高。
	exit.set_instance_shader_parameter("colHMax", ARC_HEIGHT * 0.5)
	exit.set_instance_shader_parameter("colW", 9.0)
	exit.set_instance_shader_parameter("colLean", 0.10 * self.dir)
	entry.set_instance_shader_parameter("colHMax", ARC_HEIGHT * 0.66)
	entry.set_instance_shader_parameter("colW", 12.0)
	entry.set_instance_shader_parameter("colLean", -0.05 * self.dir)
	exit.visible = true
	trail.visible = true
	fish.visible = true


## 逐帧推进鱼跃的抛物线轨迹，没有可订阅的状态源；刻意保留每帧（阶段 2.6 登记）。
func _process(delta: float) -> void:
	if t < 0.0:
		return
	t += delta
	var _total := maxf(PRE_SPLASH + FLIGHT + POST_SPLASH, EntryTime() + RIPPLE_TIME)
	if t >= _total:
		t = -1.0
		exit.visible = false
		trail.visible = false
		entry.visible = false
		ripples.visible = false
		fish.visible = false
		Finished.emit()
		return
	var _height := ARC_HEIGHT
	# 起跳初速和重力由抛物线反推，保证 shader 里算的拖尾和这里看到的鱼是同一条线。
	var _v0 := 4.0 * _height / FLIGHT
	var _gravity := 8.0 * _height / (FLIGHT * FLIGHT)
	var _drift := dir * 0.28 * _height
	var _u := clampf((t - PRE_SPLASH) / FLIGHT, 0.0, 1.0)
	var _flightEnd := PRE_SPLASH + FLIGHT
	var _flying := t >= PRE_SPLASH and t <= _flightEnd + SINK_TIME
	var _sink := maxf(t - _flightEnd, 0.0) * SINK_SPEED
	SetSplash(exit, 0.0, t / 0.52, 1.0, Vector2.ZERO, seed)
	if _flying or t < _flightEnd + 0.5:
		SetSplash(trail, 1.0, 0.0, 1.0, Vector2.ZERO, seed + 3.0)
		trail.set_instance_shader_parameter("arcV0", _v0)
		trail.set_instance_shader_parameter("arcG", _gravity)
		trail.set_instance_shader_parameter("arcVx", _drift / FLIGHT)
		trail.set_instance_shader_parameter("arcDur", FLIGHT)
		trail.set_instance_shader_parameter("arcNow", maxf(t - PRE_SPLASH, 0.0))
		trail.set_instance_shader_parameter("emerge", EMERGE)
		trail.set_instance_shader_parameter("bodyHalfW", 11.0 * FISH_SCALE)
	else:
		trail.visible = false
	# 入水水花和之后的涟漪串都以落点为中心——落点已经跟着鱼漂出去一段了。
	var _entryAt := t - EntryTime()
	var _landing := Vector2(_drift, 0.0)
	if _entryAt >= 0.0:
		SetSplash(entry, 0.0, _entryAt / 0.60, 1.3, _landing, seed + 7.0)
	else:
		entry.visible = false
	UpdateRipples(_entryAt >= 0.0, _landing)
	UpdateFish(_u, _height, _drift, _flying, _sink)


func SetSplash(rect: ColorRect, mode: float, phase: float,
		strength: float, at: Vector2, seed: float) -> void:
	if phase < 0.0 or phase > 1.0:
		rect.visible = false
		return
	rect.visible = true
	rect.position = at + (-Vector2(SPLASH_RECT.x * 0.5, SPLASH_ORIGIN_Y))
	rect.set_instance_shader_parameter("mode", mode)
	rect.set_instance_shader_parameter("phase", phase)
	rect.set_instance_shader_parameter("strength", strength)
	rect.set_instance_shader_parameter("seed", seed)
	rect.set_instance_shader_parameter("originPx",
			Vector2(SPLASH_RECT.x * 0.5, SPLASH_ORIGIN_Y))


func UpdateFish(u: float, height: float, drift: float,
		flying: bool, sink: float) -> void:
	if not flying:
		fish.visible = false
		return
	fish.visible = true
	# 头的位置：抛物线，u=0 从水下 EMERGE 处起、u=1 落回水面，落完再往下沉。
	fish.position = Vector2(drift * u,
			-4.0 * height * u * (1.0 - u) + EMERGE * (1.0 - u) + sink)
	var _last := ROT_DEG.size() - 1
	var _frame := u * float(_last)
	var _i := int(_frame)
	var _deg := lerpf(ROT_DEG[_i], ROT_DEG[clampi(_i + 1, 0, _last)], _frame - float(_i))
	fish.rotation = deg_to_rad(_deg) * dir
	fish.flip_h = dir < 0.0
	var _target := BEND_PEAK * pow(sin(PI * u), 0.85)
	var _bent := u >= BEND_FROM and u <= BEND_TO
	fish.texture = texBend if _bent else texStraight
	# 顶点弯补的是"目标曲率 - 当前这张图自带的曲率"，所以换图那一帧偏移是连续的。
	fish.set_instance_shader_parameter("bendPx",
			_target - (BEND_BEND if _bent else BEND_STRAIGHT))
	fish.set_instance_shader_parameter("waterY", global_position.y)
