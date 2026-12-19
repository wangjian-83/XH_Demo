extends Node

## 头顶名字标签探针：不跑真实世界，直接装配 WorldNameTags 验证
## 1) 己方绿色 / 敌方红色 / 描边 / 字号 / 反向缩放 / 头顶锚点；
## 2) 怪物锚点、隐藏棋子不挂名、移除条目后标签收掉；
## 3) 气泡层给名字让位，标记和台词气泡底边都在名字上方不重叠；
## 4) 精英怪筛选：普通怪不挂名，精英怪挂红名。

const NAME_TAGS := preload("res://Assets/Scripts/Adventure/WorldNameTags.gd")
const WORLD_MARKERS := preload("res://Assets/Scripts/Adventure/WorldMarkers.gd")
const WORLD_NPC_VIEW := preload("res://Assets/Scripts/Adventure/WorldNpcView.gd")

var passCount := 0
var fail := 0
var zoomValue := 0.5


class FakeStore extends RefCounted:
	var rows: Dictionary = {}
	func At(cell: Vector2i) -> Dictionary:
		return rows.get(cell, {})


class FakeStream extends RefCounted:
	var cells: Dictionary = {}
	func CellTokens() -> Dictionary:
		return cells


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("PASS ", label)
	else:
		fail += 1
		printerr("FAIL ", label)


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestNameTags()
	TestBubbleClearance()
	TestSpeechSeparation()
	TestEliteFilter()
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func MakeToken(size: Vector2, pos: Vector2) -> Control:
	var _token := Control.new()
	_token.size = size
	_token.position = pos
	add_child(_token)
	return _token


