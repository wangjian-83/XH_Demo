extends PanelContainer

# 世界屏幕底栏, 三条带为世界事件/聊天/玩家信息, 加独立聊天弹窗 .
# 世界侧只做装配与转接, 喂事件文本/聊天行/英雄格提示文本 .

# 底栏发出去的聊天行 .
# channel 是主频道, subchannel 是世界子频道或密语对象 .
signal ChatSubmitted(line: String, channel: String, subchannel: String)
# 聊天弹窗打开/关闭信号（用于通知 SocialService 按面板开合订阅/退订）.
signal ChatPanelToggled(open: bool)

# 底栏输入单元脚本 .
const HUD_INPUT := preload("res://Assets/Scripts/UI/HudInput.gd")
# 面板拖拽件 .
const PANEL_DRAG := preload("res://Assets/Scripts/UI/PanelDrag.gd")

# 世界频道 .
const CHANNEL_WORLD := "world"
# 私聊频道 .
const CHANNEL_PRIVATE := "private"
# 队伍频道 .
const CHANNEL_TEAM := "team"
# 工会频道 .
const CHANNEL_GUILD := "guild"
# 频道显示名 .
const CHANNEL_LABELS := {
	CHANNEL_WORLD: "世界",
	CHANNEL_PRIVATE: "私聊",
	CHANNEL_TEAM: "队伍",
	CHANNEL_GUILD: "工会",
}
# 世界频道子频道 .
const WORLD_SUBCHANNELS := ["综合", "本地防务", "战场", "城市"]

# 事件框可见行数 .
const EVENT_LINES := 4
# 事件行高 .
const EVENT_LINE_H := 18
# 事件行距 .
const EVENT_LINE_SEP := 1
const chatNameColor := Color(0.40, 0.73, 1.0, 1.0)
const chatTextColor := Color(0.80, 0.86, 0.95, 1.0)
# 底栏上下边距 .
const BAR_MARGIN_V := 12
# 底栏总高 .
const BAR_H_NORMAL := (BAR_MARGIN_V + EVENT_LINE_H + EVENT_LINE_SEP
	+ EVENT_LINES * EVENT_LINE_H + (EVENT_LINES - 1) * EVENT_LINE_SEP)

# 事件日志 .
@onready var eventLog: VBoxContainer = %EventLog
# 事件滚动区 .
@onready var eventScroll: ScrollContainer = %EventScroll
# 英雄行 .
@onready var heroLabel: Label = %HeroLabel
# 格信息行 .
@onready var infoLabel: Label = %Info
# 提示行 .
@onready var hintLabel: Label = %Hint
# 聊天日志 .
@onready var chatLog: VBoxContainer = %ChatLog
# 聊天滚动区 .
@onready var chatScroll: ScrollContainer = %ChatScroll
# 聊天输入框 .
@onready var chatInput: TextEdit = %ChatInput
# 聊天发送按钮 .
@onready var chatSend: Button = %ChatSend
# 聊天开关按钮 .
@onready var chatToggle: Button = %ChatToggle
# 底栏聊天根 .
@onready var chatRoot: PanelContainer = %ChatRoot
# 底栏聊天边距 .
@onready var chatMargin: MarginContainer = %ChatMargin
# 底栏聊天容器 .
@onready var chatBox: VBoxContainer = %ChatBox
# 聊天弹窗 .
@onready var chatPopup: PanelContainer = %ChatPopup
# 弹窗标题栏 .
@onready var chatPopupTitle: Control = %ChatPopupTitle
# 弹窗关闭按钮 .
@onready var chatPopupClose: Button = %ChatPopupClose
# 弹窗历史滚动区 .
@onready var popupScroll: ScrollContainer = %ChatPopupScroll
# 弹窗历史日志 .
@onready var popupLog: VBoxContainer = %ChatPopupLog
# 世界频道按钮 .
@onready var channelWorld: Button = %ChannelWorld
# 私聊频道按钮 .
@onready var channelPrivate: Button = %ChannelPrivate
# 队伍频道按钮 .
@onready var channelTeam: Button = %ChannelTeam
# 工会频道按钮 .
@onready var channelGuild: Button = %ChannelGuild
# 侧栏滚动区 .
@onready var sidebarScroll: ScrollContainer = %ChatSidebar
# 侧栏列表 .
@onready var sidebarList: VBoxContainer = %ChatSidebarList

