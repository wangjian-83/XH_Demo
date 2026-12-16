@tool
extends Button

## 可搜索的目标下拉, 显示当前对象; 点开后输入 id / tag / 名称, 回车或点击定位.

signal Picked(key: String)
## 弹窗里的"转到", 带着当前选中的键, 让页面切到目标表对应行.
signal JumpRequested(key: String)

# 弹出面板的固定尺寸, 宽 420 高 480.
const POPUP_SIZE := Vector2i(420, 480)

# 可选的候选记录列表.
var candidates: Array = []
# 当前选中的存储键.
var current := ""
# 弹出面板.
var popup: PopupPanel
# 搜索输入框.
var search: LineEdit
# 状态提示标签.
var status: Label
# 结果列表控件.
var list: ItemList
# 弹窗底部的转到按钮.
var jumpButton: Button
# 弹窗界面是否已经构建过.
var uiReady := false
# 主题是否已经应用过.
var themeReady := false


# 设置候选列表和当前值, 构建界面并刷新按钮显示.
func Setup(candidates: Array, current: String) -> void:
	self.candidates = candidates
	self.current = current
	EnsureUi()
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	custom_minimum_size = Vector2(150, 0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UpdateDisplay()


# 返回当前选中的键.
func GetCurrent() -> String:
	return current


## 打开"转到"支持, 弹窗底部出现跳转按钮, 页面接 jump requested 信号切表.
func SetJumpEnabled(enabled: bool) -> void:
	EnsureUi()
	if is_instance_valid(jumpButton):
		jumpButton.visible = enabled


## 按 id / tag / 名称搜第一条并选中, 给测试和外部回填用.
func SelectByQuery(query: String) -> bool:
	# 按查询词计算匹配列表.
	var _matches := Matching(query)
	if _matches.is_empty():
		return false
	ApplyCandidate(_matches[0])
	return true


# 首次使用时构建弹窗界面, 包括搜索框, 状态栏, 结果列表和跳转按钮.
func EnsureUi() -> void:
	if uiReady:
		return
	uiReady = true
	pressed.connect(Open)
	popup = PopupPanel.new()
	popup.name = "Popup"
	popup.size = POPUP_SIZE
	add_child(popup)
	# 弹窗内容的外边距容器.
	var _margin := MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 四个方向统一留 8 像素边距.
	for _side in ["left", "top", "right", "bottom"]:
		_margin.add_theme_constant_override("margin_" + _side, 8)
	popup.add_child(_margin)
	# 弹窗主体纵向容器, 从上到下放搜索框, 状态, 列表和底部栏.
	var _box := VBoxContainer.new()
	_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_margin.add_child(_box)
	# 创建搜索输入框, 输入变化时跳到匹配项, 回车确认, 上下键调整.
	search = LineEdit.new()
	search.name = "Search"
	search.placeholder_text = "输入 id / tag / 名称跳转，↑↓ 调整，回车确认"
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.text_changed.connect(JumpToQuery)
	search.text_submitted.connect(func(text: String) -> void: ConfirmSelected())
	search.gui_input.connect(OnSearchGuiInput)
	_box.add_child(search)
	# 创建状态提示标签, 单行裁剪并省略超长文字.
	status = Label.new()
	status.name = "Status"
	status.custom_minimum_size = Vector2(0, 18)
	status.clip_text = true
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_child(status)
	# 创建结果列表, 占满剩余空间, 选中时应用候选.
	list = ItemList.new()
	list.name = "Results"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.custom_minimum_size = Vector2(0, 360)
	list.item_selected.connect(OnItemSelected)
	_box.add_child(list)
	# 弹窗底部横排容器, 放占位和跳转按钮.
	var _bottom := HBoxContainer.new()
	_bottom.add_theme_constant_override("separation", 6)
	# 占位控件, 把跳转按钮推到弹窗右侧.
	var _spacer := Control.new()
	_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bottom.add_child(_spacer)
	# 创建默认隐藏的转到按钮, 按下时发出跳转请求.
	jumpButton = Button.new()
	jumpButton.name = "Jump"
	jumpButton.text = "转到"
	jumpButton.tooltip_text = "切到目标表并选中这一条"
	jumpButton.visible = false
	jumpButton.pressed.connect(EmitJump)
	_bottom.add_child(jumpButton)
	_box.add_child(_bottom)


# 打开弹窗, 重置搜索框并显示全部候选, 自动选择展开方向.
func Open() -> void:
	ApplyTheme()
	search.text = ""
	ShowAll()
	JumpToQuery("")
	# 按钮左下角在屏幕上的位置, 向下偏移 2 像素.
	var _origin := get_screen_position() + Vector2(0, size.y + 2)
	# 当前屏幕的可用区域.
	var _screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	# 弹窗左上角位置, 先放在按钮下方.
	var _pos := Vector2i(_origin)
	if _pos.y + POPUP_SIZE.y > _screen.end.y:
		_pos.y = int(get_screen_position().y) - POPUP_SIZE.y - 2
	_pos.x = clampi(_pos.x, _screen.position.x, _screen.end.x - POPUP_SIZE.x)
	_pos.y = clampi(_pos.y, _screen.position.y, _screen.end.y - POPUP_SIZE.y)
	popup.popup(Rect2i(_pos, POPUP_SIZE))
	FocusSearch.call_deferred()


# 给弹窗和子控件应用支持中文回退的字体与字号.
func ApplyTheme() -> void:
	if themeReady:
		return
	themeReady = true
	# PopupPanel 是独立 Window, 不继承页面的中文字体; 给它一份带中文回退的系统字体.
	var _font := SystemFont.new()
	_font.font_names = PackedStringArray([
		"Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC",
		"Noto Sans SC", "SimHei", "Arial Unicode MS",
		"PingFang SC", "Hiragino Sans GB", "WenQuanYi Micro Hei",
	])
	# 当前主题默认字号, 无效时用 16.
	var _fontSize := get_theme_default_font_size()
	if _fontSize <= 0:
		_fontSize = 16
	# 弹窗独立主题, 统一设置字体和字号.
	var _popupTheme := Theme.new()
	_popupTheme.default_font = _font
	_popupTheme.default_font_size = _fontSize
	popup.theme = _popupTheme
	# 把字体和字号应用到搜索框, 列表和状态栏.
	search.add_theme_font_override("font", _font)
	list.add_theme_font_override("font", _font)
	status.add_theme_font_override("font", _font)
	search.add_theme_font_size_override("font_size", _fontSize)
	list.add_theme_font_size_override("font_size", _fontSize)
	status.add_theme_font_size_override("font_size", maxi(_fontSize - 3, 11))


# 让搜索框获得焦点并把光标移到文本末尾.
func FocusSearch() -> void:
	if is_instance_valid(search):
		search.grab_focus()
		search.caret_column = search.text.length()


# 清空列表并显示全部候选, 没有候选时给出提示并禁用占位项.
func ShowAll() -> void:
	if not is_instance_valid(list):
		return
	list.clear()
	if candidates.is_empty():
		list.add_item("（该表里没有数据）")
		list.set_item_disabled(0, true)
		SetStatus("这张表现在没有可选数据", true)
		return
	# 把每个候选按行文字加入列表并写入键元数据.
	for _candidate in candidates:
		# 新加入列表的行下标, 用来写入候选键元数据.
		var _index := list.add_item(RowText(_candidate))
		list.set_item_metadata(_index, str(_candidate.get("key", "")))
	SelectCurrent()


## 输入 id / tag / 名称后跳到对应行; 列表始终是全量, 跳完可继续用上下键调整.
func JumpToQuery(query: String) -> void:
	if not is_instance_valid(list):
		return
	if candidates.is_empty():
		SetStatus("这张表现在没有可选数据", true)
		return
	# 去掉搜索词两端空白后的文本.
	var _raw := query.strip_edges()
	if _raw.is_empty():
		SelectCurrent()
		SetStatus(JumpHint(), false)
		return
	# 按搜索词计算匹配结果.
	var _matches := Matching(_raw)
	if not _matches.is_empty():
		# 第一条匹配的候选记录.
		var _candidate: Dictionary = _matches[0]
		SelectKey(str(_candidate.get("key", "")))
		SetStatus("已跳到：" + RowText(_candidate), false)
		return
	if _raw.is_valid_int():
		# 输入是整数时找编号最接近的候选.
		var _nearest := NearestNumeric(int(_raw))
		if not _nearest.is_empty():
			SelectKey(str(_nearest.get("key", "")))
			SetStatus("没有 ID %s，已跳到最近的：%s" % [_raw, RowText(_nearest)], true)
			return
	SetStatus("没找到“%s”；可用 ↑↓ 继续调整" % _raw, true)


# 在候选里找编号数字最接近目标数字的一条.
func NearestNumeric(target: int) -> Dictionary:
	# 目前最接近的候选记录.
	var _best: Dictionary = {}
	# 目前找到的最小差值, 初始为 32 位整数最大值.
	var _bestDiff := 2147483647
	# 遍历候选, 找编号数字最接近目标数字的一条.
	for _candidate in candidates:
		# 候选的编号文本.
		var _idText := str((_candidate as Dictionary).get("id", ""))
		if not _idText.is_valid_int():
			continue
		# 当前候选编号与目标数字的差的绝对值.
		var _diff := absi(int(_idText) - target)
		if _diff < _bestDiff:
			_bestDiff = _diff
			_best = _candidate
	return _best


# 根据当前值选中列表里的对应项.
func SelectCurrent() -> void:
	# 当前值对应的候选记录.
	var _candidate := FindCurrent()
	SelectKey(str(_candidate.get("key", current)))


# 按存储键选中列表项, 找不到就选第一项并滚动可见.
func SelectKey(key: String) -> void:
	if list.item_count == 0:
		return
	# 目标键在列表里的下标.
	var _index := IndexOfKey(key)
	if _index < 0:
		_index = 0
	list.select(_index)
	list.ensure_current_is_visible()


# 返回指定键在列表里的下标, 找不到返回负一.
func IndexOfKey(key: String) -> int:
	# 遍历列表项, 找到元数据等于目标键的下标.
	for _index in range(list.item_count):
		if str(list.get_item_metadata(_index)) == key:
			return _index
	return -1


# 上下移动列表选中项, 更新状态栏并保证选中项可见.
func MoveSelection(delta: int) -> void:
	if candidates.is_empty() or list.item_count == 0:
		return
	# 列表当前选中的下标列表.
	var _selected := list.get_selected_items()
	# 当前选中下标, 没有选中时从第一项开始.
	var _index := int(_selected[0]) if not _selected.is_empty() else 0
	_index = clampi(_index + delta, 0, list.item_count - 1)
	list.select(_index)
	list.ensure_current_is_visible()
	SetStatus("当前：%s（%d/%d）" % [list.get_item_text(_index), _index + 1, list.item_count], false)


# 处理搜索框上下键, 在列表里移动选中项.
func OnSearchGuiInput(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	# 当前处理的键盘事件.
	var _keyEvent := event as InputEventKey
	if not _keyEvent.pressed or _keyEvent.echo:
		return
	if _keyEvent.keycode == KEY_DOWN:
		MoveSelection(1)
		search.accept_event()
	elif _keyEvent.keycode == KEY_UP:
		MoveSelection(-1)
		search.accept_event()


# 设置状态栏文字, 警告时用黄色, 普通时用灰色.
func SetStatus(message: String, warning: bool) -> void:
	if not is_instance_valid(status):
		return
	status.text = message
	status.remove_theme_color_override("font_color")
	if warning:
		status.add_theme_color_override("font_color", Color("d8a657"))
	else:
		status.add_theme_color_override("font_color", Color(0.62, 0.62, 0.62, 1.0))


# 返回输入框空查询时的跳转提示.
func JumpHint() -> String:
	return "输入 id / tag / 名称跳转；↑↓ 调整，回车确认"


# 按编号, tag, 名称和键给候选打分并排序, 返回匹配列表.
func Matching(query: String) -> Array:
	# 去掉搜索词两端空白并转小写.
	var _needle := query.strip_edges().to_lower()
	# 收集匹配到的分数, 原始下标和候选记录.
	var _scored: Array = []
	# 遍历全部候选, 按编号, tag 和名称计算匹配分数.
	for _index in range(candidates.size()):
		# 当前遍历到的候选记录.
		var _candidate: Dictionary = candidates[_index]
		# 候选的编号, 转小写后参与匹配.
		var _idText := str(_candidate.get("id", "")).to_lower()
		# 候选的 tag, 转小写后参与匹配.
		var _tagText := str(_candidate.get("tag", "")).to_lower()
		# 候选的显示名称, 转小写后参与匹配.
		var _nameText := str(_candidate.get("label", "")).to_lower()
		# 候选的存储键, 转小写后参与包含匹配.
		var _keyText := str(_candidate.get("key", "")).to_lower()
		# 当前候选的匹配分数, 0 表示不匹配.
		var _score := 0
		# 空搜索词给 1 分, 完全相等给 3 分, 前缀给 2 分, 包含给 1 分.
		if _needle.is_empty():
			_score = 1
		elif _needle == _idText or _needle == _tagText or _needle == _nameText:
			_score = 3
		elif _idText.begins_with(_needle) or _tagText.begins_with(_needle) or _nameText.begins_with(_needle):
			_score = 2
		elif _idText.contains(_needle) or _tagText.contains(_needle) or _nameText.contains(_needle) or _keyText.contains(_needle):
			_score = 1
		# 有分数就记录, 最后按分数从高到低, 同分按原始顺序排序.
		if _score > 0:
			_scored.append({"score": _score, "index": _index, "candidate": _candidate})
	_scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["score"]) != int(b["score"]):
			return int(a["score"]) > int(b["score"])
		return int(a["index"]) < int(b["index"])
	)
	# 最终匹配结果列表.
	var _result: Array = []
	# 只保留按分数和原始下标排好序的候选记录.
	for _entry in _scored:
		_result.append(_entry["candidate"])
	return _result


