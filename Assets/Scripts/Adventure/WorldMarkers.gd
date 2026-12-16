extends RefCounted

# 世界头顶气泡层,给 NPC 画任务感叹号和交互省略号气泡,也给可交互对象画文字气泡 .

# 冒险模型定义脚本,用来查询树木和岩石的 prop 名称集合 .
const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

# 头顶标记层的节点名 .
const LAYER_NAME := "WorldInteractMarkers"
# 单个气泡控件的尺寸 .
const BUBBLE_SIZE := Vector2(46.0, 42.0)
# 两个独立气泡并排时的水平间距 .
const BUBBLE_GAP := 6.0
# 气泡内面板相对控件的位置和尺寸 .
const PANEL_RECT := Rect2(Vector2(2.0, 0.0), Vector2(42.0, 32.0))
# NPC 头顶落点,token 顶边再往下一点,气泡底边压在发际线上方 .
const NPC_HEAD_Y := 34.0
# 气泡相对锚点整体向上抬起的距离 .
const BUBBLE_LIFT := 4.0
# 气泡上下浮动的角速度 .
const BOB_SPEED := 2.1

# 气泡背景的米白色 .
const BUBBLE_BG := Color(0.98, 0.95, 0.86, 0.97)
# 普通交互气泡的深色边框 .
const TALK_BORDER := Color(0.30, 0.24, 0.16, 0.92)
# 普通交互气泡的文字颜色 .
const TALK_TEXT := Color(0.22, 0.20, 0.16, 1.0)
# 任务气泡的金色边框 .
const QUEST_BORDER := Color(1.0, 0.76, 0.18, 1.0)
# 任务气泡的文字颜色 .
const QUEST_TEXT := Color(0.70, 0.46, 0.02, 1.0)

# 对白泡泡的字号,台词由行为图在运行时提供,不写死在脚本里 .
const SPEECH_FONT_SIZE := 13
# 对白每行最多的字符数 .
const SPEECH_MAX_CHARS_PER_LINE := 13.0
# 对白每个字符的估算宽度 .
const SPEECH_CHAR_WIDTH := 13.0
# 对白气泡的最小宽度 .
const SPEECH_MIN_WIDTH := 84.0
# 对白气泡的最大宽度 .
const SPEECH_MAX_WIDTH := 200.0
# 对白每行的高度 .
const SPEECH_LINE_HEIGHT := 17.0
# 对白气泡小尾巴的高度 .
const SPEECH_TAIL_HEIGHT := 7.0
# 对白气泡上下浮动的角速度 .
const SPEECH_BOB_SPEED := 1.7

# 地图根节点,标记层会挂到它下面 .
var MapRoot: Node = null
# NPC 单位表,按编号取单位数据 .
var NpcUnits: Dictionary = {}
# 回调,按对象取绘制矩形 .
var artRect: Callable
# 回调,把格坐标换算成屏幕中心点 .
var cellCenter: Callable
# 回调,按对象取它关联的任务编号 .
var questOfNpc: Callable
# 回调,查询任务当前是否可接 .
var questAvailable: Callable
# 回调,查询某个格是否已探索 .
var explored: Callable
# 回调,取当前镜头缩放倍数 .
var zoom: Callable
# 英雄尺寸,用来算 NPC 头顶锚点 .
var HeroSize := Vector2(150.0, 176.0)
# 承载所有头顶标记的控件层 .
var layer: Control = null
# 当前头顶标记表,编号对应节点,类型和相位 .
var markers: Dictionary = {}
# 当前对白泡泡表,编号对应节点,剩余秒数和相位 .
var speech: Dictionary = {}
# 累计时间,用来驱动气泡上下浮动 .
var time := 0.0