func TestNameTags() -> void:
	var _mapRoot := Control.new()
	add_child(_mapRoot)
	var _tags = NAME_TAGS.new()
	_tags.Setup(_mapRoot, func() -> float: return zoomValue, 4096)
	Check(_tags.layer != null and _tags.layer.name == "WorldNameTags"
		and _tags.layer.z_index == 4096, "名字层挂在 MapRoot 下且层深 4096")
	var _npcToken := MakeToken(Vector2(150, 176), Vector2(100, 200))
	var _enemyToken := MakeToken(Vector2(150, 176), Vector2(300, 200))
	var _heroToken := MakeToken(Vector2(150, 176), Vector2(500, 200))
	var _teamToken := MakeToken(Vector2(150, 176), Vector2(700, 200))
	var _monsterToken := MakeToken(Vector2(80, 80), Vector2(900, 200))
	var _hiddenToken := MakeToken(Vector2(150, 176), Vector2(1100, 200))
	_hiddenToken.visible = false
	var _entries := [
		{"key": "npc:npcKouZhong", "token": _npcToken, "name": "寇仲", "enemy": false, "kind": "human"},
		{"key": "npc:bandit", "token": _enemyToken, "name": "山贼", "enemy": true, "kind": "human"},
		{"key": "hero", "token": _heroToken, "name": "剑客", "enemy": false, "kind": "human"},
		{"key": "team:2", "token": _teamToken, "name": "刀客", "enemy": false, "kind": "human"},
		{"key": "monster:monster_9", "token": _monsterToken, "name": "无面剑主", "enemy": true, "kind": "monster"},
		{"key": "npc:hidden", "token": _hiddenToken, "name": "隐身人", "enemy": false, "kind": "human"},
	]
	_tags.Tick(_entries)
	Check(_tags.tags.size() == 5, "五个可见条目各挂一个名字（实际 %d）" % _tags.tags.size())
	Check(not _tags.tags.has("npc:hidden"), "隐藏棋子的名字不挂")
	var _npcLabel := _tags.tags["npc:npcKouZhong"]["node"] as Label
	Check(_npcLabel != null and _npcLabel.text == "寇仲", "NPC 名字文本正确")
	Check(_npcLabel.get_theme_color("font_color") == NAME_TAGS.FRIEND_COLOR, "NPC 己方名字绿色")
	Check(_npcLabel.get_theme_color("font_outline_color") == NAME_TAGS.OUTLINE_COLOR
		and _npcLabel.get_theme_constant("outline_size") == NAME_TAGS.NAME_OUTLINE_WIDTH,
		"名字有深色描边且描边宽度 %d" % NAME_TAGS.NAME_OUTLINE_WIDTH)
	Check(_npcLabel.get_theme_font_size("font_size") == NAME_TAGS.NAME_FONT_SIZE,
		"名字字号 %d" % NAME_TAGS.NAME_FONT_SIZE)
	Check(is_equal_approx(_npcLabel.scale.x, 2.0) and is_equal_approx(_npcLabel.scale.y, 2.0),
		"镜头 0.5 时名字反向缩放 2 倍保持屏幕字号")
	# 人形锚点：标签底边中点在 token 头顶锚线上
	var _npcPivot := _npcLabel.position + _npcLabel.pivot_offset
	Check(_npcPivot.distance_to(_npcToken.position + Vector2(75.0, NAME_TAGS.HEAD_ANCHOR_Y)) < 0.01,
		"NPC 名字底边落在头顶锚线（%s）" % str(_npcPivot))
	var _enemyLabel := _tags.tags["npc:bandit"]["node"] as Label
	Check(_enemyLabel.get_theme_color("font_color") == NAME_TAGS.ENEMY_COLOR, "敌对 NPC 名字红色")
	var _heroLabel := _tags.tags["hero"]["node"] as Label
	Check(_heroLabel.get_theme_color("font_color") == NAME_TAGS.FRIEND_COLOR, "英雄角色名字绿色")
	var _teamLabel := _tags.tags["team:2"]["node"] as Label
	Check(_teamLabel.get_theme_color("font_color") == NAME_TAGS.FRIEND_COLOR, "队员名字绿色")
	var _monsterLabel := _tags.tags["monster:monster_9"]["node"] as Label
	Check(_monsterLabel.get_theme_color("font_color") == NAME_TAGS.ENEMY_COLOR, "精英怪名字红色")
	# 怪物锚点：底边中点在 token 顶边正中上方 2 屏幕像素
	var _monsterPivot := _monsterLabel.position + _monsterLabel.pivot_offset
	var _wantMonster := _monsterToken.position + Vector2(40.0, -NAME_TAGS.MONSTER_TOP_GAP * 2.0)
	Check(_monsterPivot.distance_to(_wantMonster) < 0.01,
		"精英怪名字在 token 顶边上方（%s）" % str(_monsterPivot))
	# 镜头拉远拉近后反向缩放跟着变
	zoomValue = 1.0
	_tags.Tick(_entries)
	Check(is_equal_approx(_npcLabel.scale.x, 1.0), "镜头 1.0 时名字缩放 1 倍")
	zoomValue = 0.5
	# 名字变更同步文本，条目移除收掉标签
	var _entries2: Array = []
	for _raw in _entries:
		if str(_raw["key"]) == "hero":
			_entries2.append({"key": "hero", "token": _heroToken, "name": "剑客·改", "enemy": false, "kind": "human"})
		elif str(_raw["key"]) == "npc:hidden" or str(_raw["key"]) == "team:2":
			continue
		else:
			_entries2.append(_raw)
	_tags.Tick(_entries2)
	Check(_heroLabel.text == "剑客·改", "英雄改名后标签文本同步")
	Check(not _tags.tags.has("team:2"), "移除条目后名字标签收掉")
	# 隐藏棋子把 token 隐藏后名字也收掉
	_npcToken.visible = false
	_tags.Tick(_entries2)
	Check(not _tags.tags.has("npc:npcKouZhong"), "棋子隐藏后名字收掉")
	_tags.Tick(_entries2)
	Check(_tags.tags.size() == 3 and not _tags.tags.has("npc:npcKouZhong"), "重复 Tick 后旧名字不再复活")
	_tags.Clear()
	Check(_tags.tags.is_empty(), "Clear 后名字表清空")


