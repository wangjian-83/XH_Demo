extends RefCounted

# 世界视图的 host 构造件,组合根只保留创建顺序与 tick,各模块的窄 host 字典在这里按需拼装
# 跑局快照用的窄 host,提供状态读取与恢复入口
static func Snapshot(view) -> Dictionary:
	return {
		"roomMode": func() -> bool: return view.RoomMode,
		"takePendingMapPath": Callable(view, "SnapshotTakePendingMapPath"),
		"restorePendingMapPath": Callable(view, "SnapshotRestorePendingMapPath"),
		"isLoaded": func() -> bool: return view.loaded,
		# 地图数据与物件存储和流式件的读取
		"map": func() -> Dictionary: return view.loader.Map,
		"mapSize": func() -> Vector2i: return Vector2i(view.loader.MapW, view.loader.MapH),
		"objectStore": func(): return view.loader.ObjectStore,
		"objectStream": func(): return view.loader.ObjectStream,
		"fogLayer": func(): return view.FogLayer,
		"clock": func(): return view.loader.clock,
		"disasterLayer": func(): return view.loader.DisasterLayer,
		"heroCell": func() -> Vector2i: return view.HeroView.HeroCell,
		# 制造能力与挖掘状态和账号编号的读写
		"craftCapabilities": func() -> Array:
			return AdventureMgr.Instance.CraftCapabilities() if AdventureMgr.Instance != null else [],
		"restoreCraftCapabilities": Callable(view, "SnapshotRestoreCraftCapabilities"),
		"digState": Callable(view, "SnapshotDigState"),
		"restoreDigState": Callable(view, "SnapshotRestoreDigState"),
		# 各 AI 库的运行时数值（情绪/记忆/关系/需求）, 存进跑局快照
		"aiLibraries": Callable(view, "SnapshotAiLibraries"),
		"restoreAiLibraries": Callable(view, "SnapshotRestoreAiLibraries"),
		"accountUid": func() -> int: return Kernel.Account.AuthUid() if Kernel.Account != null else 0,
	}

# 环境桥用的窄 host,提供地图与英雄状态和写入动作
static func EnvBridge(view) -> Dictionary:
	return {
		"sim": func(): return view.loader.sim,
		"loaded": func() -> bool: return view.loaded,
		"map": func() -> Dictionary: return view.loader.Map,
		"mapW": func() -> int: return view.loader.MapW,
		"mapH": func() -> int: return view.loader.MapH,
		"tile": func() -> Vector2: return view.TILE,
		# 英雄所在格与朝向和位置读取
		"heroCell": func() -> Vector2i: return view.HeroView.HeroCell,
		"heroFacing": func() -> int: return view.HeroView.HeroFacing,
		"heroGroundPoint": Callable(view, "HeroGroundPoint"),
		"heroPos": Callable(view, "HeroPos"),
		"heroToken": func(): return view.HeroView.HeroToken,
		"heroController": func(): return view.HeroView.HeroController,
		"moving": func() -> bool: return view.HeroView.moving,
		"objectsByCell": func() -> Dictionary: return view.loader.ObjectsByCell,
		"clock": func(): return view.loader.clock,
		# 提示文字与取消寻路和取消悬浮摇杆
		"setHint": func(text: String) -> void: view.HudView.SetHint(text),
		"cancelPathJob": func() -> void: view.InputView.CancelPathJob(),
		"cancelFloatingStick": func() -> void: view.InputView.CancelFloatingStick(),
		"applyHeroCell": func(cell: Vector2i) -> void: view.InputView.ApplyHeroCell(cell),
		"heroStunUntil": func() -> int: return view.HeroView.HeroStunUntilMinute,
		# 眩晕结束时间与眩晕染色读写
		"setHeroStunUntil": func(value: int) -> void: view.HeroView.HeroStunUntilMinute = value,
		"heroStunTint": func() -> Color: return view.HeroView.HeroStunTint,
		"setHeroStunTint": func(value: Color) -> void: view.HeroView.HeroStunTint = value,
		"setMoving": func(value: bool) -> void: view.HeroView.moving = value,
		"setDirectWalking": func(value: bool) -> void: view.InputView.DirectWalking = value,
		"setFreeBlocked": func(value: bool) -> void: view.InputView.FreeBlocked = value,
		# 移动标记与直走和受阻标记写入以及事件推送
		"pushEvent": Callable(view, "EnvPushEvent"),
	}

# 物件视图用的窄 host,提供图层与英雄位置读取
static func Objects(view) -> Dictionary:
	return {
		"objectsLayer": func(): return view.ObjectsLayer,
		"fogLayer": func(): return view.FogLayer,
		"map": func() -> Dictionary: return view.loader.Map,
		"mapW": func() -> int: return view.loader.MapW,
		"mapH": func() -> int: return view.loader.MapH,
		"tile": func() -> Vector2: return view.TILE,
		# 英雄立绘位置与光晕和透视描边
		"heroCell": func() -> Vector2i: return view.HeroView.HeroCell,
		"heroToken": func(): return view.HeroView.HeroToken,
		"heroPoints": func(): return view.HeroView.HeroPoints,
		"heroLocalRect": func() -> Rect2: return view.HeroView.HeroLocalRect,
		"heroGroundPoint": Callable(view, "HeroGroundPoint"),
		"setHeroGlow": Callable(view, "SetHeroGlow"),
		"setHeroXray": func(on: bool) -> void: view.HeroView.SetHeroXray(on),
	}