# 装配标记层,保存回调并创建独立控件层 .
func Setup(mapRoot: Node, npcUnits: Dictionary, artRect: Callable, cellCenter: Callable,
		questOfNpc: Callable, questAvailable: Callable, explored: Callable,
		zoom: Callable, heroSize: Vector2, layerZ: int) -> void:
	self.MapRoot = mapRoot
	self.NpcUnits = npcUnits
	self.artRect = artRect
	# 保存定位和查询用的回调 .
	self.cellCenter = cellCenter
	self.questOfNpc = questOfNpc
	self.questAvailable = questAvailable
	self.explored = explored
	self.zoom = zoom
	self.HeroSize = heroSize
	# 创建独立层并挂到地图根节点下 .
	layer = Control.new()
	layer.name = LAYER_NAME
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.z_index = layerZ
	if self.MapRoot != null:
		self.MapRoot.add_child(layer)


# 每帧刷新头顶标记,NPC 先看任务再看交互范围,两者都成立就并列显示,其他可交互对象给省略号气泡 .
func Tick(delta: float, inRange: Dictionary) -> void:
	if layer == null or not is_instance_valid(layer):
		return
	time += delta
	TickSpeech(delta)
	# 记录本帧仍然有效的标记编号 .
	var _seen: Dictionary = {}
	# 遍历所有 NPC 单位,逐个决定头顶标记 .
	for _rawKey in NpcUnits.keys():
		# 当前 NPC 单位数据 .
		var _unit: Dictionary = NpcUnits[_rawKey]
		# NPC 对应的对象数据 .
		var _obj: Dictionary = _unit.get("obj", {})
		# NPC 的场景节点,用来取头顶位置和可见性 .
		var _token := _unit.get("token") as Control
		if _obj.is_empty() or _token == null or not is_instance_valid(_token):
			continue
		# 当前 NPC 的稳定编号 .
		var _id := IdOf(_obj)
		if IsEnemy(_obj):
			Drop(_id)
			continue
		# 进屋隐藏,角色 token 不可见时,感叹号,省略号和文字泡泡全部收掉 .
		if bool(_unit.get("hidden", false)) or not _token.visible:
			Drop(_id)
			DropSpeech(_id)
			continue
		# 正在说话时文字泡泡优先,收起感叹号和省略号图标,避免叠在一起 .
		# 对话另一方的省略号也一并收起,一个人说话时对面的人不要还顶着交互泡泡 .
		var _socialPartner := str(_unit.get("socialPartner", ""))
		if speech.has(_id) or (not _socialPartner.is_empty() and speech.has(_socialPartner)):
			Drop(_id)
			continue
		# 按任务可接和是否在交互范围内算出标记类型 .
		var _kind := KindOf(QuestReady(_unit, _obj), inRange.has(_id))
		if _kind.is_empty():
			Drop(_id)
			continue
		_seen[_id] = true
		# 确保对应类型的标记节点存在 .
		var _marker := Ensure(_id, _kind)
		PlaceNpc(_marker, _unit, _kind)
	# 遍历交互范围内的对象,补上非 NPC 的头顶气泡 .
	for _rawId in inRange.keys():
		# 当前对象的编号 .
		var _id := str(_rawId)
		if _seen.has(_id):
			continue
		# 当前交互范围内的对象数据 .
		var _obj: Dictionary = inRange[_rawId]
		if str(_obj.get("type", "")) == "npc":
			continue
		# 敌人和怪物不参与头顶提示,被挡就看不见,不给任何高亮或气泡 .
		if IsEnemy(_obj):
			continue
		# 森林树是景物层铺满的,不挂省略号气泡,否则站在林子里满屏都是,
		# 交互提示走底栏的可交互说明,按键或点击照常能采 .
		if str(_obj.get("type", "")) == "forestTree":
			continue
		# 树，石头，矿，资源和宝箱这些采集物也不挂，它们没有"进了白圈才提示"的规则。
		# 挂在树冠上还会被当成旁边建筑的提示 .
		if IsHarvestable(_obj):
			continue
		_seen[_id] = true
		# 确保这个对象有普通交互气泡 .
		var _marker := Ensure(_id, "talk")
		PlaceStatic(_marker, _obj)
	# 清理本帧没有再出现的旧标记 .
	for _rawId in markers.keys():
		if not _seen.has(str(_rawId)):
			Drop(str(_rawId))


