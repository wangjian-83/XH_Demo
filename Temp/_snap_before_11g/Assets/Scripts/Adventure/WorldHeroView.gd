extends Node

# 英雄视图（WorldView 模块化第 5 块）,立绘三层,走路摆动,光晕/透视描边,重建与朝向 .

@warning_ignore("shadowed_global_identifier")
# 常量: 世界逻辑 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

# 常量: 英雄光晕margin .
const HERO_GLOW_MARGIN := 6.0
# 常量: 英雄光晕width .
const HERO_GLOW_WIDTH := 3.0
# 常量: 英雄光晕着色 .
const HERO_GLOW_SHADER := preload("res://Assets/Resources/Shaders/HeroOutline.gdshader")
# 常量: 英雄透视z .
const HERO_XRAY_Z := 4096
# 常量: 英雄size .
const HERO_SIZE := Vector2(150, 176)
# 常量: fishing骨架 .
const FISHING_RIG := preload("res://Assets/Scripts/Adventure/FishingRig.gd")
# 常量: 英雄artscale .
const HERO_ART_SCALE := 0.8
# 常量: 英雄骨架方向 .
const HERO_RIG_DIR := "art/units/rig/"
# 常量: 英雄胯部uvy .
const HERO_HIP_UV_Y := 0.62
# 钓鱼姿态图（坐姿握竿的整身立绘）里竿梢的 UV（像素 4,29 / 314x341） .
const HERO_FISH_TIP_UV := Vector2(0.0127, 0.085)
# 没有姿态图时的退路,站立立绘右手掌心（像素 155.8,194 / 256x341） .
const HERO_HAND_UV := Vector2(0.6086, 0.5689)
# 常量: 自由行走步进像素 .
const FREE_WALK_STEP_PX := 98.0
# 常量: 英雄腿摆动deg .
const HERO_LEG_SWING_DEG := 6.0
# 常量: 英雄腿抬起 .
const HERO_LEG_LIFT := 2.0
# 常量: 英雄身体起伏 .
const HERO_BODY_BOB := 1.0

# 窄 host,只认组合根递进来的读/写与动作，不拿整个 WorldView .
var host: Dictionary = {}


# 装配 .
func Setup(host: Dictionary) -> void:
	self.host = host


# call .
func Call(name: String) -> Variant:
	var _cb: Variant = host.get(name)
	if _cb is Callable and (_cb as Callable).is_valid():
		return (_cb as Callable).call()
	return null


# callarg .
func CallArg(name: String, arg: Variant) -> Variant:
	var _cb: Variant = host.get(name)
	if _cb is Callable and (_cb as Callable).is_valid():
		return (_cb as Callable).call(arg)
	return null


# callv .
func Callv(name: String, args: Array, fallback: Variant = null) -> Variant:
	var _cb: Variant = host.get(name)
	if _cb is Callable and (_cb as Callable).is_valid():
		return (_cb as Callable).callv(args)
	return fallback


# controlled编号 .
var ControlledId:
	get:
		return Call("getControlledId")
	set(value):
		CallArg("setControlledId", value)


# 光晕材质 .
var glowMaterial = null


# 光晕当 .
var glowOn = false


# 光晕tween .
var glowTween = null


# 英雄arthost .
var heroArtHost = null


# 英雄逻辑格（sim 事件驱动的只读缓存 .
var HeroCell := Vector2i.ZERO


# 角色移动中控（Locomotion/HeroController）,点击路径和摇杆自由两种实现由它选 .
var HeroController = null


# 进图时读到的英雄数据,移动模型从这里取，没有就用地面步行缺省 .
var HeroDef: Dictionary = {}


# 英雄朝向 .
var HeroFacing = -1


# 英雄光晕矩形 .
var heroGlowRect = null


# 英雄层origin .
var heroLayerOrigin = Vector2.ZERO


# 英雄腿l .
var heroLegL = null


# 英雄腿r .
var heroLegR = null


# 英雄本地矩形 .
var HeroLocalRect = Rect2()


# 英雄名字 .
var HeroName := "领主"


# 英雄点位 .
var HeroPoints = PackedVector2Array()


# 英雄点位基础 .
var heroPointsBase:
	get:
		return heroPointsBase
	set(value):
		heroPointsBase = value


# 英雄精灵 .
var heroSprite = null


# 定身期间立绘压暗用 .
var HeroStunTint := Color.WHITE


# 英雄定身到哪个游戏分钟（0 = 未定身）,按顶部时钟的分钟比较，3:05 命中记 3:10 .
var HeroStunUntilMinute := 0


# 英雄棋子 .
var HeroToken = null


