extends Node

# NPC 视图, WorldView 模块化的第 8 块, 负责 NPC 单位/立绘/遮挡/气泡/对话暂停/感知与世界标记

@warning_ignore("shadowed_global_identifier")
# 冒险模型定义脚本预加载, 提供物件高度等静态配置
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
@warning_ignore("shadowed_global_identifier")
# 世界逻辑脚本预加载, 提供可见区域与格子换算等纯函数
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const npcActiveWindowScript := preload("res://Assets/Scripts/Adventure/NpcActiveWindow.gd")
# 地图单格宽度像素
const TILE_W := 176.0
# 地图单格高度像素
const TILE_H := 88.0
# 单格尺寸向量
const TILE := Vector2(TILE_W, TILE_H)
# 默认镜头缩放
const CAMERA_ZOOM := 0.50
# 镜头最小缩放
const CAMERA_ZOOM_MIN := 0.30
# 镜头最大缩放
const CAMERA_ZOOM_MAX := 0.90
# 每次缩放镜头的步进倍数
const CAMERA_ZOOM_STEP := 1.10
# 可见区域判定的外扩边距像素
const VIEW_MARGIN := 8
# 对象池条目的保留时长, 单位秒
const POOL_TTL := 300.0
# 默认移动范围格数
const MOVE_RANGE := 10
# 浅水区域的格数上限
const SHALLOW_WATER_MAX_CELLS := 4
# 世界逻辑刷新间隔秒
const WORLD_LOGIC_SECONDS := 1.0
# 雷击眩晕持续的游戏内分钟数
const LIGHTNING_STUN_GAME_MINUTES := 5
# 雷击眩晕的作用半径格数
const LIGHTNING_STUN_RADIUS := 1
# 路径窗口外扩边距格数
const PATH_WINDOW_MARGIN := 5
# 单帧路径步进计算的耗时预算, 单位微秒
const PATH_STEP_BUDGET_US := 3500
# 单帧路径同步计算的耗时预算, 单位微秒
const PATH_SYNC_BUDGET_US := 4000
# 加载时单帧切片处理的耗时预算, 单位微秒
const LOAD_SLICE_US := 8000
# 加载阶段地图生成占用的时间比例
const LOAD_MAP_SHARE := 0.78
# 英雄光晕的外扩边距像素
const HERO_GLOW_MARGIN := 6.0
# 英雄光晕描边宽度像素
const HERO_GLOW_WIDTH := 3.0
# 英雄透视环显示的层级值
const HERO_XRAY_Z := 4096
# NPC 黄色透视环的光晕颜色
const NPC_GLOW_COLOR := Color(1.0, 0.82, 0.28, 1.0)
# NPC 遮挡检测的间隔秒数
const NPC_OCCLUSION_INTERVAL := 0.1
# 地图索引配置的路径常量
const MAP_INDEX := ConstDefine.MAP_INDEX_PATH
# 地图生成器脚本预加载
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
# NPC 行为大脑脚本预加载
const NPC_BRAIN := preload("res://Assets/Scripts/Adventure/NpcBrain.gd")
# NPC 世界门面脚本预加载
const NPC_WORLD := preload("res://Assets/Scripts/Adventure/NpcWorld.gd")
# 地点库门面脚本预加载, 核心代码只拿门面, 不直接依赖库实现
const PLACE_MGR := preload("res://Assets/Scripts/AI/libraries/place/PlaceMgr.gd")
# 关系库门面, 供 NpcCtx 喂近邻关系轴快照
const RELATION_MGR := preload("res://Assets/Scripts/AI/libraries/relation/RelationMgr.gd")
# 知识库门面：念知识动作按 NPC int id 与知识类别 int id 取内容
const KNOWLEDGE_MGR := preload("res://Assets/Scripts/AI/libraries/knowledge/KnowledgeMgr.gd")
# 角色范围名单（四类角色 id→名称/类别），范围快照显示名用
const ROLE_SCOPE := preload("res://Assets/Scripts/AI/RoleScope.gd")
# 方位纯计算
const DIRECTION_LOGIC := preload("res://Assets/Scripts/Adventure/DirectionLogic.gd")
# 地点库真实实现脚本, 只在本视图装配地点库时创建, 开关关掉时门面保持空壳
const PLACE_SERVICE := preload("res://Assets/Scripts/AI/libraries/place/PlaceService.gd")
# NPC 世界标记脚本预加载
const WORLD_MARKERS := preload("res://Assets/Scripts/Adventure/WorldMarkers.gd")
# 交互形状脚本预加载, 取建筑大门格偏移
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
# 建筑在屋名单字段名（实例上的运行时列表：{id, name}）
const BUILDING_INSIDE_KEY := "insideNpcs"

const NAME_TAGS := preload("res://Assets/Scripts/Adventure/WorldNameTags.gd")
# NPC 对白层脚本预加载
const NPC_SPEECH := preload("res://Assets/Scripts/Adventure/NpcSpeech.gd")
@warning_ignore("shadowed_global_identifier")
# 移动模型脚本预加载
const LOCOMOTION_MODEL := preload("res://Assets/Scripts/Locomotion/LocomotionModel.gd")
# 点击移动控制器脚本预加载
const CLICK_CONTROL := preload("res://Assets/Scripts/Locomotion/ClickControl.gd")
# 地面介质模型脚本预加载
const MEDIUM_GROUND := preload("res://Assets/Scripts/Locomotion/MediumGround.gd")
# 世界 HUD 场景路径
const WORLD_HUD_SCENE := "res://Assets/Resources/UI/World/WorldHud.tscn"
# 世界加载界面场景路径
const WORLD_LOADING_SCENE := "res://Assets/Resources/UI/World/WorldLoading.tscn"
# 采集加载界面场景路径
const GATHER_LOADING_SCENE := "res://Assets/Resources/UI/World/GatherLoading.tscn"
# 战斗界面的场景标识
const VIEW_BATTLE := &"battle"
# 跟随模式下与目标的距离上限格数
const FOLLOW_LEASH := 1
# 跟随模式重新寻路的间隔秒数
const FOLLOW_REPATH_SECONDS := 0.25
# 各类物件的显示高度表
const PROP_HEIGHTS := ADVENTURE_MODEL_DEFINE.PROP_HEIGHTS
# 英雄棋子的逻辑尺寸
const HERO_SIZE := Vector2(150, 176)
# 英雄立绘的缩放比例
const HERO_ART_SCALE := 0.8
# 英雄骨架贴图所在目录
const HERO_RIG_DIR := "art/units/rig/"
# 英雄胯部在贴图上的纵向位置比例
const HERO_HIP_UV_Y := 0.62
# 英雄移动速度, 单位像素每秒
const HERO_SPEED_PX := 300.0
# NPC 行走速度相对英雄速度的比例
const NPC_WALK_SPEED_SCALE := 0.35
# 怪物 AI 状态的同步间隔秒数
const MONSTER_AI_SYNC_SECONDS := 0.5
# NPC 对话结束后恢复 AI 前的等待缓冲秒数
const NPC_AI_RESUME_BUFFER := 5.0
# 玩家离开 NPC 多远才算脱离, 单位格, 与交互服务的 NPC 交互半径一致, 取 3 格
const NPC_PLAYER_HOLD_RANGE := 3
# AI 配置文件路径
const AI_SETTINGS_PATH := "res://Assets/Config/data/aiSettings.json"
# AI 细节档位开关的默认值
const AI_LOD_ENABLED_DEFAULT := true
# 近档决策间隔的默认值秒
const AI_LOD_NEAR_INTERVAL_DEFAULT := 0.0
# 怪物单帧思考耗时预算的默认值, 单位毫秒
const AI_MONSTER_THINK_BUDGET_MS := 2.0
# 怪物单次寻路的节点数预算默认值
const AI_MONSTER_PATH_NODE_BUDGET := 400
# 远档决策间隔的默认值秒
const AI_LOD_FAR_INTERVAL_DEFAULT := 1.0
# 视野档位滞回格数的默认值
const AI_LOD_HYSTERESIS_DEFAULT := 2
# 感知半径格数的默认值
const AI_PERCEIVE_RADIUS_DEFAULT := 8
# 对话事件存活时长的默认值秒
const AI_DIALOGUE_EVENT_TTL_DEFAULT := 5.0
# 愤怒情绪移动速度加成的默认值
const AI_MOD_ANGER_SPEED_DEFAULT := 0.5
# 恐惧情绪移动速度加成的默认值
const AI_MOD_FEAR_SPEED_DEFAULT := -0.2
# 愤怒情绪闲逛半径加成的默认值
const AI_MOD_ANGER_RADIUS_DEFAULT := 1.0
# 触摸与鼠标事件的防抖宽限毫秒数
const TOUCH_MOUSE_GRACE_MS := 350
# 自由行走时每步移动的像素距离
const FREE_WALK_STEP_PX := 98.0
# 英雄走路时腿部摆动角度
const HERO_LEG_SWING_DEG := 6.0
# 英雄走路时腿部抬起像素
const HERO_LEG_LIFT := 2.0
# 英雄走路时身体上下起伏像素
const HERO_BODY_BOB := 1.0
# 悬停高亮时使用的色调
const HOVER_TINT := Color(1.24, 1.21, 1.13, 1.0)
# 到达事件后等待的宽限毫秒数
const ARRIVAL_EVENT_GRACE_MS := 500
# 虚拟摇杆拖动的触发阈值像素
const STICK_DRAG_THRESHOLD := 18.0
# 默认每次揭示迷雾的步进格数
const DEFAULT_REVEAL_STEP := 3
# 出生点被占时向外偏移的环形半径格数
const SPAWN_SHIFT_RING := 8



# 窄接口宿主字典, 只接收组合根传入的读取/写入/依赖对象与动作回调, 不直接持有整个 WorldView
var host: Dictionary = {}
# 引用表, 存放组合根提供的模块获取回调
var refs: Dictionary = {}
# HUD 模块, 通过引用表懒取
var hudMod:
	get: return Ref("hud")
# 英雄模块, 通过引用表懒取
var heroMod:
	get: return Ref("hero")
# 物件模块, 通过引用表懒取
var objectsMod:
	get: return Ref("objects")
# 怪物模块, 通过引用表懒取
var monsterMod:
	get: return Ref("monster")
# 队伍模块, 通过引用表懒取
var teamMod:
	get: return Ref("team")
# 回调, 取英雄所在位置的像素坐标
var fnHeroPos := Callable()
# 回调, 取物件交互用的立绘矩形
var fnInteractArtRect := Callable()
# 回调, 按目标矩形适配贴图并返回实际绘制矩形
var fnFitTexture := Callable()
# 回调, 世界寻路
var fnFindPath := Callable()
# 回调, 判断某格是否在雨区
var fnCellInRain := Callable()


# 装配视图, 从宿主字典取出引用表与各项回调
func Setup(host: Dictionary) -> void:
	self.host = host
	refs = self.host.get("refs", {})
	fnHeroPos = self.host.get("fnHeroPos", Callable())
	fnInteractArtRect = self.host.get("fnInteractArtRect", Callable())
	fnFitTexture = self.host.get("fnFitTexture", Callable())
	fnFindPath = self.host.get("fnFindPath", Callable())
	fnCellInRain = self.host.get("fnCellInRain", Callable())


# 从引用表取模块, 值是有效回调时调用取结果, 否则原样返回
func Ref(name: String) -> Variant:
	# 取出引用表里的回调或引用值
	var _cb: Variant = refs.get(name)
	return _cb.call() if _cb is Callable and (_cb as Callable).is_valid() else _cb


# 调用宿主里的回调, 无效时返回空
func Call(name: String) -> Variant:
	# 从宿主字典取出对应回调
	var _cb: Variant = host.get(name)
	return _cb.call() if _cb is Callable and (_cb as Callable).is_valid() else null


# 带一个参数调用宿主里的回调, 无效时返回空
func CallArg(name: String, arg: Variant) -> Variant:
	# 从宿主字典取出对应回调
	var _cb: Variant = host.get(name)
	return _cb.call(arg) if _cb is Callable and (_cb as Callable).is_valid() else null


# 取物件的立绘矩形, 宿主未接回调时给空矩形
func InteractArtRect(obj: Dictionary) -> Rect2:
	# 调用宿主回调取立绘矩形
	var _rect: Variant = fnInteractArtRect.call(obj)
	return _rect if _rect is Rect2 else Rect2()


# 背包计数缓存, 每秒由世界侧刷新
var AiItemsCache = {}


# AI 细节档位设置缓存
var aiLod: Dictionary = {}


# 视野档位滞回的格数
var aiLodHysteresis := 2


# 任务状态缓存, 每秒由世界侧刷新
var AiQuestsCache = {}


# 镜头缩放, 转发到宿主读写
var CameraZoom:
	get:
		return Call("get__camera_zoom")
	set(value):
		CallArg("set__camera_zoom", value)


