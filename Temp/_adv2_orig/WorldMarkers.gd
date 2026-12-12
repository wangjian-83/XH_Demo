extends RefCounted

## 世界头顶气泡层：普通 NPC 进交互范围才顶“...”；有可接任务的 NPC 无论远近都顶“!”。
## 任务 NPC 站进交互范围时挂两个完全独立的泡泡：“!”一个、“...”一个，左右并排，
## 各有自己的面板和尾巴，不合并、不互相顶掉。
## “...”只给“人/建筑”这类目标：采集类（树/石/矿/宝箱）不挂，它们靠底栏提示 + 悬停提亮。
## 只认 interaction_service 的 _in_range + world_view 的 NPC 单位表；
## 怪物 / 敌人永远不挂气泡（2026-11-12 定案：敌人被遮挡就该彻底看不见）。
## 气泡画在物件层上方，跟着 NPC token 的像素位置走，不按格子跳。

const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

const LAYER_NAME := "WorldInteractMarkers"
const BUBBLE_SIZE := Vector2(46.0, 42.0)
## 两个独立气泡并排时的水平间距。
const BUBBLE_GAP := 6.0
const PANEL_RECT := Rect2(Vector2(2.0, 0.0), Vector2(42.0, 32.0))
## NPC 头顶落点：token 顶边再往下一点，气泡底边压在发际线上方。
const NPC_HEAD_Y := 34.0
const BUBBLE_LIFT := 4.0
const BOB_SPEED := 2.1

const BUBBLE_BG := Color(0.98, 0.95, 0.86, 0.97)
const TALK_BORDER := Color(0.30, 0.24, 0.16, 0.92)
const TALK_TEXT := Color(0.22, 0.20, 0.16, 1.0)
const QUEST_BORDER := Color(1.0, 0.76, 0.18, 1.0)
const QUEST_TEXT := Color(0.70, 0.46, 0.02, 1.0)

## 对白泡泡（2026-11-15）：行为图不写台词；这里只负责把对白层挑好的句子
## 以头顶文字泡泡显示出来。泡泡基础尺寸按字号估，镜头缩放反向吃掉。
const SPEECH_FONT_SIZE := 13
const SPEECH_MAX_CHARS_PER_LINE := 13.0
const SPEECH_CHAR_WIDTH := 13.0
const SPEECH_MIN_WIDTH := 84.0
const SPEECH_MAX_WIDTH := 200.0
const SPEECH_LINE_HEIGHT := 17.0
const SPEECH_TAIL_HEIGHT := 7.0
const SPEECH_BOB_SPEED := 1.7

var mapRoot: Node = null
var npcUnits: Dictionary = {}
var artRect: Callable
var cellCenter: Callable
var questOfNpc: Callable
var questAvailable: Callable
var explored: Callable
var zoom: Callable
var heroSize := Vector2(150.0, 176.0)
var layer: Control = null
## id -> {node, kind, phase}；id 与交互/仓库同一套。
var markers: Dictionary = {}
## 对白泡泡：id -> {node, left}；独立于“!”/“...”标记，不按交互范围显示。
var speech: Dictionary = {}
var time := 0.0


func Setup(mapRoot: Node, npcUnits: Dictionary, artRect: Callable, cellCenter: Callable,
		questOfNpc: Callable, questAvailable: Callable, explored: Callable,
		zoom: Callable, heroSize: Vector2, layerZ: int) -> void:
	mapRoot = mapRoot
	npcUnits = npcUnits
	artRect = artRect
	cellCenter = cellCenter
	questOfNpc = questOfNpc
	questAvailable = questAvailable
	explored = explored
	zoom = zoom
	heroSize = heroSize
	layer = Control.new()
	layer.name = LAYER_NAME
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.z_index = layerZ
	if mapRoot != null:
		mapRoot.add_child(layer)