# 对白层入口,给某个 NPC 挂一句文字泡泡,秒数到了自动消失 .
func Say(id: String, text: String, seconds := 3.2, tone := "") -> void:
	if id.is_empty() or text.strip_edges().is_empty():
		return
	if layer == null or not is_instance_valid(layer):
		return
	DropSpeech(id)
	# 创建文字气泡节点 .
	var _node := MakeSpeechNode(text, tone)
	layer.add_child(_node)
	speech[id] = {"node": _node, "left": maxf(seconds, 0.5), "phase": float(id.hash() % 1000) * 0.011}


# 每帧更新对白泡泡,跟随 token,到期或单位消失时收掉 .
func TickSpeech(delta: float) -> void:
	# 遍历所有对白泡泡,更新位置和倒计时 .
	for _rawId in speech.keys():
		# 当前对白泡泡的编号 .
		var _id := str(_rawId)
		# 当前对白泡泡的记录 .
		var _entry: Dictionary = speech[_id]
		_entry["left"] = float(_entry.get("left", 0.0)) - delta
		if float(_entry.get("left", 0.0)) <= 0.0:
			DropSpeech(_id)
			continue
		# 对白所属的 NPC 单位数据 .
		var _unit: Dictionary = NpcUnits.get(_id, {})
		# 对白所属 NPC 的场景节点 .
		var _token := _unit.get("token") as Control
		# 对白泡泡的界面节点 .
		var _node := _entry.get("node") as Control
		if _unit.is_empty() or _token == null or _node == null \
				or not is_instance_valid(_token) or not is_instance_valid(_node) \
				or bool(_unit.get("hidden", false)) or not _token.visible:
			DropSpeech(_id)
			continue
		# 当前镜头缩放,取不到时按一倍处理 .
		var _zoom := float(zoom.call()) if zoom.is_valid() else 1.0
		# 缩放倒数,用来抵消镜头缩放 .
		var _inv := 1.0 / maxf(_zoom, 0.01)
		# 当前帧的上下浮动偏移 .
		var _bob := sin(time * SPEECH_BOB_SPEED + float(_entry.get("phase", 0.0))) * 1.2 * _inv
		# 对白泡泡的锚点,取 NPC 头顶 .
		var _anchor := _token.position + Vector2(HeroSize.x * 0.5, NPC_HEAD_Y)
		_node.pivot_offset = Vector2(_node.size.x * 0.5, _node.size.y)
		_node.scale = Vector2(_inv, _inv)
		_node.position = _anchor - _node.pivot_offset + Vector2(0.0, -BUBBLE_LIFT * _inv + _bob)
	# 两个 NPC 靠近时泡泡会撞在一起,在所有泡泡落位后统一做一次竖直堆叠 .
	var _zoomNow := float(zoom.call()) if zoom.is_valid() else 1.0
	StackSpeech(_zoomNow)


# 对白泡泡互不遮挡,按屏幕矩形检测重叠,后放的往上叠,直到不再和已有泡泡相交 .
func StackSpeech(zoomValue: float) -> void:
	# 防除零后的安全缩放值 .
	var _safeZoom := maxf(zoomValue, 0.01)
	# 已经放好位置的气泡屏幕矩形 .
	var _placed: Array = []
	# 遍历每个对白泡泡,计算它的屏幕矩形并避让 .
	for _rawEntry in speech.values():
		if not (_rawEntry is Dictionary):
			continue
		# 当前对白泡泡的界面节点 .
		var _node := (_rawEntry as Dictionary).get("node") as Control
		if _node == null or not is_instance_valid(_node):
			continue
		# 当前气泡的屏幕矩形 .
		var _rect := Rect2(Vector2(_node.position.x, _node.position.y) * _safeZoom, _node.size)
		# 最多尝试八次上移,防止无限循环 .
		for _guard in range(8):
			# 这一帧有没有和已有气泡相交并移动过。
			var _moved := false
			# 和已经放好的每个气泡比较 .
			for _rawOther in _placed:
				# 已放好的气泡矩形 .
				var _other: Rect2 = _rawOther
				if not _rect.intersects(_other):
					continue
				# 把当前气泡底边抬到对方顶边上方的距离 .
				var _shiftPx := (_rect.position.y + _rect.size.y) - _other.position.y + 4.0
				if _shiftPx <= 0.0:
					continue
				_node.position.y -= _shiftPx / _safeZoom
				_rect.position.y -= _shiftPx
				_moved = true
			if not _moved:
				break
		_placed.append(_rect)


