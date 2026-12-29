extends Node

# 英雄视图,WorldView 模块化的第 5 块,负责三层立绘,走路摆动,光晕和透视描边,重建与朝向.

@warning_ignore("shadowed_global_identifier")
# 世界逻辑纯函数模块,走路姿态和朝向计算都调它.
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

# 英雄光晕向立绘外扩的边距像素.
const HERO_GLOW_MARGIN := 6.0
# 光晕描边的宽度像素.
const HERO_GLOW_WIDTH := 3.0
# 英雄光晕和透视描边共用的着色器.
const HERO_GLOW_SHADER := preload("res://Assets/Resources/Shaders/HeroOutline.gdshader")
# 透视描边层的 z 序,放在地图物件之上.
const HERO_XRAY_Z := 4096
# 英雄棋子的控件尺寸.
const HERO_SIZE := Vector2(150, 176)
# 钓鱼竿线漂的表现脚本.
const FISHING_RIG := preload("res://Assets/Scripts/Adventure/FishingRig.gd")
# 英雄立绘相对棋子画布的缩放.
const HERO_ART_SCALE := 0.8
# 三层立绘贴图所在目录.
const HERO_RIG_DIR := "art/units/rig/"
# 立绘胯部在绘制矩形里的纵向比例,腿绕这里摆.
const HERO_HIP_UV_Y := 0.62
# 钓鱼姿态图里竿梢的 UV,对应像素 (4,29) / (314,341).
const HERO_FISH_TIP_UV := Vector2(0.0127, 0.085)
# 没有姿态图时的退路,站立立绘右手掌心的 UV,对应像素 (155.8,194) / (256,341).
const HERO_HAND_UV := Vector2(0.6086, 0.5689)
# 自由行走时走一个名义格长的像素距离.
const FREE_WALK_STEP_PX := 98.0
# 走路时腿摆动的最大角度.
const HERO_LEG_SWING_DEG := 6.0
# 迈步时抬腿的像素量.
const HERO_LEG_LIFT := 2.0
# 走路时上身起伏的像素量.
const HERO_BODY_BOB := 1.0

# 窄 host,只认组合根递进来的读写回调和动作,不拿整个 WorldView.
var host: Dictionary = {}


# 保存组合根递进来的 host 回调表.
func Setup(host: Dictionary) -> void:
	self.host = host


# 无参调用 host 里的回调,回调无效时返回 null.
func Call(name: String) -> Variant:
	# 取出 host 里的回调对象,后面统一做有效性判断.
	var _cb: Variant = host.get(name)
	if _cb is Callable and (_cb as Callable).is_valid():
		return (_cb as Callable).call()
	return null


# 带一个参数调用 host 里的回调,回调无效时返回 null.
func CallArg(name: String, arg: Variant) -> Variant:
	# 取出 host 里的回调对象,带参数调用前先做有效性判断.
	var _cb: Variant = host.get(name)
	if _cb is Callable and (_cb as Callable).is_valid():
		return (_cb as Callable).call(arg)
	return null


# 带参数数组调用 host 里的回调,回调无效时返回 fallback.
func Callv(name: String, args: Array, fallback: Variant = null) -> Variant:
	# 取出 host 里的回调对象,带参数数组调用前先做有效性判断.
	var _cb: Variant = host.get(name)
	if _cb is Callable and (_cb as Callable).is_valid():
		return (_cb as Callable).callv(args)
	return fallback


# 当前操控角色的 id,读写都转发给 host.
var ControlledId:
	get:
		return Call("getControlledId")
	set(value):
		CallArg("setControlledId", value)


# 英雄立绘描边用的材质,光晕显隐时调它的强度.
var glowMaterial = null


# 光晕当前是否点亮.
var glowOn = false


# 光晕强度渐变的补间.
var glowTween = null


# 挂描边层的立绘宿主控件.
var heroArtHost = null


# 英雄所在的逻辑格,sim 事件驱动的只读缓存.
var HeroCell := Vector2i.ZERO


# 角色移动中控,在 Locomotion 和 HeroController 之间选点击路径或摇杆自由移动.
var HeroController = null


# 进图时读到的英雄数据,移动模型从这里取,没有就用地面步行缺省.
var HeroDef: Dictionary = {}


# 英雄朝向,负数朝左,正数朝右.
var HeroFacing = -1


# 英雄立绘的描边控件,光晕和合成贴图都挂在它上面.
var heroGlowRect = null


# 三层立绘统一画布的左上角位置.
var heroLayerOrigin = Vector2.ZERO


# 左腿图层控件.
var heroLegL = null


# 右腿图层控件.
var heroLegR = null


# 英雄不透明采样点的本地包围矩形.
var HeroLocalRect = Rect2()


# 英雄显示名字,缺省叫领主.
var HeroName := "领主"


# 英雄身上用于遮挡判定的不透明采样点.
var HeroPoints = PackedVector2Array()


# 面向原始朝左时的采样点副本,翻面时从它重算.
var heroPointsBase:
	get:
		return heroPointsBase
	set(value):
		heroPointsBase = value


# 英雄主立绘控件.
var heroSprite = null


# 定身期间立绘压暗用的颜色.
var HeroStunTint := Color.WHITE


# 英雄定身到哪个游戏分钟,0 表示未定身,按顶部时钟的分钟比较,3 点 05 分命中记到 3 点 10 分.
var HeroStunUntilMinute := 0


# 英雄棋子的根控件,阴影和各个立绘层都挂在它下面.
var HeroToken = null


# 钓鱼竿线漂的纯表现节点,钓鱼时挂在英雄 token 下跟着位置走.
var fishingRig = null
# 当前钓鱼目标格,坐标无效表示没有目标.
var fishingTarget := Vector2i(-1, -1)
# 咬钩扑腾状态,由面板的咬钩窗口驱动.
var fishBite := false