# 挖宝透视视图用的窄 host,提供光晕与英雄格和可见范围
static func Dig(view) -> Dictionary:
	return {
		"digGlow": func(): return view.DigGlow,
		"sim": func(): return view.loader.sim,
		"heroCell": func() -> Vector2i: return view.HeroView.HeroCell,
		"tile": func() -> Vector2: return view.TILE,
		"mapH": func() -> int: return view.loader.MapH,
		# 计算当前可见格的矩形范围
		"visibleRect": func() -> Rect2i:
			if view.MapRoot == null or view.MapClip == null:
				return Rect2i()
			return WorldLogic.VisibleCellRect(view.MapRoot.position, view.MapClip.size,
				view.loader.MapW, view.loader.MapH, view.TILE,
				view.InputView.CameraZoom, 1),
		# 是否持有显形增益
		"hasRevealBuff": func() -> bool:
			return MetaMgr.Instance != null and MetaMgr.Instance.HasBuff("reveal"),
	}

# 队伍视图用的窄 host,提供大量状态读写与队伍动作
static func Team(view) -> Dictionary:
	return {
		"get__direct_walking": func() -> Variant: return view.InputView.DirectWalking,
		"set__direct_walking": func(value: Variant) -> void: view.InputView.DirectWalking = value,
		"get__free_blocked": func() -> Variant: return view.InputView.FreeBlocked,
		"set__free_blocked": func(value: Variant) -> void: view.InputView.FreeBlocked = value,
		"get__grid": func() -> Variant: return view.loader.grid,
		"set__grid": func(value: Variant) -> void: view.loader.grid = value,
		# 输入状态与网格和英雄格的读写
		"get__hero_cell": func() -> Variant: return view.HeroView.HeroCell,
		"set__hero_cell": func(value: Variant) -> void: view.HeroView.HeroCell = value,
		"get__hero_controller": func() -> Variant: return view.HeroView.HeroController,
		"set__hero_controller": func(value: Variant) -> void: view.HeroView.HeroController = value,
		"get__hero_speed_px": func() -> Variant: return view.loader.HeroSpeedPx,
		"set__hero_speed_px": func(value: Variant) -> void: view.loader.HeroSpeedPx = value,
		"get__hero_token": func() -> Variant: return view.HeroView.HeroToken,
		"set__hero_token": func(value: Variant) -> void: view.HeroView.HeroToken = value,
		"get__loaded": func() -> Variant: return view.loaded,
		# 英雄令牌与已装载和地图尺寸以及移动状态的读写
		"set__loaded": func(value: Variant) -> void: view.loaded = value,
		"get__map_h": func() -> Variant: return view.loader.MapH,
		"set__map_h": func(value: Variant) -> void: view.loader.MapH = value,
		"get__map_w": func() -> Variant: return view.loader.MapW,
		"set__map_w": func(value: Variant) -> void: view.loader.MapW = value,
		"get__moving": func() -> Variant: return view.HeroView.moving,
		"set__moving": func(value: Variant) -> void: view.HeroView.moving = value,
		"get__pending_encounter_id": func() -> Variant: return view.PendingEncounterId,
		"set__pending_encounter_id": func(value: Variant) -> void: view.PendingEncounterId = value,
		# 转向移动与天气调试开关的读写
		"get__turn_move": func() -> Variant: return view.InputView.TurnMove,
		"set__turn_move": func(value: Variant) -> void: view.InputView.TurnMove = value,
		"get__weather_debug_allowed": func() -> Variant: return view.loader.WeatherDebugAllowed,
		"set__weather_debug_allowed": func(value: Variant) -> void: view.loader.WeatherDebugAllowed = value,
		# 界面物件层与队伍槽和队伍编辑面板的读写
		"getObjectsLayer": func() -> Variant: return view.ObjectsLayer,
		"setObjectsLayer": func(value: Variant) -> void: view.ObjectsLayer = value,
		"getTeamSlotBar": func() -> Variant: return view.HudView.TeamSlotBar,
		"setTeamSlotBar": func(value: Variant) -> void: view.HudView.TeamSlotBar = value,
		"getTeamEditPanel": func() -> Variant: return view.HudView.TeamEditPanel,
		"setTeamEditPanel": func(value: Variant) -> void: view.HudView.TeamEditPanel = value,
		"getTeamToggle": func() -> Variant: return view.HudView.TeamToggle,
		"setTeamToggle": func(value: Variant) -> void: view.HudView.TeamToggle = value,
		# AI 按钮与面板和调试面板以及房间模式的读写
		"getAiButton": func() -> Variant: return view.HudView.AIButton,
		"getAiPanel": func() -> Variant: return view.HudView.AIPanel,
		"setAiPanel": func(value: Variant) -> void: view.HudView.AIPanel = value,
		"getDebugPanel": func() -> Variant: return view.HudView.DebugPanel,
		"setDebugPanel": func(value: Variant) -> void: view.HudView.DebugPanel = value,
		"getRoomMode": func() -> Variant: return view.RoomMode,
		"setRoomMode": func(value: Variant) -> void: view.RoomMode = value,
		"get__sim": func() -> Variant: return view.loader.sim,
		"set__sim": func(value: Variant) -> void: view.loader.sim = value,
		# 模拟层读写与移动寻路和位置计算动作
		"applyHeroCell": func(cell) -> void: view.InputView.ApplyHeroCell(cell),
		"cancelPathJob": func() -> void: view.InputView.CancelPathJob(),
		"centerOn": func(cell) -> void: view.InputView.CenterOn(cell),
		"findPath": func(_fromCell, _toCell) -> Array: return view.FindPath(_fromCell, _toCell),
		"findPathBudgeted": func(_fromCell, _toCell, _budget: int) -> Array:
			return view.loader.FindPathBudgeted(_fromCell, _toCell, _budget),
		"heroHipPoint": func(layer, size) -> Vector2: return view.HeroView.HeroHipPoint(layer, size),
		"heroPos": func(cell) -> Vector2: return view.HeroPos(cell),
		"heroRigTextures": func(_spritePath) -> Dictionary: return view.HeroView.HeroRigTextures(_spritePath),
		# 界面提示与英雄重建和立绘阴影辅助
		"idleHint": func() -> String: return view.HudView.IdleHint(),
		"makeHeroLayer": func(texture, pos, size) -> TextureRect: return view.HeroView.MakeHeroLayer(texture, pos, size),
		"nearestOpenCell": func(cell) -> Vector2i: return view.NearestOpenCell(cell),
		"rebuildHero": func() -> void: view.HeroView.RebuildHero(),
		"resortSprites": func() -> void: view.objects.ResortSprites(),
		"setHint": func(text) -> void: view.HudView.SetHint(text),
		"syncHeroCellToPixels": func() -> void: view.InputView.SyncHeroCellToPixels(),
		"softShadowTexture": func() -> GradientTexture2D: return view.HeroView.SoftShadowTexture(),
	}

