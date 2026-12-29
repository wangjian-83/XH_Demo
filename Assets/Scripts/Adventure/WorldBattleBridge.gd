extends Node

# 战斗桥,WorldView 模块化第 10 块,负责战斗宿主,进出战斗与遭遇请求.

@warning_ignore("shadowed_global_identifier")
# 预加载冒险模型定义脚本,取道具高度等静态表.
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
# 世界模拟模型定义脚本,取统一命令类型常量.
const SIM_MODEL := preload('res://Assets/Scripts/Adventure/sim/WorldSimModelDefine.gd')
# 玩家角色身上的遭遇触发件,怪看见玩家的消息后唤醒,0.1 秒后贴上判定.
const PLAYER_ENCOUNTER := preload("res://Assets/Scripts/Adventure/PlayerEncounterModule.gd")
@warning_ignore("shadowed_global_identifier")
# 等距格子宽度的像素值.
const TILE_W := 176.0
# 等距格子高度的像素值.
const TILE_H := 88.0
# 单个格子的像素尺寸向量.
const TILE := Vector2(TILE_W, TILE_H)
# 默认镜头缩放倍率.
const CAMERA_ZOOM := 0.50
# 镜头允许的最小缩放倍率.
const CAMERA_ZOOM_MIN := 0.30
# 镜头允许的最大缩放倍率.
const CAMERA_ZOOM_MAX := 0.90
# 每次缩放镜头的倍率步进.
const CAMERA_ZOOM_STEP := 1.10
# 视图裁剪时额外保留的边距格数.
const VIEW_MARGIN := 8
# 对象池节点空闲回收的存活秒数.
const POOL_TTL := 300.0
# 单位单次移动允许的最大格数.
const MOVE_RANGE := 10
# 浅水地块允许的最大连续格数.
const SHALLOW_WATER_MAX_CELLS := 4
# 世界逻辑每次节拍推进的秒数.
const WORLD_LOGIC_SECONDS := 1.0
# 雷击造成的眩晕持续游戏分钟数.
const LIGHTNING_STUN_GAME_MINUTES := 5
# 雷击眩晕影响的范围半径格数.
const LIGHTNING_STUN_RADIUS := 1
# 规划路径时窗口外扩的边距格数.
const PATH_WINDOW_MARGIN := 5
# 单帧路径计算允许的微秒预算.
const PATH_STEP_BUDGET_US := 3500
# 同步路径阶段允许的微秒预算.
const PATH_SYNC_BUDGET_US := 4000
# 加载流程单个时间片的微秒预算.
const LOAD_SLICE_US := 8000
# 加载预算中分配给地图生成的比例.
const LOAD_MAP_SHARE := 0.78
# 英雄描边光晕的外扩边距.
const HERO_GLOW_MARGIN := 6.0
# 英雄描边光晕的线宽.
const HERO_GLOW_WIDTH := 3.0
# 英雄透视显示时使用的绘制层级.
const HERO_XRAY_Z := 4096
# NPC 描边光晕的默认颜色.
const NPC_GLOW_COLOR := Color(1.0, 0.82, 0.28, 1.0)
# NPC 遮挡检测的刷新间隔秒数.
const NPC_OCCLUSION_INTERVAL := 0.1
# 地图索引配置路径.
const MAP_INDEX := ConstDefine.MAP_INDEX_PATH
@warning_ignore("shadowed_global_identifier")
# 世界界面场景路径.
const WORLD_HUD_SCENE := "res://Assets/Resources/UI/World/WorldHud.tscn"
# 世界加载界面场景路径.
const WORLD_LOADING_SCENE := "res://Assets/Resources/UI/World/WorldLoading.tscn"
# 采集加载界面场景路径.
const GATHER_LOADING_SCENE := "res://Assets/Resources/UI/World/GatherLoading.tscn"
# 战斗视图的界面宿主标识.
const VIEW_BATTLE := &"battle"
# 跟随单位允许偏离的最大格数.
const FOLLOW_LEASH := 1
# 跟随单位重新寻路的间隔秒数.
const FOLLOW_REPATH_SECONDS := 0.25
# 场景道具的高度映射表.
const PROP_HEIGHTS := ADVENTURE_MODEL_DEFINE.PROP_HEIGHTS
# 英雄占位尺寸的像素向量.
const HERO_SIZE := Vector2(150, 176)
# 英雄美术资源的缩放比例.
const HERO_ART_SCALE := 0.8
# 英雄骨架资源的相对目录.
const HERO_RIG_DIR := "art/units/rig/"
# 英雄贴图胯部位置的纵向坐标比例.
const HERO_HIP_UV_Y := 0.62
# 英雄每秒移动的像素速度.
const HERO_SPEED_PX := 300.0
# NPC 行走速度相对英雄的缩放比例.
const NPC_WALK_SPEED_SCALE := 0.35
# 怪物 AI 状态同步间隔秒数.
const MONSTER_AI_SYNC_SECONDS := 0.5
# NPC 恢复 AI 控制前的缓冲时间.
const NPC_AI_RESUME_BUFFER := 5.0
# AI 设置配置文件路径.
const AI_SETTINGS_PATH := "res://Assets/Config/data/aiSettings.json"
# AI 远近细节分档的默认开关.
const AI_LOD_ENABLED_DEFAULT := true
# AI 近档位的默认思考间隔.
const AI_LOD_NEAR_INTERVAL_DEFAULT := 0.0
# 怪物 AI 每帧思考的毫秒预算.
const AI_MONSTER_THINK_BUDGET_MS := 2.0
# 怪物寻路单次允许展开的节点数预算.
const AI_MONSTER_PATH_NODE_BUDGET := 400
# AI 远档位的默认思考间隔.
const AI_LOD_FAR_INTERVAL_DEFAULT := 1.0
# AI 档位切换的默认滞回次数.
const AI_LOD_HYSTERESIS_DEFAULT := 2
# AI 感知玩家位置的默认半径格数.
const AI_PERCEIVE_RADIUS_DEFAULT := 8
# AI 对话事件的默认存活秒数.
const AI_DIALOGUE_EVENT_TTL_DEFAULT := 5.0
# 愤怒情绪对移动速度的默认修正值.
const AI_MOD_ANGER_SPEED_DEFAULT := 0.5
# 恐惧情绪对移动速度的默认修正值.
const AI_MOD_FEAR_SPEED_DEFAULT := -0.2
# 愤怒情绪扩散的默认半径.
const AI_MOD_ANGER_RADIUS_DEFAULT := 1.0
# 触摸与鼠标输入切换的宽限毫秒数.
const TOUCH_MOUSE_GRACE_MS := 350
# 自由行走动画每步的像素位移.
const FREE_WALK_STEP_PX := 98.0
# 英雄行走时腿部摆动的角度.
const HERO_LEG_SWING_DEG := 6.0
# 英雄行走时腿部抬起的像素高度.
const HERO_LEG_LIFT := 2.0
# 英雄行走时身体上下起伏的像素幅度.
const HERO_BODY_BOB := 1.0
# 单位悬停高亮使用的叠加色调.
const HOVER_TINT := Color(1.24, 1.21, 1.13, 1.0)
# 到达事件判定的宽限毫秒数.
const ARRIVAL_EVENT_GRACE_MS := 500
# 虚拟摇杆开始拖动的像素阈值.
const STICK_DRAG_THRESHOLD := 18.0
# 默认的地图揭示步进格数.
const DEFAULT_REVEAL_STEP := 3
# 出生点被占用时向外偏移的环形半径.
const SPAWN_SHIFT_RING := 8