# 钓鱼竿/线/漂（纯表现）,钓鱼时挂在英雄 token 下，跟着英雄位置走 .
var fishingRig = null
# fishing目标 .
var fishingTarget := Vector2i(-1, -1)
# 咬钩扑腾状态（面板的咬钩窗口驱动 .
var fishBite := false


# 英雄upper .
var heroUpper = null


# 握竿的手（可选图层）,钓鱼时叠在竿上面，收竿就藏起来 .
var heroHand = null


# 钓鱼姿态图（可选）,双手前伸合握，钓鱼时替换 upper+legs 两层 .
var heroFishPose = null


# 英雄透视 .
var heroXray = null


# 当前世界主角（名单里的几号）,换人时只重建立绘，不动格子与位置 .
var leaderId := ""


# 英雄是否在走,起步/到点/中断/定身都由输入件经 host 写这里 .
var moving := false


# 物件流式 .
var ObjectStream:
	get:
		return Call("get__object_stream")
	set(value):
		CallArg("set__object_stream", value)


# 物件层 .
var ObjectsLayer:
	get:
		return Call("getObjectsLayer")
	set(value):
		CallArg("setObjectsLayer", value)


# 地图root .
var MapRoot:
	get:
		return Call("getMapRoot")
	set(value):
		CallArg("setMapRoot", value)


# 姿态pairs .
var posePairs = []


# 姿态root .
var poseRoot = null


# 姿态viewport .
var poseViewport = null


# 阴影贴图 .
var shadowTexture = null


# 行走量 .
var walkAmount = 0.0


# 行走最后位置 .
var WalkLastPos = Vector2.ZERO


# 行走相位 .
var walkPhase = 0.0


# 透视材质 .
var xrayMaterial = null


# 透视当 .
var xrayOn = false


# 透视ring .
var xrayRing = null


# 透视tween .
var xrayTween = null


# alphaat .
func AlphaAt(texture, drawn, local) -> float:
	return float(Callv("alphaAt", [texture, drawn, local], 0.0))


# fit贴图 .
func FitTexture(controlSize, texture, offset) -> Rect2:
	var _rect: Variant = Callv("fitTexture", [controlSize, texture, offset])
	return _rect if _rect is Rect2 else Rect2(offset, controlSize)


# 英雄位置 .
func HeroPos(cell) -> Vector2:
	var _pos: Variant = CallArg("heroPos", cell)
	return _pos if _pos is Vector2 else Vector2.ZERO


# initcontrolled编号 .
func InitControlledId(roster) -> void:
	CallArg("initControlledId", roster)


# resort精灵 .
func ResortSprites() -> void:
	Call("resortSprites")


# 装配英雄locomotion .
func SetupHeroLocomotion() -> void:
	Call("setupLocomotion")


# 更新英雄标签 .
func UpdateHeroLabel() -> void:
	Call("updateHeroLabel")


# 更新小地图 .
func UpdateMinimap() -> void:
	Call("updateMinimap")


# 更新occlusion .
func UpdateOcclusion() -> void:
	Call("updateOcclusion")


# 世界roster .
func WorldRoster() -> Array:
	var _roster: Variant = Call("worldRoster")
	return _roster if _roster is Array else []


# advance行走相位 .
func AdvanceWalkPhase() -> void:
	if HeroController == null:
		return
	if HeroController.ActiveKind() == ConstDefine.MOVE_MODE_DIRECT:
		# 自由移动没有格子段，按像素位移折算：走一个名义格长迈一步。
		var _freePos: Vector2 = HeroToken.position
		var _freeMoved := _freePos.distance_to(WalkLastPos)
		if _freeMoved > 0.001:
			walkPhase = fmod(walkPhase + PI * _freeMoved / FREE_WALK_STEP_PX, TAU)
		WalkLastPos = _freePos
		return
	var _posNow: Vector2 = HeroController.Position()
	var _seg: Dictionary = HeroController.SegmentCells()
	var _cellLen := 0.0
	if not _seg.is_empty():
		_cellLen = HeroPos(_seg["from"]).distance_to(HeroPos(_seg["to"]))
	if _cellLen > 0.01:
		walkPhase = fmod(walkPhase + PI * _posNow.distance_to(WalkLastPos) / _cellLen, TAU)
	WalkLastPos = _posNow


