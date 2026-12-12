@tool
extends Button

## 可搜索的目标下拉：显示当前对象；点开后输入 id / tag / 名称，回车或点击定位。

signal Picked(key: String)
## 弹窗里的「转到」：带着当前选中的键，让页面切到目标表对应行。
signal JumpRequested(key: String)

const POPUP_SIZE := Vector2i(420, 480)

var candidates: Array = []
var current := ""
var popup: PopupPanel
var search: LineEdit
var status: Label
var list: ItemList
var jumpButton: Button
var uiReady := false
var themeReady := false


func Setup(candidates: Array, current: String) -> void:
	self.candidates = candidates
	self.current = current
	EnsureUi()
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	custom_minimum_size = Vector2(150, 0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UpdateDisplay()


func GetCurrent() -> String:
	return current


## 打开「转到」支持：弹窗底部出现跳转按钮（页面接 jump_requested 切表）。
func SetJumpEnabled(enabled: bool) -> void:
	EnsureUi()
	if is_instance_valid(jumpButton):
		jumpButton.visible = enabled


## 按 id / tag / 名称搜第一条并选中；给测试和外部回填用。
func SelectByQuery(query: String) -> bool:
	var _matches := Matching(query)
	if _matches.is_empty():
		return false
	ApplyCandidate(_matches[0])
	return true


func EnsureUi() -> void:
	if uiReady:
		return
	uiReady = true
	pressed.connect(Open)
	popup = PopupPanel.new()
	popup.name = "Popup"
	popup.size = POPUP_SIZE
	add_child(popup)
	var _margin := MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for _side in ["left", "top", "right", "bottom"]:
		_margin.add_theme_constant_override("margin_" + _side, 8)
	popup.add_child(_margin)
	var _box := VBoxContainer.new()
	_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_margin.add_child(_box)
	search = LineEdit.new()
	search.name = "Search"
	search.placeholder_text = "输入 id / tag / 名称跳转，↑↓ 调整，回车确认"
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.text_changed.connect(JumpToQuery)
	search.text_submitted.connect(func(text: String) -> void: ConfirmSelected())
	search.gui_input.connect(OnSearchGuiInput)
	_box.add_child(search)
	status = Label.new()
	status.name = "Status"
	status.custom_minimum_size = Vector2(0, 18)
	status.clip_text = true
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_child(status)
	list = ItemList.new()
	list.name = "Results"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.custom_minimum_size = Vector2(0, 360)
	list.item_selected.connect(OnItemSelected)
	_box.add_child(list)
	var _bottom := HBoxContainer.new()
	_bottom.add_theme_constant_override("separation", 6)
	var _spacer := Control.new()
	_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bottom.add_child(_spacer)
	jumpButton = Button.new()
	jumpButton.name = "Jump"
	jumpButton.text = "转到"
	jumpButton.tooltip_text = "切到目标表并选中这一条"
	jumpButton.visible = false
	jumpButton.pressed.connect(EmitJump)
	_bottom.add_child(jumpButton)
	_box.add_child(_bottom)


func Open() -> void:
	ApplyTheme()
	search.text = ""
	ShowAll()
	JumpToQuery("")
	var _origin := get_screen_position() + Vector2(0, size.y + 2)
	var _screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	var _pos := Vector2i(_origin)
	if _pos.y + POPUP_SIZE.y > _screen.end.y:
		_pos.y = int(get_screen_position().y) - POPUP_SIZE.y - 2
	_pos.x = clampi(_pos.x, _screen.position.x, _screen.end.x - POPUP_SIZE.x)
	_pos.y = clampi(_pos.y, _screen.position.y, _screen.end.y - POPUP_SIZE.y)
	popup.popup(Rect2i(_pos, POPUP_SIZE))
	FocusSearch.call_deferred()


func ApplyTheme() -> void:
	if themeReady:
		return
	themeReady = true
	# PopupPanel 是独立 Window，不继承页面的中文字体；给它一份带中文回退的系统字体。
	var _font := SystemFont.new()
	_font.font_names = PackedStringArray([
		"Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC",
		"Noto Sans SC", "SimHei", "Arial Unicode MS",
		"PingFang SC", "Hiragino Sans GB", "WenQuanYi Micro Hei",
	])
	var _fontSize := get_theme_default_font_size()
	if _fontSize <= 0:
		_fontSize = 16
	var _popupTheme := Theme.new()
	_popupTheme.default_font = _font
	_popupTheme.default_font_size = _fontSize
	popup.theme = _popupTheme
	search.add_theme_font_override("font", _font)
	list.add_theme_font_override("font", _font)
	status.add_theme_font_override("font", _font)
	search.add_theme_font_size_override("font_size", _fontSize)
	list.add_theme_font_size_override("font_size", _fontSize)
	status.add_theme_font_size_override("font_size", maxi(_fontSize - 3, 11))


func FocusSearch() -> void:
	if is_instance_valid(search):
		search.grab_focus()
		search.caret_column = search.text.length()


func ShowAll() -> void:
	if not is_instance_valid(list):
		return
	list.clear()
	if candidates.is_empty():
		list.add_item("（该表里没有数据）")
		list.set_item_disabled(0, true)
		SetStatus("这张表现在没有可选数据", true)
		return
	for _candidate in candidates:
		var _index := list.add_item(RowText(_candidate))
		list.set_item_metadata(_index, str(_candidate.get("key", "")))
	SelectCurrent()


## 输入 id / tag / 名称后跳到对应行；列表始终是全量，跳完可继续 ↑↓ 调整。
func JumpToQuery(query: String) -> void:
	if not is_instance_valid(list):
		return
	if candidates.is_empty():
		SetStatus("这张表现在没有可选数据", true)
		return
	var _raw := query.strip_edges()
	if _raw.is_empty():
		SelectCurrent()
		SetStatus(JumpHint(), false)
		return
	var _matches := Matching(_raw)
	if not _matches.is_empty():
		var _candidate: Dictionary = _matches[0]
		SelectKey(str(_candidate.get("key", "")))
		SetStatus("已跳到：" + RowText(_candidate), false)
		return
	if _raw.is_valid_int():
		var _nearest := NearestNumeric(int(_raw))
		if not _nearest.is_empty():
			SelectKey(str(_nearest.get("key", "")))
			SetStatus("没有 ID %s，已跳到最近的：%s" % [_raw, RowText(_nearest)], true)
			return
	SetStatus("没找到“%s”；可用 ↑↓ 继续调整" % _raw, true)


func NearestNumeric(target: int) -> Dictionary:
	var _best: Dictionary = {}
	var _bestDiff := 2147483647
	for _candidate in candidates:
		var _idText := str((_candidate as Dictionary).get("id", ""))
		if not _idText.is_valid_int():
			continue
		var _diff := absi(int(_idText) - target)
		if _diff < _bestDiff:
			_bestDiff = _diff
			_best = _candidate
	return _best


func SelectCurrent() -> void:
	var _candidate := FindCurrent()
	SelectKey(str(_candidate.get("key", current)))


func SelectKey(key: String) -> void:
	if list.item_count == 0:
		return
	var _index := IndexOfKey(key)
	if _index < 0:
		_index = 0
	list.select(_index)
	list.ensure_current_is_visible()


func IndexOfKey(key: String) -> int:
	for _index in range(list.item_count):
		if str(list.get_item_metadata(_index)) == key:
			return _index
	return -1


func MoveSelection(delta: int) -> void:
	if candidates.is_empty() or list.item_count == 0:
		return
	var _selected := list.get_selected_items()
	var _index := int(_selected[0]) if not _selected.is_empty() else 0
	_index = clampi(_index + delta, 0, list.item_count - 1)
	list.select(_index)
	list.ensure_current_is_visible()
	SetStatus("当前：%s（%d/%d）" % [list.get_item_text(_index), _index + 1, list.item_count], false)


func OnSearchGuiInput(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var _keyEvent := event as InputEventKey
	if not _keyEvent.pressed or _keyEvent.echo:
		return
	if _keyEvent.keycode == KEY_DOWN:
		MoveSelection(1)
		search.accept_event()
	elif _keyEvent.keycode == KEY_UP:
		MoveSelection(-1)
		search.accept_event()


func SetStatus(message: String, warning: bool) -> void:
	if not is_instance_valid(status):
		return
	status.text = message
	status.remove_theme_color_override("font_color")
	if warning:
		status.add_theme_color_override("font_color", Color("d8a657"))
	else:
		status.add_theme_color_override("font_color", Color(0.62, 0.62, 0.62, 1.0))


func JumpHint() -> String:
	return "输入 id / tag / 名称跳转；↑↓ 调整，回车确认"


func Matching(query: String) -> Array:
	var _needle := query.strip_edges().to_lower()
	var _scored: Array = []
	for _index in range(candidates.size()):
		var _candidate: Dictionary = candidates[_index]
		var _idText := str(_candidate.get("id", "")).to_lower()
		var _tagText := str(_candidate.get("tag", "")).to_lower()
		var _nameText := str(_candidate.get("label", "")).to_lower()
		var _keyText := str(_candidate.get("key", "")).to_lower()
		var _score := 0
		if _needle.is_empty():
			_score = 1
		elif _needle == _idText or _needle == _tagText or _needle == _nameText:
			_score = 3
		elif _idText.begins_with(_needle) or _tagText.begins_with(_needle) or _nameText.begins_with(_needle):
			_score = 2
		elif _idText.contains(_needle) or _tagText.contains(_needle) or _nameText.contains(_needle) or _keyText.contains(_needle):
			_score = 1
		if _score > 0:
			_scored.append({"score": _score, "index": _index, "candidate": _candidate})
	_scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["score"]) != int(b["score"]):
			return int(a["score"]) > int(b["score"])
		return int(a["index"]) < int(b["index"])
	)
	var _result: Array = []
	for _entry in _scored:
		_result.append(_entry["candidate"])
	return _result