# 窄宿主字典,只认组合根传入的读写回调,依赖对象与动作,不持有整个 WorldView.
var host: Dictionary = {}
# 组合根提供的依赖对象获取表.
var refs: Dictionary = {}
# 队伍模块引用.
var teamMod:
	get: return Ref("team")
# NPC 模块引用.
var npcMod:
	get: return Ref("npc")
# 装载器模块引用.
var loaderMod:
	get: return Ref("loader")
# 输入模块引用.
var inputMod:
	get: return Ref("input")
# 回调,设置世界是否冻结.
var fnSetFrozen := Callable()


# 注入宿主字典并取出 refs 与冻结回调.
func Setup(host: Dictionary) -> void:
	self.host = host
	refs = self.host.get("refs", {})
	fnSetFrozen = self.host.get("fnSetWorldFrozen", Callable())


# 按名字取出依赖对象,支持取值函数形式.
func Ref(name: String) -> Variant:
	# 取出依赖项,可能是值也可能是取值回调.
	var _cb: Variant = refs.get(name)
	return _cb.call() if _cb is Callable and (_cb as Callable).is_valid() else _cb


# 按名字调用宿主回调,无效时返回空.
func Call(name: String) -> Variant:
	# 从宿主字典取出回调.
	var _cb: Variant = host.get(name)
	return _cb.call() if _cb is Callable and (_cb as Callable).is_valid() else null