# 英雄上身的图层控件.
var heroUpper = null


# 握竿的手是可选图层,钓鱼时叠在竿上面,收竿就藏起来.
var heroHand = null


# 钓鱼姿态图是可选图层,双手前伸合握,钓鱼时替换 upper 和双腿两层.
var heroFishPose = null


# 透视描边的外层控件,挂在物件层之外.
var heroXray = null


# 当前世界主角在名单里的 id,换人时只重建立绘,不动格子与位置.
var leaderId := ""


# 多人渲染表,键是 actorId,值是带 actorId,node,cell,facing,name,isLocal 的字典.
var actors: Dictionary = {}


# 本地操控角色在渲染表里的 id.
var localActorId: String = 'local'


# 英雄是否在走,起步,到点,中断,定身都由输入件经 host 写这里.
var moving := false


# 物件流式对象,读写都转发给 host.
var ObjectStream:
	get:
		return Call("get__object_stream")
	set(value):
		CallArg("set__object_stream", value)


# 地图物件所在的根节点.
var ObjectsLayer:
	get:
		return Call("getObjectsLayer")
	set(value):
		CallArg("setObjectsLayer", value)


# 地图根节点,透视描边层挂在它下面.
var MapRoot:
	get:
		return Call("getMapRoot")
	set(value):
		CallArg("setMapRoot", value)


# 原始图层和姿态合成副本的配对表.
var posePairs = []


# 姿态合成用的 Viewport 根节点.
var poseRoot = null


# 把三层立绘实时合成到一块贴图的小视口.
var poseViewport = null


# 缓存下来的柔边椭圆阴影贴图.
var shadowTexture = null


# 当前走路摆动量,0 是站姿,1 是走路.
var walkAmount = 0.0


# 上一帧记录的英雄位置,用来算这一帧位移.
var WalkLastPos = Vector2.ZERO


# 当前走路相位,驱动两腿反相摆动.
var walkPhase = 0.0


# 透视描边用的材质.
var xrayMaterial = null


# 透视描边当前是否点亮.
var xrayOn = false


# 透视描边控件.
var xrayRing = null


# 透视描边强度渐变的补间.
var xrayTween = null


# 向 host 查询贴图某点的透明度,回调无效时返回 0.
func AlphaAt(texture, drawn, local) -> float:
	return float(Callv("alphaAt", [texture, drawn, local], 0.0))


# 在控件里按保持比例居中方式算贴图实际绘制矩形.
func FitTexture(controlSize, texture, offset) -> Rect2:
	# 向 host 要贴图实际绘制矩形,类型不对就按控件尺寸兜底.
	var _rect: Variant = Callv("fitTexture", [controlSize, texture, offset])
	return _rect if _rect is Rect2 else Rect2(offset, controlSize)


# 把逻辑格换成英雄的世界位置,回调无效时返回原点.
func HeroPos(cell) -> Vector2:
	# 向 host 要英雄位置,类型不对就返回原点.
	var _pos: Variant = CallArg("heroPos", cell)
	return _pos if _pos is Vector2 else Vector2.ZERO


# 按队伍名单初始化当前操控角色 id.
func InitControlledId(roster) -> void:
	CallArg("initControlledId", roster)


# 当前本地操控角色的 id,优先世界主角,其次操控角色,都没有就落到 local.
func LocalActorId() -> String:
	if not leaderId.is_empty():
		return leaderId
	# 操控角色的原始 id,host 未接上时是 null.
	var _cidRaw: Variant = ControlledId
	if _cidRaw != null:
		# 转成去掉首尾空白的字符串再判空.
		var _cid := str(_cidRaw).strip_edges()
		if not _cid.is_empty():
			return _cid
	return 'local'


# 把一名角色登记的渲染信息浅拷贝后写入渲染表,actorId 为空时不登记.
func RegisterActor(actorId: String, entry: Dictionary) -> Dictionary:
	if actorId.is_empty():
		return {}
	# 角色渲染信息的浅拷贝,补上 actorId 字段.
	var _copy := entry.duplicate()
	_copy["actorId"] = actorId
	actors[actorId] = _copy
	return _copy


# 从渲染表里移除一名角色.
func UnregisterActor(actorId: String) -> void:
	actors.erase(actorId)


# 取一名角色的渲染信息,没有时返回空字典.
func GetActor(actorId: String) -> Dictionary:
	return actors.get(actorId, {})


# 按字典序排好的全部角色 id.
func ActorIds() -> Array:
	# 渲染表里的全部角色 id,排好序再返回.
	var _ids := actors.keys()
	_ids.sort()
	return _ids


# 把本地操控角色的渲染快照同步进渲染表,换 id 时擦掉旧键.
func SyncLocalActor() -> void:
	# 本地操控角色当前的 id.
	var _id := LocalActorId()
	if localActorId != _id and actors.has(localActorId):
		actors.erase(localActorId)
	localActorId = _id
	actors[localActorId] = {
		'actorId': localActorId,
		'node': HeroToken,
		'cell': HeroCell,
		'facing': HeroFacing,
		'name': HeroName,
		'isLocal': true,
	}


# 重排精灵层级,保证遮挡顺序正确.
func ResortSprites() -> void:
	Call("resortSprites")


# 装配英雄的移动控制器.
func SetupHeroLocomotion() -> void:
	Call("setupLocomotion")


# 刷新英雄头顶的名字标签.
func UpdateHeroLabel() -> void:
	Call("updateHeroLabel")


# 刷新小地图上的英雄标记.
func UpdateMinimap() -> void:
	Call("updateMinimap")


# 按英雄当前位置更新遮挡显隐和透视描边.
func UpdateOcclusion() -> void:
	Call("updateOcclusion")


# 取世界队伍名单,回调无效时返回空数组.
func WorldRoster() -> Array:
	# 向 host 要世界队伍名单,类型不对就返回空数组.
	var _roster: Variant = Call("worldRoster")
	return _roster if _roster is Array else []


