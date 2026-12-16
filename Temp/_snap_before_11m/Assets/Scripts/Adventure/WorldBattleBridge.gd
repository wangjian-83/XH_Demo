extends Node

# 战斗桥（WorldView 模块化第 10 块）,战斗宿主,进出战斗,遭遇请求 .

@warning_ignore("shadowed_global_identifier")
# 常量: 冒险模型定义 .
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
# 玩家角色身上的遭遇触发件（怪看见玩家的消息 -> 唤醒 -> 0.1 秒贴上判定） .
const PLAYER_ENCOUNTER := preload("res://Assets/Scripts/Adventure/PlayerEncounterModule.gd")
@warning_ignore("shadowed_global_identifier")
# 常量: tilew .
const TILE_W := 176.0
# 常量: tileh .
const TILE_H := 88.0
# 常量: tile .
const TILE := Vector2(TILE_W, TILE_H)
# 常量: 镜头缩放 .
const CAMERA_ZOOM := 0.50
# 常量: 镜头缩放min .
const CAMERA_ZOOM_MIN := 0.30
# 常量: 镜头缩放最大 .
const CAMERA_ZOOM_MAX := 0.90
# 常量: 镜头缩放步进 .
const CAMERA_ZOOM_STEP := 1.10
# 常量: 视图margin .
const VIEW_MARGIN := 8
# 常量: poolttl .
const POOL_TTL := 300.0
# 常量: 移动范围 .
const MOVE_RANGE := 10
# 常量: shallow水最大格 .
const SHALLOW_WATER_MAX_CELLS := 4
# 常量: 世界逻辑seconds .
const WORLD_LOGIC_SECONDS := 1.0
# 常量: lightning眩晕gameminutes .
const LIGHTNING_STUN_GAME_MINUTES := 5
# 常量: lightning眩晕radius .
const LIGHTNING_STUN_RADIUS := 1
# 常量: 路径窗口margin .
const PATH_WINDOW_MARGIN := 5
# 常量: 路径步进budgetus .
const PATH_STEP_BUDGET_US := 3500
# 常量: 路径同步budgetus .
const PATH_SYNC_BUDGET_US := 4000
# 常量: 加载sliceus .
const LOAD_SLICE_US := 8000
# 常量: 加载地图share .
const LOAD_MAP_SHARE := 0.78
# 常量: 英雄光晕margin .
const HERO_GLOW_MARGIN := 6.0
# 常量: 英雄光晕width .
const HERO_GLOW_WIDTH := 3.0
# 常量: 英雄透视z .
const HERO_XRAY_Z := 4096
# 常量: NPC光晕color .
const NPC_GLOW_COLOR := Color(1.0, 0.82, 0.28, 1.0)
# 常量: NPCocclusioninterval .
const NPC_OCCLUSION_INTERVAL := 0.1
# 常量: 地图索引 .
const MAP_INDEX := ConstDefine.MAP_INDEX_PATH
@warning_ignore("shadowed_global_identifier")
# 常量: 世界HUD场景 .
const WORLD_HUD_SCENE := "res://Assets/Resources/UI/World/WorldHud.tscn"
# 常量: 世界loading场景 .
const WORLD_LOADING_SCENE := "res://Assets/Resources/UI/World/WorldLoading.tscn"
# 常量: gatherloading场景 .
const GATHER_LOADING_SCENE := "res://Assets/Resources/UI/World/GatherLoading.tscn"
# 常量: 视图战斗 .
const VIEW_BATTLE := &"battle"
# 常量: followleash .
const FOLLOW_LEASH := 1
# 常量: followrepathseconds .
const FOLLOW_REPATH_SECONDS := 0.25
# 常量: propheights .
const PROP_HEIGHTS := ADVENTURE_MODEL_DEFINE.PROP_HEIGHTS
# 常量: 英雄size .
const HERO_SIZE := Vector2(150, 176)
# 常量: 英雄artscale .
const HERO_ART_SCALE := 0.8
# 常量: 英雄骨架方向 .
const HERO_RIG_DIR := "art/units/rig/"
# 常量: 英雄胯部uvy .
const HERO_HIP_UV_Y := 0.62
# 常量: 英雄速度像素 .
const HERO_SPEED_PX := 300.0
# 常量: NPC行走速度scale .
const NPC_WALK_SPEED_SCALE := 0.35
# 常量: 怪物aidefault .
const MONSTER_AI_DEFAULT := "monsterGuardBt"
# 常量: 怪物ai同步seconds .
const MONSTER_AI_SYNC_SECONDS := 0.5
# 常量: NPCai恢复buffer .
const NPC_AI_RESUME_BUFFER := 5.0
# 常量: ai设置路径 .
const AI_SETTINGS_PATH := "res://Assets/Config/data/aiSettings.json"
# 常量: ailod开关default .
const AI_LOD_ENABLED_DEFAULT := true
# 常量: ailodnearintervaldefault .
const AI_LOD_NEAR_INTERVAL_DEFAULT := 0.0
# 常量: ai怪物thinkbudgetms .
const AI_MONSTER_THINK_BUDGET_MS := 2.0
# 常量: ai怪物路径nodebudget .
const AI_MONSTER_PATH_NODE_BUDGET := 400
# 常量: ailodfarintervaldefault .
const AI_LOD_FAR_INTERVAL_DEFAULT := 1.0
# 常量: ailodhysteresisdefault .
const AI_LOD_HYSTERESIS_DEFAULT := 2
# 常量: aiperceiveradiusdefault .
const AI_PERCEIVE_RADIUS_DEFAULT := 8
# 常量: aidialogueeventttldefault .
const AI_DIALOGUE_EVENT_TTL_DEFAULT := 5.0
# 常量: aimodanger速度default .
const AI_MOD_ANGER_SPEED_DEFAULT := 0.5
# 常量: aimodfear速度default .
const AI_MOD_FEAR_SPEED_DEFAULT := -0.2
# 常量: aimodangerradiusdefault .
const AI_MOD_ANGER_RADIUS_DEFAULT := 1.0
# 常量: touchmousegracems .
const TOUCH_MOUSE_GRACE_MS := 350
# 常量: 自由行走步进像素 .
const FREE_WALK_STEP_PX := 98.0
# 常量: 英雄腿摆动deg .
const HERO_LEG_SWING_DEG := 6.0
# 常量: 英雄腿抬起 .
const HERO_LEG_LIFT := 2.0
# 常量: 英雄身体起伏 .
const HERO_BODY_BOB := 1.0
# 常量: hover色调 .
const HOVER_TINT := Color(1.24, 1.21, 1.13, 1.0)
# 常量: 到达eventgracems .
const ARRIVAL_EVENT_GRACE_MS := 500
# 常量: 摇杆dragthreshold .
const STICK_DRAG_THRESHOLD := 18.0
# 常量: default揭示步进 .
const DEFAULT_REVEAL_STEP := 3
# 常量: spawn位移ring .
const SPAWN_SHIFT_RING := 8



