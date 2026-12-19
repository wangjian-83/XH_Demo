extends Node

## 真世界名字标签活体探针：装载真实世界，验证
## 1) 名字层在 MapRoot 下，过真实帧刷新后每个 NPC 与英雄都有名字标签；
## 2) 名字文本取自 NPC 表和英雄名，己方绿色、带深色描边、位置在头顶锚线；
## 3) 普通怪物不挂名字，只有精英怪（teamKind=elite）才挂红名；
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/NameTagLiveProbe.tscn

const NAME_TAGS := preload("res://Assets/Scripts/Adventure/WorldNameTags.gd")
const WORLD_MARKERS := preload("res://Assets/Scripts/Adventure/WorldMarkers.gd")

const SAVE_SLOT := "nameTagLiveProbeSlot"
const SAVE_PATH := "user://saves/nameTagLiveProbeSlot.json"

var view: Node = null
var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _absPath := ProjectSettings.globalize_path(SAVE_PATH)
	if FileAccess.file_exists(_absPath):
		DirAccess.remove_absolute(_absPath)
	Kernel.Saves.SlotId = SAVE_SLOT
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	if not await Kernel.Boot():
		FailNow("Kernel 启动失败")
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	add_child(_host)
	view = _packed.instantiate()
	_host.add_child(view)
	var _deadline := Time.get_ticks_msec() + 90000
	while not bool(view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	if not bool(view.get("loaded")):
		FailNow("世界装载超时")
		return
	# 传送到第一个 NPC 旁边，让镜头拍到 NPC 名字与交互气泡共存
	var _units: Dictionary = view.get("npc").get("NpcUnits")
	Check(not _units.is_empty(), "世界里有 NPC 单位")
	if not _units.is_empty():
		var _first: Dictionary = _units[_units.keys()[0]]
		var _cell: Vector2i = _first.get("cell", Vector2i(-1, -1))
		var _stand := FindStand(_cell, 1, 2)
		if _stand.x >= 0:
			view.get("InputView").call("TeleportHero", _stand)
	await get_tree().create_timer(1.2).timeout

	var _npc = view.get("npc")
	var _nameTags = _npc.get("nameTags")
	Check(_nameTags != null, "世界装配了名字标签层")
	if _nameTags == null:
		Finish()
		return
	var _layer := _nameTags.get("layer") as Control
	Check(_layer != null and is_instance_valid(_layer) and _layer.name == "WorldNameTags",
		"名字层节点存在")
	Check(_layer != null and _layer.z_index == 4095,
		"名字层层深 4095, 在黑雾 4096 之下, 未探索区不漏名字")
	var _tags: Dictionary = _nameTags.get("tags")
	Check(not _tags.is_empty(), "名字标签表非空（%d 个）" % _tags.size())

	# 英雄角色名字
	var _heroName := str(view.get("HeroView").get("HeroName"))
	var _heroEntry: Variant = _tags.get("hero", null)
	Check(_heroEntry is Dictionary, "英雄有名字标签")
	if _heroEntry is Dictionary:
		var _heroLabel := (_heroEntry as Dictionary).get("node") as Label
		Check(_heroLabel != null and _heroLabel.text == _heroName,
			"英雄名字文本是「%s」" % _heroName)
		if _heroLabel != null:
			Check(_heroLabel.get_theme_color("font_color") == NAME_TAGS.FRIEND_COLOR, "英雄名字绿色")
			Check(_heroLabel.get_theme_constant("outline_size") == NAME_TAGS.NAME_OUTLINE_WIDTH
				and _heroLabel.get_theme_color("font_outline_color") == NAME_TAGS.OUTLINE_COLOR,
				"英雄名字带深色描边")

	# 每个 NPC 都有名字标签，文本来自 NPC 表行，位置落在头顶锚线
	var _missing := 0
	var _wrongName := 0
	var _wrongColor := 0
	var _wrongAnchor := 0
	for _rawKey in _units.keys():
		var _unit: Dictionary = _units[_rawKey]
		var _obj: Dictionary = _unit.get("obj", {})
		var _row: Dictionary = _unit.get("row", {})
		var _id := str(_obj.get("id", ""))
		var _tagKey := "npc:" + _id
		var _entry: Variant = _tags.get(_tagKey, null)
		if not (_entry is Dictionary):
			_missing += 1
			continue
		var _label := (_entry as Dictionary).get("node") as Label
		if _label == null:
			_missing += 1
			continue
		var _wantName := str(_row.get("name", "")).strip_edges()
		if _label.text != _wantName:
			_wrongName += 1
		if _label.get_theme_color("font_color") != NAME_TAGS.FRIEND_COLOR:
			_wrongColor += 1
		var _token := _unit.get("token") as Control
		if _token != null:
			var _bottomCenter := _label.position + _label.pivot_offset
			var _wantAnchor := _token.position + Vector2(_token.size.x * 0.5,
				NAME_TAGS.HEAD_ANCHOR_Y)
			if _bottomCenter.distance_to(_wantAnchor) > 0.5:
				_wrongAnchor += 1
	Check(_missing == 0, "全部 NPC 都有名字标签（缺 %d 个）" % _missing)
	Check(_wrongName == 0, "NPC 名字都是 NPC 表里的中文名（错 %d 个）" % _wrongName)
	Check(_wrongColor == 0, "NPC 名字都是己方绿色（错 %d 个）" % _wrongColor)
	Check(_wrongAnchor == 0, "NPC 名字底边都落在头顶锚线（偏 %d 个）" % _wrongAnchor)

	# 怪物标签只允许精英怪出现，普通怪不挂名
	var _store = view.get("loader").get("ObjectStore")
	var _badMonsterTags := 0
	var _eliteTags := 0
	for _rawKey in _tags.keys():
		var _key := str(_rawKey)
		if not _key.begins_with("monster:"):
			continue
		var _monsterLabel := (_tags[_rawKey] as Dictionary).get("node") as Label
		var _okElite := false
		for _rawObj in _store.All():
			if _rawObj is Dictionary and str((_rawObj as Dictionary).get("id", "")) == _key.trim_prefix("monster:"):
				var _kind := str((_rawObj as Dictionary).get("teamKind", "")).strip_edges()
				if _kind == "elite" and _monsterLabel != null \
						and _monsterLabel.get_theme_color("font_color") == NAME_TAGS.ENEMY_COLOR:
					_okElite = true
		if _okElite:
			_eliteTags += 1
		else:
			_badMonsterTags += 1
	Check(_badMonsterTags == 0, "没有普通怪物挂名字（异常 %d 个，精英 %d 个）" % [_badMonsterTags, _eliteTags])

	# 气泡层与名字共存：近旁 NPC 应有“...”气泡且名字仍在
	var _markers = _npc.get("worldMarkers")
	var _markerTable: Dictionary = _markers.get("markers") if _markers != null else {}
	Check(not _markerTable.is_empty(), "近旁 NPC 挂出了交互气泡（%d 个）" % _markerTable.size())
	var _bothOk := true
	for _rawId in _markerTable.keys():
		if not _tags.has("npc:" + str(_rawId)):
			_bothOk = false
	Check(_bothOk, "气泡与头顶名字同时存在，互不顶掉")

	await StagedSpeechCheck()
	await Shot("res://tests/nameTagLive.png")
	Finish()


# 把两个真实 NPC 棋子摆成并列，同时说两句长台词，验证真世界里的左右分开与连线 .
func StagedSpeechCheck() -> void:
	var _npc = view.get("npc")
	var _markers = _npc.get("worldMarkers")
	var _units: Dictionary = _npc.get("NpcUnits")
	if _markers == null or _units.size() < 2:
		Check(false, "世界至少有两个 NPC 可做并列说话验证")
		return
	# 停掉世界帧循环，把乙的棋子摆在甲右边 260 世界像素（约 130 屏幕像素），再手动推进头顶层
	view.set_process(false)
	var _keys := _units.keys()
	var _idA := str(_keys[0])
	var _idB := str(_keys[1])
	var _unitA: Dictionary = _units[_idA]
	var _unitB: Dictionary = _units[_idB]
	var _tokA := _unitA.get("token") as Control
	var _tokB := _unitB.get("token") as Control
	if _tokA == null or _tokB == null:
		Check(false, "两个 NPC 都有棋子")
		return
	_tokB.position = _tokA.position + Vector2(260.0, 0.0)
	_markers.Say(_idA, "横竖给你压着，多压半晌又有什么关系。好了！可以谈正事了吗？", 6.0, "calm")
	_markers.Say(_idB, "你倒像在鼓励我仍可继续压着你动人的身体？对你们高门大族的仕女来说。", 6.0, "calm")
	# 连推两帧：第一帧摆位与分开，第二帧连线稳定
	_npc.call("TickWorldMarkers", 0.016)
	_npc.call("TickWorldMarkers", 0.016)
	var _speech: Dictionary = _markers.get("speech")
	var _entryA := _speech.get(_idA, {}) as Dictionary
	var _entryB := _speech.get(_idB, {}) as Dictionary
	var _nodeA := _entryA.get("node") as Control
	var _nodeB := _entryB.get("node") as Control
	var _lineA := _entryA.get("line") as Line2D
	var _lineB := _entryB.get("line") as Line2D
	Check(_nodeA != null and _nodeB != null and _lineA != null and _lineB != null,
		"真世界两句台词同时挂出气泡与连线")
	if _nodeA == null or _nodeB == null or _lineA == null or _lineB == null:
		return
	var _zoom := maxf(float(_npc.CameraZoom), 0.01)
	var _rectA := _BubbleRect(_nodeA, _zoom)
	var _rectB := _BubbleRect(_nodeB, _zoom)
	var _centerA := _rectA.position.x + _rectA.size.x * 0.5
	var _centerB := _rectB.position.x + _rectB.size.x * 0.5
	Check(_centerA < _centerB, "真世界里左边甲的泡泡在左，右边乙的泡泡在右")
	var _gap := _rectB.position.x - (_rectA.position.x + _rectA.size.x)
	Check(_gap >= 7.5, "真世界两个泡泡水平间隙 %.1f 像素，不再上下叠" % _gap)
	var _pointsOk := _lineA.points.size() >= 3 and _lineB.points.size() >= 3
	Check(_pointsOk, "真世界两条线头都是弧线")
	if _pointsOk:
		var _startA := _lineA.points[0] * _zoom
		var _startB := _lineB.points[0] * _zoom
		var _endA := _lineA.points[_lineA.points.size() - 1] * _zoom
		var _endB := _lineB.points[_lineB.points.size() - 1] * _zoom
		Check(_startA.distance_to(_endA) <= WORLD_MARKERS.SPEECH_STEM_LENGTH + 0.6
			and _startB.distance_to(_endB) <= WORLD_MARKERS.SPEECH_STEM_LENGTH + 0.6,
			"真世界线头很短（甲 %.1f / 乙 %.1f 像素）"
			% [_startA.distance_to(_endA), _startB.distance_to(_endB)])
		var _headA := Vector2((_tokA.position.x + _tokA.size.x * 0.5) * _zoom,
			(_tokA.position.y + NAME_TAGS.HEAD_ANCHOR_Y) * _zoom)
		var _headB := Vector2((_tokB.position.x + _tokB.size.x * 0.5) * _zoom,
			(_tokB.position.y + NAME_TAGS.HEAD_ANCHOR_Y) * _zoom)
		Check(_endA.distance_to(_headA) < _startA.distance_to(_headA)
			and _endB.distance_to(_headB) < _startB.distance_to(_headB),
			"真世界线头分别指向甲和乙")
	await Shot("res://tests/speechSeparationLive.png")


# 气泡在屏幕里的矩形, 宽高等于本地像素 .
func _BubbleRect(node: Control, zoomValue: float) -> Rect2:
	var _centerX := (node.position.x + node.pivot_offset.x) * zoomValue
	var _bottom := (node.position.y + node.pivot_offset.y) * zoomValue
	return Rect2(_centerX - node.size.x * 0.5, _bottom - node.size.y, node.size.x, node.size.y)


func Shot(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)


func FindStand(center: Vector2i, minDist: int, maxDist: int) -> Vector2i:
	var _store = view.get("loader").get("ObjectStore")
	for _radius in range(minDist, maxDist + 1):
		for _offset in [
			Vector2i(_radius, 0), Vector2i(-_radius, 0), Vector2i(0, _radius), Vector2i(0, -_radius),
			Vector2i(_radius, _radius), Vector2i(-_radius, _radius),
			Vector2i(_radius, -_radius), Vector2i(-_radius, -_radius),
		]:
			var _cell: Vector2i = center + (_offset as Vector2i)
			if _store.Has(_cell):
				continue
			if bool(view.call("InteractionCellWalkable", _cell)):
				return _cell
	return Vector2i(-1, -1)


func FailNow(text: String) -> void:
	Check(false, text)
	Finish()


func Finish() -> void:
	print("PROBE name_tag_live done pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		print("PROBE %s FAIL" % label)
