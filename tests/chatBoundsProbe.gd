extends Node

const hudScene := preload("res://Assets/Resources/UI/World/WorldHud.tscn")

var failures := 0


func checkResult(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func wheelAt(position: Vector2, direction: MouseButton) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	get_viewport().push_input(motion, true)
	var wheel := InputEventMouseButton.new()
	wheel.position = position
	wheel.global_position = position
	wheel.button_index = direction
	wheel.pressed = true
	get_viewport().push_input(wheel, true)


func _ready() -> void:
	var hud = hudScene.instantiate()
	add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	for width in [1280, 1600, 1024]:
		hud.size = Vector2(width, 720)
		await get_tree().process_frame
		hud.BottomBar.call("PushChat", "商人对旅人：这是一段很长的对话，用来验证文字在功能按钮左侧自动换行。".repeat(12))
		await get_tree().process_frame
		await get_tree().process_frame
		var bar = hud.BottomBar
		var chatRoot: Control = bar.chatRoot
		var chatToggle: Control = bar.chatToggle
		var actionColumn: Control = hud.get_node("ActionButtons/LeftColumn")
		var line := bar.chatLog.get_child(bar.chatLog.get_child_count() - 1) as RichTextLabel
		checkResult(chatRoot.get_global_rect().end.x < chatToggle.get_global_rect().position.x, "text ends before chat button at %d" % width)
		checkResult(chatToggle.get_global_rect().end.x < actionColumn.get_global_rect().position.x, "chat button precedes actions at %d" % width)
		checkResult(line.get_line_count() > 1 and line.get_global_rect().end.x <= chatRoot.get_global_rect().end.x, "long text wraps within bounds at %d" % width)
	hud.size = Vector2(1280, 720)
	var chatBar = hud.BottomBar
	chatBar.PushChat("寇仲对宋玉致：你好。", "world", "", "寇仲", "宋玉致")
	var namedLine := chatBar.chatLog.get_child(chatBar.chatLog.get_child_count() - 1) as RichTextLabel
	checkResult(namedLine.get_parsed_text() == "寇仲对宋玉致：你好。", "named dialogue preserves text")
	chatBar.RebuildPopupLog()
	var popupLine := chatBar.popupLog.get_child(chatBar.popupLog.get_child_count() - 1) as RichTextLabel
	checkResult(popupLine.get_parsed_text() == namedLine.get_parsed_text(), "popup preserves named dialogue")
	var parts: Array = chatBar.chatTextParts("听说宋玉致与寇仲同行，对：这几个字保持原色。")
	var highlighted: Array = []
	var plain := ""
	for part in parts:
		if part["isName"]:
			highlighted.append(part["text"])
		else:
			plain += str(part["text"])
	checkResult(highlighted == ["宋玉致", "寇仲"], "names highlighted anywhere in text")
	checkResult(plain.contains("对："), "connectors and punctuation remain plain")
	chatBar.registerChatName("泼皮·癞三")
	chatBar.registerChatName("货郎·王二")
	var titleParts: Array = chatBar.chatTextParts("泼皮·癞三对货郎·王二：你好。")
	var titleNames: Array = []
	var titlePlain := ""
	for part in titleParts:
		if part["isName"]:
			titleNames.append(part["text"])
		else:
			titlePlain += str(part["text"])
	checkResult(titleNames == ["泼皮·癞三", "货郎·王二"], "configured names remain intact")
	checkResult(titlePlain == "对：你好。", "other text remains plain")
	for index in range(30):
		chatBar.PushChat("聊天记录 %d" % index)
	for index in range(3):
		await get_tree().process_frame
	var scroll: ScrollContainer = chatBar.chatScroll
	var bottom := scroll.scroll_vertical
	checkResult(scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_NEVER, "scrollbar is hidden")
	wheelAt(scroll.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_UP)
	await get_tree().process_frame
	await get_tree().process_frame
	var reading := scroll.scroll_vertical
	checkResult(reading < bottom and not chatBar.chatAutoFollow, "wheel scrolls up and pauses following")
	chatBar.PushChat("新消息")
	for index in range(3):
		await get_tree().process_frame
	checkResult(absi(scroll.scroll_vertical - reading) <= 2, "new messages preserve reading position")
	for index in range(80):
		wheelAt(scroll.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_DOWN)
	await get_tree().process_frame
	await get_tree().process_frame
	checkResult(chatBar.chatAutoFollow, "scrolling to bottom resumes following")
	print("chatBoundsProbe failures: %d" % failures)
	get_tree().quit(1 if failures else 0)
