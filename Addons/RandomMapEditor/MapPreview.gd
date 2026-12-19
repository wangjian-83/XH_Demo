@tool
class_name RandomMapPreview
extends Control

## 编辑器预览, 和游戏内同一套等距地面着色器 (iso 地面着色器), 俯视/等距一致.
## 物件点, 出生点, 悬停格子按等距坐标叠加.

signal CellSelected(cell: Vector2i)

# 各类物件在预览里画点的颜色表.
const OBJECT_COLORS := {
	"town": Color("e8c77a"),
	"mine": Color("d08a3c"),
	"resource": Color("6cc38d"),
	"monster": Color("d95c52"),
	# 以下依次是宝箱, 山体, 岩石, 装饰物, NPC 的配色.
	"chest": Color("e0d060"),
	"mountain": Color("8a9a8a"),
	"rock": Color("6a6a6a"),
	"prop": Color("7fa86a"),
	"npc": Color("5ab0d8"),
	"cave": Color("b886f0"),
}

# 当前预览的地图数据字典.
var map: Dictionary = {}
# 鼠标悬停的格子, x 或 y 小于 0 表示没有悬停.
var hoverCell := Vector2i(-1, -1)

# 地图宽度格数.
var mapW := 0
# 地图高度格数.
var mapH := 0
# 等距格子半宽像素.
var halfW := 8.0
# 等距格子半高像素.
var halfH := 4.0
# 地面矩形左上角在控件里的位置.
var origin := Vector2.ZERO
# 等距原点偏移, 把格子坐标映射到菱形区域.
var originOffset := Vector2.ZERO

# 地面着色器所在的矩形节点.
@onready var terrain: ColorRect = $Terrain
# 叠加层节点, 负责画物件和悬停框.
@onready var overlay: Control = $Overlay
# 地面矩形的着色器材质缓存.
var shaderMaterial: ShaderMaterial


# 初始化鼠标过滤, 着色器引用和尺寸变化监听.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	shaderMaterial = terrain.material as ShaderMaterial
	overlay.set("preview", self)
	resized.connect(OnResized)
	queue_redraw()


# 切换预览地图并重算贴图和几何.
func SetMap(newMap: Dictionary) -> void:
	map = newMap
	hoverCell = Vector2i(-1, -1)
	# 纯参数模板没有 tiles, 不铺一格子假草地; 地面只在有地形数据时显示.
	var _hasTiles := not (map.get("tiles", []) as Array).is_empty()
	terrain.visible = _hasTiles
	mapW = int(map.get("width", 0)) if _hasTiles else 0
	mapH = int(map.get("height", 0)) if _hasTiles else 0
	RebuildTypeMap()
	UpdateGeometry()
	overlay.queue_redraw()


# 把地形编号写成类型贴图传给地面着色器.
func RebuildTypeMap() -> void:
	if shaderMaterial == null or mapW <= 0 or mapH <= 0:
		return
	# 取地图二维地形数组.
	var _tiles: Array = map.get("tiles", [])
	# 新建与地图同尺寸的 RGBA 图像.
	var _image := Image.create(mapW, mapH, false, Image.FORMAT_RGBA8)
	# 逐行扫描地形数组.
	for _y in range(mapH):
		# 取当前行, 越界时用空数组.
		var _row: Array = _tiles[_y] if _y < _tiles.size() else []
		# 逐列扫描当前行.
		for _x in range(mapW):
			# 取格子地形编号, 越界按 0 处理.
			var _terrainId := int(_row[_x]) if _x < _row.size() else 0
			_image.set_pixel(_x, _y, Color(float(_terrainId) / 255.0, 0.0, 0.0, 1.0))
	shaderMaterial.set_shader_parameter("typeMap", ImageTexture.create_from_image(_image))
	shaderMaterial.set_shader_parameter("mapSize", Vector2(mapW, mapH))


# 控件尺寸变化时重算几何并刷新覆盖层.
func OnResized() -> void:
	UpdateGeometry()
	overlay.queue_redraw()


# 按控件大小和地图尺寸计算等距缩放与原点, 同步给着色器.
func UpdateGeometry() -> void:
	if mapW <= 0 or mapH <= 0:
		return
	# 按 2 比 1 的比例试算等距区域宽度.
	var _sideW := minf(size.x, size.y * 2.0)
	# 等距区域高度取宽度的一半.
	var _sideH := _sideW * 0.5
	# 高度超出控件时改按高度收缩宽度.
	if _sideH > size.y:
		_sideH = size.y
		_sideW = _sideH * 2.0
	# 给等距区域设最小尺寸, 再按地图格数算出格子半宽半高和原点偏移.
	_sideW = maxf(4.0, _sideW)
	_sideH = maxf(2.0, _sideH)
	halfW = _sideW / float(mapW + mapH)
	halfH = halfW * 0.5
	originOffset = Vector2(float(mapH) * halfW, halfH)
	# 把地面矩形位置尺寸同步给地面节点, 并把等距参数传给着色器.
	origin = Vector2((size.x - _sideW) * 0.5, (size.y - _sideH) * 0.5)
	terrain.position = origin
	terrain.size = Vector2(_sideW, _sideH)
	if shaderMaterial != null:
		shaderMaterial.set_shader_parameter("rectSize", Vector2(_sideW, _sideH))
		shaderMaterial.set_shader_parameter("originOffset", originOffset)
		shaderMaterial.set_shader_parameter("halfW", halfW)
		shaderMaterial.set_shader_parameter("halfH", halfH)