## 每帧：NPC 头顶先认任务（“!”）再认交互范围（“...”），两者都成立就并列；
## 再给范围内静态目标补“...”，最后收掉已离开的。
## in_range 是 interaction_service 的活引用（id -> obj），只读。
func Tick(delta: float, inRange: Dictionary) -> void:
	if layer == null or not is_instance_valid(layer):
		return
	time += delta
	TickSpeech(delta)
	var _seen: Dictionary = {}
	for _rawKey in npcUnits.keys():
		var _unit: Dictionary = npcUnits[_rawKey]
		var _obj: Dictionary = _unit.get("obj", {})
		var _token := _unit.get("token") as Control
		if _obj.is_empty() or _token == null or not is_instance_valid(_token):
			continue
		var _id := IdOf(_obj)
		if IsEnemy(_obj):
			Drop(_id)
			continue
		# 进屋隐藏：角色 token 不可见时，“!”/“...”和文字泡泡全部收掉，别留一个泡泡在屋外。
		if bool(_unit.get("hidden", false)) or not _token.visible:
			Drop(_id)
			DropSpeech(_id)
			continue
		# 正在说话：文字泡泡优先，收起“!”/“...”图标，避免叠在一起。
		# 对话另一方的“...”也一并收起：一个人说话时，站在他对面的人不要还顶着交互泡泡。
		var _socialPartner := str(_unit.get("socialPartner", ""))
		if speech.has(_id) or (not _socialPartner.is_empty() and speech.has(_socialPartner)):
			Drop(_id)
			continue
		var _kind := KindOf(QuestReady(_unit, _obj), inRange.has(_id))
		if _kind.is_empty():
			Drop(_id)
			continue
		_seen[_id] = true
		var _marker := Ensure(_id, _kind)
		PlaceNpc(_marker, _unit, _kind)
	for _rawId in inRange.keys():
		var _id := str(_rawId)
		if _seen.has(_id):
			continue
		var _obj: Dictionary = inRange[_rawId]
		if str(_obj.get("type", "")) == "npc":
			continue
		# 敌人 / 怪物不参与头顶提示：被挡就看不见，不给任何高亮或气泡。
		if IsEnemy(_obj):
			continue
		# 森林树是景物层铺满的：不挂“...”气泡（否则站在林子里满屏都是），
		# 交互提示走底栏的“可交互：树”，E / 点击照常能采。
		if str(_obj.get("type", "")) == "forestTree":
			continue
		# 采集类（树/石/矿/资源/宝箱）也不挂：它们没有“进入白圈才提示”的语义，
		# 挂在树冠上还会被当成旁边建筑的提示（用户 2026-11-13 截图反馈）。
		if IsHarvestable(_obj):
			continue
		_seen[_id] = true
		var _marker := Ensure(_id, "talk")
		PlaceStatic(_marker, _obj)
	for _rawId in markers.keys():
		if not _seen.has(str(_rawId)):
			Drop(str(_rawId))


## 对白层入口：给某个 NPC 挂一句文字泡泡（秒数到了自动消失）。
## tone 只影响边框颜色（angry/fear/happy/moved/calm），文字本身由对白层选。
func Say(id: String, text: String, seconds := 3.2, tone := "") -> void:
	if id.is_empty() or text.strip_edges().is_empty():
		return
	if layer == null or not is_instance_valid(layer):
		return
	DropSpeech(id)
	var _node := MakeSpeechNode(text, tone)
	layer.add_child(_node)
	speech[id] = {"node": _node, "left": maxf(seconds, 0.5), "phase": float(id.hash() % 1000) * 0.011}


## 每帧：对白泡泡跟随 token、到期/丢件收掉；被遮住/隐藏时泡泡仍在头顶（对白层自己决定要不要说）。
func TickSpeech(delta: float) -> void:
	for _rawId in speech.keys():
		var _id := str(_rawId)
		var _entry: Dictionary = speech[_id]
		_entry["left"] = float(_entry.get("left", 0.0)) - delta
		if float(_entry.get("left", 0.0)) <= 0.0:
			DropSpeech(_id)
			continue
		var _unit: Dictionary = npcUnits.get(_id, {})
		var _token := _unit.get("token") as Control
		var _node := _entry.get("node") as Control
		if _unit.is_empty() or _token == null or _node == null \
				or not is_instance_valid(_token) or not is_instance_valid(_node) \
				or bool(_unit.get("hidden", false)) or not _token.visible:
			DropSpeech(_id)
			continue
		var _zoom := float(zoom.call()) if zoom.is_valid() else 1.0
		var _inv := 1.0 / maxf(_zoom, 0.01)
		var _bob := sin(time * SPEECH_BOB_SPEED + float(_entry.get("phase", 0.0))) * 1.2 * _inv
		var _anchor := _token.position + Vector2(heroSize.x * 0.5, NPC_HEAD_Y)
		_node.pivot_offset = Vector2(_node.size.x * 0.5, _node.size.y)
		_node.scale = Vector2(_inv, _inv)
		_node.position = _anchor - _node.pivot_offset + Vector2(0.0, -BUBBLE_LIFT * _inv + _bob)
	# 两个 NPC 靠近时泡泡会撞在一起：在所有泡泡落位后统一做一次竖直堆叠。
	var _zoomNow := float(zoom.call()) if zoom.is_valid() else 1.0
	StackSpeech(_zoomNow)