# 生成候选在列表里的一行显示文字, 包含编号, 名称和 tag.
func RowText(candidate: Dictionary) -> String:
	# 候选的编号文本.
	var _idText := str(candidate.get("id", ""))
	# 候选的显示名称.
	var _nameText := str(candidate.get("label", ""))
	# 候选的 tag 文本.
	var _tagText := str(candidate.get("tag", ""))
	# 行显示文字, 编号为空时只显示名称.
	var _text := _nameText if _idText.is_empty() else "%s  %s" % [_idText, _nameText]
	if not _tagText.is_empty() and _tagText != _idText:
		_text += "  · " + _tagText
	return _text


# 确认列表当前选中项, 应用对应候选并关闭弹窗.
func ConfirmSelected() -> void:
	if candidates.is_empty():
		return
	# 列表当前选中的下标列表.
	var _selected := list.get_selected_items()
	if _selected.is_empty():
		return
	# 列表当前选中的第一项下标.
	var _index := int(_selected[0])
	# 列表选中项保存的键.
	var _key := str(list.get_item_metadata(_index))
	# 按选中的键在候选列表里找对应记录.
	for _candidate in candidates:
		if str((_candidate as Dictionary).get("key", "")) == _key:
			ApplyCandidate(_candidate)
			popup.hide()
			return