# 移除某个编号的对白泡泡节点 .
func DropSpeech(id: String) -> void:
	# 按编号取对白泡泡记录 .
	var _entry: Variant = speech.get(id, null)
	if _entry is Dictionary:
		# 对白泡泡的界面节点 .
		var _node := (_entry as Dictionary).get("node")
		if _node != null and is_instance_valid(_node):
			(_node as Node).queue_free()
	speech.erase(id)


# 创建对白文字气泡节点,按文字长度算宽高,再画背景,尾巴和文字 .
func MakeSpeechNode(text: String, tone: String) -> Control:
	# 对白气泡的根控件 .
	var _root := Control.new()
	_root.name = "SpeechBubble"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.z_index = 1
	# 按文字长度估算气泡宽度,并限制在最小和最大宽度之间 .
	var _width := clampf(16.0 + minf(float(text.length()), SPEECH_MAX_CHARS_PER_LINE)
		* SPEECH_CHAR_WIDTH, SPEECH_MIN_WIDTH, SPEECH_MAX_WIDTH)
	# 按每行最多字符数估算行数 .
	var _lines := maxi(1, ceili(float(text.length()) / SPEECH_MAX_CHARS_PER_LINE))
	# 按行数算出气泡主体高度 .
	var _height := 10.0 + float(_lines) * SPEECH_LINE_HEIGHT
	_root.size = Vector2(_width, _height + SPEECH_TAIL_HEIGHT)
	# 按语气取气泡边框色 .
	var _border := ToneBorder(tone)
	# 气泡背景面板 .
	var _panel := Panel.new()
	_panel.name = "Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.position = Vector2.ZERO
	_panel.size = Vector2(_width, _height)
	# 气泡背景样式,米白底,圆角,边框和阴影 .
	var _style := StyleBoxFlat.new()
	_style.bg_color = BUBBLE_BG
	_style.border_color = _border
	_style.set_border_width_all(2)
	_style.set_corner_radius_all(8)
	# 设置阴影颜色,大小和偏移,让气泡有轻微立体感 .
	_style.shadow_color = Color(0.0, 0.0, 0.0, 0.26)
	_style.shadow_size = 3
	_style.shadow_offset = Vector2(0.0, 2.0)
	_panel.add_theme_stylebox_override("panel", _style)
	_root.add_child(_panel)
	# 气泡尾巴的外层深色三角形 .
	var _tailOutline := Polygon2D.new()
	_tailOutline.polygon = PackedVector2Array([
		Vector2(-6.0, 0.0), Vector2(6.0, 0.0), Vector2(0.0, SPEECH_TAIL_HEIGHT)])
	_tailOutline.color = _border
	_tailOutline.position = Vector2(_width * 0.5, _height - 1.0)
	_root.add_child(_tailOutline)
	# 气泡尾巴的内层米白三角形 .
	var _tailFill := Polygon2D.new()
	_tailFill.polygon = PackedVector2Array([
		Vector2(-3.8, 1.0), Vector2(3.8, 1.0), Vector2(0.0, 5.5)])
	_tailFill.color = BUBBLE_BG
	_tailFill.position = Vector2(_width * 0.5, _height - 1.0)
	_root.add_child(_tailFill)
	# 显示对白文字的标签 .
	var _label := Label.new()
	_label.name = "SpeechText"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.position = Vector2(6.0, 4.0)
	_label.size = Vector2(_width - 12.0, _height - 8.0)
	# 文字在标签内水平居中并垂直居中,过长时自动换行 .
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.text = text
	_label.add_theme_font_size_override("font_size", SPEECH_FONT_SIZE)
	# 设置文字颜色,描边色和描边宽度 .
	_label.add_theme_color_override("font_color", TALK_TEXT)
	_label.add_theme_color_override("font_outline_color", Color(1.0, 1.0, 1.0, 0.85))
	_label.add_theme_constant_override("outline_size", 2)
	_root.add_child(_label)
	return _root


