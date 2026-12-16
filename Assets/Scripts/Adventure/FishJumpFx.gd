extends Node2D

# 鱼跳出水面特效 , 负责鱼身跳跃 , 水花 , 拖尾 , 涟漪和入水动画 .

# 鱼跃动画结束时发出的信号 .
signal Finished

# 水花着色器 .
const SPLASH_SHADER := preload("res://Assets/Resources/Shaders/FishSplash.gdshader")
# 鱼身着色器 .
const BODY_SHADER := preload("res://Assets/Resources/Shaders/FishBody.gdshader")
# 直姿鱼贴图路径 .
const TEX_STRAIGHT := "art/world/props/fishLeapStraight.webp"
# 弯姿鱼贴图路径 .
const TEX_BEND := "art/world/props/fishLeapBend.webp"

# 原图鱼身只有 24 像素长 , 先按 3 倍放大 .
const FISH_SCALE := 3.0
# 整套效果 , 包括鱼 , 水花 , 水柱 , 跳跃高度和涟漪 , 统一缩放的总倍率 .
const FX_SCALE := 0.5
# 跳出水面高度 , 单位为地图像素 , 大约两个半身长 .
const ARC_HEIGHT := 150.0
# 水花和拖尾各占一块这么大的方形区域 , 起爆点在方形区域里贴着水面线 .
const SPLASH_RECT := Vector2(240, 240)
# 水花矩形内水面线的纵向位置 .
const SPLASH_ORIGIN_Y := 168.0
# 起跳前水花先顶一下的时间 , 原图没有独立的出场水花 , 这里补回来 .
const PRE_SPLASH := 0.16
# 鱼在空中飞行的时间 .
const FLIGHT := 1.05
# 入水之后水帘和涟漪继续播放的时间 .
const POST_SPLASH := 0.60
# 落回水面后涟漪向外扩散的时间 , 需要与着色器里的 环形间隔乘 2 加环形跨度 对上 .
const RIPPLE_TIME := 1.10
# 鱼头起跳前压在水下的深度 , 出水时从水下平滑滑出 .
const EMERGE := 34.0
# 落回水面后继续下沉的时间和速度 , 单位为地图像素每秒 , 被水面线逐渐遮住 .
const SINK_TIME := 0.28
# 落水后下沉速度 .
const SINK_SPEED := 260.0
# 实测两张鱼姿各自的中身偏移 , 相对头尾连线 , 直姿负 2.3 , 弯姿正 3.8 .
const BEND_STRAIGHT := -2.3
# 弯姿自带的弯曲偏移 .
const BEND_BEND := 3.8
# 跳跃过程的最大弯曲量 .
const BEND_PEAK := 6.0
# 实测各关键帧的转身角度 .
const ROT_DEG := [-7.4, 23.2, 36.9, 62.2, 82.9, 118.0, 132.0, 143.1, 156.8, 159.4, 164.1, 171.9]
# 弯姿只在这段飞行进度里出现 , 对应原图第 3 到 7 帧 .
const BEND_FROM := 2.0 / 11.0
# 弯姿结束的飞行进度 .
const BEND_TO := 6.0 / 11.0
# 两张贴图的共同锚点 , 鱼头位于纹理坐标 11 和 3 .
const HEAD_PX := Vector2(11, 3)

# 当前动画时间 , 小于 0 表示未播放 .
var t := -1.0
# 鱼跳跃时的朝向 , 1 为右 , 负 1 为左 .
var dir := 1.0
# 本次动画随机种子 .
var seed := 0.0
# 水花使用的材质 .
var splashMat: ShaderMaterial
# 鱼身使用的材质 .
var bodyMat: ShaderMaterial
# 鱼身精灵节点 .
var fish: Sprite2D
# 出水水柱节点 .
var exit: ColorRect
# 空中拖尾节点 .
var trail: ColorRect
# 入水水柱节点 .
var entry: ColorRect
# 水面涟漪节点 .
var ripples: ColorRect
# 直姿鱼贴图 .
var texStraight: Texture2D
# 弯姿鱼贴图 .
var texBend: Texture2D