## 对白泡泡互不遮挡：按屏幕矩形检测重叠，后放的往上叠，直到不再和已有泡泡相交。
## position 是 MapRoot 局部坐标，乘相机 zoom 后得到屏幕偏移；泡泡自身反向缩放，
## 屏幕上尺寸就是 node.size，因此用 node.position*zoom 和 node.size 做碰撞即可。
func StackSpeech(zoom: float) -> void:
	var _safeZoom := maxf(zoom, 0.01)
	var _placed: Array = []
	for _rawEntry in speech.values():
		if not (_rawEntry is Dictionary):
			continue
		var _node := (_rawEntry as Dictionary).get("node") as Control
		if _node == null or not is_instance_valid(_node):
			continue
		var _rect := Rect2(Vector2(_node.position.x, _node.position.y) * _safeZoom, _node.size)
		for _guard in range(8):
			var _moved := false
			for _rawOther in _placed:
				var _other: Rect2 = _rawOther
				if not _rect.intersects(_other):
					continue
				var _shiftPx := (_rect.position.y + _rect.size.y) - _other.position.y + 4.0
				if _shiftPx <= 0.0:
					continue
				_node.position.y -= _shiftPx / _safeZoom
				_rect.position.y -= _shiftPx
				_moved = true
			if not _moved:
				break
		_placed.append(_rect)


func DropSpeech(id: String) -> void:
	var _entry: Variant = speech.get(id, null)
	if _entry is Dictionary:
		var _node := (_entry as Dictionary).get("node")
		if _node != null and is_instance_valid(_node):
			(_node as Node).queue_free()
	speech.erase(id)


func MakeSpeechNode(text: String, tone: String) -> Control:
	var _root := Control.new()
	_root.name = "SpeechBubble"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.z_index = 1
	var _width := clampf(16.0 + minf(float(text.length()), SPEECH_MAX_CHARS_PER_LINE)
		* SPEECH_CHAR_WIDTH, SPEECH_MIN_WIDTH, SPEECH_MAX_WIDTH)
	var _lines := maxi(1, ceili(float(text.length()) / SPEECH_MAX_CHARS_PER_LINE))
	var _height := 10.0 + float(_lines) * SPEECH_LINE_HEIGHT
	_root.size = Vector2(_width, _height + SPEECH_TAIL_HEIGHT)
	var _border := ToneBorder(tone)
	var _panel := Panel.new()
	_panel.name = "Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.position = Vector2.ZERO
	_panel.size = Vector2(_width, _height)
	var _style := StyleBoxFlat.new()
	_style.bg_color = BUBBLE_BG
	_style.border_color = _border
	_style.set_border_width_all(2)
	_style.set_corner_radius_all(8)
	_style.shadow_color = Color(0.0, 0.0, 0.0, 0.26)
	_style.shadow_size = 3
	_style.shadow_offset = Vector2(0.0, 2.0)
	_panel.add_theme_stylebox_override("panel", _style)
	_root.add_child(_panel)
	var _tailOutline := Polygon2D.new()
	_tailOutline.polygon = PackedVector2Array([
		Vector2(-6.0, 0.0), Vector2(6.0, 0.0), Vector2(0.0, SPEECH_TAIL_HEIGHT)])
	_tailOutline.color = _border
	_tailOutline.position = Vector2(_width * 0.5, _height - 1.0)
	_root.add_child(_tailOutline)
	var _tailFill := Polygon2D.new()
	_tailFill.polygon = PackedVector2Array([
		Vector2(-3.8, 1.0), Vector2(3.8, 1.0), Vector2(0.0, 5.5)])
	_tailFill.color = BUBBLE_BG
	_tailFill.position = Vector2(_width * 0.5, _height - 1.0)
	_root.add_child(_tailFill)
	var _label := Label.new()
	_label.name = "SpeechText"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.position = Vector2(6.0, 4.0)
	_label.size = Vector2(_width - 12.0, _height - 8.0)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.text = text
	_label.add_theme_font_size_override("font_size", SPEECH_FONT_SIZE)
	_label.add_theme_color_override("font_color", TALK_TEXT)
	_label.add_theme_color_override("fontOutlineColor", Color(1.0, 1.0, 1.0, 0.85))
	_label.add_theme_constant_override("outline_size", 2)
	_root.add_child(_label)
	return _root


