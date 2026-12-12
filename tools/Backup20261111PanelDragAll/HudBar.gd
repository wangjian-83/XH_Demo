extends PanelContainer

## 世界屏幕底栏（三条带：世界事件 / 聊天 / 玩家信息）＋独立聊天弹窗。
## 9.4 自 Adventure/world_view.gd 搬进 UI 模块：节点排版留在世界场景，行为逻辑归这里。
## Adventure 侧只做装配与转接：喂事件文本、聊天行、英雄/格子/提示文本；/m 命令留在那边。

## 底栏发出去的聊天行：回显与命令字由 Adventure 接。
## channel = 主频道；subchannel = 世界子频道 / 密语对象，其它主频道为空。
signal ChatSubmitted( line: String, channel: String, subchannel: String)

const HUD_INPUT := preload("res://Assets/Scripts/UI/HudInput.gd")

## 聊天频道：弹窗上一排切换按钮；历史按频道过滤，system 消息（空 channel）每个频道都看得到。
const CHANNEL_WORLD := "world"
const CHANNEL_PRIVATE := "private"
const CHANNEL_TEAM := "team"
const CHANNEL_GUILD := "guild"
const CHANNEL_LABELS := {
	CHANNEL_WORLD: "世界",
	CHANNEL_PRIVATE: "私聊",
	CHANNEL_TEAM: "队伍",
	CHANNEL_GUILD: "工会",
}
## 世界主频道下面的子频道；将来要加就在这里补一行，侧栏和过滤自动跟上。
const WORLD_SUBCHANNELS := ["综合", "本地防务", "战场", "城市"]

## 底栏高度全部由这几个数推出来：13 号字一行实测 18 像素、行距 1，上下边距各 6。
## 底栏高度刚好放下「世界事件 4 条」，也正好装下右侧信息列；聊天输入走独立弹窗，不改变底栏高度。
const EVENT_LINES := 4
const EVENT_LINE_H := 18
const EVENT_LINE_SEP := 1
const BAR_MARGIN_V := 12
const BAR_H_NORMAL := (BAR_MARGIN_V + EVENT_LINE_H + EVENT_LINE_SEP
	+ EVENT_LINES * EVENT_LINE_H + (EVENT_LINES - 1) * EVENT_LINE_SEP)

@onready var eventLog: VBoxContainer = %EventLog
@onready var eventScroll: ScrollContainer = %EventScroll
@onready var heroLabel: Label = %HeroLabel
@onready var infoLabel: Label = %Info
@onready var hintLabel: Label = %Hint
@onready var chatLog: VBoxContainer = %ChatLog
@onready var chatScroll: ScrollContainer = %ChatScroll
@onready var chatInput: TextEdit = %ChatInput
@onready var chatSend: Button = %ChatSend
@onready var chatToggle: Button = %ChatToggle
@onready var chatRoot: PanelContainer = %ChatRoot
@onready var chatMargin: MarginContainer = %ChatMargin
@onready var chatBox: VBoxContainer = %ChatBox
@onready var chatPopup: PanelContainer = %ChatPopup
@onready var chatPopupClose: Button = %ChatPopupClose
@onready var popupScroll: ScrollContainer = %ChatPopupScroll
@onready var popupLog: VBoxContainer = %ChatPopupLog
@onready var channelWorld: Button = %ChannelWorld
@onready var channelPrivate: Button = %ChannelPrivate
@onready var channelTeam: Button = %ChannelTeam
@onready var channelGuild: Button = %ChannelGuild
@onready var sidebarScroll: ScrollContainer = %ChatSidebar
@onready var sidebarList: VBoxContainer = %ChatSidebarList

var chatChannel := CHANNEL_WORLD
## 世界子频道 / 密语对象：侧栏选哪个，弹窗历史就过滤到哪个。
var worldSubchannel: String = WORLD_SUBCHANNELS[0]
var whisperTargets: Array[String] = []
var whisperTarget := ""
## 弹窗历史（底栏那条只显示当前行，不参与过滤）：每条记频道+子频道，切换时重建。
var chatHistory: Array[Dictionary] = []
var chatEmptyStyle: StyleBoxEmpty = null
## 交互件报上来的"身边可交互物件"：进/出各一条消息，HUD 只维护提示行。
var interactTargets: Dictionary = {}
var hintBeforeInteract := ""


