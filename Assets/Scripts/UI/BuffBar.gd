extends ScrollContainer

# 世界 HUD 增益区 , 时钟右侧到小地图左侧, 图标悬停弹出名字/描述/剩余时间 .
# 只读 MetaMgr 的 ActiveBuffs, 不持有增益状态, 数据源可注入 Callable .

# 图标边长 .
const ICON_SIZE := 40.0
# 槽位间距 .
const SLOT_GAP := 6
# 详情框宽度 .
const DETAIL_WIDTH := 300.0
# 详情框最小高度 .
const DETAIL_MIN_HEIGHT := 44.0
# 详情行高 .
const DETAIL_LINE_HEIGHT := 20.0
# 详情内边距 .
const DETAIL_PADDING := 10.0

# 数据源, 返回增益数组 .
var provider: Callable = Callable()
# 增益 id 到槽位节点 .
var slots: Dictionary = {}
# 流式换行容器 .
var flow: HFlowContainer = null
# 详情框本体 .
var detail: PanelContainer = null
# 详情名字标签 .
var detailName: Label = null
# 详情描述标签 .
var detailDesc: Label = null
# 详情剩余时间标签 .
var detailTime: Label = null
# 当前悬停的增益 id .
var hoverId := ""

# 图标加载器, 走资源网关 .
@onready var iconLoader: Callable = func(iconName: String) -> Texture2D:
	if Kernel.Assets != null:
		return Kernel.Assets.LoadIcon(iconName)
	return null


# 建流式容器并挂详情框 .
func _ready() -> void:
	# 不显示框架结构 , 无边框/底/滚动条 .
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# 保留滚动能力但不画滚动条 .
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	mouse_filter = Control.MOUSE_FILTER_PASS
	flow = HFlowContainer.new()
	flow.name = "Flow"
	flow.mouse_filter = Control.MOUSE_FILTER_PASS
	flow.add_theme_constant_override("h_separation", SLOT_GAP)
	flow.add_theme_constant_override("v_separation", SLOT_GAP)
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(flow)
	# 滚动区不会给子节点撑宽, 手动把宽度灌给流式容器 .
	resized.connect(SyncFlowWidth)
	SyncFlowWidth()
	BuildDetail()


# 滚动区宽度同步给流式容器, 保证换行宽度正确 .
func SyncFlowWidth() -> void:
	if flow == null:
		return
	flow.custom_minimum_size = Vector2(size.x, 0.0)


# 注入数据源, 返回 [{id, name, desc, icon, remain, total}] .
func SetBuffProvider(providerCallable: Callable) -> void:
	provider = providerCallable
	Refresh()


# 取当前增益数组, 来源优先注入的数据源 .
func Buffs() -> Array:
	if provider.is_valid():
		# 调数据源取原始增益数据 .
		var _raw: Variant = provider.call()
		return _raw if _raw is Array else []
	if MetaMgr.Instance == null:
		return []
	return MetaMgr.Instance.ActiveBuffs()


# 每帧刷新槽位与详情倒计时 .
func _process(_delta: float) -> void:
	Refresh()
	if detail != null and detail.visible and not hoverId.is_empty():
		UpdateDetail(FindBuff(hoverId))


# 重建槽位集合, 处理新增与到期 .
func Refresh() -> void:
	if flow == null:
		return
	# 当前增益数组 .
	var _buffs: Array = Buffs()
	# 这一帧还活着的增益 id 集合。
	var _alive: Dictionary = {}
	# 遍历增益并维护槽位 .
	for _raw in _buffs:
		if not (_raw is Dictionary):
			continue
		# 当前增益数据 .
		var _buff: Dictionary = _raw
		# 增益 id .
		var _buffId := str(_buff.get("id", ""))
		if _buffId.is_empty():
			continue
		# 剩余秒数 .
		var _remain := float(_buff.get("remain", 0.0))
		if _remain <= 0.0:
			continue
		_alive[_buffId] = true
		# 已有槽位或新建 .
		var _slot: Control = slots.get(_buffId)
		if _slot == null or not is_instance_valid(_slot):
			_slot = MakeSlot(_buffId, _buff)
			slots[_buffId] = _slot
		UpdateSlot(_slot, _buff)
	# 回收已到期的槽位 .
	for _buffId in slots.keys():
		if _alive.has(_buffId):
			continue
		# 待回收槽位节点 .
		var _slot: Control = slots[_buffId]
		if _slot != null and is_instance_valid(_slot):
			_slot.free()
		slots.erase(_buffId)
		if hoverId == _buffId:
			HideDetail()


