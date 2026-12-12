extends Node

## 大地图标记接线探针（11-10 大地图改版第 3 步）：
## 真世界装载后开大地图，读 %BigMapMarkers 的 _items：
##   · 开局已探索区至少出现蓝方城镇与房子标记；
##   · 所有标记格都在迷雾件的 _explored 里；
##   · 未探索格上的同类型物件不会进标记列表。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/BigMapMarkersWireProbe.tscn

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _path := "user://saves/worldSlot.json"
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
	_host.size = Vector2(1280.0, 720.0)
	get_tree().root.add_child(_host)
	var _view := _packed.instantiate()
	_host.add_child(_view)
	var _deadline := Time.get_ticks_msec() + 90000
	while not bool(_view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	Check(bool(_view.get("loaded")), "世界加载完成")
	if not bool(_view.get("loaded")):
		Finish()
		return
	var _markers := _view.get("hudView").get("BigMapMarkers") as Control
	Check(_markers != null, "视图取到 %BigMapMarkers")
	var _miniTex := _view.get("hudView").get("MiniTexture") as TextureRect
	Check(_miniTex != null, "视图取到 MiniTexture")
	var _miniMarkers := _view.get("hudView").get("MiniMarkers") as Control
	Check(_miniMarkers != null, "视图取到 %MiniMarkers")
	var _miniPanel := _view.get_node_or_null("UIViewCenter/WorldHud/MiniPanel") as PanelContainer
	Check(_miniPanel != null, "小地图面板存在")
	if _miniPanel != null:
		Check(_miniPanel.size.is_equal_approx(Vector2(141.0, 141.0)),
			"小地图面板 141×141（%s）" % str(_miniPanel.size))
		var _panelStyle := _miniPanel.get_theme_stylebox("panel") as StyleBoxFlat
		Check(_panelStyle != null and int(_panelStyle.corner_radius_top_left) == 88,
			"小地图面板是圆形样式")
	var _minimapControl := _view.get("hudView").get("minimap") as Control
	Check(_minimapControl != null and _minimapControl.size.is_equal_approx(Vector2(131.0, 131.0)),
		"小地图画布 131×131（%s）" % (str(_minimapControl.size) if _minimapControl != null else "null"))
	if _miniTex != null:
		var _miniMaterial := _miniTex.material as ShaderMaterial
		var _viewSpan: Variant = null
		var _viewCenter: Variant = null
		if _miniMaterial != null:
			_viewSpan = _miniMaterial.get_shader_parameter("viewSpan")
			_viewCenter = _miniMaterial.get_shader_parameter("viewCenter")
		var _mapW := int(_view.get("loader").get("_mapW"))
		var _mapH := int(_view.get("loader").get("_mapH"))
		var _wantSpan := Vector2(96.0, 96.0)
		Check(_viewSpan is Vector2 and (_viewSpan as Vector2).is_equal_approx(_wantSpan),
			"小地图 view_span %s" % str(_viewSpan))
		var _mapSpan := float(_mapW + _mapH)
		Check(_wantSpan.x < _mapSpan, "小地图不是整张地图（%s / %d×%d）" % [
			str(_wantSpan), _mapW, _mapH])
		var _hero: Vector2i = _view.get("heroView").get("_heroCell")
		var _heroU := float(_hero.x) - float(_hero.y) + float(_mapH)
		var _heroV := (float(_hero.x) + float(_hero.y)) * 0.5 + 0.5
		var _half := _wantSpan.x * 0.5
		var _wantCenter := Vector2(
			clampf(_heroU, _half, maxf(_half, _mapSpan - _half)),
			clampf(_heroV, _half, maxf(_half, _mapSpan * 0.5 - _half)))
		Check(_viewCenter is Vector2 and (_viewCenter as Vector2).is_equal_approx(_wantCenter),
			"局部窗口贴世界边时夹住（center=%s）" % str(_viewCenter))
	if _markers == null:
		Finish()
		return
	Check((_markers.get("items") as Array).is_empty(), "开图前没有标记")
	_view.get("hudView").call("OpenBigMap")
	await get_tree().process_frame
	var _items: Array = _markers.get("items")
	var _kinds := {}
	for _raw in _items:
		var _item: Dictionary = _raw
		var _kind := str(_item.get("kind", ""))
		_kinds[_kind] = int(_kinds.get(_kind, 0)) + 1
	print("INFO markers=%d kinds=%s" % [_items.size(), str(_kinds)])
	Check(not _items.is_empty(), "开图后有标记 %d 个" % _items.size())
	Check(int(_kinds.get("town", 0)) >= 1, "已探索区出现城镇标记")
	Check(int(_kinds.get("building", 0)) >= 1, "已探索区出现房子标记")
	var _fog: Node = _view.get("_fogLayer")
	var _allExplored := true
	for _raw in _items:
		var _cell: Vector2i = (_raw as Dictionary).get("cell", Vector2i(-1, -1))
		if not bool(_fog.call("IsExplored", _cell)):
			_allExplored = false
			print("  FAIL 未探索格进了标记列表 %s" % str(_cell))
	Check(_allExplored, "所有标记格都已探索")

	# 合成对照：已探索格上的矿洞要进；未探索格上的矿洞不许进。
	var _exploredCell := Vector2i(-1, -1)
	var _hiddenCell := Vector2i(-1, -1)
	for _y in range(int(_view.get("loader").get("_mapH"))):
		for _x in range(int(_view.get("loader").get("_mapW"))):
			var _cell := Vector2i(_x, _y)
			if bool(_fog.call("IsExplored", _cell)):
				if _exploredCell.x < 0:
					_exploredCell = _cell
			elif _hiddenCell.x < 0:
				_hiddenCell = _cell
			if _exploredCell.x >= 0 and _hiddenCell.x >= 0:
				break
		if _exploredCell.x >= 0 and _hiddenCell.x >= 0:
			break
	var _fake: Array = [
		{"type": "mine", "x": _exploredCell.x, "y": _exploredCell.y, "resource": "ore"},
		{"type": "mine", "x": _hiddenCell.x, "y": _hiddenCell.y, "resource": "ore"},
		{"type": "resource", "x": _exploredCell.x, "y": _exploredCell.y, "resource": "gold"},
		{"type": "chest", "x": _exploredCell.x, "y": _exploredCell.y},
		{"type": "monster", "x": _exploredCell.x, "y": _exploredCell.y},
		{"type": "monster", "x": _hiddenCell.x, "y": _hiddenCell.y},
		{"type": "prop", "variant": "cottage", "x": _exploredCell.x, "y": _exploredCell.y},
		{"type": "prop", "variant": "treePine", "x": _exploredCell.x, "y": _exploredCell.y},
	]
	_fog.call("RefreshBigMapMarkers", _fake)
	_items = _markers.get("items")
	Check(_items.size() == 4, "合成 8 件只收 4 个标记（%d）" % _items.size())
	var _seen := {}
	for _raw in _items:
		var _item: Dictionary = _raw
		_seen["%s@%s" % [str(_item.get("kind")), str(_item.get("cell"))]] = true
	Check(_seen.has("mine@%s" % str(_exploredCell)), "已探索矿洞有标记")
	Check(not _seen.has("mine@%s" % str(_hiddenCell)), "未探索矿洞无标记")
	Check(_seen.has("resource@%s" % str(_exploredCell)), "资源点有标记")
	Check(_seen.has("chest@%s" % str(_exploredCell)), "宝箱有标记")
	Check(not _seen.has("monster@%s" % str(_exploredCell)) and not _seen.has("monster@%s" % str(_hiddenCell)),
		"怪物不画在大地图")
	Check(_seen.has("building@%s" % str(_exploredCell)), "房子有标记")

	# 小地图动态点：怪红/NPC绿，未探索格不画。
	if _miniMarkers != null:
		var _w := int(_view.get("loader").get("_mapW"))
		var _h := int(_view.get("loader").get("_mapH"))
		var _heroCell: Vector2i = _view.get("heroView").get("_heroCell")
		var _monsterCell := _heroCell
		var _npcCell := _heroCell + Vector2i(1, 0)
		if not bool(_fog.call("IsExplored", _npcCell)):
			_npcCell = _heroCell + Vector2i(0, 1)
		Check(bool(_fog.call("IsExplored", _monsterCell)) and bool(_fog.call("IsExplored", _npcCell)),
			"取到两个已探索格")
		var _hiddenNear := Vector2i(-1, -1)
		for _dy in range(-12, 13):
			for _dx in range(-12, 13):
				var _c := _heroCell + Vector2i(_dx, _dy)
				if _c.x < 0 or _c.y < 0 or _c.x >= _w or _c.y >= _h:
					continue
				if not bool(_fog.call("IsExplored", _c)):
					_hiddenNear = _c
					break
			if _hiddenNear.x >= 0:
				break
		Check(_hiddenNear.x >= 0, "局部窗口内找到未探索格 %s" % str(_hiddenNear))
		var _buildingCell := _heroCell + Vector2i(0, 1)
		if not bool(_fog.call("IsExplored", _buildingCell)):
			_buildingCell = _heroCell
		var _miniFake: Array = [
			{"type": "town", "owner": "blue", "x": _monsterCell.x, "y": _monsterCell.y},
			{"type": "prop", "variant": "cottage", "x": _buildingCell.x, "y": _buildingCell.y},
			{"type": "monster", "x": _npcCell.x, "y": _npcCell.y},
			{"type": "npc", "x": _npcCell.x, "y": _npcCell.y},
			{"type": "monster", "x": _hiddenNear.x, "y": _hiddenNear.y},
		]
		_fog.call("SetMapObjects", _miniFake)
		_fog.call("UpdateMinimap", _heroCell)
		var _dots: Array = _miniMarkers.get("items")
		Check(_dots.size() == 4, "小地图合成 5 件只出 4 个（城镇/房子/怪/NPC，%d）" % _dots.size())
		var _dotKinds := {}
		for _rawDot in _dots:
			_dotKinds[str((_rawDot as Dictionary).get("kind", ""))] = true
		Check(_dotKinds.has("town") and _dotKinds.has("building")
			and _dotKinds.has("monster") and _dotKinds.has("npc"),
			"城镇/房子/怪红点/NPC绿点都在")
	Finish()


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)