# 走路摆动,左右腿绕髋部反相小幅摆,迈出的那条微微抬起，上身跟着起伏 .
func UpdateHeroWalk(delta: float) -> void:
	# 定身时连走路摆动一起冻住；控制器已暂停，腿别再原地摆。
	if HeroStunUntilMinute > 0:
		return
	if heroLegL == null or heroLegR == null:
		return
	var _prevAmount: float = walkAmount
	walkAmount = WORLD_LOGIC.WalkAmountStep(walkAmount, moving, delta)
	if moving:
		AdvanceWalkPhase()
	# 站着不动且摆动量已经归零：pose 是常量，再算再写一遍一模一样，整帧跳过。
	# 停下那一拍 amount 从正数衰减，最后一帧正好落到 0.0 并写一次站姿，之后一直命中这里。
	if not moving and _prevAmount <= 0.0 and walkAmount <= 0.0:
		return
	var _pose := WORLD_LOGIC.WalkPose(walkPhase, walkAmount, HERO_LEG_SWING_DEG, HERO_LEG_LIFT, HERO_BODY_BOB)
	var _angle := float(_pose["angle"])
	heroLegL.rotation = _angle
	heroLegR.rotation = -_angle
	heroLegL.position = heroLayerOrigin + Vector2(0.0, float(_pose["legLY"]))
	heroLegR.position = heroLayerOrigin + Vector2(0.0, float(_pose["legRY"]))
	heroUpper.position = heroLayerOrigin + Vector2(0.0, float(_pose["bodyBob"]))
	# 上身随步伐上下起伏，竿锚在手上，跟着挪同样的量，握持才不会脱手。
	if fishingRig != null and is_instance_valid(fishingRig):
		SyncHeroHand()
		SyncFishPose()
		UpdateFishingRig()


# 柔和阴影贴图 .
func SoftShadowTexture() -> GradientTexture2D:
	if shadowTexture != null:
		return shadowTexture
	var _gradient := Gradient.new()
	_gradient.set_color(0, Color(0.0, 0.0, 0.0, 0.30))
	_gradient.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
	shadowTexture = GradientTexture2D.new()
	shadowTexture.gradient = _gradient
	shadowTexture.fill = GradientTexture2D.FILL_RADIAL
	shadowTexture.fill_from = Vector2(0.5, 0.5)
	shadowTexture.fill_to = Vector2(0.5, 0.0)
	shadowTexture.width = 128
	shadowTexture.height = 64
	return shadowTexture






# 构建英雄 .
func BuildHero() -> void:
	var _data = DataMgr.Instance
	var _roster: Array = WorldRoster()
	InitControlledId(_roster)
	var _heroId: String = ControlledId
	leaderId = _heroId
	var _heroDef: Dictionary = _data.Hero(_heroId) if DataMgr.IsLive() and not _heroId.is_empty() else {}
	self.HeroDef = _heroDef
	HeroName = str(_heroDef.get("name", "领主"))
	var _texture: Texture2D = null
	if not str(_heroDef.get("sprite", "")).is_empty():
		_texture = Kernel.Assets.LoadTexture(str(_heroDef.get("sprite", "")))
	if _texture == null:
		_texture = Kernel.Assets.LoadIcon(str(_heroDef.get("icon", "knight-banner")))
	HeroToken = Control.new()
	HeroToken.size = HERO_SIZE
	HeroToken.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 脚下只留一块柔边椭圆落影：淡、和角色差不多宽，不要硬边框/色条。
	var _shadow := TextureRect.new()
	_shadow.name = "Shadow"
	_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shadow.stretch_mode = TextureRect.STRETCH_SCALE
	_shadow.texture = SoftShadowTexture()
	_shadow.size = Vector2(80.0, 22.0)
	_shadow.position = Vector2((HERO_SIZE.x - 80.0) * 0.5, 136.0)
	_shadow.modulate = Color(1.0, 1.0, 1.0, 0.9)
	HeroToken.add_child(_shadow)
	var _sprite: TextureRect
	var _rig := HeroRigTextures(str(_heroDef.get("sprite", "")))
	if _rig.is_empty():
		_sprite = MakeHeroLayer(_texture, Vector2(4, 2), Vector2(HERO_SIZE.x - 8, HERO_SIZE.y - 22))
		_sprite.pivot_offset = Vector2(_sprite.size.x * 0.5, _sprite.size.y)
		_sprite.scale = Vector2(HERO_ART_SCALE, HERO_ART_SCALE)
		BuildHeroGlow(_sprite, _texture)
		HeroToken.add_child(_sprite)
	else:
		_sprite = BuildHeroRig(_rig, _texture)
	heroSprite = _sprite
	BuildHeroPoints(_sprite, _texture)
	heroPointsBase = HeroPoints.duplicate()
	ApplyHeroFlip()
	RefreshHeroPoints()
	BuildHeroXray(_texture)
	ObjectsLayer.add_child(HeroToken)
	# 玩家角色专属：遭遇触发件挂在角色 token 上，换人重建时随 token 一起换新 .
	CallArg("mountPlayerEncounter", HeroToken)