# 顶部时钟, 转发到宿主读写
var clock:
	get:
		return Call("get__clock")
	set(value):
		CallArg("set__clock", value)


# 迷雾层, 转发到宿主读写
var FogLayer:
	get:
		return Call("get__fog_layer")
	set(value):
		CallArg("set__fog_layer", value)


# 地图网格, 转发到宿主读写
var grid:
	get:
		return Call("get__grid")
	set(value):
		CallArg("set__grid", value)


# 建筑形状表, 转发到宿主读写, 取建筑大门格用
var interactShapes:
	get:
		var _v: Variant = Call("get__interact_shapes")
		return _v if _v is Dictionary else {}
	set(value):
		CallArg("set__interact_shapes", value)


# 英雄当前格子, 转发到宿主读写
var HeroCell:
	get:
		return Call("get__hero_cell")
	set(value):
		CallArg("set__hero_cell", value)

# ---- 范围快照（关系 / 目标用，四类：受控角色、NPC、怪、精英）----
# 怪物/精英范围缓存刷新间隔（秒）
const SCOPE_SCAN_REFRESH_SECONDS := 0.5
# 怪物/精英近邻缓存（来自物件仓库，type=monster）
var scopeMonsterCache: Array = []
# 怪物/精英按块分桶（块 32 格，与活跃窗口同一套块坐标），近邻扫描只查附近几块
var scopeMonsterByBlock: Dictionary = {}
# 缓存刷新时刻（毫秒）
var scopeMonsterCacheAtMs := -100000
# 敌人名 → 角色表 int id 文本（ScopeMonsterRows 刷新时建立一次）
var scopeHeroIdByName: Dictionary = {}


# 怪物/精英范围行：{id, variant=角色表 int id, name, cell, kind, tags}；每 0.5 秒从物件仓库重建一次 .
func ScopeMonsterRows() -> Array:
	var _now := Time.get_ticks_msec()
	if _now - scopeMonsterCacheAtMs < int(SCOPE_SCAN_REFRESH_SECONDS * 1000.0):
		return scopeMonsterCache
	scopeMonsterCacheAtMs = _now
	scopeMonsterCache = []
	scopeMonsterByBlock = {}
	if ObjectStore == null:
		return scopeMonsterCache
	# 角色表 名字→id（同名怪共享同一角色 id）
	if scopeHeroIdByName.is_empty():
		var _heroesPath := "res://Assets/Config/data/heroes.json"
		if FileAccess.file_exists(_heroesPath):
			var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_heroesPath))
			if _parsed is Array:
				for _hraw in (_parsed as Array):
					if _hraw is Dictionary:
						var _hn := str((_hraw as Dictionary).get("name", "")).strip_edges()
						if not _hn.is_empty():
							scopeHeroIdByName[_hn] = ConstDefine.IdText((_hraw as Dictionary).get("id", ""))
	for _raw in ObjectStore.All():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "monster" or bool(_obj.get("hidden", false)):
			continue
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _cell.x < 0 or _cell.y < 0:
			continue
		# 名字作显示；身份键 = 角色表 int id（查不到退回敌人编号）
		var _identity := str(_obj.get("name", "")).strip_edges()
		if _identity.is_empty():
			_identity = str(_obj.get("enemyId", "")).strip_edges()
		if _identity.is_empty():
			continue
		var _roleKey := str(scopeHeroIdByName.get(_identity, "")).strip_edges()
		if _roleKey.is_empty():
			_roleKey = ConstDefine.IdText(_obj.get("enemyId", _identity))
		var _elite := str(_obj.get("teamKind", "")).strip_edges() == "elite"
		var _row := {
			"id": str(_obj.get("id", "")),
			"variant": _roleKey,
			"name": _identity,
			"cell": _cell,
			"kind": "elite" if _elite else "monster",
			"tags": ["elite", "enemy"] if _elite else ["monster", "enemy"],
			"angry": false,
		}
		scopeMonsterCache.append(_row)
		# 按 32 格块分桶，供近邻扫描快速取附近块
		var _block := Vector2i(_cell.x >> 5, _cell.y >> 5)
		if not scopeMonsterByBlock.has(_block):
			scopeMonsterByBlock[_block] = []
		(scopeMonsterByBlock[_block] as Array).append(_row)
	return scopeMonsterCache


# 四类角色范围快照（供 NPC 与怪/精英共用）：附近 NPC / 受控角色 / 怪 / 精英，
# 条目字段 id / variant(身份键) / cell / dist / angry / name / kind / tags .
func ScopeScan(cell: Vector2i, radius: float) -> Array:
	var _out: Array = []
	if cell.x < 0:
		return _out
	# 社交查询只访问活跃窗口中的邻近单位。
	refreshNpcActiveWindow()
	for unit in npcActiveWindow.nearbyUnits(cell, radius):
		var _unit: Dictionary = unit
		if bool(_unit.get("hidden", false)):
			continue
		# NPC 当前所在格子
		var _unitCell: Vector2i = _unit.get("cell", Vector2i(-1, -1))
		if _unitCell.x < 0:
			continue
		# NPC 到扫描中心的距离
		var _dist := Vector2(_unitCell - cell).length()
		if _dist > radius:
			continue
		# 当前情绪是否为愤怒
		var _angry := false
		if AIMgr.IsLive() and AIMgr.Instance.has_method("CurrentEmotion"):
			_angry = str(AIMgr.Instance.CurrentEmotion(NpcActor(_unit))) == "angry"
		# NPC 对应的物件数据；身份键 = 人物表 int id（IdText）
		var _obj: Dictionary = _unit.get("obj", {})
		var _identity := ConstDefine.IdText(_obj.get("variant", ""))
		_out.append({
			# 快照字段, 编号/身份键(int id 文本)/格子/距离/是否愤怒/名字/类别
			"id": str(_obj.get("id", "")),
			"variant": _identity,
			"cell": _unitCell,
			"dist": _dist,
			"angry": _angry,
			"name": str(_obj.get("name", "")),
			"kind": "npc",
			"tags": ["npc"],
		})
	# 受控角色（玩家角色）：唯一身份，身份键 = 角色表 int id
	var _heroCell: Vector2i = HeroCell
	var _heroKey := ControlledRoleScopeKey()
	if _heroCell.x >= 0 and not _heroKey.is_empty():
		var _heroDist := Vector2(_heroCell - cell).length()
		if _heroDist <= radius:
			_out.append({
				"id": "hero:" + _heroKey,
				"variant": _heroKey,
				"cell": _heroCell,
				"dist": _heroDist,
				"angry": false,
				"name": ROLE_SCOPE.LabelOf(_heroKey),
				"kind": "player",
				"tags": ["player"],
			})
	# 怪 / 精英：按名字身份给条目（同名多只各自一条, 距离按最近那只生效）；只遍历半径覆盖到的 32 格块
	ScopeMonsterRows()
	var _span := maxi(int(ceilf(maxf(radius, 0.0))), 0)
	var _minBlock := Vector2i((cell.x - _span) >> 5, (cell.y - _span) >> 5)
	var _maxBlock := Vector2i((cell.x + _span) >> 5, (cell.y + _span) >> 5)
	for _by in range(_minBlock.y, _maxBlock.y + 1):
		for _bx in range(_minBlock.x, _maxBlock.x + 1):
			var _bucket: Variant = scopeMonsterByBlock.get(Vector2i(_bx, _by), null)
			if not (_bucket is Array):
				continue
			for _raw in (_bucket as Array):
				var _entry: Dictionary = _raw
				var _mcell: Vector2i = _entry.get("cell", Vector2i(-1, -1))
				var _mdist := Vector2(_mcell - cell).length()
				if _mdist > radius:
					continue
				_out.append({
					"id": str(_entry.get("id", "")),
					"variant": str(_entry.get("variant", "")),
					"cell": _mcell,
					"dist": _mdist,
					"angry": false,
					"name": str(_entry.get("name", "")),
					"kind": str(_entry.get("kind", "monster")),
					"tags": (_entry.get("tags", []) as Array).duplicate(),
				})
	return _out


# 受控角色在关系库/范围名单里的身份键：角色表 int id（IdText）；保存里受控 id 可能是角色名，查表换 id .
func ControlledRoleScopeKey() -> String:
	var _roleId := ControlledRoleId()
	if _roleId.is_empty():
		return ""
	if DataMgr.IsLive():
		var _row: Dictionary = DataMgr.Instance.Hero(_roleId)
		if not _row.is_empty():
			return ConstDefine.IdText(_row.get("id", _roleId))
	# 保存里已是数字 id 时直接归一，否则退回原名（避免空串）
	var _numeric := ConstDefine.IdText(_roleId)
	return _numeric


# 英雄移动速度像素值, 转发到宿主读写
var HeroSpeedPx:
	get:
		return Call("get__hero_speed_px")
	set(value):
		CallArg("set__hero_speed_px", value)


# 交互服务, 转发到宿主读写
var interaction:
	get:
		return Call("get__interaction")
	set(value):
		CallArg("set__interaction", value)


# 地图是否已加载完成, 转发到宿主读写
var loaded:
	get:
		return Call("get__loaded")
	set(value):
		CallArg("set__loaded", value)


# 地图高度格数, 转发到宿主读写
var MapH:
	get:
		return Call("get__map_h")
	set(value):
		CallArg("set__map_h", value)


# 地图宽度格数, 转发到宿主读写
var MapW:
	get:
		return Call("get__map_w")
	set(value):
		CallArg("set__map_w", value)


# NPC 行为大脑实例
var npcBrain = null


# NPC 行走使用的地面介质模型
var npcGround = null


# NPC 遮挡检测计时器
var npcOcclusionTimer = 0.0


# 对话期间是否暂停 NPC 行为
var npcPauseOnDialogue = true


# NPC 恢复行为前的等待缓冲秒数
var npcResumeBuffer = NPC_AI_RESUME_BUFFER


# NPC 专用随机数生成器, 与执行器共用
var npcRng = RandomNumberGenerator.new()


# NPC 对白层实例
var npcSpeech = null


# 地点库真实服务实例, 没挂上时为空, 门面此时是空壳
var placeService = null

# 建筑表行缓存, 进屋校验模型 npcs 默认名单用, 首次访问时读一次
var buildingRowsCache: Array = []


# NPC 单位表, 按对象编号索引
var NpcUnits = {}

# 活跃窗口组件由世界视图持有，空间索引随单位移动更新。
var npcActiveWindow = npcActiveWindowScript.new()


# NPC 行走速度比例
var npcWalkScale = NPC_WALK_SPEED_SCALE


# 物件仓库, 转发到宿主读写
var ObjectStore:
	get:
		return Call("get__object_store")
	set(value):
		CallArg("set__object_store", value)


# 物件流式层, 转发到宿主读写
var ObjectStream:
	get:
		return Call("get__object_stream")
	set(value):
		CallArg("set__object_stream", value)


# 任务编号表缓存
var questIdsCache = []


# 模拟层, 转发到宿主读写
var sim:
	get:
		return Call("get__sim")
	set(value):
		CallArg("set__sim", value)


# 世界标记实例
var worldMarkers = null
# 头顶名字标签实例
var nameTags = null


# 地面显示节点, 转发到宿主读写
var Ground:
	get:
		return Call("getGround")
	set(value):
		CallArg("setGround", value)


# 地图裁剪节点, 转发到宿主读写
var MapClip:
	get:
		return Call("getMapClip")
	set(value):
		CallArg("setMapClip", value)


# 地图根节点, 转发到宿主读写
var MapRoot:
	get:
		return Call("getMapRoot")
	set(value):
		CallArg("setMapRoot", value)


# 物件层节点, 转发到宿主读写
var ObjectsLayer:
	get:
		return Call("getObjectsLayer")
	set(value):
		CallArg("setObjectsLayer", value)


