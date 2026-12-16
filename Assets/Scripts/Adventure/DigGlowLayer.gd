extends Node2D

# 挖掘光晕层 , 透视状态开启时 , 在有货格上方画一圈很淡的径向柔光 , 使用 shader , 不用贴图 .

# 光晕着色器 .
const GLOW_SHADER := preload("res://Assets/Resources/Shaders/DigGlow.gdshader")
# 世界逻辑脚本 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

# 光晕直径 , 单位为像素 , 一格宽约 176 , 一格高约 88 .
const GLOW_SIZE := Vector2(160.0, 80.0)
# 光晕强度 , 太低在草地上看不见 , 太高会盖住地面 .
const GLOW_INTENSITY := 0.78

# 单格尺寸 , 宽 176 高 88 .
var tile := Vector2(176.0, 88.0)
# 地图高度 , 用于等距投影计算 .
var MapH := 0
# 已创建的光晕节点表 , 键为格子坐标 .
var nodes: Dictionary = {}
# 透视光晕是否开启 .
var active := false
# 有货格信息表 , 键为格子坐标 .
var goods: Dictionary = {}


# 设置格尺寸与地图高度 , 光晕位置按等距格心计算 .
func Setup(tile: Vector2, mapH: int) -> void:
	self.tile = tile
	self.MapH = mapH
	Rebuild()


# 按格做差量更新 , 只移除离开范围的格 , 只重建新增或数据变化的格 .
func SetGoods(cells: Dictionary) -> void:
	# 本次传入的有货格信息副本 .
	var _next: Dictionary = cells.duplicate(true)
	# 移除本次已经不存在的格子 .
	for _rawCell in nodes.keys():
		# 当前格子坐标 .
		var _cell: Vector2i = _rawCell
		if not _next.has(_cell):
			RemoveNode(_cell)
	# 检查新增或有变化的有货格 .
	for _rawCell in _next.keys():
		# 当前格子坐标 .
		var _cell: Vector2i = _rawCell
		# 当前有货格信息 .
		var _info: Dictionary = _next[_cell]
		if not goods.has(_cell) or goods[_cell] != _info:
			goods[_cell] = _info
			if active:
				EnsureNode(_cell, _info, true)
	# 清理旧表里已经不存在的格子 .
	for _rawCell in goods.keys():
		# 当前格子坐标 .
		var _cell: Vector2i = _rawCell
		if not _next.has(_cell):
			goods.erase(_cell)


# 设置透视开关 , 只有开启时才显示光晕 .
func SetReveal(on: bool) -> void:
	# 透视开关是否发生变化 .
	var _changed := active != on
	active = on
	visible = on
	if not on or not _changed:
		return
	# 开启透视时给已有有货格补建光晕 .
	for _rawCell in goods.keys():
		# 当前格子坐标 .
		var _cell: Vector2i = _rawCell
		EnsureNode(_cell, goods[_cell])


# 当前是否已开启透视显示 .
func IsRevealed() -> bool:
	return active


# 当前显示的光晕数量 , 供测试脚本读取 .
func GlowCount() -> int:
	return nodes.size()


# 清空旧光晕并重建当前全部有货格的光晕 .
func Rebuild() -> void:
	# 先清掉全部旧光晕 .
	for _rawCell in nodes.keys():
		# 当前格子坐标 .
		var _cell: Vector2i = _rawCell
		RemoveNode(_cell)
	visible = active
	if not active:
		return
	# 待创建光晕的格子列表 .
	var _cells: Array = goods.keys()
	_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x))
	# 按格子顺序逐个创建光晕 .
	for _raw in _cells:
		# 当前格子坐标 .
		var _cell: Vector2i = _raw
		EnsureNode(_cell, goods[_cell])


# 为一个有货格创建或刷新光晕节点 .
func EnsureNode(cell: Vector2i, info: Dictionary, replace: bool = false) -> void:
	if nodes.has(cell):
		if not replace:
			return
		RemoveNode(cell)
	# 光晕颜色十六进制文本 .
	var _colorText := str(info.get("glowColor", "ffffff"))
	# 光晕矩形节点 .
	var _node := ColorRect.new()
	_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_node.size = GLOW_SIZE
	_node.position = CellCenter(cell) - GLOW_SIZE * 0.5
	# 光晕着色器材质 .
	var _material := ShaderMaterial.new()
	_material.shader = GLOW_SHADER
	_material.set_shader_parameter("glow_color", HexColor(_colorText))
	_material.set_shader_parameter("intensity", GLOW_INTENSITY)
	_node.material = _material
	add_child(_node)
	nodes[cell] = _node


# 移除指定格子的光晕节点 .
func RemoveNode(cell: Vector2i) -> void:
	# 待移除的光晕节点 .
	var _node: Variant = nodes.get(cell, null)
	if _node != null and is_instance_valid(_node):
		_node.queue_free()
	nodes.erase(cell)


# 计算格子的等距投影中心 , 与场景物件使用同一套坐标系 .
func CellCenter(cell: Vector2i) -> Vector2:
	return WORLD_LOGIC.CellCenter(cell, MapH, tile)


# 把十六进制颜色文本转成颜色值 .
func HexColor(text: String) -> Color:
	# 去掉颜色前缀后的十六进制文本 .
	var _value := text.strip_edges().trim_prefix("#")
	if _value.length() != 6:
		return Color(1, 1, 1, 1)
	return Color(
		float(("0x" + _value.substr(0, 2)).hex_to_int()) / 255.0,
		float(("0x" + _value.substr(2, 2)).hex_to_int()) / 255.0,
		float(("0x" + _value.substr(4, 2)).hex_to_int()) / 255.0,
		1.0)
