extends Node

## 英雄视图（world_view 模块化第 5 块）：立绘三层、走路摆动、光晕/透视描边、重建与朝向。
## 英雄状态（格/控制器/数据行/姓名/移动中/定身）归本模块持有；组合根与其它模块经 host 读写这里。

@warning_ignore("shadowed_global_identifier")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

const HERO_GLOW_MARGIN := 6.0
const HERO_GLOW_WIDTH := 3.0
const HERO_GLOW_SHADER := preload("res://Assets/Resources/Shaders/HeroOutline.gdshader")
const HERO_XRAY_Z := 4096
const HERO_SIZE := Vector2(150, 176)
const FISHING_RIG := preload("res://Assets/Scripts/Adventure/FishingRig.gd")
const HERO_ART_SCALE := 0.8
const HERO_RIG_DIR := "art/units/rig/"
const HERO_HIP_UV_Y := 0.62
## 钓鱼姿态图（坐姿握竿的整身立绘）里竿梢的 UV（像素 4,29 / 314x341）。
## 姿态图按“切换前后轮廓等高”烘焙（帽顶≈站立头顶、脚线同在 322），不再比站立小一圈。
## 白线从竿梢甩到鱼点，方向永远指向水面；图里不再让程序画竿。
const HERO_FISH_TIP_UV := Vector2(0.0127, 0.085)
## 没有姿态图时的退路：站立立绘右手掌心（像素 155.8,194 / 256x341）。
const HERO_HAND_UV := Vector2(0.6086, 0.5689)
const FREE_WALK_STEP_PX := 98.0
const HERO_LEG_SWING_DEG := 6.0
const HERO_LEG_LIFT := 2.0
const HERO_BODY_BOB := 1.0

## 窄 host：只认组合根递进来的读/写与动作，不拿整个 world_view。
var host: Dictionary = {}


func Setup(host: Dictionary) -> void:
	host = host


func Call(name: String) -> Variant:
	var _cb: Variant = host.get(name)
	if _cb is Callable and (_cb as Callable).is_valid():
		return (_cb as Callable).call()
	return null


func CallArg(name: String, arg: Variant) -> Variant:
	var _cb: Variant = host.get(name)
	if _cb is Callable and (_cb as Callable).is_valid():
		return (_cb as Callable).call(arg)
	return null


func Callv(name: String, args: Array, fallback: Variant = null) -> Variant:
	var _cb: Variant = host.get(name)
	if _cb is Callable and (_cb as Callable).is_valid():
		return (_cb as Callable).callv(args)
	return fallback


var controlledId:
	get:
		return Call("getControlledId")
	set(value):
		CallArg("setControlledId", value)


var glowMaterial = null


var glowOn = false


var glowTween = null


var heroArtHost = null


## 英雄逻辑格（sim 事件驱动的只读缓存；唯一写入口是输入件的 _apply_hero_cell）。
var heroCell := Vector2i.ZERO


## 角色移动中控（Locomotion/HeroController）：点击路径和摇杆自由两种实现由它选。
## 输入件只发命令；身体与生命周期归英雄件，退树时在这里拆。
var heroController = null


## 进图时读到的英雄数据：移动模型从这里取，没有就用地面步行缺省。
var heroDef: Dictionary = {}


var heroFacing = -1


var heroGlowRect = null


var heroLayerOrigin = Vector2.ZERO


var heroLegL = null


var heroLegR = null


var heroLocalRect = Rect2()


var heroName := "领主"


var heroPoints = PackedVector2Array()


var heroPointsBase:
	get:
		return heroPointsBase
	set(value):
		heroPointsBase = value


var heroSprite = null


## 定身期间立绘压暗用；记下命中前的 modulate，恢复时原样还回去。
var heroStunTint := Color.WHITE


## 英雄定身到哪个游戏分钟（0 = 未定身）：按顶部时钟的分钟比较，3:05 命中记 3:10。
var heroStunUntilMinute := 0


var heroToken = null


## 钓鱼竿/线/漂（纯表现）：钓鱼时挂在英雄 token 下，跟着英雄位置走。
var fishingRig = null
var fishingTarget := Vector2i(-1, -1)
## 咬钩扑腾状态（面板的咬钩窗口驱动；重建 rig 时按它恢复）。
var fishBite := false


var heroUpper = null