func RowText(candidate: Dictionary) -> String:
	var _idText := str(candidate.get("id", ""))
	var _nameText := str(candidate.get("label", ""))
	var _tagText := str(candidate.get("tag", ""))
	var _text := _nameText if _idText.is_empty() else "%s  %s" % [_idText, _nameText]
	if not _tagText.is_empty() and _tagText != _idText:
		_text += "  · " + _tagText
	return _text


func ConfirmSelected() -> void:
	if candidates.is_empty():
		return
	var _selected := list.get_selected_items()
	if _selected.is_empty():
		return
	var _index := int(_selected[0])
	var _key := str(list.get_item_metadata(_index))
	for _candidate in candidates:
		if str((_candidate as Dictionary).get("key", "")) == _key:
			ApplyCandidate(_candidate)
			popup.hide()
			return


func SelectedKey() -> String:
	var _selected := list.get_selected_items()
	if _selected.is_empty():
		return ""
	return str(list.get_item_metadata(int(_selected[0])))


func EmitJump() -> void:
	var _key := SelectedKey()
	if _key.is_empty():
		_key = current
	if _key.is_empty():
		SetStatus("先选中一条再跳转", true)
		return
	popup.hide()
	JumpRequested.emit(_key)


func OnItemSelected(index: int) -> void:
	var _key := str(list.get_item_metadata(index))
	for _candidate in candidates:
		if str((_candidate as Dictionary).get("key", "")) == _key:
			ApplyCandidate(_candidate)
			popup.hide()
			return