# 按名字带一个参数调用宿主回调,无效时返回空.
func CallArg(name: String, arg: Variant) -> Variant:
	# 从宿主字典取出单参数回调.
	var _cb: Variant = host.get(name)
	return _cb.call(arg) if _cb is Callable and (_cb as Callable).is_valid() else null


# 战斗是否正在进行中.
var BattleActive := false


# 通过宿主读写英雄控制器.
var HeroController:
	get:
		return Call("get__hero_controller")
	set(value):
		CallArg("set__hero_controller", value)


# 通过宿主读写怪物战斗回合上限.
var MonsterBattleRounds:
	get:
		return Call("get__monster_battle_rounds")
	set(value):
		CallArg("set__monster_battle_rounds", value)


# 通过宿主读写是否正在移动.
var moving:
	get:
		return Call("get__moving")
	set(value):
		CallArg("set__moving", value)


# 通过宿主读写物件按格索引表.
var ObjectsByCell:
	get:
		return Call("get__objects_by_cell")
	set(value):
		CallArg("set__objects_by_cell", value)


# 通过宿主读写待处理的遭遇编号.
var PendingEncounterId:
	get:
		return Call("get__pending_encounter_id")
	set(value):
		CallArg("set__pending_encounter_id", value)


# 通过宿主读写世界模拟对象.
var sim:
	get:
		return Call("get__sim")
	set(value):
		CallArg("set__sim", value)


# 通过宿主读写战斗视图中心.
var BattleCenter:
	get:
		return Call("getBattleCenter")
	set(value):
		CallArg("setBattleCenter", value)


# 通过宿主读写其他世界中心.
var OtherCenter:
	get:
		return Call("getOtherCenter")
	set(value):
		CallArg("setOtherCenter", value)


# 通过宿主读写世界场景中心.
var SceneCenter:
	get:
		return Call("getSceneCenter")
	set(value):
		CallArg("setSceneCenter", value)


# 通过宿主读写世界界面中心.
var UICenter:
	get:
		return Call("getUiCenter")
	set(value):
		CallArg("setUiCenter", value)


# 把战斗中心注册为战斗视图的界面宿主.
func RegisterBattleHost() -> void:
	if UIMgr.Instance != null:
		UIMgr.Instance.RegisterScreenHost(VIEW_BATTLE, BattleCenter)


