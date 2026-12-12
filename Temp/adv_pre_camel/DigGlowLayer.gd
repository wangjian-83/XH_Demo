extends Node2D

# 挖掘光晕层,透视状态开启时，在有货格上方画一圈很淡的径向柔光（shader，不用贴图） .

# 常量: 光晕着色 .
const GLOW_SHADER := preload("res://Assets/Resources/Shaders/DigGlow.gdshader")
# 常量: 世界逻辑 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

# 光晕直径（像素）,一格宽约 176,一格高约 88 .
const GLOW_SIZE := Vector2(160.0, 80.0)
# 光晕强度,太低在草地上看不见，太高会盖住地面 .
const GLOW_INTENSITY := 0.78

# tile .
var tile := Vector2(176.0, 88.0)
# 地图h .
var mapH := 0
# nodes .
var nodes: Dictionary = {}
# 激活 .
var active := false
# goods .
var goods: Dictionary = {}


# 设置格尺寸与地图高,光晕位置按等距格心计算 .
func Setup(tile: Vector2, mapH: int) -> void:
	self.tile = tile
	self.MapH = mapH
	Rebuild()


# 按格做差量更新,只移除离开范围的格，只重建新增或数据变化的格 .
func SetGoods(cells: Dictionary) -> void:
	var _next: Dictionary = cells.duplicate(true)
	for _rawCell in nodes.keys():
		var _cell: Vector2i = _rawCell
		if not _next.has(_cell):
			RemoveNode(_cell)
	for _rawCell in _next.keys():
		var _cell: Vector2i = _rawCell
		var _info: Dictionary = _next[_cell]
		if not goods.has(_cell) or goods[_cell] != _info:
			goods[_cell] = _info
			if active:
				EnsureNode(_cell, _info, true)
	for _rawCell in goods.keys():
		var _cell: Vector2i = _rawCell
		if not _next.has(_cell):
			goods.erase(_cell)


# 透视开关,只有为 true 时才显示光晕 .
func SetReveal(on: bool) -> void:
	var _changed := active != on
	active = on
	visible = on
	if not on or not _changed:
		return
	for _rawCell in goods.keys():
		var _cell: Vector2i = _rawCell
		EnsureNode(_cell, goods[_cell])


# 是否revealed .
func IsRevealed() -> bool:
	return active


# 当前显示的光晕数量（探针用） .
func GlowCount() -> int:
	return nodes.size()


# 重建 .
func Rebuild() -> void:
	for _rawCell in nodes.keys():
		var _cell: Vector2i = _rawCell
		RemoveNode(_cell)
	visible = active
	if not active:
		return
	var _cells: Array = goods.keys()
	_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x))
	for _raw in _cells:
		var _cell: Vector2i = _raw
		EnsureNode(_cell, goods[_cell])


# ensurenode .
func EnsureNode(cell: Vector2i, info: Dictionary, replace: bool = false) -> void:
	if nodes.has(cell):
		if not replace:
			return
		RemoveNode(cell)
	var _colorText := str(info.get("glowColor", "ffffff"))
	var _node := ColorRect.new()
	_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_node.size = GLOW_SIZE
	_node.position = CellCenter(cell) - GLOW_SIZE * 0.5
	var _material := ShaderMaterial.new()
	_material.shader = GLOW_SHADER
	_material.set_shader_parameter("glowColor", HexColor(_colorText))
	_material.set_shader_parameter("intensity", GLOW_INTENSITY)
	_node._material = _material
	add_child(_node)
	nodes[cell] = _node


# 移除node .
func RemoveNode(cell: Vector2i) -> void:
	var _node: Variant = nodes.get(cell, null)
	if _node != null and is_instance_valid(_node):
		_node.queue_free()
	nodes.erase(cell)


# 等距格心,与场景物件同一套投影（origin 在 map_root 原点） .
func CellCenter(cell: Vector2i) -> Vector2:
	return WORLD_LOGIC.CellCenter(cell, mapH, tile)


# hexcolor .
func HexColor(text: String) -> Color:
	var _value := text.strip_edges().trim_prefix("#")
	if _value.length() != 6:
		return Color(1, 1, 1, 1)
	return Color(
		float(("0x" + _value.substr(0, 2)).hex_to_int()) / 255.0,
		float(("0x" + _value.substr(2, 2)).hex_to_int()) / 255.0,
		float(("0x" + _value.substr(4, 2)).hex_to_int()) / 255.0,
		1.0)