# 编队变更,回到 1 号队长 .
func RebuildHero() -> void:
	if HeroToken == null:
		return
	DisposeHeroArt()
	BuildHero()
	HeroToken.position = HeroPos(HeroCell)
	WalkLastPos = HeroToken.position
	SetupHeroLocomotion()
	if HeroStunUntilMinute > 0:
		HeroToken.modulate = HeroStunTint
	ResortSprites()
	if ObjectStream != null and is_instance_valid(ObjectStream) and ObjectStream.has_method("RebuildOrder"):
		ObjectStream.RebuildOrder()
	UpdateOcclusion()
	UpdateHeroLabel()
	UpdateMinimap()
	SyncHeroXray()


# dispose英雄art .
func DisposeHeroArt() -> void:
	if glowTween != null and glowTween.is_valid():
		glowTween.kill()
	glowTween = null
	glowOn = false
	if xrayTween != null and xrayTween.is_valid():
		xrayTween.kill()
	xrayTween = null
	xrayOn = false
	FreeHeroNode(heroXray)
	FreeHeroNode(poseViewport)
	FreeHeroNode(fishingRig)
	FreeHeroNode(HeroToken)
	HeroToken = null
	fishingRig = null
	fishingTarget = Vector2i(-1, -1)
	heroSprite = null
	heroUpper = null
	heroHand = null
	heroFishPose = null
	heroLegL = null
	heroLegR = null
	heroGlowRect = null
	glowMaterial = null
	heroArtHost = null
	heroXray = null
	xrayRing = null
	xrayMaterial = null
	poseViewport = null
	poseRoot = null
	posePairs = []
	heroLayerOrigin = Vector2.ZERO
	HeroPoints = PackedVector2Array()
	heroPointsBase = PackedVector2Array()
	HeroLocalRect = Rect2()