# 新建一个增益槽位 .
func MakeSlot(buffId: String, buff: Dictionary) -> Control:
	# 槽位面板本体 .
	var _slot := PanelContainer.new()
	_slot.name = "Buff_" + buffId
	_slot.mouse_filter = Control.MOUSE_FILTER_STOP
	_slot.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	# 槽位边框与底色样式 .
	var _style := StyleBoxFlat.new()
	_style.bg_color = Color(0.05, 0.06, 0.09, 0.78)
	_style.border_color = Color(0.42, 0.36, 0.22, 0.95)
	_style.set_border_width_all(2)
	_style.set_corner_radius_all(6)
	_slot.add_theme_stylebox_override("panel", _style)
	_slot.clip_contents = true
	_slot.mouse_entered.connect(func() -> void: ShowDetail(buffId))
	_slot.mouse_exited.connect(func() -> void: HideDetail())

	# 槽位图标 .
	var _icon := TextureRect.new()
	_icon.name = "Icon"
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icon.texture = iconLoader.call(str(buff.get("icon", "")))
	_slot.add_child(_icon)

	# 槽位倒计时标签 .
	var _time := Label.new()
	_time.name = "Time"
	_time.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_time.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_time.offset_top = -18.0
	_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_time.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# 倒计时用小号白字加描边 .
	_time.add_theme_font_size_override("font_size", 12)
	_time.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
	_time.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_time.add_theme_constant_override("outline_size", 3)
	_slot.add_child(_time)

	flow.add_child(_slot)
	return _slot


# 更新槽位图标与倒计时文本 .
func UpdateSlot(slot: Control, buff: Dictionary) -> void:
	# 槽位下的图标节点 .
	var _icon := slot.get_node_or_null("Icon") as TextureRect
	if _icon != null and _icon.texture == null:
		# 迟到的图标贴图 .
		var _loaded: Texture2D = iconLoader.call(str(buff.get("icon", "")))
		if _loaded != null:
			_icon.texture = _loaded
	# 槽位下的倒计时标签 .
	var _time := slot.get_node_or_null("Time") as Label
	if _time != null:
		_time.text = FormatRemain(float(buff.get("remain", 0.0)))


# 构建详情框结构 .
func BuildDetail() -> void:
	detail = PanelContainer.new()
	detail.name = "BuffDetail"
	detail.visible = false
	detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail.z_index = 4095
	detail.custom_minimum_size = Vector2(DETAIL_WIDTH, DETAIL_MIN_HEIGHT)
	# 详情框底色与边框 .
	var _style := StyleBoxFlat.new()
	_style.bg_color = Color(0.06, 0.07, 0.10, 0.96)
	_style.border_color = Color(0.45, 0.39, 0.24, 0.95)
	_style.set_border_width_all(1)
	# 四周留出详情内边距 .
	_style.content_margin_left = DETAIL_PADDING
	_style.content_margin_top = DETAIL_PADDING
	_style.content_margin_right = DETAIL_PADDING
	_style.content_margin_bottom = DETAIL_PADDING
	_style.set_corner_radius_all(6)
	detail.add_theme_stylebox_override("panel", _style)

	# 详情内容纵向容器 .
	var _box := VBoxContainer.new()
	_box.name = "Box"
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", 4)
	detail.add_child(_box)

	detailName = Label.new()
	detailName.name = "Name"
	detailName.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detailName.add_theme_font_size_override("font_size", 16)
	detailName.add_theme_color_override("font_color", Color(0.95, 0.88, 0.70))
	_box.add_child(detailName)

	detailTime = Label.new()
	detailTime.name = "Remain"
	detailTime.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detailTime.add_theme_font_size_override("font_size", 13)
	detailTime.add_theme_color_override("font_color", Color(0.72, 0.88, 0.78))
	_box.add_child(detailTime)

	detailDesc = Label.new()
	detailDesc.name = "Desc"
	detailDesc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detailDesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detailDesc.custom_minimum_size = Vector2(DETAIL_WIDTH - DETAIL_PADDING * 2.0, DETAIL_LINE_HEIGHT * 2.0)
	detailDesc.add_theme_font_size_override("font_size", 13)
	detailDesc.add_theme_color_override("font_color", Color(0.88, 0.89, 0.86))
	_box.add_child(detailDesc)

	# 详情框要挂到 HUD 根上, 滚动区会裁剪内容 .
	EnsureDetailHost()