# 英雄视图用的窄 host,提供受控编号与表现动作
static func Hero(view) -> Dictionary:
	return {
		"getControlledId": func() -> Variant: return view.team.ControlledId,
		"setControlledId": func(value: Variant) -> void: view.team.ControlledId = value,
		# 受控编号与物件流和物件层的读写
		"get__object_stream": func() -> Variant: return view.loader.ObjectStream,
		"set__object_stream": func(value: Variant) -> void: view.loader.ObjectStream = value,
		"getObjectsLayer": func() -> Variant: return view.ObjectsLayer,
		"setObjectsLayer": func(value: Variant) -> void: view.ObjectsLayer = value,
		"getMapRoot": func() -> Variant: return view.MapRoot,
		"setMapRoot": func(value: Variant) -> void: view.MapRoot = value,
		"get__loaded": func() -> Variant: return view.loaded,
		"set__loaded": func(value: Variant) -> void: view.loaded = value,
		"alphaAt": func(texture, drawn, local) -> float: return view.objects.AlphaAt(texture, drawn, local),
		# 透明度取样与贴图适配和英雄坐标计算
		"fitTexture": func(_controlSize, texture, offset) -> Rect2: return view.FitTexture(_controlSize, texture, offset),
		"heroPos": func(cell) -> Vector2: return view.HeroPos(cell),
		"cellCenterWorld": Callable(view, "CellCenterWorld"),
		"initControlledId": func(roster) -> void: view.team.InitControlledId(roster),
		"resortSprites": func() -> void: view.objects.ResortSprites(),
		"setupLocomotion": func() -> void: view.InputView.SetupHeroLocomotion(),
		"updateHeroLabel": func() -> void: view.HudView.UpdateHeroLabel(),
		"updateMinimap": func() -> void: view.HudView.UpdateMinimap(),
		"updateOcclusion": func() -> void: view.objects.UpdateOcclusion(),
		# 队伍名单与切换受控和跟随刷新动作
		"worldRoster": func() -> Array: return view.team.WorldRoster(),
		"switchControl": func(target: String) -> void: view.team.SwitchControlTo(target),
		"refreshFollowers": func() -> void: view.team.RefreshFollowers(),
		"refreshTeamSlotBar": func() -> void: view.team.RefreshTeamSlotBar(),
		"refreshHeroSpeed": Callable(view, "RefreshHeroSpeedHost"),
		"mountPlayerEncounter": func(token: Control) -> void: view.battle.MountPlayerEncounter(token),
	}