# 窄 host,只认组合根递进来的读/写,依赖对象与动作，不拿整个 WorldView .
var host: Dictionary = {}
# refs .
var refs: Dictionary = {}
# 队伍mod .
var teamMod:
	get: return Ref("team")
# NPCmod .
var npcMod:
	get: return Ref("npc")
# 装载器mod .
var loaderMod:
	get: return Ref("loader")
# 输入mod .
var inputMod:
	get: return Ref("input")
# 回调: 设置frozen .
var fnSetFrozen := Callable()


# 装配 .
func Setup(host: Dictionary) -> void:
	self.host = host
	refs = self.host.get("refs", {})
	fnSetFrozen = self.host.get("fnSetWorldFrozen", Callable())


# ref .
func Ref(name: String) -> Variant:
	var _cb: Variant = refs.get(name)
	return _cb.call() if _cb is Callable and (_cb as Callable).is_valid() else _cb


# call .
func Call(name: String) -> Variant:
	var _cb: Variant = host.get(name)
	return _cb.call() if _cb is Callable and (_cb as Callable).is_valid() else null


# callarg .
func CallArg(name: String, arg: Variant) -> Variant:
	var _cb: Variant = host.get(name)
	return _cb.call(arg) if _cb is Callable and (_cb as Callable).is_valid() else null


# 战斗激活 .
var BattleActive := false


# 英雄controller .
var HeroController:
	get:
		return Call("get__hero_controller")
	set(value):
		CallArg("set__hero_controller", value)


# 怪物战斗rounds .
var MonsterBattleRounds:
	get:
		return Call("get__monster_battle_rounds")
	set(value):
		CallArg("set__monster_battle_rounds", value)


# 移动中 .
var moving:
	get:
		return Call("get__moving")
	set(value):
		CallArg("set__moving", value)