# 从渲染表读取本地操控角色节点（消费 actors 表，未登记时回退 HeroToken）.
func LocalActorNode() -> Node2D:
	var _entry: Dictionary = GetActor(LocalActorId())
	var _node: Variant = _entry.get("node", null)
	if _node is Node2D and is_instance_valid(_node):
		return _node as Node2D
	return HeroToken


# 按这一帧走过的比例推进走路相位.
func AdvanceWalkPhase() -> void:
	if HeroController == null:
		return
	if HeroController.ActiveKind() == ConstDefine.MOVE_MODE_DIRECT:
		# 自由移动没有格子段,按像素位移折算,走一个名义格长迈一步.
		var _freeNode: Node2D = LocalActorNode()
		var _freePos: Vector2 = _freeNode.position if _freeNode != null else Vector2.ZERO
		# 这一帧自由移动的像素位移,超过阈值才推进相位.
		var _freeMoved := _freePos.distance_to(WalkLastPos)
		if _freeMoved > 0.001:
			walkPhase = fmod(walkPhase + PI * _freeMoved / FREE_WALK_STEP_PX, TAU)
		WalkLastPos = _freePos
		return
	# 当前帧英雄的像素位置.
	var _posNow: Vector2 = HeroController.Position()
	# 当前正在走的格子段,含起点格和终点格.
	var _seg: Dictionary = HeroController.SegmentCells()
	# 这段格子对应的名义长度,用来把位移折算成相位.
	var _cellLen := 0.0
	if not _seg.is_empty():
		_cellLen = HeroPos(_seg["from"]).distance_to(HeroPos(_seg["to"]))
	if _cellLen > 0.01:
		walkPhase = fmod(walkPhase + PI * _posNow.distance_to(WalkLastPos) / _cellLen, TAU)
	WalkLastPos = _posNow


# 走路摆动,左右腿绕髋部反相小幅摆,迈出的那条微微抬起,上身跟着起伏.
func UpdateHeroWalk(delta: float) -> void:
	# 定身时连走路摆动一起冻住,控制器已暂停,腿别再原地摆.
	if HeroStunUntilMinute > 0:
		return
	if heroLegL == null or heroLegR == null:
		return
	# 记录上一帧的摆动量,用来判断站姿是否已经写稳.
	var _prevAmount: float = walkAmount
	walkAmount = WORLD_LOGIC.WalkAmountStep(walkAmount, moving, delta)
	if moving:
		AdvanceWalkPhase()
	# 站着不动且摆动量已经归零,姿态是常量,再算再写一遍一模一样,整帧跳过.
	# 停下那一拍摆动量从正数衰减,最后一帧正好落到 0.0 并写一次站姿,之后一直命中这里.
	if not moving and _prevAmount <= 0.0 and walkAmount <= 0.0:
		return
	# 按相位和摆动量算出腿角度,抬腿量和身体起伏.
	var _pose := WORLD_LOGIC.WalkPose(walkPhase, walkAmount, HERO_LEG_SWING_DEG, HERO_LEG_LIFT, HERO_BODY_BOB)
	# 腿摆动的角度,左右腿各取正负.
	var _angle := float(_pose["angle"])
	heroLegL.rotation = _angle
	heroLegR.rotation = -_angle
	heroLegL.position = heroLayerOrigin + Vector2(0.0, float(_pose["legLY"]))
	heroLegR.position = heroLayerOrigin + Vector2(0.0, float(_pose["legRY"]))
	heroUpper.position = heroLayerOrigin + Vector2(0.0, float(_pose["bodyBob"]))
	# 上身随步伐上下起伏,竿锚在手上,跟着挪同样的量,握持才不会脱手.
	if fishingRig != null and is_instance_valid(fishingRig):
		SyncHeroHand()
		SyncFishPose()
		UpdateFishingRig()


# 生成并缓存脚下的柔边椭圆阴影贴图.
func SoftShadowTexture() -> GradientTexture2D:
	if shadowTexture != null:
		return shadowTexture
	# 径向渐变,从半透明黑过渡到全透明.
	var _gradient := Gradient.new()
	_gradient.set_color(0, Color(0.0, 0.0, 0.0, 0.30))
	_gradient.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
	# 换成 128 乘 64 的径向渐变贴图,从中心向外变透明.
	shadowTexture = GradientTexture2D.new()
	shadowTexture.gradient = _gradient
	shadowTexture.fill = GradientTexture2D.FILL_RADIAL
	shadowTexture.fill_from = Vector2(0.5, 0.5)
	shadowTexture.fill_to = Vector2(0.5, 0.0)
	shadowTexture.width = 128
	shadowTexture.height = 64
	return shadowTexture