# 输入视图用的窄 host,提供依赖引用与状态读写和动作
static func Input(view) -> Dictionary:
	return {
		# 依赖模块引用入口
		"refs": {
			"hud": func() -> Variant: return view.HudView,
			"hero": func() -> Variant: return view.HeroView,
			"battle": func() -> Variant: return view.battle,
			"team": func() -> Variant: return view.team,
			"objects": func() -> Variant: return view.objects,
			"weather": func() -> Variant: return view.WeatherLayer,
			"fog": func() -> Variant: return view.FogLayer,
			# 鱼群与灾害和飞鸟和交互及模拟器引用
			"fish": func() -> Variant: return view.loader.FishLayer,
			"disaster": func() -> Variant: return view.loader.DisasterLayer,
			"bird": func() -> Variant: return view.loader.BirdLayer,
			"interaction": func() -> Variant: return view.loader.interaction,
			"stream": func() -> Variant: return view.loader.ObjectStream,
			"sim": func() -> Variant: return view.loader.sim,
		},
		# 常量快照与速度刷新和业务回调
		"cTile": view.TILE, "cMoveRange": view.MOVE_RANGE, "cHeroSize": view.HERO_SIZE,
		"cCamStep": view.CAMERA_ZOOM_STEP, "cCamMin": view.CAMERA_ZOOM_MIN, "cCamMax": view.CAMERA_ZOOM_MAX,
		"cPathMargin": view.PATH_WINDOW_MARGIN, "cPathStepUs": view.PATH_STEP_BUDGET_US,
		"cTouchGrace": view.TOUCH_MOUSE_GRACE_MS, "cStickThreshold": view.STICK_DRAG_THRESHOLD,
		"cHeroSpeedPx": view.HERO_SPEED_PX, "cAroundNeighbors": view.AROUND_NEIGHBORS,
		"refreshHeroSpeedPx": func() -> void: view.loader.RefreshHeroSpeedPx(""),
		# 业务动作转发与时钟和可见性回调
		"fnTryPlayerMove": Callable(view, "TryPlayerMove"),
		"fnHeroPos": Callable(view, "HeroPos"),
		"fnClockMinute": Callable(view, "ClockGameMinute"),
		"fnSyncRangeScale": Callable(view, "SyncRangeScale"),
		"fnWorldVisible": Callable(view, "is_visible_in_tree"),
		"fnHeroGround": Callable(view, "HeroGroundPoint"),
		# 鸟群与灾害和鱼群与迷雾图层的读写
		"get__bird_layer": func() -> Variant: return view.loader.BirdLayer,
		"set__bird_layer": func(value: Variant) -> void: view.loader.BirdLayer = value,
		"get__disaster_layer": func() -> Variant: return view.loader.DisasterLayer,
		"set__disaster_layer": func(value: Variant) -> void: view.loader.DisasterLayer = value,
		"get__fish_layer": func() -> Variant: return view.loader.FishLayer,
		"set__fish_layer": func(value: Variant) -> void: view.loader.FishLayer = value,
		"get__fog_layer": func() -> Variant: return view.FogLayer,
		"set__fog_layer": func(value: Variant) -> void: view.FogLayer = value,
		# 传送门对与网格和英雄格及控制器读写
		"get__gate_pairs": func() -> Variant: return view.loader.GatePairs,
		"set__gate_pairs": func(value: Variant) -> void: view.loader.GatePairs = value,
		"get__grid": func() -> Variant: return view.loader.grid,
		"set__grid": func(value: Variant) -> void: view.loader.grid = value,
		"get__hero_cell": func() -> Variant: return view.HeroView.HeroCell,
		"set__hero_cell": func(value: Variant) -> void: view.HeroView.HeroCell = value,
		"get__hero_controller": func() -> Variant: return view.HeroView.HeroController,
		"set__hero_controller": func(value: Variant) -> void: view.HeroView.HeroController = value,
		# 英雄定义与朝向和速度及眩晕时间读写
		"get__hero_def": func() -> Variant: return view.HeroView.HeroDef,
		"set__hero_def": func(value: Variant) -> void: view.HeroView.HeroDef = value,
		"get__hero_facing": func() -> Variant: return view.HeroView.HeroFacing,
		"set__hero_facing": func(value: Variant) -> void: view.HeroView.HeroFacing = value,
		"get__hero_speed_px": func() -> Variant: return view.loader.HeroSpeedPx,
		"set__hero_speed_px": func(value: Variant) -> void: view.loader.HeroSpeedPx = value,
		"get__hero_stun_until_minute": func() -> Variant: return view.HeroView.HeroStunUntilMinute,
		"set__hero_stun_until_minute": func(value: Variant) -> void: view.HeroView.HeroStunUntilMinute = value,
		# 英雄令牌与界面和交互及装载标记读写
		"get__hero_token": func() -> Variant: return view.HeroView.HeroToken,
		"set__hero_token": func(value: Variant) -> void: view.HeroView.HeroToken = value,
		"get__hud": func() -> Variant: return view.HudView.hud,
		"set__hud": func(value: Variant) -> void: view.HudView.hud = value,
		"get__interaction": func() -> Variant: return view.loader.interaction,
		"set__interaction": func(value: Variant) -> void: view.loader.interaction = value,
		"get__loaded": func() -> Variant: return view.loaded,
		"set__loaded": func(value: Variant) -> void: view.loaded = value,
		# 地图像素尺寸与移动状态标记读写
		"get__map_h": func() -> Variant: return view.loader.MapH,
		"set__map_h": func(value: Variant) -> void: view.loader.MapH = value,
		"get__map_size": func() -> Variant: return view.loader.MapSize,
		"set__map_size": func(value: Variant) -> void: view.loader.MapSize = value,
		"get__map_w": func() -> Variant: return view.loader.MapW,
		"set__map_w": func(value: Variant) -> void: view.loader.MapW = value,
		"get__moving": func() -> Variant: return view.HeroView.moving,
		"set__moving": func(value: Variant) -> void: view.HeroView.moving = value,
		# 物件流与物件集合和遭遇编号及模拟器读写
		"get__object_stream": func() -> Variant: return view.loader.ObjectStream,
		"set__object_stream": func(value: Variant) -> void: view.loader.ObjectStream = value,
		"get__objects": func() -> Variant: return view.objects,
		"set__objects": func(value: Variant) -> void: view.objects = value,
		"get__pending_encounter_id": func() -> Variant: return view.PendingEncounterId,
		"set__pending_encounter_id": func(value: Variant) -> void: view.PendingEncounterId = value,
		"get__sim": func() -> Variant: return view.loader.sim,
		"set__sim": func(value: Variant) -> void: view.loader.sim = value,
		# 队伍编辑与行走落点和 AI 面板及大地图读写
		"get__team_edit_open": func() -> Variant: return view.team.TeamEditOpen,
		"set__team_edit_open": func(value: Variant) -> void: view.team.TeamEditOpen = value,
		"get__walk_last_pos": func() -> Variant: return view.HeroView.WalkLastPos,
		"set__walk_last_pos": func(value: Variant) -> void: view.HeroView.WalkLastPos = value,
		"getAiPanel": func() -> Variant: return view.HudView.AIPanel,
		"setAiPanel": func(value: Variant) -> void: view.HudView.AIPanel = value,
		"getBigMap": func() -> Variant: return view.HudView.BigMap,
		"setBigMap": func(value: Variant) -> void: view.HudView.BigMap = value,
		# 地面与地图和裁剪与地图根节点读写
		"getGround": func() -> Variant: return view.ground,
		"setGround": func(value: Variant) -> void: view.ground = value,
		"getMap": func() -> Variant: return view.loader.Map,
		"setMap": func(value: Variant) -> void: view.loader.Map = value,
		"getMapClip": func() -> Variant: return view.MapClip,
		"setMapClip": func(value: Variant) -> void: view.MapClip = value,
		"getMapRoot": func() -> Variant: return view.MapRoot,
		"setMapRoot": func(value: Variant) -> void: view.MapRoot = value,
		# 范围显示与房间模式和虚拟摇杆读写
		"getRangeEdge": func() -> Variant: return view.RangeEdge,
		"setRangeEdge": func(value: Variant) -> void: view.RangeEdge = value,
		"getRangeOverlay": func() -> Variant: return view.RangeOverlay,
		"setRangeOverlay": func(value: Variant) -> void: view.RangeOverlay = value,
		"getRoomMode": func() -> Variant: return view.RoomMode,
		"setRoomMode": func(value: Variant) -> void: view.RoomMode = value,
		"getVirtualJoystick": func() -> Variant: return view.HudView.VirtualJoystick,
		"setVirtualJoystick": func(value: Variant) -> void: view.HudView.VirtualJoystick = value,
		# 天气层引用读写
		"getWeatherLayer": func() -> Variant: return view.WeatherLayer,
		"setWeatherLayer": func(value: Variant) -> void: view.WeatherLayer = value,
	}