# 进入战斗态,世界场景与其他和界面三块内容整体隐藏,战斗视图在战斗中心独占画面.
func OnBattleStarted(_payload: Variant = null) -> void:
	BattleActive = true
	# 切入战斗音频域,世界域的音乐与雨声冻结并记下位置,战斗里只放战斗自己的声音.
	AudioMgr.EnterZone(ConstDefine.AUDIO_ZONE_BATTLE)
	# 播放战斗背景音乐,默认循环,曲子缺失就静音开战,随战斗音频域一起收掉.
	AudioMgr.PlayMusic(ConstDefine.MUSIC_BATTLE_DEFAULT, {"fadeIn": 0.5})
	fnSetFrozen.call(true)
	# 战斗时停表,时钟状态归模拟,暂停翻牌也进模拟,时钟服务自己订阅同一消息同样生效.
	if sim != null:
		if sim.has_method("ApplyCommand"):
			sim.ApplyCommand({"kind": SIM_MODEL.WCMD_CLOCK_CONTROL, "action": "battlePause", "paused": true})
		else:
			sim.SetBattlePaused(true)
	SetBattleMode(true)
	# 目睹开战,开战位置即英雄格,感知半径内的 NPC 记一次被袭击.
	npcMod.NpcWitnessBattle()


# 战斗结束时的处理,解除冻结并应用掉落,战败时记待处理战败并按需回营.
func OnBattleFinished(payload: Variant = null) -> void:
	BattleActive = false
	fnSetFrozen.call(false)
	if sim != null:
		if sim.has_method("ApplyCommand"):
			sim.ApplyCommand({"kind": SIM_MODEL.WCMD_CLOCK_CONTROL, "action": "battlePause", "paused": false})
		else:
			sim.SetBattlePaused(false)
	SetBattleMode(false)
	ApplyEliteEquipTaken(payload)
	# 玩家战败时先记待处理战败,若玩家没复活也没回营就下线,下次上线直接弹战败界面.
	if IsPlayerDefeat(payload) and MetaMgr.IsLive():
		MetaMgr.Instance.SetPendingDefeat(true)
	if ShouldEndRunAfterDefeat(payload):
		# 主角所在队伍全灭即本局失败,世界遭遇没有战斗后事件,直接回营地场景选择页.
		# 对话战斗有事件链,不在这里抢跳转.
		loaderMod.call_deferred("EndRunAndBack")


# 战斗界面真正关掉之后才收尾,对应界面关闭事件而不是战斗结束事件,此时人已回到世界场景,销毁战斗音频域,战斗声音收掉,世界音乐与雨声原位续播.
func OnBattleClosed(_payload: Variant = null) -> void:
	AudioMgr.DisposeZone(ConstDefine.AUDIO_ZONE_BATTLE)


# 玩家把精英穿戴打走后,从敌方成长容器移除对应实例.
func ApplyEliteEquipTaken(payload: Variant) -> void:
	if not (payload is Dictionary) or sim == null:
		return
	# 取出战利品里的精英穿戴记录.
	var _taken: Variant = (payload as Dictionary).get("eliteEquipTaken", {})
	if not (_taken is Dictionary):
		return
	# 取出要移除的装备编号数组.
	var _uids: Variant = (_taken as Dictionary).get("uids", [])
	if not (_uids is Array) or (_uids as Array).is_empty():
		return
	# 取敌方成长容器.
	var _growth = sim.EnemyGrowth()
	if _growth != null:
		_growth.RemoveEquipped(str((_taken as Dictionary).get("teamId", "")), _uids)


# 玩家队伍全灭且为世界遭遇且主角在阵时判为玩家战败,与是否自动回营分开判.
func IsPlayerDefeat(payload: Variant) -> bool:
	if not (payload is Dictionary):
		return false
	# 把数据当字典结果读取。
	var _result: Dictionary = payload
	if not bool(_result.get("playerBattle", false)) or not bool(_result.get("partyWiped", false)):
		return false
	if not MetaMgr.IsLive():
		return false
	# 取当前主角编号.
	var _captain := str(MetaMgr.Instance.CaptainId())
	if _captain.is_empty():
		return false
	# 遍历战后队伍成员查找主角.
	for _raw in _result.get("partyAfter", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("heroId", "")) == _captain:
			return true
	return false