# 自由英雄node .
func FreeHeroNode(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var _parent := node.get_parent()
	if _parent != null:
		_parent.remove_child(node)
	node.queue_free()


# 有切好的三层立绘就用三层，没有就退回单张 .
func HeroRigTextures(spritePath: String) -> Dictionary:
	var _base := spritePath.get_file().get_basename()
	if _base.is_empty():
		return {}
	var _upper := Kernel.Assets.LoadTexture(HERO_RIG_DIR + _base + "Upper.webp")
	var _legL := Kernel.Assets.LoadTexture(HERO_RIG_DIR + _base + "LegL.webp")
	var _legR := Kernel.Assets.LoadTexture(HERO_RIG_DIR + _base + "LegR.webp")
	if _upper == null or _legL == null or _legR == null:
		return {}
	var _rig := {"upper": _upper, "legL": _legL, "legR": _legR}
	# 握竿用的手是可选件：没有它钓鱼时只是手被竿挡住，不影响站立/走路。
	var _hand := Kernel.Assets.LoadTexture(HERO_RIG_DIR + _base + "Hand.webp")
	if _hand != null:
		_rig["hand"] = _hand
	# 钓鱼整身姿态（双手伸前握竿）：有它就用它当钓鱼外观，没有就走手部叠加的老路。
	var _fishPose := Kernel.Assets.LoadTexture(HERO_RIG_DIR + _base + "FishPose.webp")
	if _fishPose != null:
		_rig["fishPose"] = _fishPose
	return _rig


# make英雄层 .
func MakeHeroLayer(texture: Texture2D, pos: Vector2, size: Vector2) -> TextureRect:
	var _layer := TextureRect.new()
	_layer.position = pos
	_layer.size = size
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_layer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_layer.pivot_offset = Vector2(size.x * 0.5, size.y)
	_layer.texture = texture
	return _layer


# 三层共用同一块画布尺寸，翻面时各自镜像一次就等于整张图镜像，位置不会错 .
func BuildHeroRig(rig: Dictionary, fullTexture: Texture2D) -> TextureRect:
	var _baseSize := Vector2(HERO_SIZE.x - 8, HERO_SIZE.y - 22)
	var _pivot := Vector2(_baseSize.x * 0.5, _baseSize.y)
	var _pos := Vector2(4, 2) + _pivot * (1.0 - HERO_ART_SCALE)
	var _size := _baseSize * HERO_ART_SCALE
	heroLayerOrigin = _pos
	var _upper := MakeHeroLayer(rig["upper"], _pos, _size)
	var _legL := MakeHeroLayer(rig["legL"], _pos, _size)
	var _legR := MakeHeroLayer(rig["legR"], _pos, _size)
	var _hip := HeroHipPoint(_upper, _size)
	_legL.pivot_offset = _hip
	_legR.pivot_offset = _hip
	var _glowHost := Control.new()
	_glowHost.position = _pos
	_glowHost.size = _size
	_glowHost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	HeroToken.add_child(_glowHost)
	BuildHeroGlow(_glowHost, fullTexture)
	HeroToken.add_child(_legL)
	HeroToken.add_child(_legR)
	heroLegL = _legL
	heroLegR = _legR
	heroUpper = _upper
	HeroToken.add_child(_upper)
	# 握竿的手：和上身同画布同支点，默认藏着，钓鱼时叠在竿上面，手才像真的握住。
	if rig.has("hand"):
		var _hand := MakeHeroLayer(rig["hand"], _pos, _size)
		_hand.name = "HeroGripHand"
		_hand.z_index = 3
		_hand.visible = false
		HeroToken.add_child(_hand)
		heroHand = _hand
	# 钓鱼整身姿态：双手前伸合握的完整立绘，默认藏着；钓鱼时替换 upper+双腿。
	# z_index=1 盖住站立层；程序竿 z=2、双手 z=3，层序=身体<竿<手。
	if rig.has("fishPose"):
		var _pose := MakeHeroLayer(rig["fishPose"], _pos, _size)
		_pose.name = "HeroFishPose"
		_pose.z_index = 1
		_pose.visible = false
		HeroToken.add_child(_pose)
		heroFishPose = _pose
	return _upper


# 髋部支点,立绘在层里的实际绘制矩形中线,纵向 62% 处 .
func Teardown() -> void:
	if HeroController != null:
		HeroController.Teardown()
		HeroController = null


# 英雄胯部点 .
func HeroHipPoint(layer: TextureRect, size: Vector2) -> Vector2:
	var _drawn := FitTexture(size, layer.texture, Vector2.ZERO)
	return _drawn.position + Vector2(_drawn.size.x * 0.5, _drawn.size.y * HERO_HIP_UV_Y)


# 描边层挂在立绘下面当子节点,和立绘同一个 pivot/缩放，光晕始终贴着轮廓走 .
func BuildHeroGlow(sprite: Control, texture: Texture2D) -> void:
	if texture == null:
		return
	var _glow := MakeOutlineRect(sprite.size, texture)
	var _material := MakeOutlineMaterial(_glow.size)
	_glow.material = _material
	sprite.add_child(_glow)
	heroGlowRect = _glow
	glowMaterial = _material
	heroArtHost = sprite


# 按宿主控件里立绘的实际绘制矩形外扩一圈做描边控件 .
func MakeOutlineRect(hostSize: Vector2, texture: Texture2D) -> TextureRect:
	var _drawn := FitTexture(hostSize, texture, Vector2.ZERO)
	var _margin := HERO_GLOW_MARGIN
	var _glow := TextureRect.new()
	_glow.position = _drawn.position - Vector2(_margin, _margin)
	_glow.size = _drawn.size + Vector2(_margin, _margin) * 2.0
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glow.stretch_mode = TextureRect.STRETCH_SCALE
	_glow.texture = texture
	return _glow


# makeoutline材质 .
func MakeOutlineMaterial(size: Vector2) -> ShaderMaterial:
	var _material := ShaderMaterial.new()
	_material.shader = HERO_GLOW_SHADER
	_material.set_shader_parameter("strength", 0.0)
	_material.set_shader_parameter("step_uv", Vector2(HERO_GLOW_WIDTH, HERO_GLOW_WIDTH) / size)
	return _material


# 树挡住英雄时不半隐，立绘上的光晕跟着身体一起被树冠盖住，等于什么都看不见 .
func BuildHeroXray(texture: Texture2D) -> void:
	if texture == null or heroSprite == null:
		return
	var _layer := Control.new()
	_layer.name = "HeroXray"
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.size = heroSprite.size
	_layer.z_index = HERO_XRAY_Z
	MapRoot.add_child(_layer)
	var _ring := MakeOutlineRect(heroSprite.size, texture)
	xrayMaterial = MakeOutlineMaterial(_ring.size)
	_ring.material = xrayMaterial
	_ring.visible = false
	_layer.add_child(_ring)
	heroXray = _layer
	xrayRing = _ring
	# 三层立绘有走路摆腿，描边贴图换成实时合成图；单张立绘没有腿，继续用静态贴图。
	if heroLegL != null:
		BuildHeroPose(texture)
	SyncHeroXray()


# 把三层立绘实时合成到一块小 Viewport，光晕和透视描边都改采样它，腿摆动时轮廓跟着动 .
func BuildHeroPose(texture: Texture2D) -> void:
	if texture == null or heroGlowRect == null or heroArtHost == null or heroUpper == null:
		return
	var _drawn := FitTexture(heroArtHost.size, texture, Vector2.ZERO)
	if _drawn.size.x <= 0.0 or _drawn.size.y <= 0.0:
		return
	var _ringSize: Vector2 = heroGlowRect.size
	var _stretch := Vector2(_ringSize.x / _drawn.size.x, _ringSize.y / _drawn.size.y)
	var _base: Vector2 = heroArtHost.position + _drawn.position
	poseViewport = SubViewport.new()
	poseViewport.size = Vector2i(ceili(_ringSize.x), ceili(_ringSize.y))
	poseViewport.transparent_bg = true
	poseViewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(poseViewport)
	poseRoot = Control.new()
	poseRoot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	poseRoot.scale = _stretch
	poseRoot.position = -Vector2(_stretch.x * _base.x, _stretch.y * _base.y)
	poseViewport.add_child(poseRoot)
	posePairs = []
	for _raw in [heroLegL, heroLegR, heroUpper]:
		var _src := _raw as TextureRect
		if _src == null:
			continue
		var _copy := TextureRect.new()
		_copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_copy.expand_mode = _src.expand_mode
		_copy.stretch_mode = _src.stretch_mode
		_copy.texture = _src.texture
		_copy.size = _src.size
		_copy.pivot_offset = _src.pivot_offset
		_copy.position = _src.position
		_copy.rotation = _src.rotation
		_copy.scale = _src.scale
		_copy.flip_h = _src.flip_h
		poseRoot.add_child(_copy)
		posePairs.append([_src, _copy])
	var _poseTexture: Texture2D = poseViewport.get_texture()
	heroGlowRect.texture = _poseTexture
	xrayRing.texture = _poseTexture
	# 合成图里已经按每一层自己的镜像画好了，描边层不能再翻一次。
	heroGlowRect.flip_h = false
	xrayRing.flip_h = false


# 透视描边是物件层外的独立控件,每帧把立绘层的位移/缩放/镜像抄过来，两条轮廓严丝合缝 .
func SyncHeroXray() -> void:
	if heroXray == null or heroArtHost == null or HeroToken == null:
		return
	heroXray.position = HeroToken.position + heroArtHost.position
	heroXray.scale = heroArtHost.scale
	heroXray.pivot_offset = heroArtHost.pivot_offset
	if xrayRing != null and heroGlowRect != null:
		xrayRing.flip_h = heroGlowRect.flip_h
	# 合成图里的三层跟着走路姿势走：上身起伏、两条腿绕髋部摆。
	for _raw in posePairs:
		var _pair: Array = _raw
		var _src := _pair[0] as TextureRect
		var _copy := _pair[1] as TextureRect
		if _src == null or _copy == null:
			continue
		_copy.position = _src.position
		_copy.rotation = _src.rotation
		_copy.scale = _src.scale
		_copy.pivot_offset = _src.pivot_offset
		_copy.flip_h = _src.flip_h


# 英雄身上取一批不透明采样点（棋子局部坐标）,遮挡判定拿它们去对立绘逐点查 alpha .
func BuildHeroPoints(sprite: TextureRect, texture: Texture2D) -> void:
	HeroPoints = PackedVector2Array()
	var _drawn := FitTexture(sprite.size, texture, Vector2.ZERO)
	var _pivot := sprite.pivot_offset
	var _artScale := sprite.scale
	var _cols := 7
	var _rows := 9
	for _gy in range(_rows):
		for _gx in range(_cols):
			var _local := _drawn.position + Vector2(
				(float(_gx) + 0.5) / float(_cols), (float(_gy) + 0.5) / float(_rows)) * _drawn.size
			if texture != null and AlphaAt(texture, _drawn, _local) <= 0.35:
				continue
			HeroPoints.append(sprite.position + _pivot + (_local - _pivot) * _artScale)
	if HeroPoints.is_empty():
		HeroPoints.append(sprite.position + _pivot)
	HeroLocalRect = WORLD_LOGIC.PointsBounds(HeroPoints)


# 钓鱼开关（表现半）,显示/收起竿线漂，并把竿梢方向对准鱼点 .
func SetFishing(active: bool, target := Vector2i(-1, -1)) -> void:
	if not active or HeroToken == null:
		fishBite = false
		if fishingRig != null and is_instance_valid(fishingRig):
			fishingRig.queue_free()
		fishingRig = null
		fishingTarget = Vector2i(-1, -1)
		if heroHand != null:
			heroHand.visible = false
		SetFishPoseShown(false)
		return
	fishingTarget = target
	fishBite = false
	if fishingRig == null or not is_instance_valid(fishingRig):
		fishingRig = FISHING_RIG.new()
		fishingRig.name = "FishingRig"
		# 老办法里竿要压在身体前、手之下；有姿态图时竿画在图里，rig 只画线+漂。
		fishingRig.z_index = 0
		HeroToken.add_child(fishingRig)
	# 面向鱼点：竿从右手探出去，人侧对着窝才像在钓，而不是把竿横在身前。
	var _face := WORLD_LOGIC.FacingDir(HeroCell, target)
	if _face != 0:
		SetHeroFacing(_face)
	SetFishPoseShown(true)
	if heroFishPose == null and heroHand != null:
		heroHand.visible = true
		SyncHeroHand()
	UpdateFishingRig()


# 咬钩表现开关（表现半）,鱼漂扑腾 2 秒 .
func SetFishingBite(on: bool) -> void:
	fishBite = on
	if fishingRig != null and is_instance_valid(fishingRig):
		fishingRig.call("SetBite", on)


# 整身姿态开关,把 upper/双腿/手切成钓鱼姿态图（有图才生效） .
func SetFishPoseShown(on: bool) -> void:
	if heroFishPose == null:
		return
	heroFishPose.visible = on
	if heroUpper != null:
		heroUpper.visible = not on
	if heroLegL != null:
		heroLegL.visible = not on
	if heroLegR != null:
		heroLegR.visible = not on
	if on:
		SyncFishPose()


# 握竿手和上身同画布,位置跟着步伐起伏走，朝向跟着镜像，否则翻面时手会留在原侧 .
func SyncHeroHand() -> void:
	if heroHand == null or heroUpper == null:
		return
	heroHand.position = heroUpper.position
	heroHand.flip_h = heroUpper.flip_h


# 姿态图和上身同画布,位置/朝向跟着 upper 走（上下起伏也一致） .
func SyncFishPose() -> void:
	if heroFishPose == null or heroUpper == null:
		return
	heroFishPose.position = heroUpper.position
	heroFishPose.flip_h = heroUpper.flip_h


# 竿线漂的坐标,有整身姿态图时 = 图里竿梢 UV .
func UpdateFishingRig() -> void:
	if fishingRig == null or not is_instance_valid(fishingRig) or HeroToken == null:
		return
	var _usingPose: bool = heroFishPose != null and heroFishPose.visible
	var _anchor := FishTipPoint() if _usingPose else HeroHandPoint()
	var _target := Vector2.ZERO
	if fishingTarget.x >= 0:
		var _world := Callv("cellCenterWorld", [fishingTarget], Vector2.ZERO)
		if _world is Vector2:
			_target = (_world as Vector2) - HeroToken.position
			_target.y -= 6.0
	else:
		_target = _anchor + Vector2(-90.0, 20.0)
	fishingRig.call("Setup", _anchor, _target, not _usingPose)
	fishingRig.call("SetBite", fishBite)


# 钓鱼姿态图里竿梢在 token 局部空间的位置（镜像时跟着翻） .
func FishTipPoint() -> Vector2:
	var _uv := HERO_FISH_TIP_UV
	var _layer: TextureRect = heroFishPose
	if _layer == null or _layer.texture == null:
		return HeroHandPoint()
	if _layer.flip_h:
		_uv.x = 1.0 - _uv.x
	var _drawn := FitTexture(_layer.size, _layer.texture, Vector2.ZERO)
	var _local := _drawn.position + _drawn.size * _uv
	return _layer.position + _local


# 右手掌心在 token 局部空间的位置,按立绘实际绘制矩形反算贴图 UV，镜像时跟着翻 .
func HeroHandPoint() -> Vector2:
	var _handUv := HERO_HAND_UV
	if HeroFacing > 0:
		_handUv.x = 1.0 - _handUv.x
	var _layer: TextureRect = heroUpper if heroUpper != null else heroSprite
	if _layer == null or _layer.texture == null:
		return Vector2(HERO_SIZE.x * 0.5, HERO_SIZE.y * 0.58)
	var _drawn := FitTexture(_layer.size, _layer.texture, Vector2.ZERO)
	var _local := _drawn.position + _drawn.size * _handUv
	return _layer.position + _layer.pivot_offset + (_local - _layer.pivot_offset) * _layer.scale


# 走路朝向,等距地图上 +x 往屏幕右,+y 往屏幕左 .
func SetHeroFacing(direction: int) -> void:
	if heroSprite == null or direction == 0 or direction == HeroFacing:
		return
	HeroFacing = direction
	ApplyHeroFlip()
	RefreshHeroPoints()
	UpdateOcclusion()
	if fishingRig != null and is_instance_valid(fishingRig):
		UpdateFishingRig()


# 三层立绘各自镜像,三块画布一样大，合起来就是整张图翻面 .
func ApplyHeroFlip() -> void:
	var _flipped: bool = HeroFacing > 0
	if heroSprite != null:
		heroSprite.flip_h = _flipped
	if heroLegL != null:
		heroLegL.flip_h = _flipped
	if heroLegR != null:
		heroLegR.flip_h = _flipped
	if heroGlowRect != null:
		# 有实时合成图时，镜像已经画进合成图里了，描边再翻一次会翻反。
		heroGlowRect.flip_h = _flipped if poseViewport == null else false
	if heroHand != null:
		heroHand.flip_h = _flipped
	if heroFishPose != null:
		heroFishPose.flip_h = _flipped


# 立绘原始朝左，朝右时水平镜像 .
func RefreshHeroPoints() -> void:
	if heroPointsBase.is_empty():
		return
	if HeroFacing <= 0:
		HeroPoints = heroPointsBase.duplicate()
	else:
		var _centerX: float = heroSprite.position.x + heroSprite.size.x * 0.5
		HeroPoints = PackedVector2Array()
		for _point in heroPointsBase:
			HeroPoints.append(Vector2(2.0 * _centerX - _point.x, _point.y))
	HeroLocalRect = WORLD_LOGIC.PointsBounds(HeroPoints)


## NPC 角色单位：和玩家/队友同一套 ClickControl + MediumGround + WorldLogic 寻路；
## AI 只负责挑目标格，位移/逐格/像素插值全交给控制器。地图物件层不再画 NPC。
## NPC 执行器装配（拆件定案）：门面灌闭包 + new 出 NpcBrain；可重复调用（执行器无状态，重装无副作用）。
## 闭包只捕获 self、成员在调用时现读，地图尺寸/时钟/仓库换图后自动跟上，与怪门面同一套口径。
# ------------------------------------------------------------------ AI LOD（2026-11-14 分级定案）

# aiSettings.json 加载（缺文件/缺字段用代码内同值默认） .
func SetHeroGlow(on: bool) -> void:
	if glowMaterial == null or on == glowOn:
		return
	glowOn = on
	if glowTween != null and glowTween.is_valid():
		glowTween.kill()
	var _current := float(glowMaterial.get_shader_parameter("strength"))
	var _target := 1.0 if on else 0.0
	glowTween = create_tween()
	glowTween.tween_method(
		func(value: float) -> void: glowMaterial.set_shader_parameter("strength", value),
		_current, _target, 0.18
	)


# 透视描边只对不半隐的遮挡物（树 / 山石 / 矿洞）亮,会半隐的建筑本来就透出角色，不必再压一圈线 .
func SetHeroXray(on: bool) -> void:
	if xrayRing == null or xrayMaterial == null or on == xrayOn:
		return
	xrayOn = on
	if xrayTween != null and xrayTween.is_valid():
		xrayTween.kill()
	var _current := float(xrayMaterial.get_shader_parameter("strength"))
	if on:
		xrayRing.show()
	xrayTween = create_tween()
	xrayTween.tween_method(
		func(value: float) -> void: xrayMaterial.set_shader_parameter("strength", value),
		_current, 1.0 if on else 0.0, 0.18
	)
	if not on:
		xrayTween.tween_callback(xrayRing.hide)


## STRETCH_KEEP_ASPECT_CENTERED 下纹理实际落在控件里的矩形（含外层 offset）。
## 外部探针（tests/world_npc_size_probe）按原名调用，所以这里留一层转发。


# loaded .
var loaded:
	get:
		return Call("get__loaded")
	set(value):
		CallArg("set__loaded", value)


# 当profilechanged .
func OnProfileChanged(_payload: Variant) -> void:
	if not loaded or HeroToken == null or not MetaMgr.IsLive():
		return
	var _roster: Array = WorldRoster()
	var _target := str(_roster[0]) if not _roster.is_empty() else ""
	if not _target.is_empty() and _target != ControlledId:
		CallArg("switchControl", _target)
	else:
		Call("refreshFollowers")
		Call("refreshTeamSlotBar")
	Call("refreshHeroSpeed")


## 挖掘按钮：只挖面前这一格的地面。面前有物件 / 地形不可挖就提示，不落到别的交互上。
## 挖掘从常规交互里独立出来：E 和点地面都不再挖，只有这个按钮进。