# 按语气取对白气泡的边框色,未知语气用默认边框 .
func ToneBorder(tone: String) -> Color:
	match tone:
		"angry":
			return Color(0.84, 0.26, 0.18, 0.95)
		"fear":
			return Color(0.52, 0.34, 0.72, 0.95)
		"happy":
			return Color(0.86, 0.62, 0.12, 0.95)
		"moved":
			# 感动和冷静等语气各有专属边框色,未知语气走默认色 .
			return Color(0.82, 0.42, 0.52, 0.95)
		"calm":
			return Color(0.24, 0.54, 0.54, 0.95)
		_:
			return TALK_BORDER


# 清空全部标记和对白泡泡,并释放控件层 .
func Clear() -> void:
	# 先移除所有头顶标记 .
	for _rawId in markers.keys():
		Drop(str(_rawId))
	markers.clear()
	# 再移除所有对白泡泡 .
	for _rawId in speech.keys():
		DropSpeech(str(_rawId))
	speech.clear()
	if layer != null and is_instance_valid(layer):
		layer.queue_free()
	layer = null
	MapRoot = null


# 判断 NPC 的任务是否可接,并且它所在格已探索 .
func QuestReady(unit: Dictionary, obj: Dictionary) -> bool:
	if not questOfNpc.is_valid() or not questAvailable.is_valid():
		return false
	# 取对象关联的任务编号 .
	var _questId := str(questOfNpc.call(obj))
	if _questId.is_empty() or not bool(questAvailable.call(_questId)):
		return false
	# 雾里的 NPC 不提前暴露感叹号,走近揭雾后才亮 .
	if explored.is_valid():
		# NPC 所在格坐标 .
		var _cell: Vector2i = unit.get("cell", Vector2i(-1, -1))
		if _cell.x < 0 or not bool(explored.call(_cell)):
			return false
	return true


# 把任务和交互两个条件组合成标记类型,分别对应任务,交互,并列和无标记 .
func KindOf(quest: bool, talk: bool) -> String:
	if quest and talk:
		return "both"
	if quest:
		return "quest"
	if talk:
		return "talk"
	return ""


# 确保某个编号有指定类型的标记节点,类型变化时重建 .
func Ensure(id: String, kind: String) -> Dictionary:
	# 按编号取现有标记记录 .
	var _current: Variant = markers.get(id, null)
	if _current is Dictionary and str((_current as Dictionary).get("kind", "")) == kind:
		return _current
	Drop(id)
	# 新建对应类型的标记节点 .
	var _node := MakeMarker(kind)
	if layer == null or not is_instance_valid(layer):
		_node.queue_free()
		return {}
	layer.add_child(_node)
	# 记录节点,类型和由编号散列得到的相位 .
	var _marker := {"node": _node, "kind": kind, "phase": float(id.hash() % 1000) * 0.017}
	markers[id] = _marker
	return _marker


# 把 NPC 标记放到它头顶锚点上 .
func PlaceNpc(marker: Dictionary, unit: Dictionary, kind: String) -> void:
	# 标记的界面节点 .
	var _node := marker.get("node") as Control
	# NPC 的场景节点 .
	var _token := unit.get("token") as Control
	if _node == null or _token == null or not is_instance_valid(_token):
		return
	# NPC 头顶锚点 .
	var _anchor := _token.position + Vector2(HeroSize.x * 0.5, NPC_HEAD_Y)
	Place(_node, _anchor, kind, float(marker.get("phase", 0.0)))


