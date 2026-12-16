extends Control

# 棋盘之上的高亮层: 技能射程, 攻击点, 当前单位占地框 .
# z_index=1, 必须低于棋子 .

# 目标格填充色 .
const COLOR_TARGET_CELL_FILL := Color(0.95, 0.20, 0.16, 0.22)
# 目标格边色 .
const COLOR_TARGET_CELL_EDGE := Color(1.0, 0.30, 0.24, 0.95)
# 棋盘逻辑 .
@warning_ignore("shadowed_global_identifier")
# 棋盘逻辑脚本 .
const BATTLE_BOARD_LOGIC := preload("res://Assets/Scripts/Battle/BattleBoardLogic.gd")

# 所属棋盘 .
var Board


# 设为穿透层 .
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 1


# 画全部高亮 .
func _draw() -> void:
	if Board == null:
		return
	# 棋盘左上角基准点 .
	var _viewOrigin: Vector2 = BATTLE_BOARD_LOGIC.BoardOrigin(Board.size,
		BattleModelDefine.COLS, BattleModelDefine.ROWS, BattleGridBoard.TW, BattleGridBoard.TH)
	DrawCurrent(_viewOrigin)
	# 画普通可选目标格 .
	for _rawCell in Board.TargetCells.keys():
		# 当前格子坐标 .
		var _cell: Vector2i = _rawCell
		DrawCell(_cell, _viewOrigin, Color(0, 0, 0, 0), BattleGridBoard.COLOR_TARGET_EDGE, 2.0, 0.86)
	# 画红色危险目标格 .
	for _rawCell in Board.TargetRedCells.keys():
		# 当前格子坐标 .
		var _cell: Vector2i = _rawCell
		DrawCell(_cell, _viewOrigin, COLOR_TARGET_CELL_FILL, COLOR_TARGET_CELL_EDGE, 2.2, 0.92)
	# 画已选中格子 .
	for _rawCell in Board.SelectedCells.keys():
		# 当前格子坐标 .
		var _cell: Vector2i = _rawCell
		DrawCell(_cell, _viewOrigin, BattleGridBoard.COLOR_SELECT_FILL, BattleGridBoard.COLOR_SELECT_EDGE, 3.5, 0.92)
	if Board.SelectedCells.is_empty() and Board.HoverPreview \
			and Board.TargetCells.has(Board.HoverCell):
		DrawCell(Board.HoverCell, _viewOrigin, BattleGridBoard.COLOR_SELECT_FILL,
			BattleGridBoard.COLOR_SELECT_EDGE, 3.5, 0.92)


# 只画整块外轮廓, 内部接缝不画 .
func DrawCurrent(viewOrigin: Vector2) -> void:
	# 当前占地外轮廓点集 .
	var _points: PackedVector2Array = BATTLE_BOARD_LOGIC.OutlinePoints(Board.CurrentCells,
		viewOrigin, BattleGridBoard.TW, BattleGridBoard.TH)
	if _points.is_empty():
		return
	draw_polyline(_points, Board.CurrentColor, 3.0)


# 画一个格子高亮 .
func DrawCell(cell: Vector2i, viewOrigin: Vector2, fill: Color, border: Color, width: float, inset: float) -> void:
	# 格子中心点 .
	var _center: Vector2 = BATTLE_BOARD_LOGIC.CellCenter(cell, viewOrigin, BattleGridBoard.TW, BattleGridBoard.TH)
	# 菱形四个角点 .
	var _points := BATTLE_BOARD_LOGIC.DiamondPoints(_center, BattleGridBoard.TW, BattleGridBoard.TH, inset)
	if fill.a > 0.0:
		draw_colored_polygon(_points, fill)
	if border.a > 0.0:
		draw_polyline(PackedVector2Array([_points[0], _points[1], _points[2], _points[3], _points[0]]), border, width)