func _ready() -> void:
	eventScroll.customMinimumSize = Vector2(0, EVENT_LINES * EVENT_LINE_H + (EVENT_LINES - 1) * EVENT_LINE_SEP)
	var _inputUnit := HUD_INPUT.new()
	_inputUnit.name = "HudInput"
	add_child(_inputUnit)
	chatSend.pressed.connect(SendChat)
	chatInput.gui_input.connect(OnChatInputGuiInput)
	chatToggle.pressed.connect(ToggleChatPanel)
	chatPopupClose.pressed.connect(ToggleChatPanel)
	channelWorld.pressed.connect(SetChatChannel.bind(CHANNEL_WORLD))
	channelPrivate.pressed.connect(SetChatChannel.bind(CHANNEL_PRIVATE))
	channelTeam.pressed.connect(SetChatChannel.bind(CHANNEL_TEAM))
	channelGuild.pressed.connect(SetChatChannel.bind(CHANNEL_GUILD))
	ApplyChatInputMode()
	ApplyMouseFilters()
	var _kernel := get_node_or_null("/root/Kernel")
	if _kernel != null and _kernel.Events != null:
		_kernel.Events.Subscribe(Topics.INTERACT_RANGE_ENTERED, OnInteractEntered, 0, false, self)
		_kernel.Events.Subscribe(Topics.INTERACT_RANGE_EXITED, OnInteractExited, 0, false, self)


## 自 world_view._make_hud_click_through 接手：底栏范围里除按钮/输入控件外全部穿透给地图。
## 聊天根由 _apply_chat_input_mode 单独管，结果跟搬家前一致。
func ApplyMouseFilters() -> void:
	MakeClickThrough(self)