# 把静态对象标记放到绘制矩形顶部中心,取不到时退回格中心 .
func PlaceStatic(marker: Dictionary, obj: Dictionary) -> void:
	# 标记的界面节点 .
	var _node := marker.get("node") as Control
	if _node == null:
		return
	# 静态对象的锚点,默认无效 .
	var _anchor := Vector2.ZERO
	if artRect.is_valid():
		# 对象在场景里的绘制矩形 .
		var _rect: Rect2 = artRect.call(obj)
		if _rect.size.x > 0.0 and _rect.size.y > 0.0:
			_anchor = _rect.position + Vector2(_rect.size.x * 0.5, 0.0)
	if _anchor == Vector2.ZERO and cellCenter.is_valid():
		# 对象所在格坐标 .
		var _cell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
		if _cell.x >= 0:
			_anchor = cellCenter.call(_cell)
	if _anchor == Vector2.ZERO:
		return
	Place(_node, _anchor, "talk", float(marker.get("phase", 0.0)))


# 设置气泡节点的缩放,轴心和位置,并叠加随时间起伏的偏移 .
func Place(node: Control, anchor: Vector2, kind: String, phase: float) -> void:
	# 镜头缩放反向抵消,气泡在屏幕上始终约 46 乘 42 像素,不随镜头缩小成米粒 .
	# 两气泡并列时整组宽度翻倍,轴心取整组中线,仍以 NPC 头顶为中心 .
	var _zoom := float(zoom.call()) if zoom.is_valid() else 1.0
	# 缩放倒数,用来抵消镜头缩放 .
	var _inv := 1.0 / maxf(_zoom, 0.01)
	# 当前帧的上下浮动偏移,交互气泡幅度稍大 .
	var _bob := sin(time * BOB_SPEED + phase) * (1.6 if kind == "talk" else 2.4) * _inv
	node.pivot_offset = Vector2(node.size.x * 0.5, BUBBLE_SIZE.y)
	node.scale = Vector2(_inv, _inv)
	node.position = anchor - node.pivot_offset + Vector2(0.0, -BUBBLE_LIFT * _inv + _bob)


# 移除某个编号的头顶标记节点 .
func Drop(id: String) -> void:
	# 按编号取现有标记记录 .
	var _marker: Variant = markers.get(id, null)
	if _marker is Dictionary:
		# 标记的界面节点 .
		var _node := (_marker as Dictionary).get("node")
		if _node != null and is_instance_valid(_node):
			(_node as Node).queue_free()
	markers.erase(id)


# 一个 NPC 的完整标记,单气泡,或者两个独立气泡左右并排,任务在左交互在右 .
func MakeMarker(kind: String) -> Control:
	# 标记的根控件 .
	var _root := Control.new()
	_root.name = "Marker" + kind.capitalize()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if kind == "both":
		_root.size = Vector2(BUBBLE_SIZE.x * 2.0 + BUBBLE_GAP, BUBBLE_SIZE.y)
		# 左侧的任务气泡 .
		var _quest := MakeBubble("quest")
		_quest.position = Vector2.ZERO
		_root.add_child(_quest)
		# 右侧的交互气泡 .
		var _talk := MakeBubble("talk")
		_talk.position = Vector2(BUBBLE_SIZE.x + BUBBLE_GAP, 0.0)
		_root.add_child(_talk)
	else:
		_root.size = BUBBLE_SIZE
		_root.add_child(MakeBubble(kind))
	return _root