# 返回列表里当前选中项的键, 没有选中时返回空串.
func SelectedKey() -> String:
	# 列表当前选中的下标列表.
	var _selected := list.get_selected_items()
	if _selected.is_empty():
		return ""
	return str(list.get_item_metadata(int(_selected[0])))


# 发出转到请求, 没有可跳转的键时提示先选中一条.
func EmitJump() -> void:
	# 优先取当前选中项的键, 没有就用当前值.
	var _key := SelectedKey()
	if _key.is_empty():
		_key = current
	if _key.is_empty():
		SetStatus("先选中一条再跳转", true)
		return
	popup.hide()
	JumpRequested.emit(_key)


# 列表选中某项时应用候选并关闭弹窗.
func OnItemSelected(index: int) -> void:
	# 列表选中项保存的键.
	var _key := str(list.get_item_metadata(index))
	# 在候选列表里找到与选中项匹配的记录.
	for _candidate in candidates:
		if str((_candidate as Dictionary).get("key", "")) == _key:
			ApplyCandidate(_candidate)
			popup.hide()
			return


# 写入选中的键, 刷新显示并发出选中信号.
func ApplyCandidate(candidate: Dictionary) -> void:
	current = str(candidate.get("key", ""))
	UpdateDisplay()
	Picked.emit(current)