func MakeClickThrough(node: Node) -> void:
	for _child in node.get_children():
		if _child == chatRoot:
			continue
		if _child is BaseButton or _child is LineEdit or _child is TextEdit:
			continue
		if _child is Control:
			(_child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		MakeClickThrough(_child)


## 左下角事件框：最新的排在最下面，只留框里放得下的那几条。Adventure 喂文本。
func PushEvent(text: String) -> void:
	if eventLog == null:
		return
	var _label := Label.new()
	_label.text = text
	_label.add_theme_font_size_override("font_size", 13)
	_label.add_theme_color_override("font_color", Color(0.86, 0.82, 0.70))
	eventLog.add_child(_label)
	while eventLog.get_child_count() > EVENT_LINES:
		var _oldest := eventLog.get_child(0)
		eventLog.remove_child(_oldest)
		_oldest.queue_free()
	ScrollToBottom(eventScroll)


## 中间的聊天框：目前只把本地输入回显，等以后接多人/喊话再接真正的消息源。Adventure 喂文本。
## channel 空 = 系统/交互消息，每个频道都显示；私聊消息带对象名时会自动进侧栏记录。
func PushChat(text: String, channel: String = "", subchannel: String = "") -> void:
	if channel == CHANNEL_PRIVATE and not subchannel.is_empty():
		RegisterWhisperTarget(subchannel)
	chatHistory.append({"text": text, "channel": channel, "subchannel": subchannel})
	while chatHistory.size() > 60:
		chatHistory.pop_front()
	AppendChatLine(chatLog, text)
	if chatPopup != null and chatPopup.visible and EntryShows({"channel": channel, "subchannel": subchannel}):
		AppendChatLine(popupLog, text)
		ScrollToBottom(popupScroll)
	ScrollToBottom(chatScroll)


## 切换主频道：侧栏和历史一起重建（世界→子频道列表；私聊→密语对象列表）。
func SetChatChannel(channel: String) -> void:
	if chatChannel == channel:
		return
	chatChannel = channel
	RefreshChatBody()


## 换世界子频道 / 密语对象后统一刷新：侧栏高亮 + 历史过滤 + 输入框提示。
func RefreshChatBody() -> void:
	RebuildSidebar()
	RebuildPopupLog()
	UpdateChatHint()
	if chatPopup != null and chatPopup.visible:
		ScrollToBottom(popupScroll)


func EntryShows(entry: Dictionary) -> bool:
	var _channel := str(entry.get("channel", ""))
	if _channel.is_empty():
		# 系统/交互消息进世界、队伍、工会；密语是一对一窗口，不混游戏播报。
		return chatChannel != CHANNEL_PRIVATE
	if _channel != chatChannel:
		return false
	match chatChannel:
		CHANNEL_WORLD:
			return str(entry.get("subchannel", "")) == worldSubchannel
		CHANNEL_PRIVATE:
			return str(entry.get("subchannel", "")) == whisperTarget
		_:
			return true


func RebuildPopupLog() -> void:
	if popupLog == null:
		return
	for _child in popupLog.get_children():
		popupLog.remove_child(_child)
		_child.queue_free()
	for _entry in chatHistory:
		if EntryShows(_entry):
			AppendChatLine(popupLog, str(_entry.get("text", "")))


## 侧栏：世界列子频道，私聊列密语过的玩家；队伍/工会没有子频道，整栏收起。
func RebuildSidebar() -> void:
	if sidebarList == null:
		return
	for _child in sidebarList.get_children():
		sidebarList.remove_child(_child)
		_child.queue_free()
	var _showSidebar := chatChannel == CHANNEL_WORLD or chatChannel == CHANNEL_PRIVATE
	if sidebarScroll != null:
		sidebarScroll.visible = _showSidebar
	if not _showSidebar:
		return
	if chatChannel == CHANNEL_WORLD:
		for _name in WORLD_SUBCHANNELS:
			AddSidebarButton(_name, _name == worldSubchannel, OnWorldSubchannelPressed.bind(_name))
		return
	if whisperTargets.is_empty():
		var _empty := Label.new()
		_empty.text = "暂无密语"
		_empty.add_theme_font_size_override("font_size", 13)
		_empty.add_theme_color_override("font_color", Color(0.55, 0.52, 0.45))
		sidebarList.add_child(_empty)
		return
	for _name in whisperTargets:
		AddSidebarButton(_name, _name == whisperTarget, OnWhisperTargetPressed.bind(_name))


func AddSidebarButton(text: String, active: bool, callback: Callable) -> void:
	var _button := Button.new()
	_button.text = text
	_button.toggleMode = true
	_button.buttonPressed = active
	_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_button.customMinimumSize = Vector2(0, 26)
	_button.sizeFlagsHorizontal = Control.SIZE_EXPAND_FILL
	_button.pressed.connect(callback)
	sidebarList.add_child(_button)


func OnWorldSubchannelPressed(name: String) -> void:
	if worldSubchannel == name:
		return
	worldSubchannel = name
	RefreshChatBody()


func OnWhisperTargetPressed(name: String) -> void:
	if whisperTarget == name:
		return
	whisperTarget = name
	RefreshChatBody()


## 密语对象登记：收到/发出带对象的私聊就留一条记录；将来网络层也可以直接调这里。
func RegisterWhisperTarget(playerName: String) -> void:
	if playerName.is_empty() or whisperTargets.has(playerName):
		return
	whisperTargets.append(playerName)
	if whisperTarget.is_empty():
		whisperTarget = playerName
	if chatChannel == CHANNEL_PRIVATE:
		RebuildSidebar()


## 输入框提示：私聊没选对象时提示先选，不让人发进空气里。
func UpdateChatHint() -> void:
	if chatInput == null:
		return
	if chatChannel == CHANNEL_PRIVATE and whisperTarget.is_empty():
		chatInput.placeholderText = "先在左侧选一个密语对象…"
	else:
		chatInput.placeholderText = "说点什么…（Shift+回车换行，Esc 关闭）"


func AppendChatLine(log: VBoxContainer, text: String) -> void:
	if log == null:
		return
	var _label := Label.new()
	_label.text = text
	_label.add_theme_font_size_override("font_size", 13)
	_label.add_theme_color_override("font_color", Color(0.80, 0.86, 0.95))
	log.add_child(_label)
	while log.get_child_count() > 60:
		var _oldest := log.get_child(0)
		log.remove_child(_oldest)
		_oldest.queue_free()


## 右侧玩家信息条带：英雄行。Adventure 喂文本。
func SetHeroLabel(text: String) -> void:
	heroLabel.text = text


## 右侧玩家信息条带：当前格信息。Adventure 喂文本。
func SetCellInfo(text: String) -> void:
	infoLabel.text = text


## 底部提示行。Adventure 喂文本。
func SetHint(text: String) -> void:
	hintLabel.text = text


## 提示行追加（移动结束后缀等）。
func AppendHint(text: String) -> void:
	hintLabel.text += text


func OnInteractEntered(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	var _data: Dictionary = payload
	var _id := str(_data.get("id", ""))
	if _id.is_empty():
		return
	if interactTargets.is_empty():
		hintBeforeInteract = hintLabel.text
	interactTargets[_id] = _data
	RefreshInteractHint()


func OnInteractExited(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	var _id := str((payload as Dictionary).get("id", ""))
	if _id.is_empty():
		return
	interactTargets.erase(_id)
	if interactTargets.is_empty():
		hintLabel.text = hintBeforeInteract
	else:
		RefreshInteractHint()


func RefreshInteractHint() -> void:
	for _raw in interactTargets.values():
		if not (_raw is Dictionary):
			continue
		var _name := str((_raw as Dictionary).get("name", ""))
		if _name.is_empty():
			_name = "物件"
		hintLabel.text = "可交互：%s（点它）" % _name
		return


## 回车发送、Shift+回车换行；输入法正在拼字时交给输入法处理，不抢回车。
func OnChatInputGuiInput(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var _key := event as InputEventKey
	if not _key.pressed or _key.echo:
		return
	if _key.keycode == KEY_ESCAPE:
		ToggleChatPanel()
		chatInput.AcceptEvent()
		return
	if _key.keycode != KEY_ENTER and _key.keycode != KEY_KP_ENTER:
		return
	if _key.shiftPressed:
		# 自己插换行，不依赖 TextEdit 对 Shift+回车 的默认处理。
		chatInput.InsertTextAtCaret("\n")
		chatInput.AcceptEvent()
		return
	if chatInput.HasImeText():
		return
	SendChat()
	chatInput.AcceptEvent()


func SendChat() -> void:
	var _line := chatInput.text.strip_edges()
	if _line.is_empty():
		return
	# 私聊必须先在侧栏选中对象，否则发出去没有落点。
	if chatChannel == CHANNEL_PRIVATE and whisperTarget.is_empty():
		UpdateChatHint()
		return
	chatInput.text = ""
	# 命令字（/m 传送）是 Adventure 的活：发上去让世界那边接，回显带频道与子频道。
	ChatSubmitted.emit(_line, chatChannel, CurrentSubchannel())


func CurrentSubchannel() -> String:
	match chatChannel:
		CHANNEL_WORLD:
			return worldSubchannel
		CHANNEL_PRIVATE:
			return whisperTarget
		_:
			return ""


## 「聊天」按钮：打开/收起独立的聊天弹窗，底栏日志始终只读。
func ToggleChatPanel() -> void:
	if chatPopup == null:
		return
	chatPopup.visible = not chatPopup.visible
	ApplyChatInputMode()
	if chatPopup.visible:
		RefreshChatBody()
		chatInput.GrabFocus()
	else:
		chatInput.ReleaseFocus()


## 聊天弹窗是不是开着：世界直走要据此停键盘，免得在输入框里打字时角色乱跑。
func IsChatOpen() -> bool:
	return chatPopup != null and chatPopup.visible


## 底栏聊天列永远只读、点击穿透、滚动条不出现；输入只走独立弹窗。
func ApplyChatInputMode() -> void:
	if chatPopup == null:
		return
	chatScroll.verticalScrollMode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	offset_top = -float(BAR_H_NORMAL)
	for _node in [chatRoot, chatMargin, chatBox, chatScroll]:
		(_node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	chatLog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if chatEmptyStyle == null:
		chatEmptyStyle = StyleBoxEmpty.new()
	chatRoot.AddThemeStyleboxOverride("panel", chatEmptyStyle)


func ScrollToBottom(scroll: ScrollContainer) -> void:
	if scroll == null:
		return
	await get_tree().process_frame
	scroll.scrollVertical = int(scroll.GetVScrollBar().maxValue)


## 统一输入层：聊天弹窗开着时 Esc 收起它（压在一切单元之上）。
func InputCloseChat() -> bool:
	if chatPopup == null or not chatPopup.visible:
		return false
	ToggleChatPanel()
	return true