# 读取 AI 设置, 合并默认值与配置文件内容
func AISettings(path: String = AI_SETTINGS_PATH) -> Dictionary:
	if not aiLod.is_empty():
		return aiLod
	# 合并默认值与配置文件后的 AI 设置
	var _settings := {
		"enabled": AI_LOD_ENABLED_DEFAULT,
		"nearDecisionInterval": AI_LOD_NEAR_INTERVAL_DEFAULT,
		"farDecisionInterval": AI_LOD_FAR_INTERVAL_DEFAULT,
		"viewHysteresisCells": AI_LOD_HYSTERESIS_DEFAULT,
		"perceiveRadiusCells": AI_PERCEIVE_RADIUS_DEFAULT,
		"worldActiveWindowBlocks": WORLD_LOGIC.activeWindowBlocks,
		# 怪物分帧处理, 单帧思考耗时预算毫秒与单次寻路节点预算, 0 表示不限
		"monsterThinkBudgetMs": AI_MONSTER_THINK_BUDGET_MS,
		"monsterPathNodeBudget": AI_MONSTER_PATH_NODE_BUDGET,
		"npcWalkSpeedScale": NPC_WALK_SPEED_SCALE,
		"npcSocialScanRadius": 12.0,
		"npcPauseOnDialogue": true,
		"npcDialogueResumeBuffer": NPC_AI_RESUME_BUFFER,
		"npcDialogueEventTtl": AI_DIALOGUE_EVENT_TTL_DEFAULT,
		# 情绪调制配置段, 放置各项加成默认值
		"modulation": {
			"angerSpeedBonus": AI_MOD_ANGER_SPEED_DEFAULT,
			"fearSpeedBonus": AI_MOD_FEAR_SPEED_DEFAULT,
			"angerWanderRadiusBonus": AI_MOD_ANGER_RADIUS_DEFAULT,
		},
		# 扩展库开关段, 默认都开
		"libraries": {
			"place": true,
		},
	}
	if FileAccess.file_exists(path):
		# 解析 AI 配置文件内容
		var _raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if _raw is Dictionary:
			# 配置内容转成字典使用
			var _data: Dictionary = _raw
			if _data.has("enabled") and (_data["enabled"] is bool):
				_settings["enabled"] = _data["enabled"]
			# 逐项同步配置里的数值型参数
			for _key in ["nearDecisionInterval", "farDecisionInterval",
					"viewHysteresisCells", "perceiveRadiusCells", "worldActiveWindowBlocks",
					"monsterThinkBudgetMs", "monsterPathNodeBudget",
					"npcWalkSpeedScale", "npcSocialScanRadius", "npcDialogueResumeBuffer",
					"npcDialogueEventTtl"]:
				if _data.has(_key) and (_data[_key] is int or _data[_key] is float):
					_settings[_key] = _data[_key]
			# 对话暂停开关与默认行为图名称
			if _data.has("npcPauseOnDialogue") and _data["npcPauseOnDialogue"] is bool:
				_settings["npcPauseOnDialogue"] = _data["npcPauseOnDialogue"]
			if _data.has("npcDefaultAi"):
				_settings["npcDefaultAi"] = str(_data["npcDefaultAi"])
			if _data.has("monsterAiDefault"):
				_settings["monsterAiDefault"] = str(_data["monsterAiDefault"])
			# 取出情绪调制配置段
			var _mod: Variant = _data.get("modulation", null)
			if _mod is Dictionary:
				# 默认的情绪调制配置字典
				var _target: Dictionary = _settings["modulation"]
				# 逐项覆盖情绪调制配置
				for _key in ["angerSpeedBonus", "fearSpeedBonus", "angerWanderRadiusBonus"]:
					if (_mod as Dictionary).has(_key) \
							and ((_mod as Dictionary)[_key] is int or (_mod as Dictionary)[_key] is float):
						_target[_key] = (_mod as Dictionary)[_key]
			# 取出扩展库开关段, 逐项按布尔覆盖
			var _libs: Variant = _data.get("libraries", null)
			if _libs is Dictionary:
				# 默认的扩展库开关字典
				var _libTarget: Dictionary = _settings["libraries"]
				for _key in _libTarget.keys():
					if (_libs as Dictionary).has(_key) and ((_libs as Dictionary)[_key] is bool):
						_libTarget[_key] = (_libs as Dictionary)[_key]
	aiLod = _settings
	aiLodHysteresis = maxi(int(_settings.get("viewHysteresisCells", AI_LOD_HYSTERESIS_DEFAULT)), 0)
	return aiLod


# 判定 AI 细节档位, 返回 0 表示视野内按近档每拍决策, 返回 1 表示视野外按远档降频
func AIViewTier(cell: Vector2i, wasNear: bool) -> int:
	if cell.x < 0:
		return 1
	if MapRoot == null or MapClip == null:
		return 0
	# 判断格子是否在视口矩形或滞回外扩矩形内
	if WORLD_LOGIC.VisibleCellRect(MapRoot.position, MapClip.size, MapW, MapH, TILE,
			CameraZoom, 0).has_point(cell):
		return 0
	if wasNear and WORLD_LOGIC.VisibleCellRect(MapRoot.position, MapClip.size, MapW, MapH,
			TILE, CameraZoom, aiLodHysteresis).has_point(cell):
		return 0
	return 1


# 根据角色所在块刷新活跃集合。
func refreshNpcActiveWindow() -> void:
	npcActiveWindow.refresh(HeroCell)


func isNpcActive(unit: Dictionary) -> bool:
	refreshNpcActiveWindow()
	var obj: Dictionary = unit.get("obj", {})
	return npcActiveWindow.activeUnits.has(str(obj.get("id", "")))


# 按物件判 NPC 是否在屋里（隐藏中），交互服务用它拦住进屋的人。
func IsNpcObjHidden(obj: Dictionary) -> bool:
	if str(obj.get("type", "")) != "npc":
		return false
	var _unit: Variant = NpcUnits.get(str(obj.get("id", "")), null)
	if not (_unit is Dictionary):
		return false
	return bool((_unit as Dictionary).get("hidden", false))


# 感知只对活跃窗口内的 NPC 运行。
func TickNpcPerception() -> void:
	if npcBrain == null or NpcUnits.is_empty():
		return
	refreshNpcActiveWindow()
	var active: Dictionary = npcActiveWindow.activeUnits
	if sim != null:
		sim.TickNpcPerception(active)
		return
	for key in active.keys():
		npcBrain.TickPerception(active[key])


# 目睹开战事件, 开战位置取英雄所在格, 战斗总在英雄身边开始, 感知半径内的 NPC 同样触发一次被攻击情绪
func NpcWitnessBattle() -> void:
	if npcBrain == null or NpcUnits.is_empty():
		return
	# 以英雄所在格作为开战位置
	var _at: Vector2i = HeroCell
	if _at.x < 0:
		return
	refreshNpcActiveWindow()
	var active: Dictionary = npcActiveWindow.activeUnits
	if sim != null:
		sim.NpcWitnessBattle(active, _at)
		return
	for key in active.keys():
		npcBrain.PerceiveBattle(active[key], _at)


# 收尾, 退出场景树时收走 AI 大脑与气泡, 由组合根按顺序调用, 先于音频收尾
func Teardown() -> void:
	npcActiveWindow.clear()
	TeardownNpcPlace()
	if sim != null:
		sim.DisposeNpcAI()
	npcBrain = null
	if npcSpeech != null:
		npcSpeech.Clear()
		npcSpeech = null
	if nameTags != null:
		nameTags.Clear()
		nameTags = null


# 装配 NPC 行为大脑, 创建世界门面并注入各项回调
func SetupNpcBrain() -> void:
	# 读取 NPC 相关设置项
	var _npcSettings := AISettings()
	npcWalkScale = float(_npcSettings.get("npcWalkSpeedScale", NPC_WALK_SPEED_SCALE))
	npcPauseOnDialogue = bool(_npcSettings.get("npcPauseOnDialogue", true))
	npcResumeBuffer = float(_npcSettings.get("npcDialogueResumeBuffer", NPC_AI_RESUME_BUFFER))
	# 创建 NPC 世界门面实例
	var _world = NPC_WORLD.new()
	_world.HeroCell = func() -> Vector2i:
		return HeroCell
	_world.path = func(fromCell: Vector2i, toCell: Vector2i) -> Array:
		return fnFindPath.call(fromCell, toCell)
	# 注入地形阻挡/占位与地图尺寸回调
	_world.solid = func(cell: Vector2i) -> bool:
		return grid.is_point_solid(cell)
	_world.occupied = func(cell: Vector2i) -> bool:
		return ObjectStore.Has(cell)
	_world.MapSize = func() -> Vector2i:
		return Vector2i(MapW, MapH)
	# 时钟回调两条, 顶部时钟的小数小时与昼夜判定, 未接入时按正午和白天兜底,
	# 与拆件前 NPC 上下文默认值一致, 怪物门面的缺省值不同, 那边用负一表示未接入
	_world.NowHour = func() -> float:
		if not ClockMgr.IsLive() or clock == null:
			return 12.0
		return float(clock.TimeHours())
	# 注入昼夜判定与雨区判断回调
	_world.IsDay = func() -> bool:
		if not ClockMgr.IsLive() or clock == null:
			return true
		return bool(clock.IsDay())
	# 注入游戏日序号回调, 行为树按它取 NPC 当天随机数
	_world.DayIndex = func() -> int:
		if not ClockMgr.IsLive() or clock == null:
			return 0
		return int(clock.DaysElapsed())
	# 当前受控角色的角色编号（关系库按角色记录事件来源，不写 player/npc 类型字面量）
	_world.ControlledRoleId = func() -> String:
		return ControlledRoleScopeKey()
	_world.InRain = func(cell: Vector2i) -> bool:
		return fnCellInRain.call(cell)
	# 数据缓存, 世界每秒刷新一份快照, 执行器读缓存而不扫仓库, 与怪物门面保持一致
	_world.items = func() -> Dictionary:
		return AiItemsCache
	_world.quests = func() -> Dictionary:
		return AiQuestsCache
	_world.QuestIds = func() -> Array:
		return NpcQuestIds()
	# 交谈请求发布, 执行器只组装负载, 事件总线只允许视图访问
	_world.talk = func(payload: Dictionary) -> void:
		Kernel.Events.Dispatch(Topics.NPC_TALK_REQUESTED, payload)
	# 社交近邻快照, 执行器只判断最近是谁和距离多远, 这里负责产出快照,
	# 是否愤怒取情绪层当前情绪, 阈值由情绪配置决定, 隐藏中的 NPC 不进入快照;
	# 范围含四类：受控角色 / NPC / 怪 / 精英（怪同名多只给多条, 执行器按身份取最近）
	_world.NpcScan = func(cell: Vector2i, radius: float) -> Array:
		return ScopeScan(cell, radius)
	# 可破坏物快照, 只认仓库里的物件, 建筑和树与石灯都算在内, 距离按锚点格计算, 不展开占地
	_world.PropScan = func(cell: Vector2i, radius: float) -> Array:
		# 可破坏物快照结果列表
		var _out: Array = []
		if cell.x < 0 or ObjectStore == null:
			return _out
		# 按格索引扫描一个方框, 不遍历整张图的物件表, 每个 NPC 每帧都会取一次上下文
		var _span := int(ceilf(radius))
		# 按格索引的物件查询表
		var _byCell: Dictionary = ObjectStore.ByCell()
		# 纵向扫描方框内的格子
		for _dy in range(-_span, _span + 1):
			# 横向扫描方框内的格子
			for _dx in range(-_span, _span + 1):
				# 当前扫描到的格子坐标
				var _objCell := cell + Vector2i(_dx, _dy)
				# 取格子上的物件记录
				var _raw: Variant = _byCell.get(_objCell, null)
				if not (_raw is Dictionary):
					continue
				# 物件记录转成字典使用
				var _obj: Dictionary = _raw
				if str(_obj.get("type", "")) != "prop":
					continue
				# 物件到扫描中心的距离
				var _dist := Vector2(_objCell - cell).length()
				if _dist > radius:
					continue
				# 追加一条可破坏物快照字段
				_out.append({
					"id": str(_obj.get("id", "")),
					"cell": _objCell,
					"dist": _dist,
					"variant": str(_obj.get("variant", "")),
				})
		return _out
	# 跨 NPC 情绪事件发布, 执行器只组装负载, 事件总线只允许视图访问
	_world.EmotionEvent = func(payload: Dictionary) -> void:
		Kernel.Events.Dispatch(Topics.EMOTION_EVENT, payload)
	# 读取世界玩家金币, 数据模块未装载或无接口时返回 0, 执行器通过门面读取, 数据模块只允许视图访问
	_world.gold = func() -> int:
		if not DataMgr.IsLive():
			return 0
		# 取数据模块实例
		var _data = DataMgr.Instance
		if _data == null or not _data.has_method("GetCurrency"):
			return 0
		return int(_data.GetCurrency("gold"))
	# 设置 NPC 转向, 需要翻转贴图并同步黄色透视环, 执行器只负责发方向
	_world.SetFacing = func(_unit: Dictionary, direction: int) -> void:
		SetNpcFacing(_unit, direction)
	# 遮挡判定三件套, 物件层子件/谁画在谁前面/透明度采样, 都是视图的绘制私有算法
	_world.ObjectChildren = func() -> Array:
		return objectsMod.ObjectChildrenFlat()
	_world.DrawsInFront = func(occ: Control, token: Control) -> bool:
		return DrawsInFront(occ, token)
	_world.AlphaAt = func(texture: Texture2D, drawn: Rect2, local: Vector2) -> float:
		return objectsMod.AlphaAt(texture, drawn, local)
	# 进屋/出屋：改绑定建筑的在屋名单并派发消息，执行器只发动作，名单和事件归视图
	_world.NpcEnterBuilding = func(unit: Dictionary, buildingCell: Vector2i) -> bool:
		return OnNpcEnterBuilding(unit, buildingCell)
	_world.NpcLeaveBuilding = func(unit: Dictionary, buildingCell: Vector2i) -> void:
		OnNpcLeaveBuilding(unit, buildingCell)
	# 地点库回调：按种类找最近物件实例、求实例的可站落脚格、取各地点最近距离表
	_world.PlaceNearest = func(kind: String, from: Vector2i) -> Dictionary:
		return PLACE_MGR.Instance.Nearest(kind, from)
	_world.PlaceStandCell = func(hit: Dictionary, selfObj: Dictionary) -> Vector2i:
		return PlaceStandCell(hit, selfObj)
	_world.PlaceDistances = func(from: Vector2i) -> Dictionary:
		return PLACE_MGR.Instance.Distances(from)
	# 关系库回调：按角色 id 取关系轴表，关系库拔掉时门面返回空表
	_world.RelationValues = func(holder: String, target: String) -> Dictionary:
		return RELATION_MGR.Instance.Values(holder, target)
	# 知识库回调：按 NPC 表 int id 与类别 int id 取可念出的内容（同类别多候选按分值挑），拔库时返回空串
	_world.KnowledgeText = func(npcId: int, typeId: int, scoreValues: Dictionary) -> String:
		return KNOWLEDGE_MGR.Instance.PickText(npcId, typeId, scoreValues)
	# 装配地点库, 开关关掉或仓库没就绪时门面保持空壳
	SetupNpcPlace()
	# AI 细节档位判定, 执行器带上一拍档位进来, 进退档位的滞回判断放在视图侧
	_world.ViewTier = func(cell: Vector2i, wasNear: bool) -> int:
		return AIViewTier(cell, wasNear)
	# actor 的 uid 世界实例前缀与棋子逻辑尺寸, 取值与拆件前保持一致
	_world.ViewId = get_instance_id()
	_world.HeroSize = HERO_SIZE
	# 视图与执行器共用同一条随机序列, 与拆件前完全一致
	_world.rng = npcRng
	if sim != null:
		sim.SetupNpcAI(_world, AISettings())
		npcBrain = sim.NpcBrain()
	else:
		npcBrain = NPC_BRAIN.new()
		npcBrain.Setup(_world)
		npcBrain.ApplySettings(AISettings())
	# 对话事件投递回调由视图注入门面, 存活时长走同一份配置, 投递时记入黑板, 逻辑拍只推进时钟
	var _dialogueTtl := maxf(float(AISettings().get(
			"npcDialogueEventTtl", AI_DIALOGUE_EVENT_TTL_DEFAULT)), 0.0)
	_world.DialogueEventTtl = _dialogueTtl
	_world.DeliverEvent = func(targetActor: Dictionary, eventId: String,
			sourceActor: Dictionary, expectsResponse: bool) -> bool:
		if not AIMgr.IsLive():
			return false
		return bool(AIMgr.Instance.DeliverEvent(targetActor, eventId, sourceActor,
				targetActor, expectsResponse, _dialogueTtl))
	# 台词显示闭包, 转调对白层按编号取词并显示, 执行器只读取返回的是否期待回应
	_world.SayLine = func(speakerId: String, lineId: String, targetId: String) -> Dictionary:
		return npcSpeech.SayLine(speakerId, lineId, targetId) if npcSpeech != null else {}
	# 念知识显示闭包：直接说一段已取出的知识内容, 返回时长元数据
	_world.SayText = func(speakerId: String, text: String, targetId: String) -> Dictionary:
		return npcSpeech.SayText(speakerId, text, targetId) if npcSpeech != null else {}
	# 对话等待: 说话人念完上一句前, 听话人也站住面向说话人, 不先走开
	_world.HoldDialogue = func(npcId: String, seconds: float, sourceId: String) -> void:
		var _unit: Dictionary = NpcUnits.get(npcId, {})
		if _unit.is_empty():
			return
		_unit["socialPartner"] = sourceId
		_unit["socialUntil"] = maxf(float(_unit.get("socialUntil", 0.0)), seconds)
		_unit["socialRole"] = "listener"
	_world.ActorOfNpc = func(npcId: String) -> Dictionary:
		# 按编号取目标 NPC 单位
		var _targetUnit: Dictionary = NpcUnits.get(npcId, {})
		if _targetUnit.is_empty():
			return {}
		return npcBrain.NpcActor(_targetUnit)
	_world.NpcIdOfUid = func(uid: String) -> String:
		# actor 的 uid 格式为 npc 加视图编号加对象编号, 取出最后一段, 不属于本世界的 uid 返回空串
		var _prefix := "npc:%d:" % get_instance_id()
		return uid.trim_prefix(_prefix) if uid.begins_with(_prefix) else ""


