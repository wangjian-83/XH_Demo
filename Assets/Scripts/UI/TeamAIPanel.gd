# 队伍 AI 行为面板 , 按角色切换驻守或跟随模式 , 可拖拽并记住位置 .
extends PanelContainer





# 某角色行为模式改变时广播 .
signal BehaviorChanged(heroId: String, mode: String)

# 面板关闭时广播 .
signal Closed


# 通用面板拖拽 .
const PANEL_DRAG := preload("res://Assets/Scripts/UI/PanelDrag.gd")


# 驻守模式 .
const MODE_HOLD := "hold"

# 跟随模式 .
const MODE_FOLLOW := "follow"

# 与底栏的垂直间距 .
const BAR_GAP := 156.0

# 面板层级 , 保证置顶 .
const TOP_Z := 4096

# 面板位置存档键 .
const POS_SAVE_KEY := "settings/teamAiPanelPos"


# 七个角色行节点 .
var rows: Array = []

# 当前显示的角色 id 列表 .
var rowIds: Array = []

# 拖拽组件 .
var panelDrag = null

# 上次面板位置 .
var lastPos := Vector2.ZERO

# 是否已有记录位置 .
var hasLastPos := false


# 四条拖拽边条
@onready var dragStrips: Array = [%DragTop, %DragBottom, %DragLeft, %DragRight]



# 配好七行模式下拉 , 接上关闭按钮并恢复上次位置 .
func _ready() -> void:
	# 配好七行模式下拉并收集行节点
	for _i in range(1, 8):
		# 第 i 行容器及其模式下拉
		var _row := get_node("Margin/Box/Row%d" % _i) as HBoxContainer
		# 取该行的模式下拉框
		var _mode := _row.get_node("Mode") as OptionButton
		_mode.add_item("驻守")
		_mode.add_item("跟随")
		_mode.item_selected.connect(OnModeSelected.bind(_i - 1))
		rows.append(_row)
	(%CloseButton as Button).pressed.connect(OnClose)
	LoadSavedPosition()
	
	panelDrag = PANEL_DRAG.new()
	add_child(panelDrag)
	panelDrag.Setup(self, self, get_parent() as Control, dragStrips)
	
	panelDrag.connect("DragEnded", SavePosition)
	visibility_changed.connect(OnVisibilityChanged)



# 按出场名单填行 , 刷新名称与当前模式并置顶显示 .
func OpenPanel(roster: Array, names: Dictionary, behaviors: Dictionary) -> void:
	rowIds.clear()
	# 先隐藏多余行, 其余行填名字与当前模式
	for _i in range(rows.size()):
		# 当前行节点
		var _row: HBoxContainer = rows[_i]
		if _i >= roster.size():
			_row.visible = false
			continue
		# 当前行角色 id 并记入显示列表
		var _id := str(roster[_i])
		rowIds.append(_id)
		_row.visible = true
		(_row.get_node("Name") as Label).text = "%d %s" % [_i + 1, str(names.get(_id, _id))]
		# 取该行模式下拉并同步选择
		var _mode := _row.get_node("Mode") as OptionButton
		_mode.select(1 if str(behaviors.get(_id, MODE_HOLD)) == MODE_FOLLOW else 0)
	# 记下打开前是否可见, 用来决定是否套用位置
	var _keep := visible
	visible = true
	size = get_combined_minimum_size()
	
	if not _keep:
		position = lastPos if hasLastPos else get_viewport_rect().size - size - Vector2(14, BAR_GAP)
	
	z_index = TOP_Z
	move_to_front()
	if panelDrag != null:
		panelDrag.ClampIntoView()
	RememberPosition()



# 下拉切换回调 , 转发角色新行为模式 .
func OnModeSelected(index: int, rowIndex: int) -> void:
	if rowIndex < 0 or rowIndex >= rowIds.size():
		return
	BehaviorChanged.emit(rowIds[rowIndex], MODE_FOLLOW if index == 1 else MODE_HOLD)



# 关闭面板并广播 .
func OnClose() -> void:
	visible = false
	Closed.emit()



# 记下当前位置 .
func RememberPosition() -> void:
	lastPos = position
	hasLastPos = true



# 记位置并写入存档 .
func SavePosition() -> void:
	RememberPosition()
	# 取存档服务
	var _saves: Variant = Kernel.Saves
	if _saves == null:
		return
	_saves.SetValue(POS_SAVE_KEY, [lastPos.x, lastPos.y])



# 从存档读回上次位置 .
func LoadSavedPosition() -> void:
	# 取存档服务
	var _saves: Variant = Kernel.Saves
	if _saves == null:
		return
	# 读出保存的坐标数组
	var _raw: Variant = _saves.GetValue(POS_SAVE_KEY, null)
	if _raw is Array and (_raw as Array).size() == 2:
		lastPos = Vector2(float(_raw[0]), float(_raw[1]))
		hasLastPos = true



# 面板隐藏时保存位置 .
func OnVisibilityChanged() -> void:
	if not visible and is_inside_tree() and hasLastPos:
		SavePosition()