## 握竿的手（可选图层）：钓鱼时叠在竿上面，收竿就藏起来。
var heroHand = null


## 钓鱼姿态图（可选）：双手前伸合握，钓鱼时替换 upper+legs 两层；竿仍由 fishing_rig
## 程序画（永远指向鱼点），双手图层叠在竿上面，看起来就是握着的。
var heroFishPose = null


var heroXray = null


## 当前世界主角（名单里的几号）：换人时只重建立绘，不动格子与位置。
var leaderId := ""


## 英雄是否在走：起步/到点/中断/定身都由输入件经 host 写这里。
var moving := false


var objectStream:
	get:
		return Call("get__object_stream")
	set(value):
		CallArg("set__object_stream", value)


var objectsLayer:
	get:
		return Call("getObjectsLayer")
	set(value):
		CallArg("setObjectsLayer", value)


var mapRoot:
	get:
		return Call("getMapRoot")
	set(value):
		CallArg("setMapRoot", value)


var posePairs = []


var poseRoot = null


var poseViewport = null


var shadowTexture = null


var walkAmount = 0.0


var walkLastPos = Vector2.ZERO


var walkPhase = 0.0


var xrayMaterial = null


var xrayOn = false


var xrayRing = null


var xrayTween = null


func AlphaAt(texture, drawn, local) -> float:
	return float(Callv("AlphaAt", [texture, drawn, local], 0.0))


func FitTexture(controlSize, texture, offset) -> Rect2:
	var _rect: Variant = Callv("FitTexture", [controlSize, texture, offset])
	return _rect if _rect is Rect2 else Rect2(offset, controlSize)


func HeroPos(cell) -> Vector2:
	var _pos: Variant = CallArg("HeroPos", cell)
	return _pos if _pos is Vector2 else Vector2.ZERO


func InitControlledId(roster) -> void:
	CallArg("InitControlledId", roster)


func ResortSprites() -> void:
	Call("ResortSprites")


func SetupHeroLocomotion() -> void:
	Call("setupLocomotion")


func UpdateHeroLabel() -> void:
	Call("UpdateHeroLabel")


func UpdateMinimap() -> void:
	Call("UpdateMinimap")


func UpdateOcclusion() -> void:
	Call("UpdateOcclusion")


func WorldRoster() -> Array:
	var _roster: Variant = Call("WorldRoster")
	return _roster if _roster is Array else []


func AdvanceWalkPhase() -> void:
	if heroController == null:
		return
	if heroController.ActiveKind() == ConstDefine.MOVE_MODE_DIRECT:
		# 自由移动没有格子段，按像素位移折算：走一个名义格长迈一步。
		var _freePos: Vector2 = heroToken.position
		var _freeMoved := _freePos.distance_to(walkLastPos)
		if _freeMoved > 0.001:
			walkPhase = fmod(walkPhase + PI * _freeMoved / FREE_WALK_STEP_PX, TAU)
		walkLastPos = _freePos
		return
	var _posNow: Vector2 = heroController.position()
	var _seg: Dictionary = heroController.SegmentCells()
	var _cellLen := 0.0
	if not _seg.is_empty():
		_cellLen = HeroPos(_seg["from"]).distance_to(HeroPos(_seg["to"]))
	if _cellLen > 0.01:
		walkPhase = fmod(walkPhase + PI * _posNow.distance_to(walkLastPos) / _cellLen, TAU)
	walkLastPos = _posNow


## 走路摆动：左右腿绕髋部反相小幅摆、迈出的那条微微抬起，上身跟着起伏；停下回站姿。
func UpdateHeroWalk(delta: float) -> void:
	# 定身时连走路摆动一起冻住；控制器已暂停，腿别再原地摆。
	if heroStunUntilMinute > 0:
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


func SoftShadowTexture() -> GradientTexture2D:
	if shadowTexture != null:
		return shadowTexture
	var _gradient := Gradient.new()
	_gradient.set_color(0, Color(0.0, 0.0, 0.0, 0.30))
	_gradient.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
	shadowTexture = GradientTexture2D.new()
	shadowTexture._gradient = _gradient
	shadowTexture.fill = GradientTexture2D.FILL_RADIAL
	shadowTexture.fill_from = Vector2(0.5, 0.5)
	shadowTexture.fill_to = Vector2(0.5, 0.0)
	shadowTexture.width = 128
	shadowTexture.height = 64
	return shadowTexture