# 装配地点库：aiSettings 的 libraries.place 开关打开且物件仓库就绪时建服务并挂上门面, 否则保持空壳。
func SetupNpcPlace() -> void:
	TeardownNpcPlace()
	# 地点库开关, 缺省开
	var _on := true
	var _libs: Variant = AISettings().get("libraries", null)
	if _libs is Dictionary and (_libs as Dictionary).has("place"):
		_on = bool((_libs as Dictionary)["place"])
	if not _on or ObjectStore == null:
		return
	var _service = PLACE_SERVICE.new()
	if not _service.Setup(Kernel.Assets, ObjectStore):
		return
	PLACE_MGR.Bind(_service)
	placeService = _service
	# 仓库里物件增删改后清掉地点索引, 地点查询跟仓库保持一致
	if not ObjectStore.ObjectAdded.is_connected(OnPlaceStoreChanged):
		ObjectStore.ObjectAdded.connect(OnPlaceStoreChanged)
	if not ObjectStore.ObjectRemoved.is_connected(OnPlaceStoreChanged):
		ObjectStore.ObjectRemoved.connect(OnPlaceStoreChanged)
	if not ObjectStore.ObjectMoved.is_connected(OnPlaceStoreChanged):
		ObjectStore.ObjectMoved.connect(OnPlaceStoreChanged)


# 摘掉地点库：门面换回空壳, 地点查询自然返回空。
func TeardownNpcPlace() -> void:
	if placeService != null:
		PLACE_MGR.Unbind(placeService)
		placeService = null


# 物件仓库变动回调, 只有物件类变动才清地点索引, NPC 走路不触发重建。
func OnPlaceStoreChanged(obj: Variant = null, _second: Variant = null, _third: Variant = null) -> void:
	if placeService == null or not (obj is Dictionary):
		return
	if str((obj as Dictionary).get("type", "")) == "prop":
		placeService.Invalidate()


# 取地点实例的可站落脚格：建筑走大门口, 没门或非建筑就贴占地一圈圈找可站格。
# 说话人相对某类地点最近实例的方位描述, 例如「在东南边，大概 20 步远」。
# 随机地图按当前真实布局算, 不能写死方位。
func PlaceDirDesc(npcId: String, kind: String) -> String:
	if npcId.is_empty() or kind.is_empty():
		return ""
	var _unit: Dictionary = NpcUnits.get(npcId, {}) if NpcUnits.has(npcId) else {}
	if _unit.is_empty():
		return ""
	var _from: Vector2i = _unit.get("cell", Vector2i(-1, -1))
	if _from.x < 0:
		return ""
	var _hit: Dictionary = PLACE_MGR.Instance.Nearest(kind, _from)
	if _hit.is_empty():
		return ""
	var _to: Vector2i = _hit.get("cell", Vector2i(-1, -1))
	return DIRECTION_LOGIC.Describe(_from, _to)


func PlaceStandCell(hit: Dictionary, selfObj: Dictionary) -> Vector2i:
	var _cell: Vector2i = hit.get("cell", Vector2i(-1, -1))
	if _cell.x < 0 or ObjectStore == null:
		return Vector2i(-1, -1)
	var _obj: Dictionary = ObjectStore.At(_cell)
	if _obj.is_empty():
		return Vector2i(-1, -1)
	# 建筑先按大门格算, 门格站不住时函数内部会退到门前最近可站格
	var _door := BuildingDoorStandCell(_obj, _cell, selfObj)
	if _door.x >= 0:
		return _door
	# 没有门的建筑和小件景物, 按占地（没登记占地就锚点一格）一圈圈往外找能站的格
	var _parts: Dictionary = {}
	var _offsets: Array = ObjectStore.FootprintAt(_cell)
	if _offsets.is_empty():
		_parts[_cell] = true
	else:
		for _rawOff in _offsets:
			_parts[_cell + (_rawOff as Vector2i)] = true
	for _ring in [1, 2, 3]:
		var _best := Vector2i(-1, -1)
		var _bestDist := INF
		for _rawPart in _parts.keys():
			var _part: Vector2i = _rawPart
			for _dy in range(-_ring, _ring + 1):
				for _dx in range(-_ring, _ring + 1):
					if maxi(absi(_dx), absi(_dy)) != _ring:
						continue
					var _cand := _part + Vector2i(_dx, _dy)
					if _parts.has(_cand) or not HomeCellFree(_cand, selfObj):
						continue
					var _dist := Vector2(_cand - _cell).length()
					if _dist < _bestDist:
						_bestDist = _dist
						_best = _cand
		if _best.x >= 0:
			return _best
	return Vector2i(-1, -1)


# 装配 NPC 单位, 遍历仓库里的 NPC 物件并生成棋子与控制器
func SetupNpcUnits() -> void:
	NpcUnits.clear()
	npcActiveWindow.setup(WORLD_LOGIC.activeWindowRadius(AISettings()))
	npcRng.randomize()
	if ObjectStore == null or ObjectsLayer == null:
		return
	npcGround = MEDIUM_GROUND.new()
	npcGround.Bind(grid, MapW, MapH)
	# 读取 NPC 表配置
	var _npcs := GEN.LoadNpcs()
	# 遍历仓库里的全部物件
	for _raw in ObjectStore.All():
		if not (_raw is Dictionary):
			continue
		# 单个物件记录
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "npc":
			continue
		# 按变体编号查 NPC 表行
		var _row := GEN.NpcOf(_npcs, str(_obj.get("variant", "")))
		if _row.is_empty():
			continue
		# 物件所在格子坐标
		var _cell: Vector2i = ObjectStore.CellOf(_obj)
		if _cell.x < 0:
			continue
		# 构建 NPC 棋子节点
		var _token := BuildNpcToken(_row)
		_token.position = fnHeroPos.call(_cell)
		ObjectsLayer.add_child(_token)
		# 创建 NPC 行走用的移动模型
		var _model := LOCOMOTION_MODEL.FromUnit({})
		# 取地面行走档位的速度配置
		var _walk: Dictionary = _model["byMode"]["ground"]["tiers"]["walk"]
		_walk["speed"] = (HeroSpeedPx if HeroSpeedPx > 0.0 else HERO_SPEED_PX) \
			* npcWalkScale
		# 创建点击移动控制器
		var _control = CLICK_CONTROL.new()
		_control.Setup(_model, {"ground": npcGround}, _cell,
			func(c: Vector2i) -> Vector2: return fnHeroPos.call(c),
			_token.position,
			func(p: Vector2) -> Vector2i:
				# 算出脚底位置的格坐标
				var _feet := p + Vector2(HERO_SIZE.x * 0.5, HERO_SIZE.y - 6.0)
				return WORLD_LOGIC.CellAt(_feet, MapW, MapH, TILE))
		# 组装 NPC 单位数据字典
		var _unit := {
			"obj": _obj, "row": _row, "token": _token, "sprite": _token.get_meta("sprite", null),
			"control": _control, "cell": _cell, "home": NpcHomeCell(_obj, _cell), "facing": 0,
			# 立绘朝向, 取自 NPC 表的 artFace 字段, 缺省向左, 朝右画的图翻转方向要取反
			"facesRight": str(_row.get("artFace", "left")).strip_edges().to_lower() == "right",
			"timer": npcRng.randf_range(0.6, 3.2), "walking": false,
			"aiPaused": false,
			# 交互按住标记, 玩家在身边时一直站住, 离开并等待恢复缓冲秒数后才继续原 AI
			"holdByPlayer": false, "holdWait": 0.0,
			# 情绪调制行走速度的基准值与模型引用, 执行器每拍按基准乘数写回行走速度
			"model": _model, "walkSpeedBase": float(_walk["speed"]),
			# 细节档位标记, 进入时带上上一拍档位计算滞回, 附带决策节拍累计
			"aiViewNear": false, "aiAskAcc": 0.0,
			# 感知恐惧事件源的边缘状态, 进入感知半径触发一次, 离开到半径外加两格才复位
			"percepArmed": true,
			# 日常 AI 的行为图编号与运行状态, 包含状态/时间/动作/停留/重算/目标点/随机值
			"ai": NpcAIIdOf(_obj, _row),
			"aiState": "", "aiKind": "", "aiStateTime": 0.0,
			"aiIdle": 0.0, "aiRepath": 0.0,
			"aiAction": {}, "gotoTarget": Vector2i(-1, -1),
			"aiPoints": [], "aiPatrolI": 0, "aiPoint": Vector2i(-1, -1),
			"aiActLeft": 0.0, "aiRoll": 0.0, "talkFired": false,
		}
		var npcId := str(_obj.get("id", ""))
		NpcUnits[npcId] = _unit
		npcActiveWindow.registerUnit(npcId, _unit)
		BuildNpcXray(_unit)
	refreshNpcActiveWindow()