# 物件按格 .
var ObjectsByCell:
	get:
		return Call("get__objects_by_cell")
	set(value):
		CallArg("set__objects_by_cell", value)


# 待处理遭遇编号 .
var PendingEncounterId:
	get:
		return Call("get__pending_encounter_id")
	set(value):
		CallArg("set__pending_encounter_id", value)


# 模拟 .
var sim:
	get:
		return Call("get__sim")
	set(value):
		CallArg("set__sim", value)


# 战斗中心 .
var BattleCenter:
	get:
		return Call("getBattleCenter")
	set(value):
		CallArg("setBattleCenter", value)


# 其他中心 .
var OtherCenter:
	get:
		return Call("getOtherCenter")
	set(value):
		CallArg("setOtherCenter", value)


# 场景中心 .
var SceneCenter:
	get:
		return Call("getSceneCenter")
	set(value):
		CallArg("setSceneCenter", value)


# uicenter .
var UICenter:
	get:
		return Call("getUiCenter")
	set(value):
		CallArg("setUiCenter", value)


# register战斗host .
func RegisterBattleHost() -> void:
	if UIMgr.Instance != null:
		UIMgr.Instance.RegisterScreenHost(VIEW_BATTLE, BattleCenter)


# 战斗态（2026-11-10）,世界三块内容（场景/其他/UI）整体让位，战斗视图在 BattleCenter, 独占画面 .
func OnBattleStarted(_payload: Variant = null) -> void:
	BattleActive = true
	# 音频域：进战斗域 → 世界域的音乐/雨声冻结并记位置（战斗里只放战斗自己的声音）。
	AudioMgr.EnterZone(ConstDefine.AUDIO_ZONE_BATTLE)
	# 战斗 BGM：默认循环；曲子缺失就静音打，不影响开战。随 battle 域一起收掉。
	AudioMgr.PlayMusic(ConstDefine.MUSIC_BATTLE_DEFAULT, {"fadeIn": 0.5})
	fnSetFrozen.call(true)
	# 战斗停表（S3）：时钟状态归 sim，暂停翻牌进 sim；时钟服务自己订阅同一消息也照旧（兼容）。
	if sim != null:
		sim.SetBattlePaused(true)
	SetBattleMode(true)
	# 目睹开战（2026-11-14 定案）：开战位置（英雄格）在感知半径内的 NPC 记一次 attacked。
	npcMod.NpcWitnessBattle()


# 当战斗finished .
func OnBattleFinished(payload: Variant = null) -> void:
	BattleActive = false
	fnSetFrozen.call(false)
	if sim != null:
		sim.SetBattlePaused(false)
	SetBattleMode(false)
	ApplyEliteEquipTaken(payload)
	# 玩家战败：先记"待处理战败"。若玩家没复活也没回营就下线，下次上线直接弹战败界面。
	if IsPlayerDefeat(payload) and MetaMgr.IsLive():
		MetaMgr.Instance.SetPendingDefeat(true)
	if ShouldEndRunAfterDefeat(payload):
		# 主角所在队伍全灭 = 本局失败；世界遭遇没有战斗后事件，直接回营地（场景选择页）。
		# 对话战斗有事件链，不在这里抢跳转。
		loaderMod.call_deferred("EndRunAndBack")


# 战斗界面真正关掉之后（BATTLE_CLOSED，不是 BATTLE_FINISHED）,, 人已经回到世界场景，这时才销毁战斗音频域 → 战斗声音收掉,世界音乐/雨声原位续播 .
func OnBattleClosed(_payload: Variant = null) -> void:
	AudioMgr.DisposeZone(ConstDefine.AUDIO_ZONE_BATTLE)


# 玩家把精英穿戴打走后，从敌方成长容器移除对应实例 .
func ApplyEliteEquipTaken(payload: Variant) -> void:
	if not (payload is Dictionary) or sim == null:
		return
	var _taken: Variant = (payload as Dictionary).get("eliteEquipTaken", {})
	if not (_taken is Dictionary):
		return
	var _uids: Variant = (_taken as Dictionary).get("uids", [])
	if not (_uids is Array) or (_uids as Array).is_empty():
		return
	var _growth = sim.EnemyGrowth()
	if _growth != null:
		_growth.RemoveEquipped(str((_taken as Dictionary).get("teamId", "")), _uids)