func BuildHero() -> void:
	var _data = DataMgr.Instance
	var _roster: Array = WorldRoster()
	InitControlledId(_roster)
	var _heroId: String = controlledId
	leaderId = _heroId
	var _heroDef: Dictionary = _data.Hero(_heroId) if DataMgr.IsLive() and not _heroId.is_empty() else {}
	heroDef = _heroDef
	heroName = str(_heroDef.get("name", "领主"))
	var _texture: Texture2D = null
	if not str(_heroDef.get("sprite", "")).is_empty():
		_texture = Kernel.Assets.LoadTexture(str(_heroDef.get("sprite", "")))
	if _texture == null:
		_texture = Kernel.Assets.LoadIcon(str(_heroDef.get("icon", "knight-banner")))
	heroToken = Control.new()
	heroToken.size = HERO_SIZE
	heroToken.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 脚下只留一块柔边椭圆落影：淡、和角色差不多宽，不要硬边框/色条。
	var _shadow := TextureRect.new()
	_shadow.name = "Shadow"
	_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shadow.stretch_mode = TextureRect.STRETCH_SCALE
	_shadow._texture = SoftShadowTexture()
	_shadow.size = Vector2(80.0, 22.0)
	_shadow.position = Vector2((HERO_SIZE.x - 80.0) * 0.5, 136.0)
	_shadow.modulate = Color(1.0, 1.0, 1.0, 0.9)
	heroToken.add_child(_shadow)
	var _sprite: TextureRect
	var _rig := HeroRigTextures(str(_heroDef.get("sprite", "")))
	if _rig.is_empty():
		_sprite = MakeHeroLayer(_texture, Vector2(4, 2), Vector2(HERO_SIZE.x - 8, HERO_SIZE.y - 22))
		_sprite.pivot_offset = Vector2(_sprite.size.x * 0.5, _sprite.size.y)
		_sprite.scale = Vector2(HERO_ART_SCALE, HERO_ART_SCALE)
		BuildHeroGlow(_sprite, _texture)
		heroToken.add_child(_sprite)
	else:
		_sprite = BuildHeroRig(_rig, _texture)
	heroSprite = _sprite
	BuildHeroPoints(_sprite, _texture)
	heroPointsBase = heroPoints.duplicate()
	ApplyHeroFlip()
	RefreshHeroPoints()
	BuildHeroXray(_texture)
	objectsLayer.add_child(heroToken)


## 编队变更：回到 1 号队长；1 号没变就只刷新分离队员站桩与编号槽。
## 换 1 号走切换流程：换下的站桩留格，换上的连镜头落到自己格子。
func RebuildHero() -> void:
	if heroToken == null:
		return
	DisposeHeroArt()
	BuildHero()
	heroToken.position = HeroPos(heroCell)
	walkLastPos = heroToken.position
	SetupHeroLocomotion()
	if heroStunUntilMinute > 0:
		heroToken.modulate = heroStunTint
	ResortSprites()
	if objectStream != null and is_instance_valid(objectStream) and objectStream.has_method("RebuildOrder"):
		objectStream.RebuildOrder()
	UpdateOcclusion()
	UpdateHeroLabel()
	UpdateMinimap()
	SyncHeroXray()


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
	FreeHeroNode(heroToken)
	heroToken = null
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
	heroPoints = PackedVector2Array()
	heroPointsBase = PackedVector2Array()
	heroLocalRect = Rect2()