# 用当前操控角色的数据搭出英雄棋子,立绘,阴影,光晕和透视描边.
func BuildHero() -> void:
	# 当前可用的数据管理器单例.
	var _data = DataMgr.Instance
	# 当前世界队伍名单.
	var _roster: Array = WorldRoster()
	InitControlledId(_roster)
	# 当前操控角色的 id.
	var _heroId: String = ControlledId
	leaderId = _heroId
	# 当前角色的数据字典,数据未就绪时为空.
	var _heroDef: Dictionary = _data.Hero(_heroId) if DataMgr.IsLive() and not _heroId.is_empty() else {}
	self.HeroDef = _heroDef
	HeroName = str(_heroDef.get("name", "领主"))
	# 英雄立绘贴图,优先用立绘,没有就退回图标.
	var _texture: Texture2D = null
	if not str(_heroDef.get("sprite", "")).is_empty():
		_texture = Kernel.Assets.LoadTexture(str(_heroDef.get("sprite", "")))
	if _texture == null:
		_texture = Kernel.Assets.LoadIcon(str(_heroDef.get("icon", "knight-banner")))
	HeroToken = Control.new()
	HeroToken.size = HERO_SIZE
	HeroToken.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 脚下只留一块柔边椭圆落影,颜色淡,和角色差不多宽,不要硬边框或色条.
	var _shadow := TextureRect.new()
	_shadow.name = "Shadow"
	_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shadow.stretch_mode = TextureRect.STRETCH_SCALE
	_shadow.texture = SoftShadowTexture()
	# 阴影大小 80 乘 22,水平居中放在脚下.
	_shadow.size = Vector2(80.0, 22.0)
	_shadow.position = Vector2((HERO_SIZE.x - 80.0) * 0.5, 136.0)
	_shadow.modulate = Color(1.0, 1.0, 1.0, 0.9)
	HeroToken.add_child(_shadow)
	# 英雄主立绘控件,有三层贴图走骨架合成,否则用单张立绘.
	var _sprite: TextureRect
	# 查找英雄的三层立绘贴图,齐全才用三层.
	var _rig := HeroRigTextures(str(_heroDef.get("sprite", "")))
	if _rig.is_empty():
		_sprite = MakeHeroLayer(_texture, Vector2(4, 2), Vector2(HERO_SIZE.x - 8, HERO_SIZE.y - 22))
		_sprite.pivot_offset = Vector2(_sprite.size.x * 0.5, _sprite.size.y)
		_sprite.scale = Vector2(HERO_ART_SCALE, HERO_ART_SCALE)
		BuildHeroGlow(_sprite, _texture)
		HeroToken.add_child(_sprite)
	else:
		# 三层贴图齐全时用骨架合成立绘.
		_sprite = BuildHeroRig(_rig, _texture)
	heroSprite = _sprite
	BuildHeroPoints(_sprite, _texture)
	heroPointsBase = HeroPoints.duplicate()
	ApplyHeroFlip()
	RefreshHeroPoints()
	BuildHeroXray(_texture)
	ObjectsLayer.add_child(HeroToken)
	# 玩家角色专属,遭遇触发件挂在角色 token 上,换人重建时随 token 一起换新.
	CallArg("mountPlayerEncounter", HeroToken)
	SyncLocalActor()


# 编队变更后重建英雄,回到 1 号队长.
func RebuildHero() -> void:
	if HeroToken == null:
		return
	DisposeHeroArt()
	BuildHero()
	HeroToken.position = HeroPos(HeroCell)
	WalkLastPos = HeroToken.position
	# 重建完成后重新装配移动控制器.
	SetupHeroLocomotion()
	if HeroStunUntilMinute > 0:
		HeroToken.modulate = HeroStunTint
	ResortSprites()
	if ObjectStream != null and is_instance_valid(ObjectStream) and ObjectStream.has_method("RebuildOrder"):
		ObjectStream.RebuildOrder()
	# 最后刷新遮挡,名字标签,小地图和透视描边.
	UpdateOcclusion()
	UpdateHeroLabel()
	UpdateMinimap()
	SyncHeroXray()
	SyncLocalActor()


# 释放英雄的全部表现节点和缓存引用.
func DisposeHeroArt() -> void:
	if glowTween != null and glowTween.is_valid():
		glowTween.kill()
	glowTween = null
	glowOn = false
	# 停掉透视描边补间并复位开关.
	if xrayTween != null and xrayTween.is_valid():
		xrayTween.kill()
	xrayTween = null
	xrayOn = false
	# 把透视层,合成视口,钓具和英雄棋子从树上摘掉并释放.
	FreeHeroNode(heroXray)
	FreeHeroNode(poseViewport)
	FreeHeroNode(fishingRig)
	FreeHeroNode(HeroToken)
	# 清空英雄棋子和立绘图层引用.
	HeroToken = null
	fishingRig = null
	fishingTarget = Vector2i(-1, -1)
	heroSprite = null
	heroUpper = null
	heroHand = null
	heroFishPose = null
	heroLegL = null
	heroLegR = null
	# 清空描边和透视相关引用.
	heroGlowRect = null
	glowMaterial = null
	heroArtHost = null
	heroXray = null
	xrayRing = null
	xrayMaterial = null
	poseViewport = null
	poseRoot = null
	posePairs = []
	# 复位采样点,包围矩形和图层原点.
	heroLayerOrigin = Vector2.ZERO
	HeroPoints = PackedVector2Array()
	heroPointsBase = PackedVector2Array()
	HeroLocalRect = Rect2()
	actors.erase(localActorId)