# 取 NPC 的家格：物件记了绑定建筑就取建筑占地旁的可站格, 没记或找不到时回退出生格 .
func NpcHomeCell(obj: Dictionary, spawnCell: Vector2i) -> Vector2i:
	# 物件记的绑定建筑锚点格, 没有绑定的独立 NPC 家就是出生格 .
	var _bound: Variant = obj.get("homeBuilding", null)
	if not (_bound is Array) or (_bound as Array).size() < 2:
		return spawnCell
	var _buildingCell := Vector2i(int((_bound as Array)[0]), int((_bound as Array)[1]))
	if _buildingCell.x < 0 or _buildingCell.y < 0 or ObjectStore == null or grid == null:
		return spawnCell
	# 建筑物件不在仓库里（旧数据或被拆）时回退出生格 .
	var _building: Dictionary = ObjectStore.At(_buildingCell)
	var _buildingType := str(_building.get("type", ""))
	if _buildingType != "prop" and _buildingType != "town" and _buildingType != "building":
		return spawnCell
	# 家 = 绑定建筑的大门口：取建筑形状里画的门格，门格不可站就退门前半平面找可站格（与点击进屋落点同口径）。
	var _doorCell := BuildingDoorStandCell(_building, _buildingCell, obj)
	if _doorCell.x >= 0:
		return _doorCell
	# 建筑没画门或门格被占/不可走时，退回贴着建筑占地一圈圈往外找能站的格 .
	var _parts := {}
	var _offsets: Array = ObjectStore.FootprintAt(_buildingCell)
	if _offsets.is_empty():
		_parts[_buildingCell] = true
	else:
		for _rawOff in _offsets:
			_parts[_buildingCell + (_rawOff as Vector2i)] = true
	# 出生格本来就贴着建筑且能站时沿用出生格, 旧数据行为不变 .
	if HomeCellFree(spawnCell, obj) and HomeNearBuilding(spawnCell, _parts):
		return spawnCell
	# 贴着建筑占地一圈圈往外找能站的格, 先一圈再两圈 .
	for _ring in [1, 2]:
		for _rawPart in _parts.keys():
			var _part: Vector2i = _rawPart
			for _dy in range(-_ring, _ring + 1):
				for _dx in range(-_ring, _ring + 1):
					if maxi(absi(_dx), absi(_dy)) != _ring:
						continue
					var _cand := _part + Vector2i(_dx, _dy)
					if _parts.has(_cand):
						continue
					if HomeCellFree(_cand, obj):
						return _cand
	return spawnCell


# 取建筑物件大门口可站的格：门格可站就用门格，门格在障碍脚印里（画在门板上）就退到门前最近的可站格 .
func BuildingDoorStandCell(building: Dictionary, buildingCell: Vector2i, selfObj: Dictionary) -> Vector2i:
	if interactShapes.is_empty():
		return Vector2i(-1, -1)
	var _shape: Dictionary = INTERACT_SHAPES.ShapeOf(interactShapes, INTERACT_SHAPES.KeyOf(building))
	if _shape.is_empty():
		return Vector2i(-1, -1)
	var _door: Variant = INTERACT_SHAPES.DoorOf(_shape)
	if not (_door is Vector2):
		return Vector2i(-1, -1)
	var _doorCell := Vector2i(roundi((_door as Vector2).x), roundi((_door as Vector2).y)) + buildingCell
	if HomeCellFree(_doorCell, selfObj):
		return _doorCell
	# 门格站不住（门板红格）时，在门格周围一圈圈找可站格，优先门前方向（画面下方 dy >= 0）
	for _ring in [1, 2, 3]:
		var _best := Vector2i(-1, -1)
		var _bestFront := false
		var _bestSide := 1 << 30
		for _dy in range(-_ring, _ring + 1):
			for _dx in range(-_ring, _ring + 1):
				if maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				var _cand := _doorCell + Vector2i(_dx, _dy)
				if not HomeCellFree(_cand, selfObj):
					continue
				var _front := _dy >= 0
				var _side := absi(_dx)
				if _best.x < 0 or (_front and not _bestFront) or (_front == _bestFront and _side < _bestSide):
					_best = _cand
					_bestFront = _front
					_bestSide = _side
		if _best.x >= 0:
			return _best
	return Vector2i(-1, -1)


# 建筑模型行的 npcs 默认名单（数据编辑器建筑表按类型填的 NPC 列表）是否允许这个 NPC 进入。
func BuildingModelAllows(building: Dictionary, npcVariant: String) -> bool:
	if npcVariant.is_empty():
		return false
	if buildingRowsCache.is_empty():
		buildingRowsCache = INTERACT_SHAPES.LoadBuildingRows()
	var _variant := str(building.get("variant", "")).strip_edges()
	var _key := INTERACT_SHAPES.KeyOf(building)
	for _raw in buildingRowsCache:
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		var _rowVariant := str(_row.get("variant", "")).strip_edges()
		var _rowTag := str(_row.get("tag", "")).strip_edges()
		var _rowName := str(_row.get("name", "")).strip_edges()
		if _rowVariant != _variant and _rowTag != _key and _rowName != _key:
			continue
		var _list: Variant = _row.get("npcs", [])
		return _list is Array and (_list as Array).has(npcVariant)
	return false


# 进屋：在绑定建筑的在屋名单里记一条（id + 名字），列出当前在屋的 NPC，并发进屋消息。
func OnNpcEnterBuilding(unit: Dictionary, buildingCell: Vector2i) -> bool:
	if ObjectStore == null:
		return false
	var _building: Dictionary = ObjectStore.At(buildingCell)
	if _building.is_empty():
		return false
	# 只有建筑模型 npcs 绑定名单里的 NPC 才能进这栋楼（实例绑定名单 + 建筑模型行的默认名单）。
	var _obj: Dictionary = unit.get("obj", {})
	var _variant := str(_obj.get("variant", ""))
	var _bound: Array = _building.get("npcs", []) if _building.get("npcs", []) is Array else []
	if not _bound.has(_variant) and not BuildingModelAllows(_building, _variant):
		return false
	# 在屋名单记 {id, name}，同一个 id 只记一条。
	var _inside: Array = _building.get(BUILDING_INSIDE_KEY, [])
	if not (_inside is Array):
		_inside = []
	# 遍历已有条目，已存在就直接返回（幂等）
	var _npcId := str(_obj.get("id", ""))
	for _raw in _inside:
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == _npcId:
			return true
	_inside.append({"id": _npcId, "name": str(_obj.get("name", "")),
		"variant": _variant})
	_building[BUILDING_INSIDE_KEY] = _inside
	# 进屋消息
	Kernel.Events.Dispatch(Topics.NPC_ENTERED_BUILDING, {
		"npcId": _npcId, "npcName": str(_obj.get("name", "")),
		"buildingId": str(_building.get("id", "")),
		"buildingName": str(_building.get("name", "")),
		"buildingCell": [buildingCell.x, buildingCell.y],
		"insideCount": _inside.size(),
		"inside": _inside.duplicate(true),
	})
	return true


# 出屋：从绑定建筑的在屋名单里移除并发出门消息，进过屋才会走到这里。
func OnNpcLeaveBuilding(unit: Dictionary, buildingCell: Vector2i) -> void:
	if ObjectStore == null:
		return
	var _building: Dictionary = ObjectStore.At(buildingCell)
	if _building.is_empty():
		return
	var _obj: Dictionary = unit.get("obj", {})
	var _npcId := str(_obj.get("id", ""))
	var _inside: Array = _building.get(BUILDING_INSIDE_KEY, [])
	if not (_inside is Array) or _inside.is_empty():
		return
	var _removed := false
	for _i in range(_inside.size() - 1, -1, -1):
		var _raw: Variant = _inside[_i]
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == _npcId:
			_inside.remove_at(_i)
			_removed = true
	if not _removed:
		return
	_building[BUILDING_INSIDE_KEY] = _inside
	Kernel.Events.Dispatch(Topics.NPC_LEFT_BUILDING, {
		"npcId": _npcId, "npcName": str(_obj.get("name", "")),
		"buildingId": str(_building.get("id", "")),
		"buildingName": str(_building.get("name", "")),
		"buildingCell": [buildingCell.x, buildingCell.y],
		"insideCount": _inside.size(),
		"inside": _inside.duplicate(true),
	})


# 判断格子是不是贴着建筑占地格（切比雪夫距离 ≤ 1） .
func HomeNearBuilding(cell: Vector2i, parts: Dictionary) -> bool:
	for _rawPart in parts.keys():
		var _part: Vector2i = _rawPart
		if maxi(absi(cell.x - _part.x), absi(cell.y - _part.y)) <= 1:
			return true
	return false


# 判断格子能不能当家的落点：界内, 不在寻路障碍里, 也没被别的物件占着 .
func HomeCellFree(cell: Vector2i, selfObj: Dictionary) -> bool:
	if not WORLD_LOGIC.InBounds(cell, MapW, MapH):
		return false
	if grid != null and grid.is_point_solid(cell):
		return false
	if ObjectStore != null:
		var _at: Variant = ObjectStore.At(cell)
		if _at is Dictionary and not (_at as Dictionary).is_empty() and not is_same(_at, selfObj):
			return false
	return true


# NPC 黄色透视环, 与玩家白环共用同一份轮廓补齐算法, 只更换颜色与宿主
func BuildNpcXray(unit: Dictionary) -> void:
	# 取出 NPC 立绘节点
	var _sprite := unit.get("sprite") as TextureRect
	# 取出 NPC 棋子节点
	var _token := unit.get("token") as Control
	if _sprite == null or _token == null or MapRoot == null:
		return
	# 敌对的 NPC 类型也不给黄环, 将来网络游戏的敌对玩家若走 NPC 表, 这里直接挡掉
	var _obj: Dictionary = unit.get("obj", {})
	if bool(_obj.get("hostile", false)):
		return
	# 取出物件阵营标记
	var _faction := str(_obj.get("faction", ""))
	if _faction == "enemy" or _faction == "hostile":
		return
	# 立绘使用的贴图
	var _texture := _sprite.texture
	if _texture == null:
		return
	# 创建承载透视环的透明层
	var _layer := Control.new()
	_layer.name = "NpcXray"
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.size = _sprite.size
	_layer.z_index = HERO_XRAY_Z
	MapRoot.add_child(_layer)
	# 生成轮廓补齐用的环贴图
	var _ring: TextureRect = heroMod.MakeOutlineRect(_sprite.size, _texture)
	# 生成透视环着色器材质
	var _material: ShaderMaterial = heroMod.MakeOutlineMaterial(_ring.size)
	_material.set_shader_parameter("glowColor", NPC_GLOW_COLOR)
	_ring.material = _material
	_ring.visible = false
	_layer.add_child(_ring)
	# 把透视环节点与材质记到 NPC 单位上
	unit["xrayLayer"] = _layer
	unit["xrayRing"] = _ring
	unit["xrayMat"] = _material
	unit["xrayOn"] = false
	unit["occPoints"] = BuildNpcPoints(_sprite, _texture)
	SyncNpcXray(unit)


# 与英雄一样按立绘实际绘制矩形取网格采样点, 跳过透明像素
func BuildNpcPoints(sprite: TextureRect, texture: Texture2D) -> PackedVector2Array:
	# 遮挡采样点集合
	var _points := PackedVector2Array()
	# 立绘实际绘制的矩形区域
	var _drawn: Rect2 = fnFitTexture.call(sprite.size, texture, Vector2.ZERO)
	# 立绘轴心偏移
	var _pivot := sprite.pivot_offset
	# 立绘缩放比例
	var _artScale := sprite.scale
	# 横向采样列数
	var _cols := 3
	# 纵向采样行数
	var _rows := 4
	# 逐行遍历采样网格
	for _gy in range(_rows):
		# 逐列遍历采样网格
		for _gx in range(_cols):
			# 当前采样点在立绘局部坐标系里的位置
			var _local: Vector2 = _drawn.position + Vector2(
				(float(_gx) + 0.5) / float(_cols), (float(_gy) + 0.5) / float(_rows)) * _drawn.size
			if objectsMod.AlphaAt(texture, _drawn, _local) <= 0.35:
				continue
			_points.append(sprite.position + _pivot + (_local - _pivot) * _artScale)
	if _points.is_empty():
		_points.append(sprite.position + _pivot)
	return _points


