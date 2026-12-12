extends PanelContainer

## 队伍行为面板：每队一行（编号+名字+驻守/跟随），结构在 tscn，这里只填内容与发变更。
## 驻守=站在自己格子（分离默认）；跟随=跟当前主控走。行为在该队不被控制时生效。

signal BehaviorChanged( heroId: String, mode: String)
signal Closed

const MODE_HOLD := "hold"
const MODE_FOLLOW := "follow"
## 底栏高 144 + 缝隙 12：面板贴在底栏上方右侧。
const BAR_GAP := 156.0

var rows: Array = []
var rowIds: Array = []


func _ready() -> void:
	for _i in range(1, 8):
		var _row := get_node("Margin/Box/Row%d" % _i) as HBoxContainer
		var _mode := _row.get_node("Mode") as OptionButton
		_mode.AddItem("驻守")
		_mode.AddItem("跟随")
		_mode.itemSelected.connect(OnModeSelected.bind(_i - 1))
		rows.append(_row)
	(%CloseButton as Button).pressed.connect(OnClose)


## 世界侧开面板时喂名单/名字/当前行为；行数按名单显隐，尺寸收拢后贴右下。
func OpenPanel(roster: Array, names: Dictionary, behaviors: Dictionary) -> void:
	rowIds.clear()
	for _i in range(rows.size()):
		var _row: HBoxContainer = rows[_i]
		if _i >= roster.size():
			_row.visible = false
			continue
		var _id := str(roster[_i])
		rowIds.append(_id)
		_row.visible = true
		(_row.get_node("Name") as Label).text = "%d %s" % [_i + 1, str(names.get(_id, _id))]
		var _mode := _row.get_node("Mode") as OptionButton
		_mode.select(1 if str(behaviors.get(_id, MODE_HOLD)) == MODE_FOLLOW else 0)
	visible = true
	size = get_combined_minimum_size()
	position = get_viewport_rect().size - size - Vector2(14, BAR_GAP)


func OnModeSelected(index: int, rowIndex: int) -> void:
	if rowIndex < 0 or rowIndex >= rowIds.size():
		return
	BehaviorChanged.emit(rowIds[rowIndex], MODE_FOLLOW if index == 1 else MODE_HOLD)


func OnClose() -> void:
	visible = false
	Closed.emit()