# 玩家队伍 + 全灭 + 世界遭遇 + 主角在阵 = 玩家战败（与是否自动回营分开判） .
func IsPlayerDefeat(payload: Variant) -> bool:
	if not (payload is Dictionary):
		return false
	var _result: Dictionary = payload
	if not bool(_result.get("playerBattle", false)) or not bool(_result.get("partyWiped", false)):
		return false
	if not MetaMgr.IsLive():
		return false
	var _captain := str(MetaMgr.Instance.CaptainId())
	if _captain.is_empty():
		return false
	for _raw in _result.get("partyAfter", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("heroId", "")) == _captain:
			return true
	return false


# 只有玩家队伍 + 全灭 + 主角在阵 + 世界遭遇才结束本局 .
func ShouldEndRunAfterDefeat(payload: Variant) -> bool:
	if not (payload is Dictionary):
		return false
	var _result: Dictionary = payload
	if not bool(_result.get("playerBattle", false)) or not bool(_result.get("partyWiped", false)):
		return false
	if str(_result.get("source", "")) != "worldMonster":
		return false
	if bool(_result.get("defeatChoice", false)):
		# 战败结算画面自己处理复生/返回，世界侧不抢跳转。
		return false
	if not MetaMgr.IsLive():
		return false
	var _captain := str(MetaMgr.Instance.CaptainId())
	if _captain.is_empty():
		return false
	for _raw in _result.get("partyAfter", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("heroId", "")) == _captain:
			return true
	return false


# 设置战斗模式 .
func SetBattleMode(active: bool) -> void:
	SceneCenter.visible = not active
	OtherCenter.visible = not active
	UICenter.visible = not active


# 逐帧推进,地图生成按阶段出进度，物件/网格按行铺，读条状态行显示当前做的事 .
func MonsterAt(cell: Vector2i) -> Dictionary:
	var _obj: Dictionary = ObjectsByCell.get(cell, {})
	if _obj.is_empty() or str(_obj.get("type", "")) != "monster":
		return {}
	return _obj


# 给玩家角色挂遭遇模块：一个玩家角色一份，随角色 token 建/拆（网络版每个玩家角色各挂一份） .
func MountPlayerEncounter(token: Control) -> void:
	if token == null or not is_instance_valid(token):
		return
	var _module = PLAYER_ENCOUNTER.new()
	_module.name = "PlayerEncounterModule"
	token.add_child(_module)
	var _playerId := ""
	if teamMod != null:
		_playerId = str(teamMod.ControlledId)
	_module.Setup(_playerId, {
		"playerCell": func(): return inputMod.HeroCell,
		"targetsPlayer": func(obj: Dictionary) -> bool: return EncounterTargetsPlayer(obj),
		"gated": func() -> bool: return BattleActive,
		"requestBattle": func(obj: Dictionary) -> void: RequestMonsterBattle(obj, "monsterEngage"),
	})
	# 新玩家角色挂上时，怪那边先清“正在看”的状态，下一步 TickHeroSight 会重发 enter .
	var _monster = Ref("monster")
	if _monster != null and _monster.has_method("ResetSightWatchers"):
		_monster.ResetSightWatchers()


func EncounterTargetsPlayer(obj: Dictionary) -> bool:
	var _monster = Ref("monster")
	if _monster != null and _monster.has_method("MonsterTargetIsPlayer"):
		return bool(_monster.MonsterTargetIsPlayer(obj))
	var _kind := str(obj.get("targetKind", "")).strip_edges()
	return _kind.is_empty() or _kind == "player"