# NPC 视图用的窄 host,提供模块引用与世界状态读写
static func Npc(view) -> Dictionary:
	return {
		"refs": {
			# NPC 需要的模块引用
			"hud": func() -> Variant: return view.HudView,
			"hero": func() -> Variant: return view.HeroView,
			"objects": func() -> Variant: return view.objects,
			"monster": func() -> Variant: return view.monster,
			"team": func() -> Variant: return view.team,
		},
		"fnHeroPos": Callable(view, "HeroPos"),
		"fnInteractArtRect": Callable(view, "InteractArtRect"),
		"fnFitTexture": Callable(view, "FitTexture"),
		"fnFindPath": Callable(view, "FindPath"),
		# 环境和天气与时钟等基础读取
		"fnCellInRain": Callable(view, "CellInRain"),
		"get__camera_zoom": func() -> Variant: return view.InputView.CameraZoom,
		"set__camera_zoom": func(value: Variant) -> void: view.InputView.CameraZoom = value,
		"get__clock": func() -> Variant: return view.loader.clock,
		"set__clock": func(value: Variant) -> void: view.loader.clock = value,
		"get__fog_layer": func() -> Variant: return view.FogLayer,
		"set__fog_layer": func(value: Variant) -> void: view.FogLayer = value,
		"get__grid": func() -> Variant: return view.loader.grid,
		"set__grid": func(value: Variant) -> void: view.loader.grid = value,
		# 英雄格与速度和交互状态读写
		"get__hero_cell": func() -> Variant: return view.HeroView.HeroCell,
		"set__hero_cell": func(value: Variant) -> void: view.HeroView.HeroCell = value,
		"get__hero_speed_px": func() -> Variant: return view.loader.HeroSpeedPx,
		"set__hero_speed_px": func(value: Variant) -> void: view.loader.HeroSpeedPx = value,
		"get__interaction": func() -> Variant: return view.loader.interaction,
		"set__interaction": func(value: Variant) -> void: view.loader.interaction = value,
		"get__loaded": func() -> Variant: return view.loaded,
		"set__loaded": func(value: Variant) -> void: view.loaded = value,
		# 地图尺寸与物件存储及模拟器读写
		"get__map_h": func() -> Variant: return view.loader.MapH,
		"set__map_h": func(value: Variant) -> void: view.loader.MapH = value,
		"get__map_w": func() -> Variant: return view.loader.MapW,
		"set__map_w": func(value: Variant) -> void: view.loader.MapW = value,
		"get__object_store": func() -> Variant: return view.loader.ObjectStore,
		"set__object_store": func(value: Variant) -> void: view.loader.ObjectStore = value,
		"get__object_stream": func() -> Variant: return view.loader.ObjectStream,
		"set__object_stream": func(value: Variant) -> void: view.loader.ObjectStream = value,
		"get__sim": func() -> Variant: return view.loader.sim,
		"set__sim": func(value: Variant) -> void: view.loader.sim = value,
		# NPC 视图取建筑形状表（大门格在形状的 door 偏移里）
		"get__interact_shapes": func() -> Variant: return view.loader.interactShapes,
		"set__interact_shapes": func(_value: Variant) -> void: pass,
		# 地面与地图裁剪和地图根及物件层读写
		"getGround": func() -> Variant: return view.ground,
		"setGround": func(value: Variant) -> void: view.ground = value,
		"getMapClip": func() -> Variant: return view.MapClip,
		"setMapClip": func(value: Variant) -> void: view.MapClip = value,
		"getMapRoot": func() -> Variant: return view.MapRoot,
		"setMapRoot": func(value: Variant) -> void: view.MapRoot = value,
		"getObjectsLayer": func() -> Variant: return view.ObjectsLayer,
		"setObjectsLayer": func(value: Variant) -> void: view.ObjectsLayer = value,
	}

# 怪物桥用的窄 host,提供模块引用与缓存及状态读写
static func Monster(view) -> Dictionary:
	return {
		# 怪物需要的模块与数据引用
		"refs": {
			"npc": func() -> Variant: return view.npc,
			"battle": func() -> Variant: return view.battle,
			"team": func() -> Variant: return view.team,
			"loader": func() -> Variant: return view.loader,
			"sim": func() -> Variant: return view.loader.sim,
			# 物件存储与交互引用
			"objectStream": func() -> Variant: return view.loader.ObjectStream,
			"objectStore": func() -> Variant: return view.loader.ObjectStore,
			"interaction": func() -> Variant: return view.loader.interaction,
		},
		"fnIsStunned": Callable(view, "IsWorldUnitStunned"),
		"fnCellInRain": Callable(view, "CellInRain"),
		"fnAiViewTier": Callable(view, "AIViewTier"),
		"get__ai_items_cache": func() -> Variant: return view.npc.AiItemsCache,
		"set__ai_items_cache": func(value: Variant) -> void: view.npc.AiItemsCache = value,
		# NPC 缓存与战斗和时钟和网格的读写
		"get__ai_quests_cache": func() -> Variant: return view.npc.AiQuestsCache,
		"set__ai_quests_cache": func(value: Variant) -> void: view.npc.AiQuestsCache = value,
		"get__battle_active": func() -> Variant: return view.battle.BattleActive,
		"set__battle_active": func(value: Variant) -> void: view.battle.BattleActive = value,
		"get__clock": func() -> Variant: return view.loader.clock,
		"set__clock": func(value: Variant) -> void: view.loader.clock = value,
		"get__grid": func() -> Variant: return view.loader.grid,
		"set__grid": func(value: Variant) -> void: view.loader.grid = value,
		# 英雄格与装载和地图尺寸的读写
		"get__hero_cell": func() -> Variant: return view.HeroView.HeroCell,
		"set__hero_cell": func(value: Variant) -> void: view.HeroView.HeroCell = value,
		"get__loaded": func() -> Variant: return view.loaded,
		"set__loaded": func(value: Variant) -> void: view.loaded = value,
		"get__map_h": func() -> Variant: return view.loader.MapH,
		"set__map_h": func(value: Variant) -> void: view.loader.MapH = value,
		"get__map_w": func() -> Variant: return view.loader.MapW,
		"set__map_w": func(value: Variant) -> void: view.loader.MapW = value,
		# 物件存储与物件流和定居格及模拟器读写
		"get__object_store": func() -> Variant: return view.loader.ObjectStore,
		"set__object_store": func(value: Variant) -> void: view.loader.ObjectStore = value,
		"get__object_stream": func() -> Variant: return view.loader.ObjectStream,
		"set__object_stream": func(value: Variant) -> void: view.loader.ObjectStream = value,
		"get__settlement_cells": func() -> Variant: return view.loader.SettlementCells,
		"set__settlement_cells": func(value: Variant) -> void: view.loader.SettlementCells = value,
		"get__sim": func() -> Variant: return view.loader.sim,
		"set__sim": func(value: Variant) -> void: view.loader.sim = value,
	}