# 只有玩家队伍全灭且为世界遭遇且主角在阵时才结束本局.
func ShouldEndRunAfterDefeat(payload: Variant) -> bool:
	if not (payload is Dictionary):
		return false
	# 把数据当字典结果读取。
	var _result: Dictionary = payload
	if not bool(_result.get("playerBattle", false)) or not bool(_result.get("partyWiped", false)):
		return false
	if str(_result.get("source", "")) != "worldMonster":
		return false
	if bool(_result.get("defeatChoice", false)):
		# 战败结算画面自己处理复生与返回,世界侧不抢跳转.
		return false
	if not MetaMgr.IsLive():
		return false
	# 取当前主角编号.
	var _captain := str(MetaMgr.Instance.CaptainId())
	if _captain.is_empty():
		return false
	# 遍历战后队伍成员查找主角.
	for _raw in _result.get("partyAfter", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("heroId", "")) == _captain:
			return true
	return false


# 切换战斗模式,进入时隐藏世界三块中心,退出时恢复.
func SetBattleMode(active: bool) -> void:
	SceneCenter.visible = not active
	OtherCenter.visible = not active
	UICenter.visible = not active


# 按格子取怪物物件,不是怪物类型时返回空.
func MonsterAt(cell: Vector2i) -> Dictionary:
	# 从按格索引里取出该格物件.
	var _obj: Dictionary = ObjectsByCell.get(cell, {})
	if _obj.is_empty() or str(_obj.get("type", "")) != "monster":
		return {}
	return _obj


# 给玩家角色挂遭遇模块,一个玩家角色一份,随角色 token 建拆,网络版每个玩家角色各挂一份.
func MountPlayerEncounter(token: Control) -> void:
	if token == null or not is_instance_valid(token):
		return
	# 创建玩家遭遇模块实例.
	var _module = PLAYER_ENCOUNTER.new()
	_module.name = "PlayerEncounterModule"
	token.add_child(_module)
	# 默认玩家编号为空.
	var _playerId := ""
	if teamMod != null:
		_playerId = str(teamMod.ControlledId)
	# 注入遭遇回调,提供玩家格,目标判断,战斗门控与开战请求.
	_module.Setup(_playerId, {
		"playerCell": func(): return inputMod.HeroCell,
		"targetsPlayer": func(obj: Dictionary) -> bool: return EncounterTargetsPlayer(obj),
		"gated": func() -> bool: return BattleActive,
		"requestBattle": func(obj: Dictionary) -> void: RequestMonsterBattle(obj, "monsterEngage"),
	})
	# 新玩家角色挂上时,怪那边先清正在看的状态,下一步视野检查会重发进入事件.
	var _monster = Ref("monster")
	if _monster != null and _monster.has_method("ResetSightWatchers"):
		_monster.ResetSightWatchers()


# 判断怪物是否以玩家为目标,优先问怪物桥,否则按目标类型兜底.
func EncounterTargetsPlayer(obj: Dictionary) -> bool:
	# 取怪物模块引用.
	var _monster = Ref("monster")
	if _monster != null and _monster.has_method("MonsterTargetIsPlayer"):
		return bool(_monster.MonsterTargetIsPlayer(obj))
	# 读取目标类型并去掉首尾空白.
	var _kind := str(obj.get("targetKind", "")).strip_edges()
	return _kind.is_empty() or _kind == "player"