# 当前主频道 .
var chatChannel := CHANNEL_WORLD
# 当前世界子频道或密语对象 .
var worldSubchannel: String = WORLD_SUBCHANNELS[0]
# 密语对象列表 .
var whisperTargets: Array[String] = []
# 当前密语对象 .
var whisperTarget := ""
# 弹窗历史, 每条记频道与子频道 .
var chatHistory: Array[Dictionary] = []
var chatAutoFollow := true
var chatLayoutQueued := false
var chatRemovedHeight := 0.0
var chatNamesByInitial: Dictionary = {}
var chatNamesLoaded := false
# 聊天空格样式 .
var chatEmptyStyle: StyleBoxEmpty = null
# 身边可交互物件 .
var interactTargets: Dictionary = {}
# 交互前的提示原文 .
var hintBeforeInteract := ""
# 聊天弹窗拖拽件 .
var chatDrag = null
# 格信息文本 .
var cellInfoText := ""
# 帧率累计 .
var fpsAccum := 0.0


# 每半秒刷一次格信息与帧率 .
func _process(delta: float) -> void:
	# 帧内起始时间戳, 用于统计耗时 .
	var _started := Time.get_ticks_usec()
	fpsAccum += delta
	if fpsAccum < 0.5:
		NoteSpan(_started)
		return
	fpsAccum = 0.0
	RefreshCellInfo()
	NoteSpan(_started)


# 上报一次 HUD 耗时 .
func NoteSpan(started: int) -> void:
	# 性能统计服务 .
	var _perf: Variant = Kernel.Perf
	if _perf != null:
		_perf.call("NoteSpan", "HUD拍", Time.get_ticks_usec() - started)


# 接按钮并建拖拽件与交互订阅 .
func _ready() -> void:
	eventScroll.custom_minimum_size = Vector2(0, EVENT_LINES * EVENT_LINE_H + (EVENT_LINES - 1) * EVENT_LINE_SEP)
	# 底栏专有输入单元 .
	var _inputUnit := HUD_INPUT.new()
	_inputUnit.name = "HudInput"
	add_child(_inputUnit)
	# 接聊天发送与弹窗开关按钮 .
	chatSend.pressed.connect(SendChat)
	chatInput.gui_input.connect(OnChatInputGuiInput)
	chatToggle.pressed.connect(ToggleChatPanel)
	chatPopupClose.pressed.connect(ToggleChatPanel)
	chatScroll.get_v_scroll_bar().value_changed.connect(onChatScrollChanged)
	# 接四个频道切换按钮 .
	channelWorld.pressed.connect(SetChatChannel.bind(CHANNEL_WORLD))
	channelPrivate.pressed.connect(SetChatChannel.bind(CHANNEL_PRIVATE))
	channelTeam.pressed.connect(SetChatChannel.bind(CHANNEL_TEAM))
	channelGuild.pressed.connect(SetChatChannel.bind(CHANNEL_GUILD))
	ApplyChatInputMode()
	ApplyMouseFilters()
	# 聊天弹窗可拖, 标题栏做把手, 位置由面板实例保留 .
	chatDrag = PANEL_DRAG.new()
	chatPopup.add_child(chatDrag)
	chatDrag.Setup(chatPopup, chatPopup, chatPopup.get_parent() as Control, [chatPopupTitle])
	# 内核节点, 用于订阅交互事件 .
	var _kernel := get_node_or_null("/root/Kernel")
	if _kernel != null and _kernel.Events != null:
		_kernel.Events.Subscribe(Topics.INTERACT_RANGE_ENTERED, OnInteractEntered, 0, false, self)
		_kernel.Events.Subscribe(Topics.INTERACT_RANGE_EXITED, OnInteractExited, 0, false, self)


# 底栏除按钮与输入控件外全部穿透给地图 .
func ApplyMouseFilters() -> void:
	MakeClickThrough(self)