# 发起世界怪战斗,先停步，再按对话触发器同一份请求形状发 BATTLE_REQUESTED, （enemies = 敌人 id 数组,level 单一等级，队伍由战斗服务自己从世界队取） .
func RequestMonsterBattle(obj: Dictionary, trigger: String = "monsterEngage",
		headless: bool = false, targetTeamId: String = "") -> void:
	if BattleActive:
		return
	var _enemyId := str(obj.get("enemyId", ""))
	if _enemyId.is_empty():
		return
	if moving and not headless:
		if HeroController != null:
			HeroController.Abort()
		moving = false
	var _monsterId := str(obj.get("id", ""))
	var _ledger = sim.TeamLedger() if sim != null else null
	var _teamId := _monsterId
	var _teamKind := "enemy"
	var _teamUnits: Array = []
	if _ledger != null:
		_teamId = _ledger.TeamOf(_monsterId)
		if _teamId.is_empty():
			_teamId = _monsterId
		_teamUnits = _ledger.BattleUnits(_teamId)
		var _teamRow: Dictionary = _ledger.Team(_teamId)
		if not _teamRow.is_empty():
			_teamKind = str(_teamRow.get("kind", "enemy"))
	if _teamUnits.is_empty():
		_teamUnits.append({
			"uid": "world:%s" % _monsterId,
			"worldMemberId": _monsterId,
			"enemyId": _enemyId,
			"level": maxi(1, int(obj.get("level", 1))),
			"name": str(obj.get("name", "")),
		})
	_teamUnits = ExpandTeamUnits(_monsterId, obj, _teamUnits)
	var _growth = sim.EnemyGrowth() if sim != null else null
	if _growth != null:
		_teamUnits = _growth.DecorateUnits(_teamId, _teamUnits)
	var _monsterTeam := {"id": _teamId, "kind": _teamKind, "units": _teamUnits}
	if headless:
		if _ledger == null or targetTeamId.is_empty():
			return
		var _defenderUnits: Array = _ledger.BattleUnits(targetTeamId)
		if _defenderUnits.is_empty():
			return
		if _growth != null:
			_defenderUnits = _growth.DecorateUnits(targetTeamId, _defenderUnits)
		var _defenderRow: Dictionary = _ledger.Team(targetTeamId)
		var _defenderTeam := {"id": targetTeamId,
			"kind": str(_defenderRow.get("kind", "enemy")), "units": _defenderUnits}
		var _defenderLoot := LootListsOfUnits(_defenderUnits)
		var _worldMonsterIds: Array = []
		for _unit in _teamUnits:
			_worldMonsterIds.append(str((_unit as Dictionary).get("worldMemberId", "")))
		for _unit in _defenderUnits:
			_worldMonsterIds.append(str((_unit as Dictionary).get("worldMemberId", "")))
		var _request := {
			"title": "「%s」袭击「%s」" % [str(obj.get("name", "怪物")),
				str(_defenderRow.get("id", "敌方队伍"))],
			"enemies": [],
			"level": maxi(1, int(obj.get("level", 1))),
			"loot": "battleCommon" if _defenderLoot.is_empty() else "",
			"lootLists": _defenderLoot,
			"seed": Time.get_ticks_usec(),
			"source": "worldMonster",
			"trigger": trigger,
			"attackerTeam": _monsterTeam,
			"defenderTeam": _defenderTeam,
			"ownerTeam": _teamId,
			"headless": true,
			"enemyExpEnabled": _growth.IsExpEnabled() if _growth != null else true,
			"resultCallback": Callable(self, "ApplyHeadlessResult"),
			"worldMonsterIds": _worldMonsterIds,
			"worldMonsterId": _monsterId,
		}
		if MonsterBattleRounds > 0:
			_request["maxRounds"] = MonsterBattleRounds
		Kernel.Events.Dispatch(Topics.BATTLE_REQUESTED, _request)
		return
	var _playerTeam := {"id": "player", "kind": "player"}
	# 只有"被控英雄所属那一队"参战：分裂队伍是另一支队，不跟随主角队进同一场战斗。
	var _controlledId := ""
	if teamMod != null:
		_controlledId = str(teamMod.ControlledId)
	var _playerUnits: Array = []
	if MetaMgr.IsLive():
		_playerUnits = MetaMgr.Instance.BuildPartyOf(_controlledId)
	if not headless and _playerUnits.is_empty():
		if UIMgr.IsLive():
			UIMgr.Instance.Toast("当前队伍没有人能参战（0 血），请用药或切换队伍。")
		return
	_playerTeam["units"] = _playerUnits
	var _monsterAttacks := trigger == "monsterEngage"
	var _attackerTeam: Dictionary = _monsterTeam if _monsterAttacks else _playerTeam
	var _defenderTeam: Dictionary = _playerTeam if _monsterAttacks else _monsterTeam
	var _worldMonsterIds: Array = []
	for _unit in _teamUnits:
		_worldMonsterIds.append(str((_unit as Dictionary).get("worldMemberId", "")))
	var _monsterLoot := LootListsOfUnits(_teamUnits)
	var _request := {
		"title": "遭遇「%s」" % str(obj.get("name", "怪物")),
		"enemies": [_enemyId],
		"level": maxi(1, int(obj.get("level", 1))),
		"loot": "battleCommon" if _monsterLoot.is_empty() else "",
		"lootCount": 1,
		"lootLists": _monsterLoot,
		"seed": Time.get_ticks_usec(),
		"source": "worldMonster",
		"trigger": trigger,
		"attackerTeam": _attackerTeam,
		"defenderTeam": _defenderTeam,
		"ownerTeam": str(_attackerTeam.get("id", "")),
		"headless": false,
		"worldMonsterIds": _worldMonsterIds,
		# 战败后不自动回营地：交给战败结算画面（复生/返回）。
		"defeatChoice": true,
		# 结算闭环用：战斗获胜后由战斗服务发 MONSTER_DIED，账本按这个 id 记录死亡。
		"worldMonsterId": _monsterId,
	}
	# 模板配置的遭遇回合上限（0 = 不限）：只有配了才带，不带就是不限。
	if MonsterBattleRounds > 0:
		_request["maxRounds"] = MonsterBattleRounds
	Kernel.Events.Dispatch(Topics.BATTLE_REQUESTED, _request)