# 发起世界怪战斗,先停步,再按对话触发器同一份请求形状发出战斗请求,enemies 是敌人编号数组,level 是单一等级,队伍由战斗服务自己从世界队取.
func RequestMonsterBattle(obj: Dictionary, trigger: String = "monsterEngage",
		headless: bool = false, targetTeamId: String = "") -> void:
	if BattleActive:
		return
	# 取怪物的敌人配置编号.
	var _enemyId := str(obj.get("enemyId", ""))
	if _enemyId.is_empty():
		return
	if moving and not headless:
		if HeroController != null:
			HeroController.Abort()
		moving = false
	# 取怪物在世界里的物件编号.
	var _monsterId := str(obj.get("id", ""))
	# 取模拟里的队伍账本.
	var _ledger = sim.TeamLedger() if sim != null else null
	# 队伍编号默认沿用怪物编号.
	var _teamId := _monsterId
	# 队伍类型默认为敌方.
	var _teamKind := "enemy"
	# 初始化怪物队伍的战斗单位列表.
	var _teamUnits: Array = []
	if _ledger != null:
		_teamId = _ledger.TeamOf(_monsterId)
		if _teamId.is_empty():
			_teamId = _monsterId
		_teamUnits = _ledger.BattleUnits(_teamId)
		# 读队伍记录以确认队伍类型.
		var _teamRow: Dictionary = _ledger.Team(_teamId)
		if not _teamRow.is_empty():
			_teamKind = str(_teamRow.get("kind", "enemy"))
	# 账本里没有队伍单位时按怪物自身补一条兜底单位.
	if _teamUnits.is_empty():
		_teamUnits.append({
			"uid": "world:%s" % _monsterId,
			"worldMemberId": _monsterId,
			"enemyId": _enemyId,
			"level": maxi(1, int(obj.get("level", 1))),
			"name": str(obj.get("name", "")),
		})
	_teamUnits = ExpandTeamUnits(_monsterId, obj, _teamUnits)
	# 取敌方成长容器,无模拟时为空.
	var _growth = sim.EnemyGrowth() if sim != null else null
	if _growth != null:
		_teamUnits = _growth.DecorateUnits(_teamId, _teamUnits)
	# 组装怪物方队伍数据.
	var _monsterTeam := {"id": _teamId, "kind": _teamKind, "units": _teamUnits}
	if headless:
		if _ledger == null or targetTeamId.is_empty():
			return
		# 取防守方队伍的战斗单位.
		var _defenderUnits: Array = _ledger.BattleUnits(targetTeamId)
		if _defenderUnits.is_empty():
			return
		if _growth != null:
			_defenderUnits = _growth.DecorateUnits(targetTeamId, _defenderUnits)
		# 读防守方队伍记录.
		var _defenderRow: Dictionary = _ledger.Team(targetTeamId)
		# 组装防守方队伍数据.
		var _defenderTeam := {"id": targetTeamId,
			"kind": str(_defenderRow.get("kind", "enemy")), "units": _defenderUnits}
		# 收集防守方各单位的掉落列表.
		var _defenderLoot := LootListsOfUnits(_defenderUnits)
		# 收集参与战斗的世界怪物编号.
		var _worldMonsterIds: Array = []
		# 遍历怪物方单位.
		for _unit in _teamUnits:
			_worldMonsterIds.append(str((_unit as Dictionary).get("worldMemberId", "")))
		# 遍历防守方单位.
		for _unit in _defenderUnits:
			_worldMonsterIds.append(str((_unit as Dictionary).get("worldMemberId", "")))
		# 组装无界面战斗请求.
		var _request := {
			"title": "「%s」袭击「%s」" % [str(obj.get("name", "怪物")),
				str(_defenderRow.get("id", "敌方队伍"))],
			"enemies": [],
			"level": maxi(1, int(obj.get("level", 1))),
			"loot": "battleCommon" if _defenderLoot.is_empty() else "",
			"lootLists": _defenderLoot,
			"seed": Time.get_ticks_usec(),
			# 战斗来源与触发方式,以及攻防双方与归属队伍.
			"source": "worldMonster",
			"trigger": trigger,
			"attackerTeam": _monsterTeam,
			"defenderTeam": _defenderTeam,
			"ownerTeam": _teamId,
			"headless": true,
			# 经验开关与结果回调,以及参与的世界怪物编号.
			"enemyExpEnabled": _growth.IsExpEnabled() if _growth != null else true,
			"resultCallback": Callable(self, "ApplyHeadlessResult"),
			"worldMonsterIds": _worldMonsterIds,
			"worldMonsterId": _monsterId,
		}
		if MonsterBattleRounds > 0:
			_request["maxRounds"] = MonsterBattleRounds
		Kernel.Events.Dispatch(Topics.BATTLE_REQUESTED, _request)
		return
	# 组装玩家方队伍数据.
	var _playerTeam := {"id": "player", "kind": "player"}
	# 只有被控英雄所属那一队参战,分裂队伍是另一支队,不跟随主角队进同一场战斗.
	var _controlledId := ""
	if teamMod != null:
		_controlledId = str(teamMod.ControlledId)
	# 初始化玩家方战斗单位列表.
	var _playerUnits: Array = []
	if MetaMgr.IsLive():
		_playerUnits = MetaMgr.Instance.BuildPartyOf(_controlledId)
	if not headless and _playerUnits.is_empty():
		if UIMgr.IsLive():
			UIMgr.Instance.Toast("当前队伍没有人能参战（0 血），请用药或切换队伍。")
		return
	_playerTeam["units"] = _playerUnits
	# 判断是否怪物主动袭击.
	var _monsterAttacks := trigger == "monsterEngage"
	# 怪物袭击时怪物为攻方,否则玩家为攻方.
	var _attackerTeam: Dictionary = _monsterTeam if _monsterAttacks else _playerTeam
	# 对应选出防守方队伍.
	var _defenderTeam: Dictionary = _playerTeam if _monsterAttacks else _monsterTeam
	# 收集参与战斗的世界怪物编号.
	var _worldMonsterIds: Array = []
	# 遍历怪物方单位.
	for _unit in _teamUnits:
		_worldMonsterIds.append(str((_unit as Dictionary).get("worldMemberId", "")))
	# 收集怪物方各单位的掉落列表.
	var _monsterLoot := LootListsOfUnits(_teamUnits)
	# 组装世界遭遇战斗请求.
	var _request := {
		"title": "遭遇「%s」" % str(obj.get("name", "怪物")),
		"enemies": [_enemyId],
		"level": maxi(1, int(obj.get("level", 1))),
		"loot": "battleCommon" if _monsterLoot.is_empty() else "",
		"lootCount": 1,
		"lootLists": _monsterLoot,
		# 随机种子,战斗来源与触发方式,以及攻防双方与归属队伍.
		"seed": Time.get_ticks_usec(),
		"source": "worldMonster",
		"trigger": trigger,
		"attackerTeam": _attackerTeam,
		"defenderTeam": _defenderTeam,
		"ownerTeam": str(_attackerTeam.get("id", "")),
		"headless": false,
		"worldMonsterIds": _worldMonsterIds,
		# 战败后不自动回营地,交给战败结算画面处理复生与返回.
		"defeatChoice": true,
		# 结算用。战斗获胜后由战斗服务发怪物死亡事件，账本按这个编号记录死亡。
		"worldMonsterId": _monsterId,
	}
	# 模板配置的遭遇回合上限,0 表示不限,只有配了才带,不带就是不限.
	if MonsterBattleRounds > 0:
		_request["maxRounds"] = MonsterBattleRounds
	Kernel.Events.Dispatch(Topics.BATTLE_REQUESTED, _request)