func TestBubbleClearance() -> void:
	var _mapRoot := Control.new()
	add_child(_mapRoot)
	var _token := Control.new()
	_token.size = Vector2(150, 176)
	_token.position = Vector2(200, 300)
	_mapRoot.add_child(_token)
	var _obj := {"id": "npc_probe", "type": "npc", "name": "探针人"}
	var _unit := {"obj": _obj, "row": {"name": "探针人"}, "token": _token, "cell": Vector2i(0, 0),
		"hidden": false, "socialPartner": ""}
	var _units := {"npc_probe": _unit}
	var _zoom := func() -> float: return zoomValue
	var _tags = NAME_TAGS.new()
	_tags.Setup(_mapRoot, _zoom, 4096)
	_tags.Tick([{"key": "npc:npc_probe", "token": _token, "name": "探针人", "enemy": false, "kind": "human"}])
	var _label := _tags.tags["npc:npc_probe"]["node"] as Label
	# 名字上沿(世界坐标)
	var _inv := 1.0 / zoomValue
	var _nameTop := _label.position.y + _label.pivot_offset.y * (1.0 - _inv)
	var _markers = WORLD_MARKERS.new()
	_markers.Setup(_mapRoot, _units,
		func(_obj2: Dictionary) -> Rect2: return Rect2(), func(_c: Vector2i) -> Vector2: return Vector2.ZERO,
		func(_obj2: Dictionary) -> String: return "", func(_q: String) -> bool: return false,
		func(_c: Vector2i) -> bool: return true, _zoom, Vector2(150, 176), 4096)
	# 1) 交互“...”气泡在名字上方
	_markers.Tick(0.1, {"npc_probe": _obj})
	var _marker := _markers.markers.get("npc_probe", {}) as Dictionary
	var _mnode := _marker.get("node") as Control
	Check(_mnode != null, "NPC 进范围后挂出省略号气泡")
	if _mnode != null:
		var _bubbleBottom := _mnode.position.y + _mnode.pivot_offset.y
		var _gapScreen := (_nameTop - _bubbleBottom) * zoomValue
		Check(_gapScreen > 1.5 and _gapScreen < 8.0,
			"省略号气泡底边在名字上方，屏幕间隙 %.1f 像素" % _gapScreen)
	# 2) 台词气泡同样在名字上方
	_markers.Say("npc_probe", "原来是你！", 3.2, "calm")
	_markers.Tick(0.1, {"npc_probe": _obj})
	var _speech := _markers.speech.get("npc_probe", {}) as Dictionary
	var _snode := _speech.get("node") as Control
	Check(_snode != null, "说话后挂出台词气泡")
	if _snode != null:
		var _sBottom := _snode.position.y + _snode.pivot_offset.y
		var _sGapScreen := (_nameTop - _sBottom) * zoomValue
		Check(_sGapScreen > 10.0 and _sGapScreen < 17.0,
			"台词气泡底边在名字上方并抬高给连线，屏幕间隙 %.1f 像素" % _sGapScreen)