# 队伍展开,世界里只落队长一个物件 .
func ExpandTeamUnits(monsterId: String, obj: Dictionary, teamUnits: Array) -> Array:
	var _teamCfg: Dictionary = obj.get("team", {})
	var _members: Array = _teamCfg.get("members", [])
	if _members.is_empty():
		return teamUnits
	var _candidates: Array = []
	for _raw in _members:
		var _tag := str(_raw).strip_edges()
		if _tag.is_empty():
			continue
		var _row: Dictionary = DataMgr.Instance.Enemy(_tag) if DataMgr.IsLive() else {}
		if _row.is_empty():
			continue
		_candidates.append({"tag": _tag, "row": _row})
	if _candidates.is_empty():
		return teamUnits
	var _picked: Array = []
	if str(_teamCfg.get("mode", "fixed")) == "random":
		var _pool := _candidates.duplicate()
		var _lo := clampi(int(_teamCfg.get("min", 1)), 1, _pool.size())
		var _hi := clampi(int(_teamCfg.get("max", _lo)), _lo, _pool.size())
		var _count := randi_range(_lo, _hi)
		for _i in range(_count):
			var _idx := randi_range(0, _pool.size() - 1)
			_picked.append(_pool[_idx])
			_pool.remove_at(_idx)
	else:
		_picked = _candidates
	var _teamLevel := maxi(1, int(obj.get("level", 1)))
	if not teamUnits.is_empty():
		_teamLevel = maxi(1, int((teamUnits[0] as Dictionary).get("level", _teamLevel)))
	var _out: Array = teamUnits.duplicate()
	for _i in range(_picked.size()):
		var _entry: Dictionary = _picked[_i]
		var _row: Dictionary = _entry["row"]
		_out.append({
			"uid": "world:%s#m%d" % [monsterId, _i + 1],
			"worldMemberId": "%s#m%d" % [monsterId, _i + 1],
			"enemyId": str(_entry["tag"]),
			"level": _teamLevel,
			"name": str(_row.get("name", "")),
		})
	return _out


# 应用headless结果 .
func ApplyHeadlessResult(result: Dictionary) -> void:
	if not bool(result.get("ownerWon", false)) or sim == null:
		return
	var _growth = sim.EnemyGrowth()
	if _growth == null:
		return
	var _teamId := str(result.get("ownerTeam", ""))
	var _memberSpecs: Array = result.get("ownerUnits", [])
	var _rewards: Dictionary = result.get("ownerRewards", {})
	_growth.ApplyReward(_teamId, _rewards, _memberSpecs)


# 交战队各自带自己的掉落列表,按队伍成员的 enemy_id 查数据表 .
func LootListsOfUnits(units: Array) -> Array:
	var _lists: Array = []
	var _data = DataMgr.Instance
	if _data == null:
		return _lists
	for _raw in units:
		if not (_raw is Dictionary):
			continue
		var _enemyId := str((_raw as Dictionary).get("enemyId", ""))
		if _enemyId.is_empty():
			continue
		var _def: Dictionary = _data.Enemy(_enemyId)
		var _loot: Variant = _def.get("loot", [])
		if _loot is Array and not (_loot as Array).is_empty():
			_lists.append((_loot as Array).duplicate(true))
	return _lists


# 交战意图同步进视图镜像（旧探针/旧 UI 仍读 _pending_encounter_id） .
func SyncPendingEncounter() -> void:
	PendingEncounterId = sim.PendingEncounter() if sim != null else ""