# 从父节点摘下并释放一个英雄表现节点.
func FreeHeroNode(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	# 节点当前的父节点.
	var _parent := node.get_parent()
	if _parent != null:
		_parent.remove_child(node)
	node.queue_free()


# 有切好的三层立绘就用三层,没有就退回单张.
func HeroRigTextures(spritePath: String) -> Dictionary:
	# 立绘文件名去掉扩展名后的基础名.
	var _base := spritePath.get_file().get_basename()
	if _base.is_empty():
		return {}
	# 英雄上身贴图.
	var _upper := Kernel.Assets.LoadTexture(HERO_RIG_DIR + _base + "Upper.webp")
	# 英雄左腿贴图.
	var _legL := Kernel.Assets.LoadTexture(HERO_RIG_DIR + _base + "LegL.webp")
	# 英雄右腿贴图.
	var _legR := Kernel.Assets.LoadTexture(HERO_RIG_DIR + _base + "LegR.webp")
	if _upper == null or _legL == null or _legR == null:
		return {}
	# 三层贴图字典,键是 upper,legL 和 legR.
	var _rig := {"upper": _upper, "legL": _legL, "legR": _legR}
	# 握竿用的手是可选件,没有它钓鱼时只是手被竿挡住,不影响站立和走路.
	var _hand := Kernel.Assets.LoadTexture(HERO_RIG_DIR + _base + "Hand.webp")
	if _hand != null:
		_rig["hand"] = _hand
	# 钓鱼整身姿态是双手伸前握竿的贴图,有它就用它当钓鱼外观,没有就走手部叠加的老路.
	var _fishPose := Kernel.Assets.LoadTexture(HERO_RIG_DIR + _base + "FishPose.webp")
	if _fishPose != null:
		_rig["fishPose"] = _fishPose
	return _rig


# 创建一个英雄立绘层控件,统一鼠标穿透,拉伸方式和底部支点.
func MakeHeroLayer(texture: Texture2D, pos: Vector2, size: Vector2) -> TextureRect:
	# 新建的立绘层控件.
	var _layer := TextureRect.new()
	_layer.position = pos
	_layer.size = size
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_layer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_layer.pivot_offset = Vector2(size.x * 0.5, size.y)
	_layer.texture = texture
	return _layer


# 三层共用同一块画布尺寸,翻面时各自镜像一次就等于整张图镜像,位置不会错.
func BuildHeroRig(rig: Dictionary, fullTexture: Texture2D) -> TextureRect:
	# 三层立绘共用的基础画布尺寸.
	var _baseSize := Vector2(HERO_SIZE.x - 8, HERO_SIZE.y - 22)
	# 基础画布的底部中点支点.
	var _pivot := Vector2(_baseSize.x * 0.5, _baseSize.y)
	# 缩放后画布左上角的位置.
	var _pos := Vector2(4, 2) + _pivot * (1.0 - HERO_ART_SCALE)
	# 缩放后的三层立绘尺寸.
	var _size := _baseSize * HERO_ART_SCALE
	heroLayerOrigin = _pos
	# 上身图层.
	var _upper := MakeHeroLayer(rig["upper"], _pos, _size)
	# 左腿图层.
	var _legL := MakeHeroLayer(rig["legL"], _pos, _size)
	# 右腿图层.
	var _legR := MakeHeroLayer(rig["legR"], _pos, _size)
	# 两条腿共用的胯部支点.
	var _hip := HeroHipPoint(_upper, _size)
	_legL.pivot_offset = _hip
	_legR.pivot_offset = _hip
	# 承载描边层的控件,和三层立绘同位置同尺寸.
	var _glowHost := Control.new()
	_glowHost.position = _pos
	_glowHost.size = _size
	_glowHost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	HeroToken.add_child(_glowHost)
	BuildHeroGlow(_glowHost, fullTexture)
	# 按层序把双腿和上身挂到英雄棋子上.
	HeroToken.add_child(_legL)
	HeroToken.add_child(_legR)
	heroLegL = _legL
	heroLegR = _legR
	heroUpper = _upper
	HeroToken.add_child(_upper)
	# 握竿的手和上身同画布同支点,默认藏着,钓鱼时叠在竿上面,手才像真的握住.
	if rig.has("hand"):
		# 新建的握竿手图层.
		var _hand := MakeHeroLayer(rig["hand"], _pos, _size)
		_hand.name = "HeroGripHand"
		_hand.z_index = 3
		_hand.visible = false
		HeroToken.add_child(_hand)
		heroHand = _hand
	# 钓鱼整身姿态是双手前伸合握的完整立绘,默认藏着,钓鱼时替换 upper 和双腿.
	# 合成层 z 序为 1 盖住站立层,程序竿 z 序为 2,手 z 序为 3,层序是身体 < 竿 < 手.
	if rig.has("fishPose"):
		# 新建的钓鱼整身姿态图层.
		var _pose := MakeHeroLayer(rig["fishPose"], _pos, _size)
		_pose.name = "HeroFishPose"
		_pose.z_index = 1
		_pose.visible = false
		HeroToken.add_child(_pose)
		heroFishPose = _pose
	return _upper


# 拆掉移动控制器并清空引用.
func Teardown() -> void:
	if HeroController != null:
		HeroController.Teardown()
		HeroController = null
	actors.clear()


# 算立绘的胯部点,取实际绘制矩形中线纵向 0.62 处.
func HeroHipPoint(layer: TextureRect, size: Vector2) -> Vector2:
	# 贴图在图层控件里的实际绘制矩形.
	var _drawn := FitTexture(size, layer.texture, Vector2.ZERO)
	return _drawn.position + Vector2(_drawn.size.x * 0.5, _drawn.size.y * HERO_HIP_UV_Y)


# 描边层挂在立绘下面当子节点,和立绘同一个支点和缩放,光晕始终贴着轮廓走.
func BuildHeroGlow(sprite: Control, texture: Texture2D) -> void:
	if texture == null:
		return
	# 新建的描边控件.
	var _glow := MakeOutlineRect(sprite.size, texture)
	# 新建的描边材质.
	var _material := MakeOutlineMaterial(_glow.size)
	_glow.material = _material
	sprite.add_child(_glow)
	heroGlowRect = _glow
	glowMaterial = _material
	heroArtHost = sprite


# 按宿主控件里立绘的实际绘制矩形往外扩一圈做描边控件.
func MakeOutlineRect(hostSize: Vector2, texture: Texture2D) -> TextureRect:
	# 贴图在宿主控件里的实际绘制矩形.
	var _drawn := FitTexture(hostSize, texture, Vector2.ZERO)
	# 描边向外扩的边距.
	var _margin := HERO_GLOW_MARGIN
	# 新建的描边控件.
	var _glow := TextureRect.new()
	_glow.position = _drawn.position - Vector2(_margin, _margin)
	_glow.size = _drawn.size + Vector2(_margin, _margin) * 2.0
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glow.stretch_mode = TextureRect.STRETCH_SCALE
	_glow.texture = texture
	return _glow


# 创建描边材质,强度从 0 开始,采样步长按宽度和控件尺寸算.
func MakeOutlineMaterial(size: Vector2) -> ShaderMaterial:
	# 新建的着色器材质.
	var _material := ShaderMaterial.new()
	_material.shader = HERO_GLOW_SHADER
	_material.set_shader_parameter("strength", 0.0)
	_material.set_shader_parameter("stepUv", Vector2(HERO_GLOW_WIDTH, HERO_GLOW_WIDTH) / size)
	return _material


# 树挡住英雄时不半隐,立绘上的光晕跟着身体一起被树冠盖住,等于什么都看不见.
func BuildHeroXray(texture: Texture2D) -> void:
	if texture == null or heroSprite == null:
		return
	# 透视描边的外层控件.
	var _layer := Control.new()
	_layer.name = "HeroXray"
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.size = heroSprite.size
	_layer.z_index = HERO_XRAY_Z
	MapRoot.add_child(_layer)
	# 新建的透视描边控件.
	var _ring := MakeOutlineRect(heroSprite.size, texture)
	xrayMaterial = MakeOutlineMaterial(_ring.size)
	_ring.material = xrayMaterial
	_ring.visible = false
	_layer.add_child(_ring)
	heroXray = _layer
	xrayRing = _ring
	# 三层立绘有走路摆腿,描边贴图换成实时合成图,单张立绘没有腿,继续用静态贴图.
	if heroLegL != null:
		BuildHeroPose(texture)
	SyncHeroXray()


# 把三层立绘实时合成到一块小 Viewport,光晕和透视描边都改采样它,腿摆动时轮廓跟着动.
func BuildHeroPose(texture: Texture2D) -> void:
	if texture == null or heroGlowRect == null or heroArtHost == null or heroUpper == null:
		return
	# 贴图在立绘宿主里的实际绘制矩形.
	var _drawn := FitTexture(heroArtHost.size, texture, Vector2.ZERO)
	if _drawn.size.x <= 0.0 or _drawn.size.y <= 0.0:
		return
	# 描边控件的尺寸,也就是合成视口的尺寸.
	var _ringSize: Vector2 = heroGlowRect.size
	# 描边尺寸和实际绘制尺寸的比例.
	var _stretch := Vector2(_ringSize.x / _drawn.size.x, _ringSize.y / _drawn.size.y)
	# 实际绘制矩形左上角在英雄 token 里的位置.
	var _base: Vector2 = heroArtHost.position + _drawn.position
	# 新建合成立绘用的小视口,背景透明并每帧刷新.
	poseViewport = SubViewport.new()
	poseViewport.size = Vector2i(ceili(_ringSize.x), ceili(_ringSize.y))
	poseViewport.transparent_bg = true
	poseViewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(poseViewport)
	# 视口里放一个缩放过的根控件,把三层立绘坐标换算进去.
	poseRoot = Control.new()
	poseRoot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	poseRoot.scale = _stretch
	poseRoot.position = -Vector2(_stretch.x * _base.x, _stretch.y * _base.y)
	poseViewport.add_child(poseRoot)
	posePairs = []
	# 依次给双腿和上身各建一份合成副本.
	for _raw in [heroLegL, heroLegR, heroUpper]:
		# 当前要复制的原始图层.
		var _src := _raw as TextureRect
		if _src == null:
			continue
		# 新建的合成副本控件.
		var _copy := TextureRect.new()
		_copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_copy.expand_mode = _src.expand_mode
		_copy.stretch_mode = _src.stretch_mode
		_copy.texture = _src.texture
		# 把原始图层的贴图,尺寸,支点,位置,旋转,缩放和镜像抄给副本.
		_copy.size = _src.size
		_copy.pivot_offset = _src.pivot_offset
		_copy.position = _src.position
		_copy.rotation = _src.rotation
		_copy.scale = _src.scale
		_copy.flip_h = _src.flip_h
		poseRoot.add_child(_copy)
		posePairs.append([_src, _copy])
	# 合成视口的贴图,描边层改采样它.
	var _poseTexture: Texture2D = poseViewport.get_texture()
	heroGlowRect.texture = _poseTexture
	xrayRing.texture = _poseTexture
	# 合成图里已经按每一层自己的镜像画好了,描边层不能再翻一次.
	heroGlowRect.flip_h = false
	xrayRing.flip_h = false


# 透视描边是物件层外的独立控件,每帧把立绘层的位移,缩放,镜像抄过来,两条轮廓严丝合缝.
func SyncHeroXray() -> void:
	if heroXray == null or heroArtHost == null or HeroToken == null:
		return
	heroXray.position = HeroToken.position + heroArtHost.position
	heroXray.scale = heroArtHost.scale
	heroXray.pivot_offset = heroArtHost.pivot_offset
	if xrayRing != null and heroGlowRect != null:
		xrayRing.flip_h = heroGlowRect.flip_h
	# 合成图里的三层跟着走路姿势走,上身起伏,两条腿绕髋部摆.
	for _raw in posePairs:
		# 这一对原始图层和合成副本.
		var _pair: Array = _raw
		# 原始图层.
		var _src := _pair[0] as TextureRect
		# 合成副本控件.
		var _copy := _pair[1] as TextureRect
		if _src == null or _copy == null:
			continue
		_copy.position = _src.position
		_copy.rotation = _src.rotation
		_copy.scale = _src.scale
		_copy.pivot_offset = _src.pivot_offset
		_copy.flip_h = _src.flip_h


# 英雄身上取一批不透明采样点,坐标是棋子局部坐标,遮挡判定拿它们去对立绘逐点查 alpha.
func BuildHeroPoints(sprite: TextureRect, texture: Texture2D) -> void:
	HeroPoints = PackedVector2Array()
	# 贴图在立绘控件里的实际绘制矩形.
	var _drawn := FitTexture(sprite.size, texture, Vector2.ZERO)
	# 立绘控件的支点.
	var _pivot := sprite.pivot_offset
	# 立绘控件的缩放.
	var _artScale := sprite.scale
	# 采样网格的列数.
	var _cols := 7
	# 采样网格的行数.
	var _rows := 9
	# 逐行采样.
	for _gy in range(_rows):
		# 逐列采样.
		for _gx in range(_cols):
			# 这个采样点在绘制矩形里的局部坐标.
			var _local := _drawn.position + Vector2(
				(float(_gx) + 0.5) / float(_cols), (float(_gy) + 0.5) / float(_rows)) * _drawn.size
			if texture != null and AlphaAt(texture, _drawn, _local) <= 0.35:
				continue
			HeroPoints.append(sprite.position + _pivot + (_local - _pivot) * _artScale)
	if HeroPoints.is_empty():
		HeroPoints.append(sprite.position + _pivot)
	HeroLocalRect = WORLD_LOGIC.PointsBounds(HeroPoints)


# 钓鱼开关的表现部分,显示或收起竿线漂,并把竿梢方向对准鱼点.
func SetFishing(active: bool, target := Vector2i(-1, -1)) -> void:
	if not active or HeroToken == null:
		# 先清掉咬钩标记,再释放旧钓具和手部图层.
		fishBite = false
		if fishingRig != null and is_instance_valid(fishingRig):
			fishingRig.queue_free()
		fishingRig = null
		fishingTarget = Vector2i(-1, -1)
		if heroHand != null:
			heroHand.visible = false
		SetFishPoseShown(false)
		return
	# 记录目标格并清掉咬钩标记,准备新建钓具.
	fishingTarget = target
	fishBite = false
	if fishingRig == null or not is_instance_valid(fishingRig):
		fishingRig = FISHING_RIG.new()
		fishingRig.name = "FishingRig"
		# 老办法里竿要压在身体前和手之下,有姿态图时竿画在图里,rig 只画线和漂.
		fishingRig.z_index = 0
		HeroToken.add_child(fishingRig)
	# 面向鱼点,竿从右手探出去,人侧对着窝才像在钓,而不是把竿横在身前.
	var _face := WORLD_LOGIC.FacingDir(HeroCell, target)
	if _face != 0:
		SetHeroFacing(_face)
	SetFishPoseShown(true)
	if heroFishPose == null and heroHand != null:
		heroHand.visible = true
		SyncHeroHand()
	UpdateFishingRig()


# 咬钩表现开关,让鱼漂扑腾 2 秒.
func SetFishingBite(on: bool) -> void:
	fishBite = on
	if fishingRig != null and is_instance_valid(fishingRig):
		fishingRig.call("SetBite", on)


# 整身姿态开关,把 upper,双腿和手切成钓鱼姿态图,有图才生效.
func SetFishPoseShown(on: bool) -> void:
	if heroFishPose == null:
		return
	# 按开关显示整身姿态图,并把上身和双腿切成相反显隐.
	heroFishPose.visible = on
	if heroUpper != null:
		heroUpper.visible = not on
	if heroLegL != null:
		heroLegL.visible = not on
	if heroLegR != null:
		heroLegR.visible = not on
	if on:
		SyncFishPose()


# 握竿手和上身同画布,位置跟着步伐起伏走,朝向跟着镜像,否则翻面时手会留在原侧.
func SyncHeroHand() -> void:
	if heroHand == null or heroUpper == null:
		return
	heroHand.position = heroUpper.position
	heroHand.flip_h = heroUpper.flip_h


# 姿态图和上身同画布,位置和朝向跟着 upper 走,上下起伏也一致.
func SyncFishPose() -> void:
	if heroFishPose == null or heroUpper == null:
		return
	heroFishPose.position = heroUpper.position
	heroFishPose.flip_h = heroUpper.flip_h


# 更新竿线漂的坐标,有整身姿态图时锚点用图里竿梢的 UV.
func UpdateFishingRig() -> void:
	if fishingRig == null or not is_instance_valid(fishingRig) or HeroToken == null:
		return
	# 当前是否在用整身钓鱼姿态图.
	var _usingPose: bool = heroFishPose != null and heroFishPose.visible
	# 竿梢锚点,有姿态图时取图里竿梢,否则取右手掌心.
	var _anchor := FishTipPoint() if _usingPose else HeroHandPoint()
	# 鱼漂在英雄 token 局部空间里的目标位置.
	var _target := Vector2.ZERO
	if fishingTarget.x >= 0:
		# 目标格中心的世界坐标.
		var _world := Callv("cellCenterWorld", [fishingTarget], Vector2.ZERO)
		if _world is Vector2:
			_target = (_world as Vector2) - HeroToken.position
			_target.y -= 6.0
	else:
		_target = _anchor + Vector2(-90.0, 20.0)
	fishingRig.call("Setup", _anchor, _target, not _usingPose)
	fishingRig.call("SetBite", fishBite)


# 算钓鱼姿态图里竿梢在 token 局部空间的位置,镜像时跟着翻.
func FishTipPoint() -> Vector2:
	# 竿梢在姿态贴图里的 UV.
	var _uv := HERO_FISH_TIP_UV
	# 钓鱼姿态图图层.
	var _layer: TextureRect = heroFishPose
	if _layer == null or _layer.texture == null:
		return HeroHandPoint()
	if _layer.flip_h:
		_uv.x = 1.0 - _uv.x
	# 姿态贴图在图层里的实际绘制矩形.
	var _drawn := FitTexture(_layer.size, _layer.texture, Vector2.ZERO)
	# 竿梢在图层画布里的位置.
	var _local := _drawn.position + _drawn.size * _uv
	return _layer.position + _local


# 算右手掌心在 token 局部空间的位置,按立绘实际绘制矩形反算贴图 UV,镜像时跟着翻.
func HeroHandPoint() -> Vector2:
	# 右手掌心在立绘贴图里的 UV.
	var _handUv := HERO_HAND_UV
	if HeroFacing > 0:
		_handUv.x = 1.0 - _handUv.x
	# 手掌计算用的图层,优先上身,没有就用主立绘.
	var _layer: TextureRect = heroUpper if heroUpper != null else heroSprite
	if _layer == null or _layer.texture == null:
		return Vector2(HERO_SIZE.x * 0.5, HERO_SIZE.y * 0.58)
	# 贴图在图层里的实际绘制矩形.
	var _drawn := FitTexture(_layer.size, _layer.texture, Vector2.ZERO)
	# 掌心在图层画布里的位置.
	var _local := _drawn.position + _drawn.size * _handUv
	return _layer.position + _layer.pivot_offset + (_local - _layer.pivot_offset) * _layer.scale


# 设置走路朝向,等距地图上 x 正方向往屏幕右,y 正方向往屏幕左.
func SetHeroFacing(direction: int) -> void:
	if heroSprite == null or direction == 0 or direction == HeroFacing:
		return
	HeroFacing = direction
	ApplyHeroFlip()
	RefreshHeroPoints()
	UpdateOcclusion()
	if fishingRig != null and is_instance_valid(fishingRig):
		UpdateFishingRig()
	SyncLocalActor()


# 三层立绘各自镜像,三块画布一样大,合起来就是整张图翻面.
func ApplyHeroFlip() -> void:
	# 朝右时是否水平镜像.
	var _flipped: bool = HeroFacing > 0
	if heroSprite != null:
		heroSprite.flip_h = _flipped
	if heroLegL != null:
		heroLegL.flip_h = _flipped
	if heroLegR != null:
		heroLegR.flip_h = _flipped
	if heroGlowRect != null:
		# 有实时合成图时,镜像已经画进合成图里了,描边再翻一次会翻反.
		heroGlowRect.flip_h = _flipped if poseViewport == null else false
	if heroHand != null:
		heroHand.flip_h = _flipped
	if heroFishPose != null:
		heroFishPose.flip_h = _flipped


# 重算采样点,立绘原始朝左,朝右时水平镜像.
func RefreshHeroPoints() -> void:
	if heroPointsBase.is_empty():
		return
	if HeroFacing <= 0:
		HeroPoints = heroPointsBase.duplicate()
	else:
		# 立绘控件水平中心线,镜像采样点用.
		var _centerX: float = heroSprite.position.x + heroSprite.size.x * 0.5
		HeroPoints = PackedVector2Array()
		# 逐个把基础采样点沿中心线镜像.
		for _point in heroPointsBase:
			HeroPoints.append(Vector2(2.0 * _centerX - _point.x, _point.y))
	HeroLocalRect = WORLD_LOGIC.PointsBounds(HeroPoints)


# 英雄视图的显示开关部分,负责光晕和透视描边的渐隐渐显.
# 光晕和透视描边都通过着色器强度参数平滑过渡,切换时先停掉旧补间.
# 透视描边只在树,山石,矿洞这类不半隐的遮挡物挡住英雄时点亮.
# 会半隐的建筑本身就能透出角色,不必再加描边.
# 下面的 SetHeroGlow 和 SetHeroXray 分别控制光晕和透视描边的开关.

# 开关英雄光晕,材质强度在 0 和 1 之间平滑过渡.
func SetHeroGlow(on: bool) -> void:
	if glowMaterial == null or on == glowOn:
		return
	glowOn = on
	if glowTween != null and glowTween.is_valid():
		glowTween.kill()
	# 光晕材质当前的强度.
	var _current := float(glowMaterial.get_shader_parameter("strength"))
	# 目标强度,点亮是 1,熄灭是 0.
	var _target := 1.0 if on else 0.0
	glowTween = create_tween()
	glowTween.tween_method(
		func(value: float) -> void: glowMaterial.set_shader_parameter("strength", value),
		_current, _target, 0.18
	)


# 开关透视描边,只对不半隐的遮挡物点亮,会半隐的建筑本来就透出角色,不必再压一圈线.
func SetHeroXray(on: bool) -> void:
	if xrayRing == null or xrayMaterial == null or on == xrayOn:
		return
	xrayOn = on
	if xrayTween != null and xrayTween.is_valid():
		xrayTween.kill()
	# 透视材质当前的强度.
	var _current := float(xrayMaterial.get_shader_parameter("strength"))
	if on:
		xrayRing.show()
	# 新建补间,把透视材质强度渐变到目标值.
	xrayTween = create_tween()
	xrayTween.tween_method(
		func(value: float) -> void: xrayMaterial.set_shader_parameter("strength", value),
		_current, 1.0 if on else 0.0, 0.18
	)
	if not on:
		xrayTween.tween_callback(xrayRing.hide)


# 视图状态部分,保存 host 的加载标记,并在角色档案变化后刷新操控角色和队伍界面.
# 加载标记和 hero 相关状态都通过 host 读写,本文件只负责英雄表现.


# 界面是否已经加载完成,读写都转发给 host.
var loaded:
	get:
		return Call("get__loaded")
	set(value):
		CallArg("set__loaded", value)


# 角色档案变化时回调,加载完成且英雄存在才处理.
func OnProfileChanged(_payload: Variant) -> void:
	if not loaded or HeroToken == null or not MetaMgr.IsLive():
		return
	# 当前世界队伍名单.
	var _roster: Array = WorldRoster()
	# 名单里的 1 号队长,名单为空时为空串.
	var _target := str(_roster[0]) if not _roster.is_empty() else ""
	if not _target.is_empty() and _target != ControlledId:
		CallArg("switchControl", _target)
	else:
		Call("refreshFollowers")
		Call("refreshTeamSlotBar")
	Call("refreshHeroSpeed")


# 英雄视图只管立绘,光晕,透视描边和钓鱼表现,交互动作都通过 host 回调完成.
# 换人刷新只在加载完成且数据就绪时执行,避免重复切换操控角色.