# 每帧把透视环的位置/缩放/轴心/翻面同步成 NPC 立绘的样子
func SyncNpcXray(unit: Dictionary) -> void:
	# 取出透视环透明层
	var _layer := unit.get("xrayLayer") as Control
	# 取出 NPC 棋子节点
	var _token := unit.get("token") as Control
	# 取出 NPC 立绘节点
	var _sprite := unit.get("sprite") as TextureRect
	if _layer == null or _token == null or _sprite == null:
		return
	if not is_instance_valid(_layer) or not is_instance_valid(_token) or not is_instance_valid(_sprite):
		return
	_layer.position = _token.position + _sprite.position
	_layer.scale = _sprite.scale
	_layer.pivot_offset = _sprite.pivot_offset
	# 取出透视环贴图节点
	var _ring := unit.get("xrayRing") as TextureRect
	if _ring != null:
		_ring.flip_h = _sprite.flip_h


# 只对 NPC 自己身上的采样点做遮挡判定
func UpdateNpcOcclusion(unit: Dictionary) -> void:
	SetNpcGlow(unit, NpcOccluded(unit))


# 逻辑在 NPC 行为大脑脚本里。这里做一层薄转发保留旧调用，测试和黄环同步按原名调。
func NpcOccluded(unit: Dictionary) -> bool:
	return npcBrain.NpcOccluded(unit)


# 按当前像素下沿判断谁画在谁前面, 与物件模块的层序规则一致
func DrawsInFront(occ: Control, token: Control) -> bool:
	# 遮挡物下沿纵坐标
	var _occY := occ.position.y + occ.size.y
	# NPC 棋子下沿纵坐标
	var _npcY := token.position.y + token.size.y
	if _occY < _npcY - 0.5:
		return false
	if _occY > _npcY + 0.5:
		return true
	# 遮挡物横向中心坐标
	var _occX := occ.position.x + occ.size.x * 0.5
	# NPC 棋子横向中心坐标
	var _npcX := token.position.x + token.size.x * 0.5
	return _occX <= _npcX


# 开关 NPC 黄色光晕, 用补间动画渐变光晕强度并控制透视环显隐
func SetNpcGlow(unit: Dictionary, on: bool) -> void:
	# 取 NPC 透视环材质
	var _material := unit.get("xrayMat") as ShaderMaterial
	# 取 NPC 透视环贴图节点
	var _ring := unit.get("xrayRing") as TextureRect
	if _material == null or _ring == null:
		return
	if on == bool(unit.get("xrayOn", false)):
		return
	unit["xrayOn"] = on
	# 取上一次的光晕补间动画
	var _tween: Tween = unit.get("xrayTween")
	if _tween != null and _tween.is_valid():
		_tween.kill()
	# 当前光晕强度
	var _current := float(_material.get_shader_parameter("strength"))
	if on and is_instance_valid(_ring):
		_ring.show()
	_tween = create_tween()
	# 补间渐变光晕强度, 关闭时结束后隐藏透视环
	_tween.tween_method(
		func(value: float) -> void: _material.set_shader_parameter("strength", value),
		_current, 1.0 if on else 0.0, 0.18
	)
	if not on:
		_tween.tween_callback(_ring.hide)
	unit["xrayTween"] = _tween


# 构建 NPC 棋子, 生成阴影与立绘层并挂到棋子节点上
func BuildNpcToken(row: Dictionary) -> Control:
	# 创建 NPC 棋子根节点
	var _token := Control.new()
	_token.size = HERO_SIZE
	_token.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 创建脚下阴影贴图节点
	var _shadow := TextureRect.new()
	_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shadow.stretch_mode = TextureRect.STRETCH_SCALE
	_shadow.texture = heroMod.SoftShadowTexture()
	_shadow.size = Vector2(80.0, 22.0)
	_shadow.position = Vector2((HERO_SIZE.x - 80.0) * 0.5, 136.0)
	_shadow.modulate = Color(1.0, 1.0, 1.0, 0.9)
	_token.add_child(_shadow)
	# NPC 立绘贴图
	var _texture: Texture2D = null
	# NPC 表里配置的立绘路径
	var _path := str(row.get("portrait", ""))
	if not _path.is_empty():
		_texture = Kernel.Assets.LoadTexture(_path)
	if _texture == null:
		_texture = Kernel.Assets.LoadIcon("knight-banner")
	# 生成立绘层节点
	var _sprite: TextureRect = heroMod.MakeHeroLayer(_texture, Vector2(4, 2),
		Vector2(HERO_SIZE.x - 8, HERO_SIZE.y - 22))
	_sprite.pivot_offset = Vector2(_sprite.size.x * 0.5, _sprite.size.y)
	_sprite.scale = Vector2(HERO_ART_SCALE, HERO_ART_SCALE)
	_token.add_child(_sprite)
	_token.set_meta("sprite", _sprite)
	return _token


# 每帧推进, 先更新控制器再让棋子跟随像素位置, 并处理遮挡/交互按住/移动与 AI
func TickNpcUnits(delta: float) -> void:
	if not loaded or NpcUnits.is_empty():
		return
	npcOcclusionTimer -= delta
	# 本帧是否需要更新遮挡判定
	var _checkOcclusion: bool = npcOcclusionTimer <= 0.0
	if _checkOcclusion:
		npcOcclusionTimer = NPC_OCCLUSION_INTERVAL
	refreshNpcActiveWindow()
	# 只推进活跃窗口内的 NPC，窗口外保留原有状态。
	for _key in npcActiveWindow.activeUnits.keys():
		var _unit: Dictionary = NpcUnits[_key]
		# 当前 NPC 的移动控制器
		var _control = _unit["control"]
		# 当前 NPC 的棋子节点
		var _token := _unit["token"] as Control
		if _control == null or _token == null or not is_instance_valid(_token):
			continue
		_control.Tick(delta)
		_token.position = _control.Position()
		SyncNpcXray(_unit)
		if _checkOcclusion:
			UpdateNpcOcclusion(_unit)
		# 交互状态处理, 默认硬暂停 NPC 行为, 关闭暂停后由行为图的对话分支决定对话中做什么,
		# 对话状态只作为行为图上下文输入
		# 交互按住, 玩家在交互保持范围内就一直站住,
		# 离开后数满恢复缓冲秒数才恢复原 AI, AI 状态不清空, 继续之前的日常行为图
		if bool(_unit.get("holdByPlayer", false)):
			# 英雄当前所在格子
			var _heroCell: Vector2i = self.HeroCell
			# NPC 当前所在格子
			var _unitCell: Vector2i = _unit.get("cell", Vector2i(-1, -1))
			# 判断英雄与 NPC 的格子距离是否在保持范围内
			var _near: bool = _heroCell.x >= 0 and _unitCell.x >= 0 \
				and maxi(absi(_heroCell.x - _unitCell.x), absi(_heroCell.y - _unitCell.y)) \
					<= NPC_PLAYER_HOLD_RANGE
			# 玩家仍在保持范围内, 重新填满等待时间
			if _near:
				_unit["holdWait"] = npcResumeBuffer
			else:
				# 玩家已离开, 倒计时结束后解除按住并恢复行为
				_unit["holdWait"] = float(_unit.get("holdWait", npcResumeBuffer)) - delta
				if float(_unit["holdWait"]) <= 0.0:
					_unit["holdByPlayer"] = false
					_unit["holdWait"] = 0.0
					_unit["aiPaused"] = false
					_unit["walking"] = false
					_unit["timer"] = 0.0
		# 对话暂停开启时, 被暂停的 NPC 原地站住不移动
		if bool(_unit.get("aiPaused", false)) and npcPauseOnDialogue:
			_unit["walking"] = false
			continue
		# 社交停顿生效中（被制住 / 被搭话）还在走路的 NPC 立刻停步：
		# 不把手里那条闲逛路线走完，避免一边冒泡一边走远、对话节奏对不上。
		if float(_unit.get("socialUntil", 0.0)) > 0.0 and _control.IsMoving():
			_control.Abort()
			_unit["walking"] = false
		# 当前 NPC 是否正在移动
		var _moving: bool = _control.IsMoving()
		if _moving:
			# 取出当前移动路段的起点与终点格
			var _seg: Dictionary = _control.SegmentCells()
			if not _seg.is_empty():
				SetNpcFacing(_unit, WORLD_LOGIC.FacingDir(_seg["from"], _seg["to"]))
		elif bool(_unit.get("walking", false)):
			_unit["walking"] = false
			_unit["timer"] = npcRng.randf_range(1.2, 3.8)
			# 闲逛走到目标点后歇一下, 时长由动作的 pause 参数决定
			if str(_unit.get("aiKind", "")) == "wander":
				_unit["aiIdle"] = NpcPauseOf(_unit)
		_unit["walking"] = _moving
		# 控制器当前所在格子
		var _cell: Vector2i = _control.CurrentCell()
		if _cell != _unit["cell"]:
			# 移动前的旧格子
			var _oldCell: Vector2i = _unit["cell"]
			# 只推进逻辑格, 推不动时比如压到建筑或别的 NPC 就中止这条路并回到原格,
			# 绝不能把原格上的建筑当成 NPC 搬走, NPC 挪格不封格
			if not sim.MoveObject(_unit["obj"], _oldCell, _cell, false):
				# 旧格子对应的像素位置
				var _backPos: Vector2 = fnHeroPos.call(_oldCell)
				_control.Abort()
				_control.Adopt(_backPos, _oldCell)
				_token.position = _backPos
				_unit["timer"] = npcRng.randf_range(1.0, 2.2)
				_unit["walking"] = false
				continue
			_unit["cell"] = _cell
			npcActiveWindow.moveUnit(str(_key), _cell)
			if not npcActiveWindow.activeUnits.has(_key):
				continue
			# 不为 NPC 每步做整层重排 z, 物件层序缓存与视图全排序交替写会把
			# 建筑和树的层序反复顶回旧值, 看起来像建筑在飘或闪, NPC 棋子的下沿 z
			# 留到下一次正常的物件重排时一起校准
		if _moving:
			continue
		TickNpcAI(_unit, delta)
	# NPC 之间的层序, 每帧按脚下位置做局部交换, 不是整层重排, 避免两个人交错时
	# 互相当对方是空气, 与 NPC 每步不整层重排的做法兼容
	SortNpcZ()


## 只查询视口附近的单位，包含休眠但仍可见的 NPC。
func visibleNpcUnits() -> Array:
	if MapRoot == null or MapClip == null or CameraZoom <= 0.0:
		return npcActiveWindow.activeUnits.values()
	var rect := WORLD_LOGIC.VisibleCellRect(MapRoot.position, MapClip.size, MapW, MapH,
		TILE, CameraZoom, maxi(aiLodHysteresis, 2))
	return npcActiveWindow.unitsInRect(rect)


# 按位置校正 NPC 棋子之间的 z 值, 下沿纵坐标大的在前
func SortNpcZ() -> void:
	# 待排序的 NPC 棋子列表
	var _tokens: Array = []
	# 收集视口附近可见的 NPC 棋子。
	for unit in visibleNpcUnits():
		var _unit: Dictionary = unit
		if bool(_unit.get("hidden", false)):
			continue
		# 当前 NPC 的棋子节点
		var _token := _unit.get("token") as Control
		if _token != null and is_instance_valid(_token) and _token.visible:
			_tokens.append(_token)
	if _tokens.size() < 2:
		return
	# 外层遍历棋子列表
	for _i in range(_tokens.size()):
		# 内层遍历后续棋子做两两比较
		for _j in range(_i + 1, _tokens.size()):
			# 参与比较的第一个棋子
			var _a := _tokens[_i] as Control
			# 参与比较的第二个棋子
			var _b := _tokens[_j] as Control
			# 第一个棋子的下沿纵坐标
			var _aY := _a.position.y + _a.size.y
			# 第二个棋子的下沿纵坐标
			var _bY := _b.position.y + _b.size.y
			# 第一个棋子是否应该显示在前面
			var _aFront := false
			if _aY > _bY + 0.5:
				_aFront = true
			elif absf(_aY - _bY) <= 0.5:
				# 第一个棋子的横向中心坐标
				var _aX := _a.position.x + _a.size.x * 0.5
				# 第二个棋子的横向中心坐标
				var _bX := _b.position.x + _b.size.x * 0.5
				_aFront = _aX <= _bX
			if _aFront and _a.z_index < _b.z_index:
				# 暂存第一个棋子的层级值
				var _tmp := _a.z_index
				_a.z_index = _b.z_index
				_b.z_index = _tmp
			elif not _aFront and _a.z_index > _b.z_index:
				# 暂存第一个棋子的层级值用于交换
				var _tmp2 := _a.z_index
				_a.z_index = _b.z_index
				_b.z_index = _tmp2