# 加载贴图并创建鱼身与水花节点 .
func _ready() -> void:
	texStraight = Kernel.Assets.LoadTexture(TEX_STRAIGHT)
	texBend = Kernel.Assets.LoadTexture(TEX_BEND)
	splashMat = ShaderMaterial.new()
	splashMat.shader = SPLASH_SHADER
	splashMat.set_shader_parameter("rect_size", SPLASH_RECT)
	bodyMat = ShaderMaterial.new()
	bodyMat.shader = BODY_SHADER
	# 整条鱼按父节点的 Y 层序走 , 组内只靠子节点顺序分前后 , 不用相对 z ,
	# 否则负 z 会被地面盖掉 , 也会打乱整条鱼的深度 .
	ripples = MakeSplash("Ripples")
	exit = MakeSplash("Exit")
	trail = MakeSplash("Trail")
	fish = Sprite2D.new()
	fish.name = "Fish"
	fish.z_index = 0
	fish.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	fish.scale = Vector2(FISH_SCALE, FISH_SCALE)
	# 把鱼头移到节点原点上 , 空翻绕头旋转 , 两张图长度差异都体现在尾巴上 .
	fish.offset = texStraight.get_size() * 0.5 - HEAD_PX
	fish.material = bodyMat
	fish.visible = false
	add_child(fish)
	entry = MakeSplash("Entry")


# 创建一个水花矩形节点 .
func MakeSplash(partName: String) -> ColorRect:
	# 当前水花矩形节点 .
	var _rect := ColorRect.new()
	_rect.name = "Splash" + partName
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = splashMat
	_rect.size = SPLASH_RECT
	_rect.position = -Vector2(SPLASH_RECT.x * 0.5, SPLASH_ORIGIN_Y)
	_rect.visible = false
	add_child(_rect)
	return _rect


# 更新落水后向外扩散的涟漪 , 从入水那一刻开始持续指定时长 .
func UpdateRipples(entryStarted: bool, at: Vector2) -> void:
	if not entryStarted:
		ripples.visible = false
		return
	SetSplash(ripples, 2.0, (t - EntryTime()) / RIPPLE_TIME, 1.0, at, seed + 13.0)


# 入水水花和涟漪的共同起算时刻 , 鱼头快落回水面前一刻 .
func EntryTime() -> float:
	return PRE_SPLASH + FLIGHT * 0.90


# 当前这次跳跃是否还在播放 .
func IsBusy() -> bool:
	return t >= 0.0


# 开始播放一次鱼跃动画 .
func Play(dir := 1.0) -> void:
	self.dir = 1.0 if dir >= 0.0 else -1.0
	seed = randf() * 100.0
	t = 0.0
	# 池里回收的鱼节点在释放时被藏起来 , 再次使用必须自己翻回可见 .
	# 否则镜头一走一停 , 复用到的全是隐藏节点 , 画面里一条鱼都没有 .
	visible = true
	scale = Vector2(FX_SCALE, FX_SCALE)
	# 水柱 , 出场水柱跟着鱼出水方向倾斜 , 入水水柱更粗更高 .
	exit.set_instance_shader_parameter("col_h_max", ARC_HEIGHT * 0.5)
	exit.set_instance_shader_parameter("col_w", 9.0)
	exit.set_instance_shader_parameter("col_lean", 0.10 * self.dir)
	entry.set_instance_shader_parameter("col_h_max", ARC_HEIGHT * 0.66)
	entry.set_instance_shader_parameter("col_w", 12.0)
	entry.set_instance_shader_parameter("col_lean", -0.05 * self.dir)
	exit.visible = true
	trail.visible = true
	fish.visible = true