# 递归设置鼠标穿透 .
func MakeClickThrough(node: Node) -> void:
	# 递归处理子节点 .
	for _child in node.get_children():
		if _child == chatRoot:
			continue
		if _child is BaseButton or _child is LineEdit or _child is TextEdit:
			continue
		if _child is Control:
			(_child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		MakeClickThrough(_child)


# 追加一条世界事件, 只留框内放得下的 .
func PushEvent(text: String) -> void:
	if eventLog == null:
		return
	# 新事件行标签 .
	var _label := Label.new()
	_label.text = text
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.add_theme_font_size_override("font_size", 13)
	_label.add_theme_color_override("font_color", Color(0.86, 0.82, 0.70))
	eventLog.add_child(_label)
	while eventLog.get_child_count() > EVENT_LINES:
		# 超出可见行数的旧行 .
		var _oldest := eventLog.get_child(0)
		eventLog.remove_child(_oldest)
		_oldest.queue_free()
	ScrollToBottom(eventScroll)


# 追加一条聊天, 空 channel 为系统消息 .
func PushChat(text: String, channel: String = "", subchannel: String = "", speakerName: String = "", targetName: String = "") -> void:
	registerChatName(speakerName)
	registerChatName(targetName)
	if channel == CHANNEL_WORLD and subchannel.is_empty():
		subchannel = WORLD_SUBCHANNELS[0]
	if channel == CHANNEL_PRIVATE and not subchannel.is_empty():
		RegisterWhisperTarget(subchannel)
	chatHistory.append({"text": text, "channel": channel, "subchannel": subchannel, "speakerName": speakerName, "targetName": targetName})
	while chatHistory.size() > 60:
		chatHistory.pop_front()
	# 追加到底栏聊天日志 .
	if not chatAutoFollow and chatLog.get_child_count() >= 60:
		var oldest := chatLog.get_child(0) as Control
		chatRemovedHeight += oldest.size.y + chatLog.get_theme_constant("separation")
	chatLayoutQueued = true
	AppendChatLine(chatLog, text, speakerName, targetName)
	if chatPopup != null and chatPopup.visible and EntryShows({"channel": channel, "subchannel": subchannel}):
		AppendChatLine(popupLog, text, speakerName, targetName)
		ScrollToBottom(popupScroll)
	queueChatLayout()


# 切换主频道并重建侧栏与历史 .
func SetChatChannel(channel: String) -> void:
	if chatChannel == channel:
		return
	chatChannel = channel
	RefreshChatBody()


# 刷新侧栏, 历史与输入提示 .
func RefreshChatBody() -> void:
	RebuildSidebar()
	RebuildPopupLog()
	UpdateChatHint()
	if chatPopup != null and chatPopup.visible:
		ScrollToBottom(popupScroll)


# 判断一条历史是否在当前频道显示 .
func EntryShows(entry: Dictionary) -> bool:
	# 条目的主频道 .
	var _channel := str(entry.get("channel", ""))
	if _channel.is_empty():
		# 系统消息进世界/队伍/工会, 密语是一对一不混播 .
		return chatChannel != CHANNEL_PRIVATE
	if _channel != chatChannel:
		return false
	# 按主频道分派匹配规则 .
	match chatChannel:
		CHANNEL_WORLD:
			return str(entry.get("subchannel", "")) == worldSubchannel
		CHANNEL_PRIVATE:
			return str(entry.get("subchannel", "")) == whisperTarget
		_:
			return true


# 按当前频道重建弹窗历史 .
func RebuildPopupLog() -> void:
	if popupLog == null:
		return
	# 清空旧弹窗历史行 .
	for _child in popupLog.get_children():
		popupLog.remove_child(_child)
		_child.queue_free()
	# 重放符合当前频道的历史 .
	for _entry in chatHistory:
		if EntryShows(_entry):
			AppendChatLine(popupLog, str(_entry.get("text", "")), str(_entry.get("speakerName", "")), str(_entry.get("targetName", "")))


# 重建侧栏, 世界列子频道私聊列对象 .
func RebuildSidebar() -> void:
	if sidebarList == null:
		return
	# 清空旧侧栏按钮 .
	for _child in sidebarList.get_children():
		sidebarList.remove_child(_child)
		_child.queue_free()
	# 仅世界与私聊需要侧栏 .
	var _showSidebar := chatChannel == CHANNEL_WORLD or chatChannel == CHANNEL_PRIVATE
	if sidebarScroll != null:
		sidebarScroll.visible = _showSidebar
	if not _showSidebar:
		return
	if chatChannel == CHANNEL_WORLD:
		# 世界频道列子频道按钮 .
		for _name in WORLD_SUBCHANNELS:
			AddSidebarButton(_name, _name == worldSubchannel, OnWorldSubchannelPressed.bind(_name))
		return
	if whisperTargets.is_empty():
		# 无密语对象时的占位提示 .
		var _empty := Label.new()
		_empty.text = "暂无密语"
		_empty.add_theme_font_size_override("font_size", 13)
		_empty.add_theme_color_override("font_color", Color(0.55, 0.52, 0.45))
		sidebarList.add_child(_empty)
		return
	# 私聊频道列密语对象按钮 .
	for _name in whisperTargets:
		AddSidebarButton(_name, _name == whisperTarget, OnWhisperTargetPressed.bind(_name))


# 加一个侧栏按钮 .
func AddSidebarButton(text: String, active: bool, callback: Callable) -> void:
	# 侧栏按钮本体 .
	var _button := Button.new()
	_button.text = text
	_button.toggle_mode = true
	_button.button_pressed = active
	_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_button.custom_minimum_size = Vector2(0, 26)
	_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button.pressed.connect(callback)
	sidebarList.add_child(_button)


# 选世界子频道 .
func OnWorldSubchannelPressed(name: String) -> void:
	if worldSubchannel == name:
		return
	worldSubchannel = name
	RefreshChatBody()


# 选密语对象 .
func OnWhisperTargetPressed(name: String) -> void:
	if whisperTarget == name:
		return
	whisperTarget = name
	RefreshChatBody()


# 登记密语对象 .
func RegisterWhisperTarget(playerName: String) -> void:
	if playerName.is_empty() or whisperTargets.has(playerName):
		return
	whisperTargets.append(playerName)
	if whisperTarget.is_empty():
		whisperTarget = playerName
	if chatChannel == CHANNEL_PRIVATE:
		RebuildSidebar()


# 更新输入框提示 .
func UpdateChatHint() -> void:
	if chatInput == null:
		return
	if chatChannel == CHANNEL_PRIVATE and whisperTarget.is_empty():
		chatInput.placeholder_text = "先在左侧选一个密语对象…"
	else:
		chatInput.placeholder_text = "说点什么…（Shift+回车换行，Esc 关闭）"


# 往日志追加一行 .
func AppendChatLine(log: VBoxContainer, text: String, speakerName: String = "", targetName: String = "") -> void:
	if log == null:
		return
	# 新聊天行标签 .
	var _label := RichTextLabel.new()
	_label.fit_content = true
	_label.scroll_active = false
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("normal_font_size", 13)
	_label.add_theme_color_override("default_color", chatTextColor)
	registerChatName(speakerName)
	registerChatName(targetName)
	for part in chatTextParts(text):
		if bool(part["isName"]):
			_label.push_color(chatNameColor)
		_label.add_text(str(part["text"]))
		if bool(part["isName"]):
			_label.pop()
	log.add_child(_label)
	while log.get_child_count() > 60:
		# 超出上限的最旧行 .
		var _oldest := log.get_child(0)
		log.remove_child(_oldest)
		_oldest.queue_free()


func registerChatName(rawName: String) -> void:
	var nameText := rawName.strip_edges()
	if nameText.length() < 2 or nameText == "我":
		return
	var initial := nameText.substr(0, 1)
	var names: Array = chatNamesByInitial.get(initial, [])
	if names.has(nameText):
		return
	names.append(nameText)
	names.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
	chatNamesByInitial[initial] = names


func loadChatNames() -> void:
	if not chatNamesLoaded and DataMgr.IsLive():
		var table: Variant = DataMgr.Instance.Table("npcs")
		var rows: Array = table.values() if table is Dictionary else table if table is Array else []
		for row in rows:
			if not (row is Dictionary):
				continue
			var nameText := str((row as Dictionary).get("name", ""))
			registerChatName(nameText)
		chatNamesLoaded = table != null
	if is_instance_valid(Kernel) and Kernel.Roster != null:
		for entry in Kernel.Roster.List():
			if entry is Dictionary:
				registerChatName(str((entry as Dictionary).get("id", "")))


func chatTextParts(text: String) -> Array[Dictionary]:
	loadChatNames()
	var parts: Array[Dictionary] = []
	var plainStart := 0
	var index := 0
	while index < text.length():
		var matchName := ""
		for candidate in chatNamesByInitial.get(text.substr(index, 1), []):
			var candidateName := str(candidate)
			if text.substr(index, candidateName.length()) == candidateName:
				matchName = candidateName
				break
		if matchName.is_empty():
			index += 1
			continue
		if index > plainStart:
			parts.append({"text": text.substr(plainStart, index - plainStart), "isName": false})
		parts.append({"text": matchName, "isName": true})
		index += matchName.length()
		plainStart = index
	if plainStart < text.length():
		parts.append({"text": text.substr(plainStart), "isName": false})
	return parts


# 设置英雄行文本 .
func SetHeroLabel(text: String) -> void:
	heroLabel.text = text


# 设置格信息文本 .
func SetCellInfo(text: String) -> void:
	cellInfoText = text
	RefreshCellInfo()


# 刷新格信息与帧率 .
func RefreshCellInfo() -> void:
	if infoLabel == null:
		return
	# 当前帧率 .
	var _fps := Engine.get_frames_per_second()
	# 去掉首尾空白的格信息 .
	var _base := cellInfoText.strip_edges()
	infoLabel.text = ("%s · %d FPS" % [_base, _fps]) if not _base.is_empty() else ("%d FPS" % _fps)


# 设置提示行文本 .
func SetHint(text: String) -> void:
	hintLabel.text = text


# 追加提示行文本 .
func AppendHint(text: String) -> void:
	hintLabel.text += text


# 交互物件进入范围 .
func OnInteractEntered(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	# 交互事件数据 .
	var _data: Dictionary = payload
	# 物件 id .
	var _id := str(_data.get("id", ""))
	if _id.is_empty():
		return
	if interactTargets.is_empty():
		hintBeforeInteract = hintLabel.text
	interactTargets[_id] = _data
	RefreshInteractHint()


# 交互物件离开范围 .
func OnInteractExited(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	# 离开物件的 id .
	var _id := str((payload as Dictionary).get("id", ""))
	if _id.is_empty():
		return
	interactTargets.erase(_id)
	if interactTargets.is_empty():
		hintLabel.text = hintBeforeInteract
	else:
		RefreshInteractHint()


# 刷新可交互提示 .
func RefreshInteractHint() -> void:
	# 取第一个有效物件显示 .
	for _raw in interactTargets.values():
		if not (_raw is Dictionary):
			continue
		# 物件显示名 .
		var _name := str((_raw as Dictionary).get("name", ""))
		if _name.is_empty():
			_name = "物件"
		hintLabel.text = "可交互：%s（点它）" % _name
		return


# 聊天输入框按键, 回车发送, Shift 回车换行 .
func OnChatInputGuiInput(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	# 按键事件本体 .
	var _key := event as InputEventKey
	if not _key.pressed or _key.echo:
		return
	# Esc 收起聊天弹窗 .
	if _key.keycode == KEY_ESCAPE:
		ToggleChatPanel()
		chatInput.accept_event()
		return
	# 非回车键忽略 .
	if _key.keycode != KEY_ENTER and _key.keycode != KEY_KP_ENTER:
		return
	# Shift 加回车插入换行 .
	if _key.shift_pressed:
		chatInput.insert_text_at_caret("\n")
		chatInput.accept_event()
		return
	if chatInput.has_ime_text():
		return
	SendChat()
	chatInput.accept_event()


# 发送聊天行 .
func SendChat() -> void:
	# 去掉首尾空白的输入文本 .
	var _line := chatInput.text.strip_edges()
	if _line.is_empty():
		return
	# 私聊必须先选对象 .
	if chatChannel == CHANNEL_PRIVATE and whisperTarget.is_empty():
		UpdateChatHint()
		return
	chatInput.text = ""
	ChatSubmitted.emit(_line, chatChannel, CurrentSubchannel())


# 当前子频道或密语对象 .
func CurrentSubchannel() -> String:
	match chatChannel:
		CHANNEL_WORLD:
			return worldSubchannel
		CHANNEL_PRIVATE:
			return whisperTarget
		_:
			return ""


# 开关聊天弹窗 .
func ToggleChatPanel() -> void:
	if chatPopup == null:
		return
	chatPopup.visible = not chatPopup.visible
	ApplyChatInputMode()
	if chatPopup.visible:
		RefreshChatBody()
		# 延迟一帧抓焦点, 避免被按钮抢回 .
		chatInput.call_deferred("grab_focus")
	else:
		chatInput.release_focus()
	ChatPanelToggled.emit(chatPopup.visible)


# 聊天弹窗是否开着 .
func IsChatOpen() -> bool:
	return chatPopup != null and chatPopup.visible


# 底栏聊天允许滚动，输入只走弹窗。
func ApplyChatInputMode() -> void:
	if chatPopup == null:
		return
	chatScroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	offset_top = -float(BAR_H_NORMAL)
	for _node in [chatRoot, chatMargin, chatBox]:
		(_node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	chatScroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chatLog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if chatEmptyStyle == null:
		chatEmptyStyle = StyleBoxEmpty.new()
	chatRoot.add_theme_stylebox_override("panel", chatEmptyStyle)


func _input(event: InputEvent) -> void:
	if chatScroll == null or not chatScroll.is_visible_in_tree() or IsChatOpen():
		return
	var pointer := Vector2.ZERO
	var movement := 0.0
	if event is InputEventMouseButton and event.pressed \
			and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		pointer = event.position
		var direction := -1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
		movement = direction * 48.0 * (event.factor if event.factor > 0.0 else 1.0)
	elif event is InputEventPanGesture:
		pointer = event.position
		movement = event.delta.y * 24.0
	else:
		return
	if UIMgr.IsLive() and UIMgr.Instance.IsModalOpen():
		return
	var localPoint := chatScroll.get_global_transform_with_canvas().affine_inverse() * pointer
	if not Rect2(Vector2.ZERO, chatScroll.size).has_point(localPoint):
		return
	chatScroll.scroll_vertical += roundi(movement)
	var bar := chatScroll.get_v_scroll_bar()
	chatAutoFollow = bar.value >= bar.max_value - bar.page - 1.0
	get_viewport().set_input_as_handled()


func onChatScrollChanged(value: float) -> void:
	if chatLayoutQueued:
		return
	var bar := chatScroll.get_v_scroll_bar()
	chatAutoFollow = value >= bar.max_value - bar.page - 1.0


func queueChatLayout() -> void:
	if chatLayoutPending or not is_inside_tree():
		return
	chatLayoutPending = true
	await get_tree().process_frame
	if not is_inside_tree():
		chatLayoutPending = false
		return
	if chatAutoFollow:
		chatScroll.scroll_vertical = int(chatScroll.get_v_scroll_bar().max_value)
	elif chatRemovedHeight > 0.0:
		chatScroll.scroll_vertical = maxi(0, chatScroll.scroll_vertical - int(chatRemovedHeight))
	chatRemovedHeight = 0.0
	chatLayoutQueued = false
	chatLayoutPending = false


var chatLayoutPending := false


# 滚到滚动区底部 .
func ScrollToBottom(scroll: ScrollContainer) -> void:
	if scroll == null or not is_inside_tree():
		return
	await get_tree().process_frame
	if not is_inside_tree() or not is_instance_valid(scroll):
		return
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)


# 统一输入层, 回车打开聊天 .
func InputOpenChat() -> bool:
	if chatPopup == null or chatPopup.visible:
		return false
	if UIMgr.IsLive() and UIMgr.Instance.IsModalOpen():
		return false
	ToggleChatPanel()
	return true


# 统一输入层, Esc 收起聊天 .
func InputCloseChat() -> bool:
	if chatPopup == null or not chatPopup.visible:
		return false
	ToggleChatPanel()
	return true