# 取 NPC 的 AI 行为图编号, 优先物件配置, 其次 NPC 表行, 最后默认日常图, 逻辑在行为大脑脚本里
func NpcAIIdOf(obj: Dictionary, row: Dictionary) -> String:
	return npcBrain.NpcAIIdOf(obj, row)


# 内景关闭后一次性对齐：每个 NPC 下一拍强制向 AI 要一次意图，按当前时间与天气重新决策，
# 冻结期间没走的短冷却一并清掉，长时长动作（坐/睡/工作剩余时间）保留。
func AlignNpcIntentAfterInterior() -> void:
	for _key in NpcUnits.keys():
		var _unit: Dictionary = NpcUnits[_key]
		if _unit.is_empty():
			continue
		_unit["aiHold"] = 0.0
		_unit["aiIdle"] = 0.0
		_unit["aiRepath"] = 0.0
		_unit["aiAskNow"] = true
		_unit["aiAskAcc"] = 0.0


# 每拍向 AI 服务要一次意图, 把动作翻成挑目标格并交给点击移动控制器寻路
func TickNpcAI(unit: Dictionary, delta: float) -> void:
	if sim != null:
		sim.TickNpcAI(unit, delta)
		return
	npcBrain.TickNpcAI(unit, delta)


# 没有 AI 结果时的兜底旧行为, 计时到就在出生格附近三格内挑一格走
func NpcAIFallback(unit: Dictionary, delta: float) -> void:
	if sim != null:
		sim.NpcAIFallback(unit, delta)
		return
	npcBrain.NpcAIFallback(unit, delta)


# 让 NPC 控制器走一条到目标格的路
func NpcWalkTo(unit: Dictionary, target: Vector2i) -> bool:
	return npcBrain.NpcWalkTo(unit, target)


# 取日常 AI 的 actor, uid 带世界实例前缀, 行为树进度按 uid 记录
func NpcActor(unit: Dictionary) -> Dictionary:
	return npcBrain.NpcActor(unit)


# 当前受控角色的角色编号（角色表 id）；没有队伍模块或未选角色时为空串
func ControlledRoleId() -> String:
	var _team = teamMod
	if _team == null or not is_instance_valid(_team):
		return ""
	return str(_team.ControlledId).strip_edges()


# 取日常 AI 的上下文, 距离按格计算, 时钟取顶部时钟, 对话状态记录是否正在对话
func NpcCtx(unit: Dictionary) -> Dictionary:
	return npcBrain.NpcCtx(unit)


# 取动作配置里的目标点坐标
func NpcActionPoint(action: Dictionary) -> Vector2i:
	return npcBrain.NpcActionPoint(action)


# 取上下文里的金币数, 即世界玩家的金币, 数据模块未装载或无接口时返回 0
func NpcGold() -> int:
	return npcBrain.NpcGold()


# 生成背包计数快照, 键为物品定义编号, 值为数量, 数据模块未装载时返回空字典
func BuildItemCounts() -> Dictionary:
	# 背包计数结果字典
	var _out: Dictionary = {}
	if not DataMgr.IsLive():
		return _out
	# 取数据模块实例
	var _data = DataMgr.Instance
	if _data == null or not _data.has_method("AllStacks"):
		return _out
	# 遍历全部背包堆叠记录
	for _raw in _data.AllStacks():
		if not (_raw is Dictionary):
			continue
		# 单条背包堆叠记录
		var _stack: Dictionary = _raw
		# 堆叠的物品定义编号
		var _defId := str(_stack.get("defId", "")).strip_edges()
		if _defId.is_empty():
			continue
		_out[_defId] = int(_out.get(_defId, 0)) + int(_stack.get("qty", 0))
	return _out


# 生成任务状态快照, 键为任务编号, 值为 0 未接 1 可接 2 已完成, 任务管理只允许视图访问
func BuildQuestStates() -> Dictionary:
	# 任务状态结果字典
	var _out: Dictionary = {}
	# 逐个读取任务编号
	for _rawId in NpcQuestIds():
		# 当前任务编号
		var _questId := str(_rawId)
		# 当前任务状态, 默认未接
		var _state := 0
		if QuestMgr.QuestComplete(_questId):
			_state = 2
		elif QuestMgr.QuestAvailable(_questId):
			_state = 1
		_out[_questId] = _state
	return _out


# 懒加载任务编号表, 缓存为空时才读盘, 读一次后随世界常驻
func NpcQuestIds() -> Array:
	if questIdsCache.is_empty():
		questIdsCache = LoadQuestIds()
	return questIdsCache


# 读取任务编号表, 数据随包发布, 读取失败时返回空数组
func LoadQuestIds() -> Array:
	# 任务编号结果数组
	var _out: Array = []
	# 任务配置文件路径
	var _path := "res://Assets/Config/data/quests.json"
	if not FileAccess.file_exists(_path):
		return _out
	# 解析任务配置文件内容
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
	if not (_parsed is Array):
		return _out
	# 逐条读取任务配置
	for _row in _parsed:
		if _row is Dictionary:
			# 任务配置里的任务编号
			var _questId := str((_row as Dictionary).get("id", "")).strip_edges()
			if not _questId.is_empty():
				_out.append(_questId)
	return _out


# 把配置值转成数字, 无效时用备用值
func NpcNum(raw: Variant, fallback: float) -> float:
	return npcBrain.NpcNum(raw, fallback)


# 取闲逛的停留时长, 读取动作的 pause 参数, 支持区间或数字, 缺省在 1.2 到 3.2 秒之间随机
func NpcPauseOf(unit: Dictionary) -> float:
	return npcBrain.NpcPauseOf(unit)


# 多点巡逻, 按点列循环行走, 每到一个点歇 wait 秒
func TickNpcPatrol(unit: Dictionary) -> void:
	npcBrain.TickNpcPatrol(unit)


# 驻点行为, 走到点位后站住
func TickNpcGuard(unit: Dictionary) -> void:
	npcBrain.TickNpcGuard(unit)


# 转向行为, 面向指定点或主角
func TickNpcFace(unit: Dictionary) -> void:
	npcBrain.TickNpcFace(unit)


# 定时生活动作, 坐/睡/工作/吃/用物件, 有可选点位就先走过去, 站住计时, 时间到重来一轮
func TickNpcTimed(unit: Dictionary, fallback: Vector2) -> void:
	npcBrain.TickNpcTimed(unit, fallback)


# 进入生活动作, 显示头顶动作文字与睡觉暗化
func NpcLifeVisualEnter(unit: Dictionary, kind: String) -> void:
	npcBrain.NpcLifeVisualEnter(unit, kind)


# 离开生活动作, 清除头顶动作文字并恢复明暗
func NpcLifeVisualExit(unit: Dictionary) -> void:
	npcBrain.NpcLifeVisualExit(unit)


# 交谈行为, 主角在交互距离内时发一次 NPC 对话请求
func TickNpcTalk(unit: Dictionary) -> void:
	npcBrain.TickNpcTalk(unit)


# 让 NPC 面向指定格子
func NpcFaceTo(unit: Dictionary, target: Vector2i) -> void:
	npcBrain.NpcFaceTo(unit, target)


# 取动作配置里的格子坐标
func NpcPoint(action: Dictionary) -> Vector2i:
	return npcBrain.NpcPoint(action)


# 取动作配置里的点列, 支持坐标数组或坐标字典数组
func NpcPoints(action: Dictionary) -> Array:
	return npcBrain.NpcPoints(action)


# 取动作时长, 支持数字或区间, 缺失时在备用区间里随机
func NpcDuration(action: Dictionary, fallback: Vector2) -> float:
	return npcBrain.NpcDuration(action, fallback)


# 从区间或数字里抽值, 数字原样返回, 区间则随机取一个, 缺失时用备用区间
func NpcRange(raw: Variant, fallback: Vector2) -> float:
	return npcBrain.NpcRange(raw, fallback)


# 为 NPC 挑选随机目标格
func NpcPickTarget(unit: Dictionary, radius := 3) -> Vector2i:
	return npcBrain.NpcPickTarget(unit, radius)


# 怪物世界 AI 分区, 按 JSON 配置执行

# 执行器共用的世界门面, 怪物执行器不认视图, 只通过这里的回调访问世界
func HoldNpcForPlayer(unit: Dictionary) -> void:
	if unit.is_empty() or not npcPauseOnDialogue or not isNpcActive(unit):
		return
	# 进入按住时递增中断代数（事件沿，不轮询）：流程步骤据此识别被玩家打断
	if not bool(unit.get("aiPaused", false)):
		unit["interruptGen"] = int(unit.get("interruptGen", 0)) + 1
	unit["aiPaused"] = true
	unit["holdByPlayer"] = true
	unit["holdWait"] = npcResumeBuffer
	unit["walking"] = false
	unit["timer"] = 0.0
	# 取 NPC 的移动控制器
	var _control = unit.get("control")
	if _control != null and _control.IsMoving():
		_control.Abort()


# 任何 NPC 交互请求都先按住 NPC, 对话/直接触发商店或传授/主动搭话都算, 面板开着时不许移动, 玩家离开后五秒再继续原 AI
func OnNpcTalkRequested(payload: Variant = null) -> void:
	HoldNpcForPlayer(NpcUnitFromPayload(payload))


# 对话开始时的处理, 按住 NPC 并记录情绪层事件
func OnDialogueStarted(payload: Variant = null) -> void:
	# 从消息负载解析 NPC 单位
	var _unit := NpcUnitFromPayload(payload)
	if _unit.is_empty() or not isNpcActive(_unit):
		return
	HoldNpcForPlayer(_unit)
	# 情绪层事件源, 记录久别重逢与交谈情绪,
	# 上次对话隔了重逢天数个游戏天再开口, 先记一次重逢再记交谈,
	# 首次见面没有上次对话天数不算重逢, 天数记在 NPC 单位上, 跟随世界实例
	var _today := WorldDay()
	# 上次与该 NPC 对话的游戏天
	var _lastDay := int(_unit.get("lastTalkDay", -1))
	if AIMgr.IsLive() and AIMgr.Instance.has_method("ApplyEmotionEvent"):
		# 取该 NPC 对应的 actor
		var _actor := NpcActor(_unit)
		# 关系对象 = 玩家当前受控角色（按角色表 int id 记，与范围名单/种子同一身份键）
		var _roleId := ControlledRoleScopeKey()
		if _today >= 0 and _lastDay >= 0 and _today - _lastDay >= ReunionDays():
			AIMgr.Instance.ApplyEmotionEvent(_actor, "reunion", _roleId)
		AIMgr.Instance.ApplyEmotionEvent(_actor, "talk", _roleId)
	if _today >= 0:
		_unit["lastTalkDay"] = _today


# 对话结束时的处理, 面板关闭不等于放行, 玩家还在身边就继续按住
func OnDialogueEnded(payload: Variant = null) -> void:
	# 从消息负载解析 NPC 单位
	var _unit := NpcUnitFromPayload(payload)
	if _unit.is_empty() or not isNpcActive(_unit):
		return
	# 面板关掉不等于放行, 玩家还在身边就继续站住, 离开后再等恢复缓冲秒数才恢复原 AI
	HoldNpcForPlayer(_unit)


# 情绪事件处理, 负载里带事件编号与对象信息
func OnEmotionEvent(payload: Variant = null) -> void:
	if not (payload is Dictionary):
		return
	# 负载里的事件编号
	var _eventId := str((payload as Dictionary).get("event", "")).strip_edges()
	if _eventId.is_empty():
		return
	# 从消息负载解析 NPC 单位
	var _unit := NpcUnitFromPayload(payload)
	if _unit.is_empty():
		# 对象没带或不是同一份引用时按 NPC 编号兜底, 单位表以对象编号为键
		var _npcId := str((payload as Dictionary).get("npcId", "")).strip_edges()
		if not _npcId.is_empty() and NpcUnits.has(_npcId):
			_unit = NpcUnits[_npcId] as Dictionary
	if _unit.is_empty() or not isNpcActive(_unit) or not AIMgr.IsLive() or not AIMgr.Instance.has_method("ApplyEmotionEvent"):
		return
	# 来源角色 id：sourceId 是来源 NPC 的对象编号，换算成 NPC 表 id，关系库按角色记账
	var _sourceRole := ""
	var _payloadSourceId := str((payload as Dictionary).get("sourceId", "")).strip_edges()
	if not _payloadSourceId.is_empty() and NpcUnits.has(_payloadSourceId):
		var _sourceUnit: Dictionary = NpcUnits[_payloadSourceId]
		_sourceRole = str(NpcActor(_sourceUnit).get("npcId", "")).strip_edges()
	AIMgr.Instance.ApplyEmotionEvent(NpcActor(_unit), _eventId, _sourceRole)
	# 被搭话或被安抚时记下说话方, 执行器停住并面向对方, 对话不是各说各话
	if payload is Dictionary:
		# 说话方编号
		var _sourceId := str((payload as Dictionary).get("sourceId", "")).strip_edges()
		# 面向对方的持续秒数
		var _focus := float((payload as Dictionary).get("focusSeconds", 0.0))
		if not _sourceId.is_empty() and _focus > 0.0:
			_unit["socialPartner"] = _sourceId
			_unit["socialUntil"] = _focus
			_unit["socialRole"] = "listener"


