extends Node

## 世界场景自测：64x64 地图加载、物件/英雄生成、A* 走位。

const SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _path := "user://saves/world_slot.json"
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Kernel.Saves.SlotId = "worldSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	Check(await Kernel.Boot(), "Kernel.boot")
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	Check(_packed != null, "世界场景可加载")
	if _packed == null:
		Finish()
		return
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	var _view := _packed.instantiate()
	_host.add_child(_view)
	var _loadDeadline := Time.get_ticks_msec() + 60000
	while not bool(_view.get("loaded")) and Time.get_ticks_msec() < _loadDeadline:
		await get_tree().process_frame
	Check(bool(_view.get("loaded")), "世界加载完成")
	var _map: Dictionary = _view.get("loader").get("Map")
	var _mapW := int(_map.get("width", 0))
	var _mapH := int(_map.get("height", 0))
	Check(_mapW > 0 and _mapH > 0 and (_map.get("tiles", []) as Array).size() == _mapH and ((_map.get("tiles", []) as Array)[0] as Array).size() == _mapW, "地图 %d×%d" % [_mapW, _mapH])
	var _ground: ColorRect = _view.get("ground")
	Check(_ground != null, "地面节点存在")
	var _groundMaterial: ShaderMaterial = _ground.material as ShaderMaterial if _ground != null else null
	Check(_groundMaterial != null, "地面着色器已挂上")
	if _groundMaterial != null:
		Check(_groundMaterial.get_shader_parameter("map_size") == Vector2(_mapW, _mapH), "着色器地图尺寸一致")
	var _hud: CanvasLayer = _view.get_node_or_null("UIViewCenter") as CanvasLayer
	Check(_hud != null and _hud.layer > 0, "UI 独立 CanvasLayer（layer=%d）" % (_hud.layer if _hud != null else -1))
	var _minimapPanel: Node = _view.get_node_or_null("UIViewCenter/WorldHud/MiniPanel")
	Check(_minimapPanel != null and _minimapPanel.get_parent() != null
		and _minimapPanel.get_parent().get_parent() == _hud, "小地图挂 UI 中心的 WorldHud 下")
	var _miniControl: Control = _minimapPanel as Control
	Check(_miniControl != null and _miniControl.mouse_filter == Control.MOUSE_FILTER_IGNORE, "小地图面板鼠标穿透")
	var _backButton: Button = _view.find_child("BackButton", true, false)
	Check(_backButton != null and _backButton.mouse_filter != Control.MOUSE_FILTER_IGNORE, "返回按钮仍可点击")
	var _miniTexture: TextureRect = _view.get("HudView").get("MiniTexture")
	Check(_miniTexture != null and _miniTexture.material is ShaderMaterial, "小地图迷雾材质已挂上")
	var _objectsByCell: Dictionary = _view.get("loader").get("ObjectsByCell")
	Check(_objectsByCell.size() == (_map.get("objects", []) as Array).size(), "物件标记齐全（%d）" % _objectsByCell.size())
	var _wetBuildings := 0
	for _rawObj in _map.get("objects", []):
		if not (_rawObj is Dictionary):
			continue
		var _wetObj: Dictionary = _rawObj
		var _wetType := str(_wetObj.get("type", ""))
		var _wetVariant := str(_wetObj.get("variant", ""))
		var _checkBuilding := _wetType == "town" or _wetType == "mine" or _wetType == "resource" or _wetType == "chest" \
			or (_wetType == "prop" and ["cottage", "inn", "pavilion", "temple", "tower", "watchtower"].has(_wetVariant))
		if not _checkBuilding:
			continue
		var _wetCell := Vector2i(int(_wetObj.get("x", -1)), int(_wetObj.get("y", -1)))
		var _touchesWater := false
		for _dy in range(-2, 3):
			for _dx in range(-2, 3):
				var _nearCell := _wetCell + Vector2i(_dx, _dy)
				if _nearCell.x < 0 or _nearCell.y < 0 or _nearCell.x >= _mapW or _nearCell.y >= _mapH:
					continue
				if int((_map["tiles"][_nearCell.y] as Array)[_nearCell.x]) == 3:
					_touchesWater = true
					break
			if _touchesWater:
				break
		if _touchesWater:
			_wetBuildings += 1
	Check(_wetBuildings == 0, "建筑/矿/资源/宝箱都不贴水（%d）" % _wetBuildings)
	# 矿洞按数据核对：手画障碍格必须封死；手画通道格（含锚点）必须可走。
	var _mineGrid: AStarGrid2D = _view.get("loader").get("grid")
	var _mineShapes: Dictionary = _view.get("loader").get("interactShapes")
	var _mineShape: Dictionary = (_mineShapes.get("shapes", {}) as Dictionary).get("mine", {})
	var _blockedOffsets: Array = SHAPES.BlockedOf(_mineShape)
	var _passageOffsets: Array = SHAPES.PassageOf(_mineShape)
	var _mineTotal := 0
	var _badBlocked := 0
	var _badPassage := 0
	for _rawObj in _map.get("objects", []):
		if not (_rawObj is Dictionary):
			continue
		var _mineObj: Dictionary = _rawObj
		if str(_mineObj.get("type", "")) != "mine":
			continue
		_mineTotal += 1
		var _mineCell := Vector2i(int(_mineObj.get("x", -1)), int(_mineObj.get("y", -1)))
		for _rawOff in _blockedOffsets:
			var _blockedCell: Vector2i = _mineCell + (_rawOff as Vector2i)
			if _mineGrid.is_in_boundsv(_blockedCell) and not _mineGrid.is_point_solid(_blockedCell):
				_badBlocked += 1
		for _rawOff in _passageOffsets:
			var _passageCell: Vector2i = _mineCell + (_rawOff as Vector2i)
			if _mineGrid.is_in_boundsv(_passageCell) and _mineGrid.is_point_solid(_passageCell):
				_badPassage += 1
	Check(_mineTotal > 0, "找到矿洞（%d）" % _mineTotal)
	Check(_badBlocked == 0, "矿洞障碍格全部封死（错 %d）" % _badBlocked)
	Check(_badPassage == 0, "矿洞通道格全部可走（错 %d）" % _badPassage)
	var _objectsLayer: Node2D = _view.get("ObjectsLayer")
	var _tokenCells: Dictionary = _view.get("loader").get("ObjectStream").CellTokens()
	var _activeTokens := 0
	for _rawCell in _tokenCells.keys():
		_activeTokens += (_tokenCells[_rawCell] as Array).size()
	var _specCount := (_view.get("loader").get("ObjectStream").Specs() as Dictionary).size()
	# 2026-11-11 分组后 Objects 直挂的是类型组容器：token 面用拍平枚举对账（active + 英雄）。
	var _flatTokens: Array = (_view.get("loader").get("ObjectStream") as Object).call("OrderChildren")
	Check(_objectsLayer != null and _flatTokens.size() >= _activeTokens + 1 and _activeTokens > 0, "视野内物件按需生成（%d / 全图 %d 格）" % [_activeTokens, _specCount])
	var _heroToken: Variant = _view.get("HeroView").get("HeroToken")
	Check(_heroToken != null and is_instance_valid(_heroToken) and _heroToken.get_parent() != null, "英雄棋子已生成")
	var _grid: AStarGrid2D = _view.get("loader").get("grid")
	Check(_grid != null, "寻路网格已建立")
	var _gateCell := Vector2i(-1, -1)
	var _towerCell := Vector2i(-1, -1)
	for _rawObj in _map.get("objects", []):
		if not (_rawObj is Dictionary):
			continue
		var _checkObj: Dictionary = _rawObj
		var _variant := str(_checkObj.get("variant", ""))
		var _objCell := Vector2i(int(_checkObj.get("x", -1)), int(_checkObj.get("y", -1)))
		if _variant == "paifang" and _gateCell.x < 0:
			_gateCell = _objCell
		elif _variant == "watchtower" and _towerCell.x < 0:
			_towerCell = _objCell
	if _gateCell.x >= 0:
		Check(not _grid.is_point_solid(_gateCell), "牌坊中央通道可走 %s" % str(_gateCell))
	if _towerCell.x >= 0:
		# 塔基按立绘贴地带采（原来是手写 (-1,0)/(0,-1) 两格，放大后与画面对不上）：
		# 门缝这一侧要留着能走——锚点格与夹角门缝格都可走，同时画面里真站得住的
		# 塔基至少封住一格（查锚点八邻里有实心格）。
		var _baseSealed := false
		for _rawDir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
				Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var _dir: Vector2i = _rawDir
			if _grid.is_point_solid(_towerCell + _dir):
				_baseSealed = true
				break
		Check(not _grid.is_point_solid(_towerCell) \
			and not _grid.is_point_solid(_towerCell + Vector2i(-1, -1)) \
			and _baseSealed, "瞭望塔门缝可走且塔基按画面封死")
	var _gateTower := Vector2i(-1, -1)
	for _rawObj in _map.get("objects", []):
		if not (_rawObj is Dictionary):
			continue
		var _probeObj: Dictionary = _rawObj
		if str(_probeObj.get("variant", "")) != "watchtower":
			continue
		var _probeCell := Vector2i(int(_probeObj.get("x", -1)), int(_probeObj.get("y", -1)))
		var _probeBack := _probeCell + Vector2i(-1, -1)
		if _probeBack.x < 0 or _probeBack.y < 0 or _probeBack.x >= _mapW or _probeBack.y >= _mapH:
			continue
		# 门缝两端不能被别的物件/水占住；两侧塔基本来就该被门自己封死。
		if _grid.is_point_solid(_probeCell) or _grid.is_point_solid(_probeBack):
			continue
		_gateTower = _probeCell
		break
	Check(_gateTower.x >= 0, "找到门缝两端都能站的瞭望塔")
	if _gateTower.x >= 0:
		var _gateBack := _gateTower + Vector2i(-1, -1)
		var _gatePath: Array = _view.call("FindPath", _gateBack, _gateTower)
		Check(_gatePath.size() == 2, "门缝一步穿过（%d 步）" % (_gatePath.size() - 1))
		var _gateRange: Dictionary = _view.get("InputView").call("ComputeMoveRange", _gateBack)
		Check(_gateRange.has(_gateTower), "门缝在移动范围里 %s" % str(_gateTower))
	var _rockTerrainCell := Vector2i(-1, -1)
	var _rockBlocked: Dictionary = {}
	for _anchor in (_view.get("loader").get("gridFootprints") as Dictionary).keys():
		var _base := Vector2i(_anchor)
		_rockBlocked[_base] = true
		for _rawOff in (_view.get("loader").get("gridFootprints") as Dictionary)[_anchor]:
			_rockBlocked[_base + Vector2i(_rawOff)] = true
	# 山石/建筑压着的岩地本来就该封；这里要验的是“岩地本身不封”，所以跳过有物件的格。
	for _y in range(_mapH):
		for _x in range(_mapW):
			if int((_map["tiles"][_y] as Array)[_x]) != 4:
				continue
			var _rockCell := Vector2i(_x, _y)
			if _objectsByCell.has(_rockCell) or _rockBlocked.has(_rockCell):
				continue
			_rockTerrainCell = _rockCell
			break
		if _rockTerrainCell.x >= 0:
			break
	if _rockTerrainCell.x >= 0:
		Check(not _grid.is_point_solid(_rockTerrainCell), "岩地地表可走，山石由物件挡（%s）" % str(_rockTerrainCell))
	# 水面分档：陆地里 ≤N 格的小水洼算浅水要能走，成片的水（海/湖）仍然挡。
	# 被山/石/建筑立绘压住的格子本来就该封，这里跳过它们只看水本身。
	var _waterObjectCells: Dictionary = {}
	for _anchorCell in (_view.get("loader").get("gridFootprints") as Dictionary).keys():
		var _footprintBase := Vector2i(_anchorCell)
		_waterObjectCells[_footprintBase] = true
		for _rawFootOff in (_view.get("loader").get("gridFootprints") as Dictionary)[_anchorCell]:
			_waterObjectCells[_footprintBase + Vector2i(_rawFootOff)] = true
	var _shallowMax: int = int((_view.get_script() as Script).get_script_constant_map().get("SHALLOW_WATER_MAX_CELLS", 4))
	var _waterSeen: Dictionary = {}
	var _waterBad := 0
	var _shallowCells := 0
	var _deepCells := 0
	for _y in range(_mapH):
		for _x in range(_mapW):
			if int((_map["tiles"][_y] as Array)[_x]) != 3:
				continue
			var _waterStart := Vector2i(_x, _y)
			if _waterSeen.has(_waterStart):
				continue
			var _waterGroup: Array = [_waterStart]
			_waterSeen[_waterStart] = true
			var _waterHead := 0
			while _waterHead < _waterGroup.size():
				var _waterCell: Vector2i = _waterGroup[_waterHead]
				_waterHead += 1
				for _waterDir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var _waterNext: Vector2i = _waterCell + _waterDir
					if _waterNext.x < 0 or _waterNext.y < 0 or _waterNext.x >= _mapW or _waterNext.y >= _mapH:
						continue
					if _waterSeen.has(_waterNext) or int((_map["tiles"][_waterNext.y] as Array)[_waterNext.x]) != 3:
						continue
					_waterSeen[_waterNext] = true
					_waterGroup.append(_waterNext)
			var _isShallow := _waterGroup.size() <= _shallowMax
			for _rawWater in _waterGroup:
				var _waterCell2: Vector2i = _rawWater
				if _waterObjectCells.has(_waterCell2):
					continue
				if _isShallow:
					_shallowCells += 1
					if _grid.is_point_solid(_waterCell2):
						_waterBad += 1
				else:
					_deepCells += 1
					if not _grid.is_point_solid(_waterCell2):
						_waterBad += 1
	Check(_waterBad == 0, "小水洼能走、成片水域挡路（浅%d/深%d，错%d）" % [_shallowCells, _deepCells, _waterBad])
	var _start: Vector2i = _view.get("HeroView").get("HeroCell")
	var _explored: Dictionary = _view.get("FogLayer").get("explored")
	var _exploredBefore: int = _explored.size()
	Check(_exploredBefore > 9, "己方城镇视野已揭开（%d 格）" % _exploredBefore)
	var _blueTown: Dictionary = {}
	var _neutralTown: Dictionary = {}
	for _rawTown in _map.get("objects", []):
		if not (_rawTown is Dictionary) or str((_rawTown as Dictionary).get("type", "")) != "town":
			continue
		var _town: Dictionary = _rawTown
		var _owner := str(_town.get("owner", ""))
		if _owner == "blue" and _blueTown.is_empty():
			_blueTown = _town
		elif _owner.is_empty() and _neutralTown.is_empty():
			_neutralTown = _town
	Check(not _blueTown.is_empty(), "找到己方城镇")
	if not _blueTown.is_empty():
		var _townCell := Vector2i(int(_blueTown["x"]), int(_blueTown["y"]))
		var _beyond := false
		for _dy in range(-12, 13):
			for _dx in range(-12, 13):
				var _cell := _townCell + Vector2i(_dx, _dy)
				if maxi(absi(_cell.x - _start.x), absi(_cell.y - _start.y)) <= 3:
					continue
				if _explored.has(_cell):
					_beyond = true
		Check(_beyond, "己方城镇视野超出角色 3 格视野")
	if not _neutralTown.is_empty():
		var _neutralCell := Vector2i(int(_neutralTown["x"]), int(_neutralTown["y"]))
		var _farEnough := maxi(absi(_neutralCell.x - _start.x), absi(_neutralCell.y - _start.y)) > 20
		if not _blueTown.is_empty():
			_farEnough = _farEnough and maxi(absi(_neutralCell.x - int(_blueTown["x"])), absi(_neutralCell.y - int(_blueTown["y"]))) > 20
		if _farEnough:
			Check(not _explored.has(_neutralCell + Vector2i(0, 2)), "中立城镇不提供视野")
	var _fogNode: ColorRect = _view.get("fog")
	Check(_fogNode != null and _fogNode.material is ShaderMaterial, "迷雾层已挂上")
	var _rangeNode: ColorRect = _view.get("RangeOverlay")
	Check(_rangeNode != null and _rangeNode.material is ShaderMaterial and not _rangeNode.visible, "范围层就位且默认隐藏")
	var _keyEvent := InputEventKey.new()
	_keyEvent.physical_keycode = KEY_A
	_keyEvent.pressed = true
	Input.parse_input_event(_keyEvent)
	await get_tree().process_frame
	Check(bool(_view.get("InputView").get("RangeActive")), "按 A 进入移动状态")
	var _rangeCells: Dictionary = _view.get("InputView").get("RangeCells")
	Check(not _rangeCells.is_empty() and _rangeCells.size() <= 440, "范围格数 %d（10 格内）" % _rangeCells.size())
	Check(not _rangeCells.has(_start + Vector2i(11, 0)), "10 格外的格子不显示")
	var _maxDist := 0
	for _rawCell in _rangeCells.keys():
		var _rc: Vector2i = _rawCell
		_maxDist = maxi(_maxDist, maxi(absi(_rc.x - _start.x), absi(_rc.y - _start.y)))
	Check(_maxDist <= 10, "范围最大 %d 格（半径 10 内，未超标）" % _maxDist)
	var _rangeImage: Image = _view.get("InputView").get("RangeImage")
	var _marked := 0
	var _redMarked := 0
	var _redBad := 0
	for _y in range(_mapH):
		for _x in range(_mapW):
			var _col := _rangeImage.get_pixel(_x, _y)
			if _col.r > 0.5:
				_marked += 1
			elif _col.g > 0.5:
				_redMarked += 1
				var _rc := Vector2i(_x, _y)
				if not _grid.is_point_solid(_rc):
					_redBad += 1
				if maxi(absi(_rc.x - _start.x), absi(_rc.y - _start.y)) > 10:
					_redBad += 1
	var _expectedRed: Dictionary = {}
	for _rawCell in _rangeCells.keys():
		var _rc2: Vector2i = _rawCell
		for _rawDir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var _edge: Vector2i = _rc2 + _rawDir
			if _edge.x < 0 or _edge.y < 0 or _edge.x >= _mapW or _edge.y >= _mapH:
				continue
			if _rangeCells.has(_edge) or maxi(absi(_edge.x - _start.x), absi(_edge.y - _start.y)) > 10:
				continue
			if _grid.is_point_solid(_edge):
				_expectedRed[_edge] = true
	Check(_redMarked == _expectedRed.size(), "边界不可走格全部红边（%d/%d）" % [_redMarked, _expectedRed.size()])
	Check(_redBad == 0, "红边只落在 10 格内的不可走格（错 %d）" % _redBad)
	var _rockMask: Dictionary = _view.get("FogLayer").get("rockMaskCells")
	var _specs: Dictionary = _view.get("loader").get("ObjectStream").Specs()
	var _footprints: Dictionary = _view.get("loader").get("gridFootprints")
	var _blockedCells: Dictionary = {}
	for _anchor in _footprints.keys():
		var _base := Vector2i(_anchor)
		_blockedCells[_base] = true
		for _rawOff in _footprints[_anchor]:
			_blockedCells[_base + Vector2i(_rawOff)] = true
	var _rockMasked := 0
	var _hiddenWall := 0
	for _rawRock in _map.get("objects", []):
		if not (_rawRock is Dictionary):
			continue
		var _rock: Dictionary = _rawRock
		if str(_rock.get("type", "")) != "prop":
			continue
		var _variant := str(_rock.get("variant", ""))
		if not ["rockery", "rockFormation", "rocksA", "bushRock"].has(_variant):
			continue
		var _rockCell := Vector2i(int(_rock["x"]), int(_rock["y"]))
		for _rawOff in _view.get("loader").call("RockFootprint", _variant):
			var _off: Vector2i = _rawOff
			var _c := _rockCell + _off
			if _c == _start or _c.x < 0 or _c.y < 0 or _c.x >= _mapW or _c.y >= _mapH:
				continue
			if _rockMask.has(_c):
				_rockMasked += 1
			var _terrain := int((_map["tiles"][_c.y] as Array)[_c.x])
			if _terrain == 3 or _terrain == 4 or _specs.has(_c) or _blockedCells.has(_c):
				continue
			if _grid.is_point_solid(_c):
				_hiddenWall += 1
	Check(_rockMasked > 0, "石头轮廓进入显示遮罩（%d）" % _rockMasked)
	var _expectedMarked := 0
	for _rawCell in _rangeCells.keys():
		if not _rockMask.has(_rawCell):
			_expectedMarked += 1
	Check(_marked == _expectedMarked, "绿格只画可达且不在石头轮廓内的格（%d/%d）" % [_marked, _expectedMarked])
	Check(_hiddenWall == 0, "石头轮廓不产生隐形墙（%d）" % _hiddenWall)
	Check(_rangeNode.visible, "范围层已显示")
	var _before: Vector2i = _view.get("HeroView").get("HeroCell")
	_view.call("TryPlayerMove", _start + Vector2i(30, 30))
	await get_tree().process_frame
	Check(_view.get("HeroView").get("HeroCell") == _before, "范围外点击不走")
	var _gatedCell: Vector2i = _rangeCells.keys()[0]
	_view.call("TryPlayerMove", _gatedCell)
	var _gateDeadline := Time.get_ticks_msec() + 6000
	while bool(_view.get("HeroView").get("moving")) and Time.get_ticks_msec() < _gateDeadline:
		await get_tree().create_timer(0.05).timeout
	Check(_view.get("HeroView").get("HeroCell") == _gatedCell, "按 A 后点绿格走到 %s" % str(_gatedCell))
	Check(not bool(_view.get("InputView").get("RangeActive")) and not _rangeNode.visible, "走一次后范围收起")
	# 不按 A 时不再有 10 格限制：点 11 格开外也得出发并走到。
	var _far := FindFarWalkable(_grid, _gatedCell, _view)
	if _far.x >= 0:
		Check(maxi(absi(_far.x - _gatedCell.x), absi(_far.y - _gatedCell.y)) > 10,
			"远点在 10 格外 %s" % str(_far))
		_view.call("TryPlayerMove", _far)
		# 点击寻路改成窗口 A* 分帧算，算完才起步：等它真的开始走，不再假设一帧就出发。
		var _startDeadline := Time.get_ticks_msec() + 5000
		while not bool(_view.get("HeroView").get("moving")) and Time.get_ticks_msec() < _startDeadline:
			await get_tree().process_frame
		Check(bool(_view.get("HeroView").get("moving")), "不按 A 点 10 格外也出发")
		var _farDeadline := Time.get_ticks_msec() + 60000
		while bool(_view.get("HeroView").get("moving")) and Time.get_ticks_msec() < _farDeadline:
			await get_tree().create_timer(0.05).timeout
		Check(_view.get("HeroView").get("HeroCell") == _far, "不限格数走到 %s" % str(_far))
	else:
		Check(false, "找不到 10 格外的可走点")
	_start = _view.get("HeroView").get("HeroCell")
	var _target := FindTarget(_grid, _start, _explored)
	var _canExpandFog := _target.x >= 0
	if not _canExpandFog:
		_target = FindWalkable(_grid, _start)
	Check(_target.x >= 0, "找到可走目标 %s" % str(_target))
	if _target.x >= 0:
		_view.call("MoveHeroTo", _target)
		var _deadline := Time.get_ticks_msec() + 30000
		while bool(_view.get("HeroView").get("moving")) and Time.get_ticks_msec() < _deadline:
			await get_tree().create_timer(0.05).timeout
		Check(not bool(_view.get("HeroView").get("moving")), "走位结束")
		Check(_view.get("HeroView").get("HeroCell") == _target, "英雄到达目标 %s（astar=%d mine=%d end=%s）" % [
			str(_target), _grid.get_id_path(_start, _target).size(),
			(_view.call("FindPath", _start, _target) as Array).size(), str(_view.get("HeroView").get("HeroCell"))])
		if _canExpandFog:
			Check(_explored.size() > _exploredBefore, "走过之后迷雾扩大（%d → %d）" % [_exploredBefore, _explored.size()])
	var _stream = _view.get("loader").get("ObjectStream")
	while bool(_stream.call("IsStreaming")):
		await get_tree().process_frame
	var _mapRootNode: Node2D = _view.get("MapRoot")
	var _mapClip: Control = _view.get("MapClip")
	var _expectedRect := WORLD_LOGIC.VisibleCellRect(
		_mapRootNode.position, _mapClip.size, int(_view.get("loader").get("MapW")), int(_view.get("loader").get("MapH")),
		_view.get("TILE"), float(_view.get("CAMERA_ZOOM")), 8)
	Check(_stream.call("StreamRect") == _expectedRect,
		"物件流式跟随实际可视矩形（%s）" % str(_expectedRect))
	Check((_stream.call("StreamCells") as Dictionary).size() == _expectedRect.size.x * _expectedRect.size.y,
		"铺开格数 = 可视矩形（%d 格）" % (_expectedRect.size.x * _expectedRect.size.y))
	Finish()