# 详情框挂到 HUD 根, 已挂则跳过 .
func EnsureDetailHost() -> void:
	if detail == null or detail.get_parent() != null:
		return
	# 带 WorldHud 的根节点 .
	var _root := HudRoot()
	if _root != null:
		if _root.is_node_ready():
			_root.add_child(detail)
		else:
			_root.add_child.call_deferred(detail)
	else:
		add_child(detail)


# 向上找带 WorldHud 脚本的 HUD 根, 找不到退回父级 .
func HudRoot() -> Control:
	# 从父级起逐层向上找 .
	var _node: Node = get_parent()
	while _node != null:
		# 节点脚本 .
		var _script: Variant = _node.get_script() if _node is Object else null
		if _script is Script and (_script as Script).resource_path.ends_with("/WorldHud.gd"):
			return _node as Control
		_node = _node.get_parent()
	return get_parent() as Control


# 悬停显示详情框 .
func ShowDetail(buffId: String) -> void:
	if detail == null:
		return
	EnsureDetailHost()
	hoverId = buffId
	# 对应增益数据 .
	var _buff := FindBuff(buffId)
	if _buff.is_empty():
		HideDetail()
		return
	detail.visible = true
	UpdateDetail(_buff)
	PositionDetail()


# 隐藏详情框 .
func HideDetail() -> void:
	hoverId = ""
	if detail != null:
		detail.visible = false


# 按 id 查找增益数据 .
func FindBuff(buffId: String) -> Dictionary:
	# 遍历增益匹配 id .
	for _raw in Buffs():
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == buffId:
			return _raw as Dictionary
	return {}


# 刷新详情框内容与尺寸 .
func UpdateDetail(buff: Dictionary) -> void:
	if buff.is_empty() or detail == null:
		return
	# 增益显示名, 缺省用 id .
	var _displayName := str(buff.get("name", buff.get("id", "")))
	# 增益描述文本 .
	var _desc := str(buff.get("desc", "")).strip_edges()
	if _desc.is_empty():
		_desc = "持续生效的增益效果。"
	detailName.text = _displayName
	detailTime.text = "剩余 " + FormatRemain(float(buff.get("remain", 0.0))) \
		+ "（共 %s）" % FormatRemain(float(buff.get("total", 0.0)))
	detailDesc.text = _desc
	# 高度随文本自适应, 最少两行 .
	var _textWidth := DETAIL_WIDTH - DETAIL_PADDING * 2.0
	# 描述字体 .
	var _font := detailDesc.get_theme_font("font")
	# 描述字号 .
	var _fontSize := detailDesc.get_theme_font_size("font_size")
	# 描述至少占两行高度 .
	var _textHeight := DETAIL_LINE_HEIGHT * 2.0
	if _font != null:
		_textHeight = maxf(_textHeight, _font.get_multiline_string_size(
			_desc, HORIZONTAL_ALIGNMENT_LEFT, _textWidth, _fontSize).y)
	# 内边距加标题时间与描述总高 .
	var _contentHeight := DETAIL_PADDING * 2.0 + 24.0 + 18.0 + 8.0 + _textHeight
	detail.custom_minimum_size = Vector2(DETAIL_WIDTH, maxf(DETAIL_MIN_HEIGHT, _contentHeight))
	detail.reset_size()


# 详情框贴在图标下方, 右侧空间不足时向左回收 .
func PositionDetail() -> void:
	if detail == null or flow == null:
		return
	# 当前悬停槽位 .
	var _slot: Control = slots.get(hoverId)
	if _slot == null or not is_instance_valid(_slot):
		return
	# 详情框挂载的宿主节点 .
	var _host := detail.get_parent() as Control
	if _host == null:
		return
	# 槽位相对宿主的坐标 .
	var _origin := _slot.get_global_rect().position - _host.get_global_rect().position
	_origin.y += _slot.size.y + 4.0
	# 详情框左移的右边界 .
	var _maxX := _host.size.x - DETAIL_WIDTH
	_origin.x = clampf(_origin.x, 0.0, maxf(0.0, _maxX))
	detail.position = _origin


# 倒计时文本, 60 秒以上用 m:ss, 否则 Ns, 向上取整 .
static func FormatRemain(seconds: float) -> String:
	# 向上取整且至少一秒 .
	var _total := maxi(1, int(ceil(seconds)))
	if _total >= 60:
		@warning_ignore("integer_division")
		return "%d:%02d" % [_total / 60, _total % 60]
	return "%ds" % _total