# 取当前游戏天, 来自时钟服务的累计天数
func WorldDay() -> int:
	if not ClockMgr.IsLive() or clock == null or not clock.has_method("DaysElapsed"):
		return -1
	return int(clock.DaysElapsed())


# 取久别重逢阈值天数, 来自情绪配置
func ReunionDays() -> int:
	if not AIMgr.IsLive() or not AIMgr.Instance.has_method("EmotionReunionDays"):
		return 0
	return int(AIMgr.Instance.EmotionReunionDays())


# 把消息负载转成 NPC 单位
func NpcUnitFromPayload(payload: Variant) -> Dictionary:
	if not (payload is Dictionary):
		return {}
	# 负载里的对象数据
	var _objV: Variant = (payload as Dictionary).get("object", null)
	if not (_objV is Dictionary):
		return {}
	return NpcUnitOf(_objV)


# 把对象字典转成 NPC 单位
func NpcUnitOf(obj: Dictionary) -> Dictionary:
	# 对象编号
	var _key := str(obj.get("id", ""))
	if not _key.is_empty() and NpcUnits.has(_key):
		# 按编号取出的 NPC 单位
		var _unit: Dictionary = NpcUnits[_key]
		if _unit.get("obj") == obj:
			return _unit
	# 编号不匹配时遍历单位表按引用查找
	for _unitKey in NpcUnits.keys():
		# 当前遍历到的 NPC 单位
		var _unit: Dictionary = NpcUnits[_unitKey]
		if _unit.get("obj") == obj:
			return _unit
	return {}


# 设置 NPC 朝向, 更新朝向标记并翻转立绘与透视环
func SetNpcFacing(unit: Dictionary, direction: int) -> void:
	if direction == 0 or direction == int(unit.get("facing", 0)):
		return
	unit["facing"] = direction
	# 取 NPC 立绘节点
	var _sprite := unit.get("sprite") as TextureRect
	if _sprite != null:
		# 绝大多数立绘默认朝左, 往右走才镜像, 标记为朝右的图则整条反过来
		_sprite.flip_h = (direction > 0) != bool(unit.get("facesRight", false))
	SyncNpcXray(unit)


# 装配世界头顶气泡层, NPC 的感叹号等标记跟随棋子, 静态目标进入范围后补显示
func SetupWorldMarkers() -> void:
	if interaction == null or FogLayer == null or MapRoot == null:
		return
	if worldMarkers != null:
		worldMarkers.clear()
	worldMarkers = WORLD_MARKERS.new()
	# 传入位置/任务/迷雾/镜头等回调与标记尺寸
	worldMarkers.Setup(MapRoot, npcActiveWindow.activeUnits, Callable(self, "InteractArtRect"),
		func(cell: Vector2i) -> Vector2: return fnHeroPos.call(cell),
		func(obj: Dictionary) -> String: return interaction.NpcQuestId(obj),
		func(questId: String) -> bool: return QuestMgr.Instance.QuestAvailable(questId),
		func(cell: Vector2i) -> bool: return FogLayer.IsExplored(cell),
		func() -> float: return CameraZoom,
		HERO_SIZE, HERO_XRAY_Z)


# 推进世界头顶气泡层与名字标签层的动画与显示
func TickWorldMarkers(delta: float) -> void:
	# 名字标签每帧先跟着棋子和镜头重排,气泡层在它之上再摆位
	TickNameTags(delta)
	if worldMarkers == null or interaction == null:
		return
	worldMarkers.Tick(delta, interaction.InRangeObjects())


# 装配世界头顶名字标签层, NPC, 玩家角色和精英怪的名字都挂在这一层上
func SetupNameTags() -> void:
	if MapRoot == null:
		return
	if nameTags != null:
		nameTags.Clear()
	nameTags = NAME_TAGS.new()
	# 层深比黑雾低一级,未探索区的黑雾盖住名字不漏字,世界里的棋子仍画在名字下面
	nameTags.Setup(MapRoot, func() -> float: return CameraZoom, HERO_XRAY_Z - 1)


# 每帧收集需要挂名字的条目, 角色和 NPC 己方绿色, 精英怪和敌对 NPC 红色
func TickNameTags(_delta: float) -> void:
	if nameTags == null or not is_instance_valid(nameTags):
		return
	# 本帧要挂名字的全部条目
	var _entries: Array = []
	# 名字只查询视口附近的单位。
	for unit in visibleNpcUnits():
		var _unit: Dictionary = unit
		if bool(_unit.get("hidden", false)):
			continue
		# 当前 NPC 的棋子节点
		var _token := _unit.get("token") as Control
		if _token == null or not is_instance_valid(_token) or not _token.visible:
			continue
		# NPC 物件与 NPC 表行
		var _obj: Dictionary = _unit.get("obj", {})
		var _row: Dictionary = _unit.get("row", {})
		# 展示用中文名
		var _name := str(_row.get("name", "")).strip_edges()
		if _name.is_empty():
			_name = str(_obj.get("name", "")).strip_edges()
		if _name.is_empty():
			continue
		_entries.append({"key": "npc:" + str(_obj.get("id", "")), "token": _token,
			"name": _name, "enemy": NpcNameHostile(_obj), "kind": "human"})
	# 当前操控的英雄角色, 己方绿色
	if heroMod != null:
		var _heroToken := heroMod.HeroToken as Control
		if _heroToken != null and is_instance_valid(_heroToken) and _heroToken.visible:
			var _heroName := str(heroMod.HeroName).strip_edges()
			if not _heroName.is_empty():
				_entries.append({"key": "hero", "token": _heroToken, "name": _heroName,
					"enemy": false, "kind": "human"})
	# 跟随队员, 名字从角色表取
	var _team = teamMod
	if _team != null:
		# 跟随队员表, 键是角色编号
		var _followers: Dictionary = _team.followerUnits
		for _rawId in _followers.keys():
			var _fUnit: Dictionary = _followers[_rawId]
			# 跟随队员的棋子节点
			var _fToken := _fUnit.get("token") as Control
			if _fToken == null or not is_instance_valid(_fToken) or not _fToken.visible:
				continue
			# 跟随队员的名字, 查不到角色定义时退回编号
			var _fName := HeroNameOf(str(_rawId))
			if _fName.is_empty():
				continue
			_entries.append({"key": "team:" + str(_rawId), "token": _fToken,
				"name": _fName, "enemy": false, "kind": "human"})
	# 视野内的精英怪挂红色名字, 普通怪物不挂
	AppendEliteMonsterNames(_entries)
	nameTags.Tick(_entries)


# 判断 NPC 是否敌对, 带 hostile 标记或 enemy/hostile 阵营给红色名字
func NpcNameHostile(obj: Dictionary) -> bool:
	if bool(obj.get("hostile", false)):
		return true
	# 物件阵营标记
	var _faction := str(obj.get("faction", "")).strip_edges()
	return _faction == "enemy" or _faction == "hostile"


# 按角色编号取展示名, 数据未就绪时退回编号
func HeroNameOf(heroId: String) -> String:
	if DataMgr.IsLive():
		# 角色定义行
		var _def: Dictionary = DataMgr.Instance.Hero(heroId)
		var _name := str(_def.get("name", "")).strip_edges()
		if not _name.is_empty():
			return _name
	return heroId


# 把视野内的精英怪加入名字条目, 普通野怪不显示名字
func AppendEliteMonsterNames(entries: Array) -> void:
	# 物件流式层与物件仓库
	var _stream = ObjectStream
	var _store = ObjectStore
	if _stream == null or _store == null or not is_instance_valid(_stream):
		return
	# 格到棋子数组的映射
	var _cells: Dictionary = _stream.CellTokens()
	# 逐格找怪物物件和对应的怪物棋子
	for _rawCell in _cells.keys():
		# 当前格上的物件
		var _obj: Dictionary = _store.At(_rawCell)
		if _obj.is_empty() or str(_obj.get("type", "")) != "monster":
			continue
		# 精英怪按队伍类型识别
		if str(_obj.get("teamKind", "")).strip_edges() != "elite":
			continue
		# 怪物显示名
		var _name := str(_obj.get("name", "")).strip_edges()
		if _name.is_empty():
			continue
		# 这一格上的怪物池棋子
		var _monsterToken: Control = null
		for _rawToken in (_cells[_rawCell] as Array):
			var _tok := _rawToken as Control
			if _tok != null and is_instance_valid(_tok) \
					and str(_tok.get_meta("poolKey", "")).begins_with("monster:"):
				_monsterToken = _tok
				break
		if _monsterToken == null:
			continue
		entries.append({"key": "monster:" + str(_obj.get("id", "")),
			"token": _monsterToken, "name": _name, "enemy": true, "kind": "monster"})


# 底栏只接收当前屏幕范围内说话的 NPC。
func isNpcInPlayerSight(npcId: String) -> bool:
	if MapClip == null:
		return false
	var unit: Dictionary = NpcUnits.get(npcId, {})
	if unit.is_empty() or bool(unit.get("hidden", false)):
		return false
	var token := unit.get("token") as Control
	if token == null or not is_instance_valid(token) or not token.is_visible_in_tree():
		return false
	var tokenToClip: Transform2D = MapClip.get_global_transform_with_canvas().affine_inverse() \
		* token.get_global_transform_with_canvas()
	var tokenRect: Rect2 = tokenToClip * Rect2(Vector2.ZERO, token.size)
	return Rect2(Vector2.ZERO, MapClip.size).intersects(tokenRect)


# 装配 NPC 对白层, 台词表来自 data/npcSpeech.json (按 NPC 分块 + lines 公共兜底)
func SetupNpcSpeech() -> void:
	if npcSpeech != null:
		npcSpeech.clear()
		npcSpeech = null
	if NpcUnits.is_empty() or worldMarkers == null:
		return
	# 读取 NPC 台词配置
	var _data: Variant = Kernel.Assets.LoadJson("data/npcSpeech.json", {})
	if not (_data is Dictionary) or (_data as Dictionary).is_empty():
		return
	# 台词表配置
	var _lines: Variant = (_data as Dictionary).get("lines", {})
	print("NPC_SPEECH active lines=%d" % (
			(_lines as Dictionary).size() if _lines is Dictionary else 0))
	npcSpeech = NPC_SPEECH.new()
	# 当前状态名回调, 取单位字典里的行为状态名
	var _stateOf := func(npcId: String) -> String:
		var _unit: Dictionary = NpcUnits.get(npcId, {})
		return str(_unit.get("aiState", ""))
	# 当前情绪回调, 取情绪层的当前情绪
	var _emotionOf := func(npcId: String) -> String:
		if not AIMgr.IsLive():
			return "calm"
		var _unit: Dictionary = NpcUnits.get(npcId, {})
		if _unit.is_empty() or npcBrain == null:
			return "calm"
		return str(AIMgr.Instance.CurrentEmotion(npcBrain.NpcActor(_unit)))
	# 当前情绪分值回调，供对白候选权重打分
	var _emotionValuesOf := func(npcId: String) -> Dictionary:
		if not AIMgr.IsLive():
			return {}
		var _unit: Dictionary = NpcUnits.get(npcId, {})
		if _unit.is_empty() or npcBrain == null:
			return {}
		return AIMgr.Instance.EmotionValues(npcBrain.NpcActor(_unit))
	npcSpeech.Setup(NpcUnits, _data,
		func(npcId: String, text: String, seconds: float, tone: String,
				speakerName: String, targetName: String, targetId: String) -> void:
			if worldMarkers != null:
				worldMarkers.Say(npcId, text, seconds, tone, targetId)
			# 屏幕范围内说话的 NPC 写入底栏。
			if not isNpcInPlayerSight(npcId):
				return
			var _who := speakerName if not speakerName.is_empty() else npcId
			if not targetName.is_empty():
				_who += "对" + targetName
			hudMod.PushChat(_who + "：" + text, "world", "", speakerName, targetName),
		_emotionOf, _stateOf, func(npcId: String, kind: String) -> String:
			return PlaceDirDesc(npcId, kind), _emotionValuesOf)


## 物件事件接线, 封格与解封和占地规则已在模拟层处理完再外发,
## 视图只订阅模拟层事件做流式显示和交互覆盖, 不再直接连接仓库信号