func ApplyCandidate(candidate: Dictionary) -> void:
	current = str(candidate.get("key", ""))
	UpdateDisplay()
	Picked.emit(current)


func UpdateDisplay() -> void:
	var _candidate := FindCurrent()
	if _candidate.is_empty():
		if current.is_empty():
			text = "（请选择）  ▾"
			remove_theme_color_override("font_color")
			tooltip_text = "点开下拉，可按 id / tag / 名称搜索"
		else:
			text = "（缺失）" + current + "  ▾"
			add_theme_color_override("font_color", Color("d95c52"))
			tooltip_text = "当前值在数据表里找不到：" + current
		return
	remove_theme_color_override("font_color")
	var _idText := str(_candidate.get("id", ""))
	var _nameText := str(_candidate.get("label", ""))
	text = _nameText + "  ▾" if _idText.is_empty() else "%s（%s）  ▾" % [_nameText, _idText]
	tooltip_text = "存储 tag：%s\n可输入 id / tag / 名称搜索" % str(_candidate.get("key", ""))


func FindCurrent() -> Dictionary:
	for _candidate in candidates:
		var _row: Dictionary = _candidate
		if str(_row.get("key", "")) == current:
			return _row
		if (_row.get("aliases", []) as Array).has(current):
			return _row
	return {}