# 刷新按钮显示文字, 缺失值和提示文字.
func UpdateDisplay() -> void:
	# 当前值对应的候选记录.
	var _candidate := FindCurrent()
	if _candidate.is_empty():
		if current.is_empty():
			text = "（请选择）  ▾"
			remove_theme_color_override("font_color")
			tooltip_text = "点开下拉，可按 id / tag / 名称搜索"
		else:
			text = "（缺失）" + current + "  ▾"
			# 当前值缺失时显示红色缺失文字和提示.
			add_theme_color_override("font_color", Color("d95c52"))
			tooltip_text = "当前值在数据表里找不到：" + current
		return
	remove_theme_color_override("font_color")
	# 候选的编号文本.
	var _idText := str(_candidate.get("id", ""))
	# 候选的显示名称.
	var _nameText := str(_candidate.get("label", ""))
	text = _nameText + "  ▾" if _idText.is_empty() else "%s（%s）  ▾" % [_nameText, _idText]
	tooltip_text = "存储 tag：%s\n可输入 id / tag / 名称搜索" % str(_candidate.get("key", ""))


# 查找当前值对应的候选记录, 找不到返回空字典.
func FindCurrent() -> Dictionary:
	# 逐条查找与当前值匹配的候选, 先比 key 再比别名列表.
	for _candidate in candidates:
		# 当前遍历到的候选记录.
		var _row: Dictionary = _candidate
		if str(_row.get("key", "")) == current:
			return _row
		if (_row.get("aliases", []) as Array).has(current):
			return _row
	return {}