# 逐帧推进鱼跃的抛物线轨迹 .
func _process(delta: float) -> void:
	if t < 0.0:
		return
	t += delta
	# 本次鱼跃的总时长 .
	var _total := maxf(PRE_SPLASH + FLIGHT + POST_SPLASH, EntryTime() + RIPPLE_TIME)
	# 动画总时长结束后隐藏所有节点并发出完成信号 .
	if t >= _total:
		t = -1.0
		exit.visible = false
		trail.visible = false
		entry.visible = false
		ripples.visible = false
		fish.visible = false
		Finished.emit()
		return
	# 鱼跃高度 .
	var _height := ARC_HEIGHT
	# 由抛物线反推起跳初速和重力 , 保证着色器里的拖尾和鱼身走同一条轨迹 .
	var _v0 := 4.0 * _height / FLIGHT
	# 抛物线重力加速度 .
	var _gravity := 8.0 * _height / (FLIGHT * FLIGHT)
	# 水平漂移距离 .
	var _drift := dir * 0.28 * _height
	# 飞行阶段的进度 .
	var _u := clampf((t - PRE_SPLASH) / FLIGHT, 0.0, 1.0)
	# 飞行阶段结束时刻 .
	var _flightEnd := PRE_SPLASH + FLIGHT
	# 当前是否处于飞行或下沉阶段 .
	var _flying := t >= PRE_SPLASH and t <= _flightEnd + SINK_TIME
	# 落水后下沉的像素距离 .
	var _sink := maxf(t - _flightEnd, 0.0) * SINK_SPEED
	SetSplash(exit, 0.0, t / 0.52, 1.0, Vector2.ZERO, seed)
	# 飞行或刚结束阶段显示并更新拖尾 .
	if _flying or t < _flightEnd + 0.5:
		SetSplash(trail, 1.0, 0.0, 1.0, Vector2.ZERO, seed + 3.0)
		trail.set_instance_shader_parameter("arc_v0", _v0)
		trail.set_instance_shader_parameter("arc_g", _gravity)
		trail.set_instance_shader_parameter("arc_vx", _drift / FLIGHT)
		trail.set_instance_shader_parameter("arc_dur", FLIGHT)
		# 更新拖尾弧线的当前进度和鱼身参数 .
		trail.set_instance_shader_parameter("arc_now", maxf(t - PRE_SPLASH, 0.0))
		trail.set_instance_shader_parameter("emerge", EMERGE)
		trail.set_instance_shader_parameter("body_half_w", 11.0 * FISH_SCALE)
	else:
		trail.visible = false
	# 入水水花和后续涟漪都以落点为中心 , 落点已经随鱼水平移动 .
	var _entryAt := t - EntryTime()
	# 落水点相对起跳点的水平位置 .
	var _landing := Vector2(_drift, 0.0)
	if _entryAt >= 0.0:
		SetSplash(entry, 0.0, _entryAt / 0.60, 1.3, _landing, seed + 7.0)
	else:
		entry.visible = false
	UpdateRipples(_entryAt >= 0.0, _landing)
	UpdateFish(_u, _height, _drift, _flying, _sink)


# 设置水花矩形的显示状态和着色参数 .
func SetSplash(rect: ColorRect, mode: float, phase: float,
		strength: float, at: Vector2, seed: float) -> void:
	# 相位超出范围时隐藏水花 .
	if phase < 0.0 or phase > 1.0:
		rect.visible = false
		return
	# 可见时设置位置和着色器参数 .
	rect.visible = true
	rect.position = at + (-Vector2(SPLASH_RECT.x * 0.5, SPLASH_ORIGIN_Y))
	rect.set_instance_shader_parameter("mode", mode)
	rect.set_instance_shader_parameter("phase", phase)
	rect.set_instance_shader_parameter("strength", strength)
	rect.set_instance_shader_parameter("seed", seed)
	rect.set_instance_shader_parameter("origin_px",
			Vector2(SPLASH_RECT.x * 0.5, SPLASH_ORIGIN_Y))


# 更新鱼身的位置 , 旋转 , 姿态和弯曲参数 .
func UpdateFish(u: float, height: float, drift: float,
		flying: bool, sink: float) -> void:
	if not flying:
		fish.visible = false
		return
	fish.visible = true
	# 头的位置按抛物线计算 , 进度为 0 时从水下起跳 , 进度为 1 时落回水面 , 落水后继续下沉 .
	fish.position = Vector2(drift * u,
			-4.0 * height * u * (1.0 - u) + EMERGE * (1.0 - u) + sink)
	# 旋转角度表的最后下标 .
	var _last := ROT_DEG.size() - 1
	# 当前对应的旋转关键帧位置 .
	var _frame := u * float(_last)
	# 当前关键帧整数下标 .
	var _i := int(_frame)
	# 当前插值得到的旋转角度 .
	var _deg := lerpf(ROT_DEG[_i], ROT_DEG[clampi(_i + 1, 0, _last)], _frame - float(_i))
	fish.rotation = deg_to_rad(_deg) * dir
	fish.flip_h = dir < 0.0
	# 当前目标弯曲量 .
	var _target := BEND_PEAK * pow(sin(PI * u), 0.85)
	# 当前是否使用弯姿贴图 .
	var _bent := u >= BEND_FROM and u <= BEND_TO
	fish.texture = texBend if _bent else texStraight
	# 顶点弯曲量是目标曲率减去当前贴图自带曲率 , 所以切换贴图时偏移保持连续 .
	fish.set_instance_shader_parameter("bend_px",
			_target - (BEND_BEND if _bent else BEND_STRAIGHT))
	fish.set_instance_shader_parameter("water_y", global_position.y)