func FindTarget(grid: AStarGrid2D, start: Vector2i, explored: Dictionary) -> Vector2i:
	var _region := grid.region.size
	for _radius in range(3, 12):
		for _dx in range(-_radius, _radius + 1):
			for _dy in range(-_radius, _radius + 1):
				var _cell := start + Vector2i(_dx, _dy)
				if _cell.x < 0 or _cell.y < 0 or _cell.x >= _region.x or _cell.y >= _region.y:
					continue
				if _cell == start or grid.is_point_solid(_cell) or explored.has(_cell):
					continue
				if grid.get_id_path(start, _cell).size() >= 2:
					return _cell
	return Vector2i(-1, -1)


func FindWalkable(grid: AStarGrid2D, start: Vector2i) -> Vector2i:
	var _region := grid.region.size
	for _radius in range(3, 12):
		for _dx in range(-_radius, _radius + 1):
			for _dy in range(-_radius, _radius + 1):
				var _cell := start + Vector2i(_dx, _dy)
				if _cell.x < 0 or _cell.y < 0 or _cell.x >= _region.x or _cell.y >= _region.y:
					continue
				if _cell == start or grid.is_point_solid(_cell):
					continue
				if grid.get_id_path(start, _cell).size() >= 2:
					return _cell
	return Vector2i(-1, -1)


## 10 格开外、能走通的一格：用来验「不按 A 不限格数」。
func FindFarWalkable(grid: AStarGrid2D, start: Vector2i, viewNode: Node) -> Vector2i:
	var _region := grid.region.size
	for _radius in [11, 12, 13]:
		for _dx in range(-_radius, _radius + 1):
			for _dy in range(-_radius, _radius + 1):
				if maxi(absi(_dx), absi(_dy)) != _radius:
					continue
				var _cell := start + Vector2i(_dx, _dy)
				if _cell.x < 0 or _cell.y < 0 or _cell.x >= _region.x or _cell.y >= _region.y:
					continue
				if grid.is_point_solid(_cell):
					continue
				if (viewNode.call("FindPath", start, _cell) as Array).size() >= 2:
					return _cell
	return Vector2i(-1, -1)


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)


func Finish() -> void:
	print("")
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