# 战斗桥用的窄 host,提供模块引用与冻结开关和画布节点
static func Battle(view) -> Dictionary:
	return {
		# 战斗需要的队伍与 NPC 和怪物及装载器引用
		"refs": {
			"team": func() -> Variant: return view.team,
			"npc": func() -> Variant: return view.npc,
			"monster": func() -> Variant: return view.monster,
			"loader": func() -> Variant: return view.loader,
			"input": func() -> Variant: return view.InputView,
		},
		# 冻结开关与控制器和回合数与移动及物件表读写
		"fnSetWorldFrozen": Callable(view, "SetWorldFrozen"),
		"get__hero_controller": func() -> Variant: return view.HeroView.HeroController,
		"set__hero_controller": func(value: Variant) -> void: view.HeroView.HeroController = value,
		"get__monster_battle_rounds": func() -> Variant: return view.loader.MonsterBattleRounds,
		"set__monster_battle_rounds": func(value: Variant) -> void: view.loader.MonsterBattleRounds = value,
		"get__moving": func() -> Variant: return view.HeroView.moving,
		"set__moving": func(value: Variant) -> void: view.HeroView.moving = value,
		"get__objects_by_cell": func() -> Variant: return view.loader.ObjectsByCell,
		"set__objects_by_cell": func(value: Variant) -> void: view.loader.ObjectsByCell = value,
		# 遭遇编号与模拟器和各画布中心节点读写
		"get__pending_encounter_id": func() -> Variant: return view.PendingEncounterId,
		"set__pending_encounter_id": func(value: Variant) -> void: view.PendingEncounterId = value,
		"get__sim": func() -> Variant: return view.loader.sim,
		"set__sim": func(value: Variant) -> void: view.loader.sim = value,
		"getBattleCenter": func() -> Variant: return view.BattleCenter,
		"setBattleCenter": func(value: Variant) -> void: view.BattleCenter = value,
		"getOtherCenter": func() -> Variant: return view.OtherCenter,
		"setOtherCenter": func(value: Variant) -> void: view.OtherCenter = value,
		# 场景中心与界面中心画布节点读写
		"getSceneCenter": func() -> Variant: return view.SceneCenter,
		"setSceneCenter": func(value: Variant) -> void: view.SceneCenter = value,
		"getUiCenter": func() -> Variant: return view.UiCenter,
		"setUiCenter": func(value: Variant) -> void: view.UiCenter = value,
	}

# HUD 桥用的窄 host,提供界面动作与节点状态读写
static func Hud(view) -> Dictionary:
	return {
		# 装配期接线要的跨模块动作,按钮与摇杆和人员面板都由 HUD 桥自己接
		"fnStickDirection": func(direction: Vector2) -> void: view.InputView.OnStickDirection(direction),
		# 环境与调试和寻路及传送等跨模块动作
		"fnDigGround": Callable(view, "DigGround"),
		"fnRevealAllFog": Callable(view, "DebugRevealAllFog"),
		"fnToggleFreeCamera": Callable(view, "DebugToggleFreeCamera"),
		"fnFreeCameraCenter": Callable(view, "DebugCenterCamera"),
		"fnBigMapPathTo": Callable(view, "BigMapPathTo"),
		"fnFishReport": Callable(view, "DebugFishReport"),
		"fnAddChild": func(node: Node) -> void: view.add_child(node),
		"fnEffectiveMoveMode": func() -> Variant: return view.InputView.EffectiveMoveMode(),
		"fnHeroGround": Callable(view, "HeroGroundPoint"),
		# 取消寻路与传送和迷雾与英雄及交互读写
		"fnCancelPathJob": func() -> void: view.InputView.CancelPathJob(),
		"fnTeleportHero": func(cell: Vector2i) -> void: view.InputView.TeleportHero(cell),
		"get__fog_layer": func() -> Variant: return view.FogLayer,
		"set__fog_layer": func(value: Variant) -> void: view.FogLayer = value,
		"get__hero_cell": func() -> Variant: return view.HeroView.HeroCell,
		"set__hero_cell": func(value: Variant) -> void: view.HeroView.HeroCell = value,
		"get__hero_name": func() -> Variant: return view.HeroView.HeroName,
		"set__hero_name": func(value: Variant) -> void: view.HeroView.HeroName = value,
		# 交互与装载和地图尺寸及物件存储读写
		"get__interaction": func() -> Variant: return view.loader.interaction,
		"set__interaction": func(value: Variant) -> void: view.loader.interaction = value,
		"get__loaded": func() -> Variant: return view.loaded,
		"set__loaded": func(value: Variant) -> void: view.loaded = value,
		"get__map_h": func() -> Variant: return view.loader.MapH,
		"set__map_h": func(value: Variant) -> void: view.loader.MapH = value,
		"get__map_w": func() -> Variant: return view.loader.MapW,
		"set__map_w": func(value: Variant) -> void: view.loader.MapW = value,
		# 物件存储与物件流和物件表及地图读写
		"get__object_store": func() -> Variant: return view.loader.ObjectStore,
		"set__object_store": func(value: Variant) -> void: view.loader.ObjectStore = value,
		"get__object_stream": func() -> Variant: return view.loader.ObjectStream,
		"set__object_stream": func(value: Variant) -> void: view.loader.ObjectStream = value,
		"get__objects_by_cell": func() -> Variant: return view.loader.ObjectsByCell,
		"set__objects_by_cell": func(value: Variant) -> void: view.loader.ObjectsByCell = value,
		"getMap": func() -> Variant: return view.loader.Map,
		"setMap": func(value: Variant) -> void: view.loader.Map = value,
		# 界面中心与时钟和英雄令牌及 NPC 单位读写
		"getUiCenter": func() -> Variant: return view.UiCenter,
		"setUiCenter": func(value: Variant) -> void: view.UiCenter = value,
		"get__clock": func() -> Variant: return view.loader.clock,
		"set__clock": func(value: Variant) -> void: view.loader.clock = value,
		"get__hero_token": func() -> Variant: return view.HeroView.HeroToken,
		"set__hero_token": func(value: Variant) -> void: view.HeroView.HeroToken = value,
		"get__npc_units": func() -> Variant: return view.npc.NpcUnits,
		"set__npc_units": func(value: Variant) -> void: view.npc.NpcUnits = value,
	}