# 队伍展开,把模板成员补成战斗单位,世界里只落队长一个物件.
func ExpandTeamUnits(monsterId: String, obj: Dictionary, teamUnits: Array) -> Array:
	# 读怪物物件上的队伍模板配置.
	var _teamCfg: Dictionary = obj.get("team", {})
	# 取模板成员列表.
	var _members: Array = _teamCfg.get("members", [])
	if _members.is_empty():
		return teamUnits
	# 收集有效候选成员.
	var _candidates: Array = []
	# 遍历模板成员标签.
	for _raw in _members:
		# 去掉成员标签首尾空白.
		var _tag := str(_raw).strip_edges()
		if _tag.is_empty():
			continue
		# 查敌人配置表.
		var _row: Dictionary = DataMgr.Instance.Enemy(_tag) if DataMgr.IsLive() else {}
		if _row.is_empty():
			continue
		_candidates.append({"tag": _tag, "row": _row})
	if _candidates.is_empty():
		return teamUnits
	# 记录最终选中的模板成员.
	var _picked: Array = []
	if str(_teamCfg.get("mode", "fixed")) == "random":
		# 复制候选池用于随机抽取.
		var _pool := _candidates.duplicate()
		# 随机数量下限限制在候选池范围内.
		var _lo := clampi(int(_teamCfg.get("min", 1)), 1, _pool.size())
		# 随机数量上限不低于下限.
		var _hi := clampi(int(_teamCfg.get("max", _lo)), _lo, _pool.size())
		# 随机决定成员数量.
		var _count := randi_range(_lo, _hi)
		# 逐个抽取成员.
		for _i in range(_count):
			# 随机挑一个候选索引.
			var _idx := randi_range(0, _pool.size() - 1)
			_picked.append(_pool[_idx])
			_pool.remove_at(_idx)
	else:
		_picked = _candidates
	# 队伍等级默认取怪物等级.
	var _teamLevel := maxi(1, int(obj.get("level", 1)))
	if not teamUnits.is_empty():
		_teamLevel = maxi(1, int((teamUnits[0] as Dictionary).get("level", _teamLevel)))
	# 复制原队伍单位列表再追加成员.
	var _out: Array = teamUnits.duplicate()
	# 遍历选中的模板成员.
	for _i in range(_picked.size()):
		# 取当前成员条目.
		var _entry: Dictionary = _picked[_i]
		# 取成员对应的敌人配置.
		var _row: Dictionary = _entry["row"]
		_out.append({
			"uid": "world:%s#m%d" % [monsterId, _i + 1],
			"worldMemberId": "%s#m%d" % [monsterId, _i + 1],
			"enemyId": str(_entry["tag"]),
			"level": _teamLevel,
			"name": str(_row.get("name", "")),
		})
	return _out