# 在给定画布上画物件点, 出生点和悬停格.
func DrawOverlay(canvas: CanvasItem) -> void:
	if map.is_empty() or mapW <= 0:
		return
	# 物件圆点半径随格子大小变化.
	var _radius := maxf(2.0, halfW * 0.55)
	# 遍历地图物件画出对应颜色的点.
	for _obj in map.get("objects", []):
		if not (_obj is Dictionary):
			continue
		# 取物件所在格子坐标.
		var _cell := Vector2i(int((_obj as Dictionary).get("x", -1)), int((_obj as Dictionary).get("y", -1)))
		# 取物件类型名.
		var _objectType := str((_obj as Dictionary).get("type", ""))
		# 算物件格子的等距中心点.
		var _center := CellCenter(_cell)
		# 水里的石头描白圈, 和陆上物件区分.
		if bool((_obj as Dictionary).get("reef", false)):
			canvas.draw_circle(_center, _radius + 1.6, Color(1, 1, 1, 0.95))
		else:
			canvas.draw_circle(_center, _radius + 1.0, Color(0.05, 0.05, 0.05, 0.85))
		canvas.draw_circle(_center, _radius, OBJECT_COLORS.get(_objectType, Color.WHITE))
	# 遍历各出生点画出英雄标记.
	for _start in map.get("starts", []):
		# 取出生点里的英雄信息.
		var _hero: Dictionary = (_start as Dictionary).get("hero", {})
		# 取英雄所在格子坐标.
		var _cell := Vector2i(int(_hero.get("x", -1)), int(_hero.get("y", -1)))
		if _cell.x < 0:
			continue
		# 算英雄格子的等距中心点.
		var _center := CellCenter(_cell)
		canvas.draw_circle(_center, maxf(3.0, _radius * 1.3), Color(0.95, 0.95, 0.95, 0.95))
		canvas.draw_arc(_center, maxf(3.5, _radius * 1.5), 0.0, TAU, 20, Color("6f9fd8"), 2.0)
	if hoverCell.x >= 0:
		# 算悬停格子的等距中心点.
		var _center := CellCenter(hoverCell)
		# 菱形四角和闭合点的坐标集合.
		var _points := PackedVector2Array([
			_center + Vector2(0, -halfH), _center + Vector2(halfW, 0),
			_center + Vector2(0, halfH), _center + Vector2(-halfW, 0),
			_center + Vector2(0, -halfH),
		])
		canvas.draw_polyline(_points, Color(1, 1, 1, 0.9), 1.5)


# 控件坐标反算等距格子坐标, 越界返回无效值.
func CellAt(local: Vector2) -> Vector2i:
	if mapW <= 0 or halfW <= 0.0:
		return Vector2i(-1, -1)
	# 减去原点偏移得到等距坐标.
	var _p := local - origin - originOffset
	# 由等距坐标反算格子 x.
	var _x := (_p.x / halfW + _p.y / halfH) * 0.5
	# 由等距坐标反算格子 y.
	var _y := (_p.y / halfH - _p.x / halfW) * 0.5
	# 四舍五入得到格子坐标.
	var _cell := Vector2i(roundi(_x), roundi(_y))
	if _cell.x < 0 or _cell.y < 0 or _cell.x >= mapW or _cell.y >= mapH:
		return Vector2i(-1, -1)
	return _cell


# 格子坐标转等距中心点控件坐标.
func CellCenter(cell: Vector2i) -> Vector2:
	return origin + originOffset + Vector2(
		(cell.x - cell.y) * halfW,
		(cell.x + cell.y) * halfH
	)


# 处理悬停高亮和左键选中格子.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		# 鼠标移动时实时算悬停格子.
		var _cell := CellAt((event as InputEventMouseMotion).position)
		if _cell != hoverCell:
			hoverCell = _cell
			overlay.queue_redraw()
		return
	if event is InputEventMouseButton:
		# 转成鼠标按键事件.
		var _button := event as InputEventMouseButton
		if _button.pressed and _button.button_index == MOUSE_BUTTON_LEFT:
			# 算点击位置对应的格子.
			var _cell := CellAt(_button.position)
			if _cell.x >= 0:
				CellSelected.emit(_cell)
				accept_event()