# 创建单个气泡,包含面板,小尾巴和文字符号 .
func MakeBubble(kind: String) -> Control:
	# 是否是任务气泡 .
	var _quest := kind == "quest"
	# 单个气泡的根控件 .
	var _root := Control.new()
	_root.name = "BubbleQuest" if _quest else "BubbleTalk"
	_root.size = BUBBLE_SIZE
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 任务气泡用金色边框,否则用普通深色边框 .
	var _border := QUEST_BORDER if _quest else TALK_BORDER
	# 气泡背景面板 .
	var _panel := Panel.new()
	_panel.name = "Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.position = PANEL_RECT.position
	_panel.size = PANEL_RECT.size
	# 气泡背景样式,米白底,圆角,边框和阴影 .
	var _style := StyleBoxFlat.new()
	_style.bg_color = BUBBLE_BG
	_style.border_color = _border
	_style.set_border_width_all(2)
	_style.set_corner_radius_all(10)
	# 设置阴影颜色,大小和偏移,让气泡有轻微立体感 .
	_style.shadow_color = Color(0.0, 0.0, 0.0, 0.28)
	_style.shadow_size = 3
	_style.shadow_offset = Vector2(0.0, 2.0)
	_panel.add_theme_stylebox_override("panel", _style)
	_root.add_child(_panel)
	# 小尾巴由外层深色边和内层米白组成,和气泡同色,看起来是一张完整聊天泡泡 .
	var _tailOutline := Polygon2D.new()
	_tailOutline.polygon = PackedVector2Array([
		Vector2(-7.0, 0.0), Vector2(7.0, 0.0), Vector2(0.0, 9.0)])
	_tailOutline.color = _border
	_tailOutline.position = Vector2(BUBBLE_SIZE.x * 0.5, 31.0)
	_root.add_child(_tailOutline)
	# 气泡尾巴的内层米白三角形 .
	var _tailFill := Polygon2D.new()
	_tailFill.polygon = PackedVector2Array([
		Vector2(-4.5, 1.2), Vector2(4.5, 1.2), Vector2(0.0, 7.0)])
	_tailFill.color = BUBBLE_BG
	_tailFill.position = Vector2(BUBBLE_SIZE.x * 0.5, 31.0)
	_root.add_child(_tailFill)
	# 显示感叹号或省略号的标签 .
	var _label := Label.new()
	_label.name = "Text"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.position = PANEL_RECT.position
	_label.size = PANEL_RECT.size
	# 文字在标签内水平居中并垂直居中 .
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.text = "!" if _quest else "..."
	# 按气泡类型设置字号和文字颜色 .
	_label.add_theme_font_size_override("font_size", 24 if _quest else 17)
	_label.add_theme_color_override("font_color", QUEST_TEXT if _quest else TALK_TEXT)
	_root.add_child(_label)
	return _root


# 取对象编号,没有编号时用类型和坐标拼一个 .
func IdOf(obj: Dictionary) -> String:
	# 对象自带的编号 .
	var _id := str(obj.get("id", ""))
	if not _id.is_empty():
		return _id
	return "%s_%d_%d" % [str(obj.get("type", "")), int(obj.get("x", -1)), int(obj.get("y", -1))]


# 敌人一律不挂头顶提示,包括怪物,通用 enemy 和敌对玩家,带 hostile 标记或 enemy,hostile 阵营 .
func IsEnemy(obj: Dictionary) -> bool:
	# 对象类型 .
	var _type := str(obj.get("type", ""))
	if _type == "monster" or _type == "enemy" or _type == "mob":
		return true
	if bool(obj.get("hostile", false)):
		return true
	# 对象阵营 .
	var _faction := str(obj.get("faction", ""))
	return _faction == "enemy" or _faction == "hostile"


# 采集类目标如树,石,矿,资源和宝箱不挂省略号气泡,走底栏提示和悬停提亮 .
func IsHarvestable(obj: Dictionary) -> bool:
	# 对象类型 .
	var _type := str(obj.get("type", ""))
	if _type == "chest" or _type == "resource" or _type == "mine" \
			or _type == "rock" or _type == "mountain":
		return true
	if _type != "prop":
		return false
	# 对象的 prop 变体名 .
	var _variant := str(obj.get("variant", ""))
	return MODEL_DEFINE.TREE_PROPS.has(_variant) \
		or MODEL_DEFINE.ROCK_FOOTPRINT_PROPS.has(_variant)