func TestSpeechSeparation() -> void:
	var _mapRoot := Control.new()
	add_child(_mapRoot)
	var _tokA := Control.new()
	_tokA.size = Vector2(150, 176)
	_tokA.position = Vector2(100, 300)
	_mapRoot.add_child(_tokA)
	var _tokB := Control.new()
	_tokB.size = Vector2(150, 176)
	_tokB.position = Vector2(260, 300)
	_mapRoot.add_child(_tokB)
	var _units := {
		"a": {"obj": {"id": "a", "type": "npc", "name": "甲"}, "row": {"name": "甲"},
			"token": _tokA, "cell": Vector2i(0, 0), "hidden": false, "socialPartner": ""},
		"b": {"obj": {"id": "b", "type": "npc", "name": "乙"}, "row": {"name": "乙"},
			"token": _tokB, "cell": Vector2i(0, 0), "hidden": false, "socialPartner": ""},
	}
	var _zoom := func() -> float: return zoomValue
	var _markers = WORLD_MARKERS.new()
	_markers.Setup(_mapRoot, _units,
		func(_obj2: Dictionary) -> Rect2: return Rect2(), func(_c: Vector2i) -> Vector2: return Vector2.ZERO,
		func(_obj2: Dictionary) -> String: return "", func(_q: String) -> bool: return false,
		func(_c: Vector2i) -> bool: return true, _zoom, Vector2(150, 176), 4096)
	var _text := "你倒像在鼓励我仍可继续压着你动人的身体？对你们高门大族的仕女来说。"
	_markers.Say("a", _text, 3.2, "calm")
	_markers.Say("b", _text, 3.2, "angry")
	_markers.Tick(0.016, {})
	var _entryA := _markers.speech.get("a", {}) as Dictionary
	var _entryB := _markers.speech.get("b", {}) as Dictionary
	var _nodeA := _entryA.get("node") as Control
	var _nodeB := _entryB.get("node") as Control
	Check(_nodeA != null and _nodeB != null, "两人同时说话各挂一个气泡")
	if _nodeA == null or _nodeB == null:
		return
	var _rectA := BubbleScreenRect(_nodeA)
	var _rectB := BubbleScreenRect(_nodeB)
	Check(_rectA.position.x + _rectA.size.x * 0.5 < _rectB.position.x + _rectB.size.x * 0.5,
		"并列两人气泡按说话人左右分开")
	var _gap := _rectB.position.x - (_rectA.position.x + _rectA.size.x)
	Check(_gap >= WORLD_MARKERS.SPEECH_SIDE_GAP - 0.5,
		"两个气泡水平间隙 %.1f 像素, 不再上下叠住" % _gap)
	Check(_rectA.position.y < _rectB.position.y + _rectB.size.y
		and _rectB.position.y < _rectA.position.y + _rectA.size.y, "两个气泡保持同一高度左右并排")
	var _lineA := _entryA.get("line") as Line2D
	var _lineB := _entryB.get("line") as Line2D
	Check(_lineA != null and _lineB != null, "每个气泡都有指向说话人的小线头")
	Check(not _entryA.has("lineCore") and not _entryB.has("lineCore"),
		"不再有外层内芯双层连线")
	Check(_markers.stemLayer != null and _markers.stemLayer.z_index == 4094
		and _lineA.get_parent() == _markers.stemLayer,
		"小线头挂在层深 4094 的下层，比名字层 4095 更低")
	if _lineA != null and _lineB != null:
		Check(_lineA.default_color == WORLD_MARKERS.SPEECH_STEM_COLOR
			and _lineB.default_color == WORLD_MARKERS.SPEECH_STEM_COLOR, "小线头是黑色")
		var _widthOk := absf(_lineA.width * zoomValue - WORLD_MARKERS.SPEECH_STEM_WIDTH) < 0.01
		Check(_widthOk, "线头宽度按屏幕像素反向缩放（%.2f）" % _lineA.width)
		Check(_lineA.points.size() >= 3 and _lineB.points.size() >= 3, "线头是弧线采样点")
		var _startA := _lineA.points[0] * zoomValue
		var _bottomA := Vector2((_nodeA.position.x + _nodeA.pivot_offset.x) * zoomValue,
			(_nodeA.position.y + _nodeA.pivot_offset.y) * zoomValue)
		Check(_startA.distance_to(_bottomA) < 0.5, "线头起点接在气泡底边中心")
		var _endA := _lineA.points[_lineA.points.size() - 1] * zoomValue
		var _endB := _lineB.points[_lineB.points.size() - 1] * zoomValue
		var _lenA := _startA.distance_to(_endA)
		var _lenB := (_lineB.points[0] * zoomValue).distance_to(_endB)
		Check(_lenA <= WORLD_MARKERS.SPEECH_STEM_LENGTH + 0.6
			and _lenB <= WORLD_MARKERS.SPEECH_STEM_LENGTH + 0.6,
			"线头很短（A %.1f / B %.1f 像素）" % [_lenA, _lenB])
		var _headA := Vector2((_tokA.position.x + _tokA.size.x * 0.5) * zoomValue,
			(_tokA.position.y + NAME_TAGS.HEAD_ANCHOR_Y) * zoomValue)
		var _headB := Vector2((_tokB.position.x + _tokB.size.x * 0.5) * zoomValue,
			(_tokB.position.y + NAME_TAGS.HEAD_ANCHOR_Y) * zoomValue)
		Check(_endA.distance_to(_headA) < _startA.distance_to(_headA)
			and _endB.distance_to(_headB) < _startA.distance_to(_headB),
			"线头朝各自说话人的头顶方向")
		# 弧线: 中点偏离首尾连线, 但偏离量很小
		var _midA := _lineA.points[_lineA.points.size() / 2] * zoomValue
		var _chordMid := _startA.lerp(_endA, 0.5)
		var _bulge := _midA.distance_to(_chordMid)
		Check(_bulge > 0.2 and _bulge < WORLD_MARKERS.SPEECH_STEM_CURVE,
			"线头带弧度（中点偏离 %.2f 像素）" % _bulge)
	# 两人相距很远时气泡回到各自头顶正中, 没有多余偏移
	_tokB.position.x = 1400
	_markers.Tick(0.016, {})
	var _rectA2 := BubbleScreenRect(_nodeA)
	var _rectB2 := BubbleScreenRect(_nodeB)
	var _centerA := _rectA2.position.x + _rectA2.size.x * 0.5
	var _centerB := _rectB2.position.x + _rectB2.size.x * 0.5
	var _wantA := (_tokA.position.x + 75.0) * zoomValue
	var _wantB := (_tokB.position.x + 75.0) * zoomValue
	Check(absf(_centerA - _wantA) < 0.5 and absf(_centerB - _wantB) < 0.5,
		"分开后距离够远时气泡回正到各自头顶（%.1f / %.1f）" % [_centerA, _centerB])
	# 收掉时连线跟气泡一起清掉
	_markers.DropSpeech("a")
	Check(not _markers.speech.has("a") and _lineA.is_queued_for_deletion(),
		"气泡收掉时连线节点一并释放")