# 装载器用的窄 host,提供模块引用与大量节点和状态读写
static func Loader(view) -> Dictionary:
	return {
		# 装载器需要的界面与输入和英雄队伍及怪物战斗引用
		"refs": {
			"hud": func() -> Variant: return view.HudView,
			"input": func() -> Variant: return view.InputView,
			"hero": func() -> Variant: return view.HeroView,
			"team": func() -> Variant: return view.team,
			"npc": func() -> Variant: return view.npc,
			"monster": func() -> Variant: return view.monster,
			# 战斗与环境及物件和快照引用以及标题和返回动作
			"battle": func() -> Variant: return view.battle,
			"env": func() -> Variant: return view.env,
			"objects": func() -> Variant: return view.objects,
			"snapshot": func() -> Variant: return view.snapshot,
		},
		"fnTitleText": Callable(view, "TitleText"),
		"fnSetWorldFrozen": Callable(view, "SetWorldFrozen"),
		"fnBack": Callable(view, "OnBack"),
		# 时钟变化与最近空位和位置及贴图和时间动作
		"fnClockDayChanged": Callable(view, "OnClockDayChanged"),
		"fnClockMinuteChanged": Callable(view, "OnClockMinuteChanged"),
		"fnNearestOpenCell": Callable(view, "NearestOpenCell"),
		"fnHeroPos": Callable(view, "HeroPos"),
		"fnFitTexture": Callable(view, "FitTexture"),
		"fnGameHours": Callable(view, "GameHours"),
		"fnHeroCellNow": Callable(view, "HeroCellNow"),
		"fnRangeActiveNow": Callable(view, "RangeActiveNow"),
		"fnInteractionCellWalkable": Callable(view, "InteractionCellWalkable"),
		# 交互矩形与交互格计算和房间模式及范围缩放动作
		"fnInteractArtRect": Callable(view, "InteractArtRect"),
		"fnInteractCellCenter": Callable(view, "InteractCellCenter"),
		"fnInteractCellAt": Callable(view, "InteractCellAt"),
		# 进屋的 NPC 不参与点击和按键交互, 交互服务用它拦人（装载器早于 NPC 模块创建, 取引用要延迟到调用时）
		"fnNpcObjHidden": func(obj: Dictionary) -> bool: return view.npc.IsNpcObjHidden(obj),
		"fnApplyRoomMode": Callable(view, "ApplyRoomMode"),
		"fnSyncRangeScale": Callable(view, "SyncRangeScale"),
		# 层装配要的 UI 节点,天气件与迷雾小地图件一次装配只读不写并直接持有活引用
		"fnWeatherNodes": func() -> Array: return [view.WeatherRain, view.WeatherSnow,
			view.WeatherFog, view.WeatherCloud, view.WeatherFlash],
		"fnMinimapNodes": func() -> Array: return [view.HudView.Minimap, view.HudView.MiniTexture,
			view.HudView.MiniHero, view.HudView.BigMapImage, view.HudView.BigMapHero, view.HudView.BigMapTitle,
			view.HudView.BigMapAspect, view.HudView.BigMapMarkers, view.HudView.MiniMarkers],
		# 战斗中心与镜头缩放和迷雾层及英雄格与控制器读写
		"getBattleCenter": func() -> Variant: return view.BattleCenter,
		"get__camera_zoom": func() -> Variant: return view.InputView.CameraZoom,
		"set__camera_zoom": func(value: Variant) -> void: view.InputView.CameraZoom = value,
		"get__fog_layer": func() -> Variant: return view.FogLayer,
		"set__fog_layer": func(value: Variant) -> void: view.FogLayer = value,
		"get__hero_cell": func() -> Variant: return view.HeroView.HeroCell,
		"set__hero_cell": func(value: Variant) -> void: view.HeroView.HeroCell = value,
		"get__hero_controller": func() -> Variant: return view.HeroView.HeroController,
		"set__hero_controller": func(value: Variant) -> void: view.HeroView.HeroController = value,
		# 英雄眩晕与装载和移动状态读写
		"get__hero_stun_tint": func() -> Variant: return view.HeroView.HeroStunTint,
		"set__hero_stun_tint": func(value: Variant) -> void: view.HeroView.HeroStunTint = value,
		"get__hero_stun_until_minute": func() -> Variant: return view.HeroView.HeroStunUntilMinute,
		"set__hero_stun_until_minute": func(value: Variant) -> void: view.HeroView.HeroStunUntilMinute = value,
		"get__loaded": func() -> Variant: return view.loaded,
		"set__loaded": func(value: Variant) -> void: view.loaded = value,
		"get__moving": func() -> Variant: return view.HeroView.moving,
		"set__moving": func(value: Variant) -> void: view.HeroView.moving = value,
		# 返回按钮与大地图关闭按钮和迷雾与地面节点读写
		"getBackButton": func() -> Variant: return view.HudView.BackButton,
		"setBackButton": func(value: Variant) -> void: view.HudView.BackButton = value,
		"getBigMapClose": func() -> Variant: return view.HudView.BigMapClose,
		"setBigMapClose": func(value: Variant) -> void: view.HudView.BigMapClose = value,
		"getFog": func() -> Variant: return view.fog,
		"setFog": func(value: Variant) -> void: view.fog = value,
		"getGround": func() -> Variant: return view.ground,
		"setGround": func(value: Variant) -> void: view.ground = value,
		# 地图按钮与地图裁剪和地图根及物件层读写
		"getMapButton": func() -> Variant: return view.HudView.MapButton,
		"setMapButton": func(value: Variant) -> void: view.HudView.MapButton = value,
		"getMapClip": func() -> Variant: return view.MapClip,
		"setMapClip": func(value: Variant) -> void: view.MapClip = value,
		"getMapRoot": func() -> Variant: return view.MapRoot,
		"setMapRoot": func(value: Variant) -> void: view.MapRoot = value,
		"getObjectsLayer": func() -> Variant: return view.ObjectsLayer,
		"setObjectsLayer": func(value: Variant) -> void: view.ObjectsLayer = value,
		# 其他中心与范围边界和范围覆盖层及房间模式读写
		"getOtherCenter": func() -> Variant: return view.OtherCenter,
		"setOtherCenter": func(value: Variant) -> void: view.OtherCenter = value,
		"getRangeEdge": func() -> Variant: return view.RangeEdge,
		"setRangeEdge": func(value: Variant) -> void: view.RangeEdge = value,
		"getRangeOverlay": func() -> Variant: return view.RangeOverlay,
		"setRangeOverlay": func(value: Variant) -> void: view.RangeOverlay = value,
		"getRoomMode": func() -> Variant: return view.RoomMode,
		"setRoomMode": func(value: Variant) -> void: view.RoomMode = value,
		# 标题文本与天气层和雨雪及台风节点读写
		"getTitleLabel": func() -> Variant: return view.HudView.TitleLabel,
		"setTitleLabel": func(value: Variant) -> void: view.HudView.TitleLabel = value,
		"getWeatherLayer": func() -> Variant: return view.WeatherLayer,
		"setWeatherLayer": func(value: Variant) -> void: view.WeatherLayer = value,
		"getWeatherRain": func() -> Variant: return view.WeatherRain,
		"setWeatherRain": func(value: Variant) -> void: view.WeatherRain = value,
		"getWeatherTyphoon": func() -> Variant: return view.WeatherTyphoon,
		"setWeatherTyphoon": func(value: Variant) -> void: view.WeatherTyphoon = value,
		# 大地图与底栏和聊天弹窗及调试面板读写
		"getBigMap": func() -> Variant: return view.HudView.BigMap,
		"setBigMap": func(value: Variant) -> void: view.HudView.BigMap = value,
		"getBottomBar": func() -> Variant: return view.HudView.BottomBar,
		"setBottomBar": func(value: Variant) -> void: view.HudView.BottomBar = value,
		"getChatPopup": func() -> Variant: return view.HudView.ChatPopup,
		"setChatPopup": func(value: Variant) -> void: view.HudView.ChatPopup = value,
		"getDebugPanel": func() -> Variant: return view.HudView.DebugPanel,
		"setDebugPanel": func(value: Variant) -> void: view.HudView.DebugPanel = value,
		# 小地图与设置按钮和输入到达时间及范围状态读写
		"getMinimap": func() -> Variant: return view.HudView.Minimap,
		"setMinimap": func(value: Variant) -> void: view.HudView.Minimap = value,
		"getSettingsButton": func() -> Variant: return view.HudView.SettingsButton,
		"setSettingsButton": func(value: Variant) -> void: view.HudView.SettingsButton = value,
		"get__arrival_cell": func() -> Variant: return view.InputView.ArrivalCell,
		"set__arrival_cell": func(value: Variant) -> void: view.InputView.ArrivalCell = value,
		"get__arrival_msec": func() -> Variant: return view.InputView.ArrivalMsec,
		"set__arrival_msec": func(value: Variant) -> void: view.InputView.ArrivalMsec = value,
		# 移动范围格与范围图像和范围贴图及英雄令牌读写
		"get__range_active": func() -> Variant: return view.InputView.RangeActive,
		"set__range_active": func(value: Variant) -> void: view.InputView.RangeActive = value,
		"get__range_cells": func() -> Variant: return view.InputView.RangeCells,
		"set__range_cells": func(value: Variant) -> void: view.InputView.RangeCells = value,
		"get__range_image": func() -> Variant: return view.InputView.RangeImage,
		"set__range_image": func(value: Variant) -> void: view.InputView.RangeImage = value,
		"get__range_texture": func() -> Variant: return view.InputView.RangeTexture,
		"set__range_texture": func(value: Variant) -> void: view.InputView.RangeTexture = value,
		# 英雄令牌与朝向和队员格读写
		"get__hero_token": func() -> Variant: return view.HeroView.HeroToken,
		"set__hero_token": func(value: Variant) -> void: view.HeroView.HeroToken = value,
		"get__hero_facing": func() -> Variant: return view.HeroView.HeroFacing,
		"set__hero_facing": func(value: Variant) -> void: view.HeroView.HeroFacing = value,
		"get__member_cells": func() -> Variant: return view.team.MemberCells,
		"set__member_cells": func(value: Variant) -> void: view.team.MemberCells = value,
	}