# 应用无界面战斗的结果,胜方按队伍给奖励.
func ApplyHeadlessResult(result: Dictionary) -> void:
	if not bool(result.get("ownerWon", false)) or sim == null:
		return
	# 取敌方成长容器.
	var _growth = sim.EnemyGrowth()
	if _growth == null:
		return
	# 取胜方队伍编号.
	var _teamId := str(result.get("ownerTeam", ""))
	# 取胜方单位列表.
	var _memberSpecs: Array = result.get("ownerUnits", [])
	# 取胜方奖励数据.
	var _rewards: Dictionary = result.get("ownerRewards", {})
	_growth.ApplyReward(_teamId, _rewards, _memberSpecs)


# 交战队各自带自己的掉落列表,按队伍成员的敌人编号查数据表.
func LootListsOfUnits(units: Array) -> Array:
	# 初始化掉落列表数组.
	var _lists: Array = []
	# 取数据模块实例.
	var _data = DataMgr.Instance
	if _data == null:
		return _lists
	# 遍历队伍单位.
	for _raw in units:
		if not (_raw is Dictionary):
			continue
		# 取单位的敌人配置编号.
		var _enemyId := str((_raw as Dictionary).get("enemyId", ""))
		if _enemyId.is_empty():
			continue
		# 查敌人配置表.
		var _def: Dictionary = _data.Enemy(_enemyId)
		# 取配置里的掉落列表.
		var _loot: Variant = _def.get("loot", [])
		if _loot is Array and not (_loot as Array).is_empty():
			_lists.append((_loot as Array).duplicate(true))
	return _lists


# 交战意图同步到视图镜像，旧测试和旧界面还在读待处理遭遇编号。
func SyncPendingEncounter() -> void:
	PendingEncounterId = sim.PendingEncounter() if sim != null else ""