# 气泡节点在屏幕里的矩形, 宽高等于本地像素, 底边中心由 position 加轴心乘镜头缩放得到 .
func BubbleScreenRect(node: Control) -> Rect2:
	var _centerX := (node.position.x + node.pivot_offset.x) * zoomValue
	var _bottom := (node.position.y + node.pivot_offset.y) * zoomValue
	return Rect2(_centerX - node.size.x * 0.5, _bottom - node.size.y, node.size.x, node.size.y)


func TestEliteFilter() -> void:
	var _store := FakeStore.new()
	var _stream := FakeStream.new()
	var _monsterToken := Control.new()
	_monsterToken.set_meta("poolKey", "monster:baize")
	var _normalToken := Control.new()
	_normalToken.set_meta("poolKey", "monster:shanxiao")
	var _cellElite := Vector2i(5, 5)
	var _cellNormal := Vector2i(6, 6)
	var _cellProp := Vector2i(7, 7)
	_stream.cells = {
		_cellElite: [_monsterToken],
		_cellNormal: [_normalToken],
		_cellProp: [Control.new()],
	}
	_store.rows = {
		_cellElite: {"id": "monster_1", "type": "monster", "teamKind": "elite", "name": "无面剑主"},
		_cellNormal: {"id": "monster_2", "type": "monster", "teamKind": "enemy", "name": "山魈"},
		_cellProp: {"id": "prop_1", "type": "prop", "variant": "rock"},
	}
	var _view = WORLD_NPC_VIEW.new()
	_view.Setup({
		"refs": {},
		"get__object_store": func() -> Variant: return _store,
		"get__object_stream": func() -> Variant: return _stream,
	})
	var _entries: Array = []
	_view.AppendEliteMonsterNames(_entries)
	Check(_entries.size() == 1, "只给精英怪挂名字，普通怪和物件不挂（实际 %d 条）" % _entries.size())
	if _entries.size() == 1:
		var _entry: Dictionary = _entries[0]
		Check(str(_entry.get("key", "")) == "monster:monster_1"
			and str(_entry.get("name", "")) == "无面剑主"
			and bool(_entry.get("enemy", false))
			and str(_entry.get("kind", "")) == "monster"
			and _entry.get("token") == _monsterToken,
			"精英怪条目字段正确（%s）" % str(_entry.get("name", "")))