func ToneBorder(tone: String) -> Color:
	match tone:
		"angry":
			return Color(0.84, 0.26, 0.18, 0.95)
		"fear":
			return Color(0.52, 0.34, 0.72, 0.95)
		"happy":
			return Color(0.86, 0.62, 0.12, 0.95)
		"moved":
			return Color(0.82, 0.42, 0.52, 0.95)
		"calm":
			return Color(0.24, 0.54, 0.54, 0.95)
		_:
			return TALK_BORDER


func Clear() -> void:
	for _rawId in markers.keys():
		Drop(str(_rawId))
	markers.Clear()
	for _rawId in speech.keys():
		DropSpeech(str(_rawId))
	speech.Clear()
	if layer != null and is_instance_valid(layer):
		layer.queue_free()
	layer = null
	mapRoot = null


func QuestReady(unit: Dictionary, obj: Dictionary) -> bool:
	if not questOfNpc.is_valid() or not questAvailable.is_valid():
		return false
	var _questId := str(questOfNpc.call(obj))
	if _questId.is_empty() or not bool(questAvailable.call(_questId)):
		return false
	# 雾里的 NPC 不提前暴露“!”；走近揭雾后才亮。
	if explored.is_valid():
		var _cell: Vector2i = unit.get("cell", Vector2i(-1, -1))
		if _cell.x < 0 or not bool(explored.call(_cell)):
			return false
	return true


## 三种状态：quest“!” / talk“...” / both 两个并列。任务态远近都认，聊天气泡只认交互范围。
func KindOf(quest: bool, talk: bool) -> String:
	if quest and talk:
		return "both"
	if quest:
		return "quest"
	if talk:
		return "talk"
	return ""


func Ensure(id: String, kind: String) -> Dictionary:
	var _current: Variant = markers.get(id, null)
	if _current is Dictionary and str((_current as Dictionary).get("kind", "")) == kind:
		return _current
	Drop(id)
	var _node := MakeMarker(kind)
	if layer == null or not is_instance_valid(layer):
		_node.queue_free()
		return {}
	layer.add_child(_node)
	var _marker := {"node": _node, "kind": kind, "phase": float(id.hash() % 1000) * 0.017}
	markers[id] = _marker
	return _marker


func PlaceNpc(marker: Dictionary, unit: Dictionary, kind: String) -> void:
	var _node := marker.get("node") as Control
	var _token := unit.get("token") as Control
	if _node == null or _token == null or not is_instance_valid(_token):
		return
	var _anchor := _token.position + Vector2(heroSize.x * 0.5, NPC_HEAD_Y)
	Place(_node, _anchor, kind, float(marker.get("phase", 0.0)))


func PlaceStatic(marker: Dictionary, obj: Dictionary) -> void:
	var _node := marker.get("node") as Control
	if _node == null:
		return
	var _anchor := Vector2.ZERO
	if artRect.is_valid():
		var _rect: Rect2 = artRect.call(obj)
		if _rect.size.x > 0.0 and _rect.size.y > 0.0:
			_anchor = _rect.position + Vector2(_rect.size.x * 0.5, 0.0)
	if _anchor == Vector2.ZERO and cellCenter.is_valid():
		var _cell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
		if _cell.x >= 0:
			_anchor = cellCenter.call(_cell)
	if _anchor == Vector2.ZERO:
		return
	Place(_node, _anchor, "talk", float(marker.get("phase", 0.0)))


func Place(node: Control, anchor: Vector2, kind: String, phase: float) -> void:
	# 镜头缩放反向吃掉：气泡在屏幕上始终约 46×42 像素，不随 0.5 倍镜头缩成米粒。
	# 两气泡并列时整组宽度翻倍，轴心取整组中线，仍以 NPC 头顶为中心。
	var _zoom := float(zoom.call()) if zoom.is_valid() else 1.0
	var _inv := 1.0 / maxf(_zoom, 0.01)
	var _bob := sin(time * BOB_SPEED + phase) * (1.6 if kind == "talk" else 2.4) * _inv
	node.pivot_offset = Vector2(node.size.x * 0.5, BUBBLE_SIZE.y)
	node.scale = Vector2(_inv, _inv)
	node.position = anchor - node.pivot_offset + Vector2(0.0, -BUBBLE_LIFT * _inv + _bob)


func Drop(id: String) -> void:
	var _marker: Variant = markers.get(id, null)
	if _marker is Dictionary:
		var _node := (_marker as Dictionary).get("node")
		if _node != null and is_instance_valid(_node):
			(_node as Node).queue_free()
	markers.erase(id)