func FreeHeroNode(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var _parent := node.get_parent()
	if _parent != null:
		_parent.remove_child(node)
	node.queue_free()


## 有切好的三层立绘就用三层，没有就退回单张。
func HeroRigTextures(spritePath: String) -> Dictionary:
	var _base := spritePath.get_file().get_basename()
	if _base.is_empty():
		return {}
	var _upper := Kernel.Assets.LoadTexture(HERO_RIG_DIR + _base + "_upper.webp")
	var _legL := Kernel.Assets.LoadTexture(HERO_RIG_DIR + _base + "_leg_l.webp")
	var _legR := Kernel.Assets.LoadTexture(HERO_RIG_DIR + _base + "_leg_r.webp")
	if _upper == null or _legL == null or _legR == null:
		return {}
	var _rig := {"upper": _upper, "legL": _legL, "legR": _legR}
	# 握竿用的手是可选件：没有它钓鱼时只是手被竿挡住，不影响站立/走路。
	var _hand := Kernel.Assets.LoadTexture(HERO_RIG_DIR + _base + "_hand.webp")
	if _hand != null:
		_rig["hand"] = _hand
	# 钓鱼整身姿态（双手伸前握竿）：有它就用它当钓鱼外观，没有就走手部叠加的老路。
	var _fishPose := Kernel.Assets.LoadTexture(HERO_RIG_DIR + _base + "_fish_pose.webp")
	if _fishPose != null:
		_rig["fishPose"] = _fishPose
	return _rig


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


## 三层共用同一块画布尺寸，翻面时各自镜像一次就等于整张图镜像，位置不会错。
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
	_glowHost._size = _size
	_glowHost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heroToken.add_child(_glowHost)
	BuildHeroGlow(_glowHost, fullTexture)
	heroToken.add_child(_legL)
	heroToken.add_child(_legR)
	heroLegL = _legL
	heroLegR = _legR
	heroUpper = _upper
	heroToken.add_child(_upper)
	# 握竿的手：和上身同画布同支点，默认藏着，钓鱼时叠在竿上面，手才像真的握住。
	if rig.has("hand"):
		var _hand := MakeHeroLayer(rig["hand"], _pos, _size)
		_hand.name = "HeroGripHand"
		_hand.z_index = 3
		_hand.visible = false
		heroToken.add_child(_hand)
		heroHand = _hand
	# 钓鱼整身姿态：双手前伸合握的完整立绘，默认藏着；钓鱼时替换 upper+双腿。
	# z_index=1 盖住站立层；程序竿 z=2、双手 z=3，层序=身体<竿<手。
	if rig.has("fishPose"):
		var _pose := MakeHeroLayer(rig["fishPose"], _pos, _size)
		_pose.name = "HeroFishPose"
		_pose.z_index = 1
		_pose.visible = false
		heroToken.add_child(_pose)
		heroFishPose = _pose
	return _upper


## 髋部支点：立绘在层里的实际绘制矩形中线、纵向 62% 处。
## 收尾：拆掉英雄移动控制器（组合根按序调用）。
func Teardown() -> void:
	if heroController != null:
		heroController.Teardown()
		heroController = null


func HeroHipPoint(layer: TextureRect, size: Vector2) -> Vector2:
	var _drawn := FitTexture(size, layer.texture, Vector2.ZERO)
	return _drawn.position + Vector2(_drawn.size.x * 0.5, _drawn.size.y * HERO_HIP_UV_Y)


## 描边层挂在立绘下面当子节点：和立绘同一个 pivot/缩放，光晕始终贴着轮廓走。
func BuildHeroGlow(sprite: Control, texture: Texture2D) -> void:
	if texture == null:
		return
	var _glow := MakeOutlineRect(sprite.size, texture)
	var _material := MakeOutlineMaterial(_glow.size)
	_glow._material = _material
	sprite.add_child(_glow)
	heroGlowRect = _glow
	glowMaterial = _material
	heroArtHost = sprite


## 按宿主控件里立绘的实际绘制矩形外扩一圈做描边控件；光晕和透视描边共用，两条线才会完全重合。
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


func MakeOutlineMaterial(size: Vector2) -> ShaderMaterial:
	var _material := ShaderMaterial.new()
	_material.shader = HERO_GLOW_SHADER
	_material.set_shader_parameter("strength", 0.0)
	_material.set_shader_parameter("stepUv", Vector2(HERO_GLOW_WIDTH, HERO_GLOW_WIDTH) / size)
	return _material


## 树挡住英雄时不半隐，立绘上的光晕跟着身体一起被树冠盖住，等于什么都看不见。
## 再挂一份同形状的描边到物件层上面：只在"不半隐的遮挡物"盖住英雄时淡入，
## 身体被挡住了，轮廓仍然画在树冠上。
func BuildHeroXray(texture: Texture2D) -> void:
	if texture == null or heroSprite == null:
		return
	var _layer := Control.new()
	_layer.name = "HeroXray"
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.size = heroSprite.size
	_layer.z_index = HERO_XRAY_Z
	mapRoot.add_child(_layer)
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


## 把三层立绘实时合成到一块小 Viewport，光晕和透视描边都改采样它，腿摆动时轮廓跟着动。
## 合成坐标照搬原来"整张贴图外扩一圈"的映射（静态站姿下与旧描边逐像素重合）；
## 三层按脚→上身的顺序叠，和角色本体的绘制顺序一致，髋部接缝不会多出一条线。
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


## 透视描边是物件层外的独立控件：每帧把立绘层的位移/缩放/镜像抄过来，两条轮廓严丝合缝。
func SyncHeroXray() -> void:
	if heroXray == null or heroArtHost == null or heroToken == null:
		return
	heroXray.position = heroToken.position + heroArtHost.position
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


## 英雄身上取一批不透明采样点（棋子局部坐标）：遮挡判定拿它们去对立绘逐点查 alpha。
func BuildHeroPoints(sprite: TextureRect, texture: Texture2D) -> void:
	heroPoints = PackedVector2Array()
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
			heroPoints.append(sprite.position + _pivot + (_local - _pivot) * _artScale)
	if heroPoints.is_empty():
		heroPoints.append(sprite.position + _pivot)
	heroLocalRect = WORLD_LOGIC.PointsBounds(heroPoints)


## 钓鱼开关（表现半）：显示/收起竿线漂，并把竿梢方向对准鱼点。
## target 是世界格；内部换算成 token 局部坐标（token 挂在 map_root 下，两者同空间）。
## 关掉时传 (-1,-1) 即可。
## 有整身姿态图时：upper+双腿+手全部换成姿态图（双手前伸握竿），程序竿关闭、只拉线；
## 没有姿态图时退回老办法（右手叠加层 + 程序竿）。
func SetFishing(active: bool, target := Vector2i(-1, -1)) -> void:
	if not active or heroToken == null:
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
		fishingRig.name = "FISHING_RIG"
		# 老办法里竿要压在身体前、手之下；有姿态图时竿画在图里，rig 只画线+漂。
		fishingRig.z_index = 0
		heroToken.add_child(fishingRig)
	# 面向鱼点：竿从右手探出去，人侧对着窝才像在钓，而不是把竿横在身前。
	var _face := WORLD_LOGIC.FacingDir(heroCell, target)
	if _face != 0:
		SetHeroFacing(_face)
	SetFishPoseShown(true)
	if heroFishPose == null and heroHand != null:
		heroHand.visible = true
		SyncHeroHand()
	UpdateFishingRig()


## 咬钩表现开关（表现半）：鱼漂扑腾 2 秒；由面板的咬钩窗口经世界侧转发。
func SetFishingBite(on: bool) -> void:
	fishBite = on
	if fishingRig != null and is_instance_valid(fishingRig):
		fishingRig.call("SetBite", on)


## 整身姿态开关：把 upper/双腿/手切成钓鱼姿态图（有图才生效）。
## 位置/镜像跟随 upper，和走路起伏同一套来源，避免换图后人物位置跳一下。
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


## 握竿手和上身同画布：位置跟着步伐起伏走，朝向跟着镜像，否则翻面时手会留在原侧。
func SyncHeroHand() -> void:
	if heroHand == null or heroUpper == null:
		return
	heroHand.position = heroUpper.position
	heroHand.flip_h = heroUpper.flip_h


## 姿态图和上身同画布：位置/朝向跟着 upper 走（上下起伏也一致）。
func SyncFishPose() -> void:
	if heroFishPose == null or heroUpper == null:
		return
	heroFishPose.position = heroUpper.position
	heroFishPose.flip_h = heroUpper.flip_h


## 竿线漂的坐标：有整身姿态图时 = 图里竿梢 UV；否则 = 立绘里真实的右手掌心。
## 鱼点 = 世界格心换算到 token 局部。
func UpdateFishingRig() -> void:
	if fishingRig == null or not is_instance_valid(fishingRig) or heroToken == null:
		return
	var _usingPose: bool = heroFishPose != null and heroFishPose.visible
	var _anchor := FishTipPoint() if _usingPose else HeroHandPoint()
	var _target := Vector2.ZERO
	if fishingTarget.x >= 0:
		var _world := Callv("CellCenterWorld", [fishingTarget], Vector2.ZERO)
		if _world is Vector2:
			_target = (_world as Vector2) - heroToken.position
			_target.y -= 6.0
	else:
		_target = _anchor + Vector2(-90.0, 20.0)
	fishingRig.call("Setup", _anchor, _target, not _usingPose)
	fishingRig.call("SetBite", fishBite)


## 钓鱼姿态图里竿梢在 token 局部空间的位置（镜像时跟着翻）。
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


## 右手掌心在 token 局部空间的位置：按立绘实际绘制矩形反算贴图 UV，镜像时跟着翻。
func HeroHandPoint() -> Vector2:
	var _handUv := HERO_HAND_UV
	if heroFacing > 0:
		_handUv.x = 1.0 - _handUv.x
	var _layer: TextureRect = heroUpper if heroUpper != null else heroSprite
	if _layer == null or _layer.texture == null:
		return Vector2(HERO_SIZE.x * 0.5, HERO_SIZE.y * 0.58)
	var _drawn := FitTexture(_layer.size, _layer.texture, Vector2.ZERO)
	var _local := _drawn.position + _drawn.size * _handUv
	return _layer.position + _layer.pivot_offset + (_local - _layer.pivot_offset) * _layer.scale


## 走路朝向：等距地图上 +x 往屏幕右、+y 往屏幕左；两个方向抵消时 WorldLogic.FacingDir 返 0，保持原朝向。
func SetHeroFacing(direction: int) -> void:
	if heroSprite == null or direction == 0 or direction == heroFacing:
		return
	heroFacing = direction
	ApplyHeroFlip()
	RefreshHeroPoints()
	UpdateOcclusion()
	if fishingRig != null and is_instance_valid(fishingRig):
		UpdateFishingRig()


## 三层立绘各自镜像：三块画布一样大，合起来就是整张图翻面。
func ApplyHeroFlip() -> void:
	var _flipped: bool = heroFacing > 0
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


## 立绘原始朝左，朝右时水平镜像；遮挡采样点跟着镜像，否则挡树判定会对不上像素。
func RefreshHeroPoints() -> void:
	if heroPointsBase.is_empty():
		return
	if heroFacing <= 0:
		heroPoints = heroPointsBase.duplicate()
	else:
		var _centerX: float = heroSprite.position.x + heroSprite.size.x * 0.5
		heroPoints = PackedVector2Array()
		for _point in heroPointsBase:
			heroPoints.append(Vector2(2.0 * _centerX - _point.x, _point.y))
	heroLocalRect = WORLD_LOGIC.PointsBounds(heroPoints)


## NPC 角色单位：和玩家/队友同一套 ClickControl + MediumGround + WorldLogic 寻路；
## AI 只负责挑目标格，位移/逐格/像素插值全交给控制器。地图物件层不再画 NPC。
## NPC 执行器装配（拆件定案）：门面灌闭包 + new 出 NpcBrain；可重复调用（执行器无状态，重装无副作用）。
## 闭包只捕获 self、成员在调用时现读，地图尺寸/时钟/仓库换图后自动跟上，与怪门面同一套口径。
# ------------------------------------------------------------------ AI LOD（2026-11-14 分级定案）

## aiSettings.json 加载（缺文件/缺字段用代码内同值默认）。会话内缓存；探针可用假路径
## 验证缺文件分支（每个裸实例首次调用生效，复测换实例）。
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


## 透视描边只对不半隐的遮挡物（树 / 山石 / 矿洞）亮：会半隐的建筑本来就透出角色，不必再压一圈线。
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


var loaded:
	get:
		return Call("get__loaded")
	set(value):
		CallArg("set__loaded", value)


func OnProfileChanged(_payload: Variant) -> void:
	if not loaded or heroToken == null or not MetaMgr.IsLive():
		return
	var _roster: Array = WorldRoster()
	var _target := str(_roster[0]) if not _roster.is_empty() else ""
	if not _target.is_empty() and _target != controlledId:
		CallArg("switchControl", _target)
	else:
		Call("RefreshFollowers")
		Call("RefreshTeamSlotBar")
	Call("RefreshHeroSpeed")


## 挖掘按钮：只挖面前这一格的地面。面前有物件 / 地形不可挖就提示，不落到别的交互上。
## 挖掘从常规交互里独立出来：E 和点地面都不再挖，只有这个按钮进。