## 一个 NPC 的完整标记：单气泡，或两个独立气泡左右并排（“!”左、“...”右）。
## 并排只是外层给它们排位置；每个气泡都有自己的面板、尾巴和文字。
func MakeMarker(kind: String) -> Control:
	var _root := Control.new()
	_root.name = "Marker" + kind.capitalize()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if kind == "both":
		_root.size = Vector2(BUBBLE_SIZE.x * 2.0 + BUBBLE_GAP, BUBBLE_SIZE.y)
		var _quest := MakeBubble("quest")
		_quest.position = Vector2.ZERO
		_root.add_child(_quest)
		var _talk := MakeBubble("talk")
		_talk.position = Vector2(BUBBLE_SIZE.x + BUBBLE_GAP, 0.0)
		_root.add_child(_talk)
	else:
		_root.size = BUBBLE_SIZE
		_root.add_child(MakeBubble(kind))
	return _root


func MakeBubble(kind: String) -> Control:
	var _quest := kind == "quest"
	var _root := Control.new()
	_root.name = "BubbleQuest" if _quest else "BubbleTalk"
	_root.size = BUBBLE_SIZE
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var _border := QUEST_BORDER if _quest else TALK_BORDER
	var _panel := Panel.new()
	_panel.name = "Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.position = PANEL_RECT.position
	_panel.size = PANEL_RECT.size
	var _style := StyleBoxFlat.new()
	_style.bg_color = BUBBLE_BG
	_style.border_color = _border
	_style.set_border_width_all(2)
	_style.set_corner_radius_all(10)
	_style.shadow_color = Color(0.0, 0.0, 0.0, 0.28)
	_style.shadow_size = 3
	_style.shadow_offset = Vector2(0.0, 2.0)
	_panel.add_theme_stylebox_override("panel", _style)
	_root.add_child(_panel)
	# 小尾巴：外层深色边 + 内层米白，和气泡同色，看起来是一张完整聊天泡泡。
	var _tailOutline := Polygon2D.new()
	_tailOutline.polygon = PackedVector2Array([
		Vector2(-7.0, 0.0), Vector2(7.0, 0.0), Vector2(0.0, 9.0)])
	_tailOutline.color = _border
	_tailOutline.position = Vector2(BUBBLE_SIZE.x * 0.5, 31.0)
	_root.add_child(_tailOutline)
	var _tailFill := Polygon2D.new()
	_tailFill.polygon = PackedVector2Array([
		Vector2(-4.5, 1.2), Vector2(4.5, 1.2), Vector2(0.0, 7.0)])
	_tailFill.color = BUBBLE_BG
	_tailFill.position = Vector2(BUBBLE_SIZE.x * 0.5, 31.0)
	_root.add_child(_tailFill)
	var _label := Label.new()
	_label.name = "Text"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.position = PANEL_RECT.position
	_label.size = PANEL_RECT.size
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.text = "!" if _quest else "..."
	_label.add_theme_font_size_override("font_size", 24 if _quest else 17)
	_label.add_theme_color_override("font_color", QUEST_TEXT if _quest else TALK_TEXT)
	_root.add_child(_label)
	return _root


func IdOf(obj: Dictionary) -> String:
	var _id := str(obj.get("id", ""))
	if not _id.is_empty():
		return _id
	return "%s_%d_%d" % [str(obj.get("type", "")), int(obj.get("x", -1)), int(obj.get("y", -1))]


## 敌人一律不挂头顶提示：怪物、通用 enemy，以及将来网络游戏的敌对玩家
## （带 hostile 标记或 enemy/hostile 阵营）。活人 NPC 只认 type=npc。
func IsEnemy(obj: Dictionary) -> bool:
	var _type := str(obj.get("type", ""))
	if _type == "monster" or _type == "enemy" or _type == "mob":
		return true
	if bool(obj.get("hostile", false)):
		return true
	var _faction := str(obj.get("faction", ""))
	return _faction == "enemy" or _faction == "hostile"


## 采集类目标（树/石/矿/资源/宝箱）：不挂“...”气泡，走底栏提示 + 悬停提亮。
func IsHarvestable(obj: Dictionary) -> bool:
	var _type := str(obj.get("type", ""))
	if _type == "chest" or _type == "resource" or _type == "mine" \
			or _type == "rock" or _type == "mountain":
		return true
	if _type != "prop":
		return false
	var _variant := str(obj.get("variant", ""))
	return MODEL_DEFINE.TREE_PROPS.has(_variant) \
		or MODEL_DEFINE.ROCK_FOOTPRINT_PROPS.has(_variant)
