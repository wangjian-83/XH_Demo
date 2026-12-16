@tool
class_name RandomMapPreview
extends Control

## 编辑器预览：和游戏内同一套等距地面着色器（iso_ground），俯视/等距一致。
## 物件点、出生点、悬停格子按等距坐标叠加。

signal CellSelected(cell: Vector2i)

const OBJECT_COLORS := {
	"town": Color("e8c77a"),
	"mine": Color("d08a3c"),
	"resource": Color("6cc38d"),
	"monster": Color("d95c52"),
	"chest": Color("e0d060"),
	"mountain": Color("8a9a8a"),
	"rock": Color("6a6a6a"),
	"prop": Color("7fa86a"),
	"npc": Color("5ab0d8"),
}

var map: Dictionary = {}
var hoverCell := Vector2i(-1, -1)

var mapW := 0
var mapH := 0
var halfW := 8.0
var halfH := 4.0
var origin := Vector2.ZERO
var originOffset := Vector2.ZERO

@onready var terrain: ColorRect = $Terrain
@onready var overlay: Control = $Overlay
var shaderMaterial: ShaderMaterial


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	shaderMaterial = terrain.material as ShaderMaterial
	overlay.set("preview", self)
	resized.connect(OnResized)
	queue_redraw()


func SetMap(newMap: Dictionary) -> void:
	map = newMap
	hoverCell = Vector2i(-1, -1)
	mapW = int(map.get("width", 0))
	mapH = int(map.get("height", 0))
	RebuildTypeMap()
	UpdateGeometry()
	overlay.queue_redraw()


func RebuildTypeMap() -> void:
	if shaderMaterial == null or mapW <= 0 or mapH <= 0:
		return
	var _tiles: Array = map.get("tiles", [])
	var _image := Image.create(mapW, mapH, false, Image.FORMAT_RGBA8)
	for _y in range(mapH):
		var _row: Array = _tiles[_y] if _y < _tiles.size() else []
		for _x in range(mapW):
			var _terrainId := int(_row[_x]) if _x < _row.size() else 0
			_image.set_pixel(_x, _y, Color(float(_terrainId) / 255.0, 0.0, 0.0, 1.0))
	shaderMaterial.set_shader_parameter("type_map", ImageTexture.create_from_image(_image))
	shaderMaterial.set_shader_parameter("mapSize", Vector2(mapW, mapH))


func OnResized() -> void:
	UpdateGeometry()
	overlay.queue_redraw()


func UpdateGeometry() -> void:
	if mapW <= 0 or mapH <= 0:
		return
	var _sideW := minf(size.x, size.y * 2.0)
	var _sideH := _sideW * 0.5
	if _sideH > size.y:
		_sideH = size.y
		_sideW = _sideH * 2.0
	_sideW = maxf(4.0, _sideW)
	_sideH = maxf(2.0, _sideH)
	halfW = _sideW / float(mapW + mapH)
	halfH = halfW * 0.5
	originOffset = Vector2(float(mapH) * halfW, halfH)
	origin = Vector2((size.x - _sideW) * 0.5, (size.y - _sideH) * 0.5)
	terrain.position = origin
	terrain.size = Vector2(_sideW, _sideH)
	if shaderMaterial != null:
		shaderMaterial.set_shader_parameter("rect_size", Vector2(_sideW, _sideH))
		shaderMaterial.set_shader_parameter("origin_offset", originOffset)
		shaderMaterial.set_shader_parameter("half_w", halfW)
		shaderMaterial.set_shader_parameter("half_h", halfH)


func DrawOverlay(canvas: CanvasItem) -> void:
	if map.is_empty() or mapW <= 0:
		return
	var _radius := maxf(2.0, halfW * 0.55)
	for _obj in map.get("objects", []):
		if not (_obj is Dictionary):
			continue
		var _cell := Vector2i(int((_obj as Dictionary).get("x", -1)), int((_obj as Dictionary).get("y", -1)))
		var _objectType := str((_obj as Dictionary).get("type", ""))
		var _center := CellCenter(_cell)
		# 水里的石头描白圈，和陆上物件区分。
		if bool((_obj as Dictionary).get("reef", false)):
			canvas.draw_circle(_center, _radius + 1.6, Color(1, 1, 1, 0.95))
		else:
			canvas.draw_circle(_center, _radius + 1.0, Color(0.05, 0.05, 0.05, 0.85))
		canvas.draw_circle(_center, _radius, OBJECT_COLORS.get(_objectType, Color.WHITE))
	for _start in map.get("starts", []):
		var _hero: Dictionary = (_start as Dictionary).get("hero", {})
		var _cell := Vector2i(int(_hero.get("x", -1)), int(_hero.get("y", -1)))
		if _cell.x < 0:
			continue
		var _center := CellCenter(_cell)
		canvas.draw_circle(_center, maxf(3.0, _radius * 1.3), Color(0.95, 0.95, 0.95, 0.95))
		canvas.draw_arc(_center, maxf(3.5, _radius * 1.5), 0.0, TAU, 20, Color("6f9fd8"), 2.0)
	if hoverCell.x >= 0:
		var _center := CellCenter(hoverCell)
		var _points := PackedVector2Array([
			_center + Vector2(0, -halfH), _center + Vector2(halfW, 0),
			_center + Vector2(0, halfH), _center + Vector2(-halfW, 0),
			_center + Vector2(0, -halfH),
		])
		canvas.draw_polyline(_points, Color(1, 1, 1, 0.9), 1.5)


func CellAt(local: Vector2) -> Vector2i:
	if mapW <= 0 or halfW <= 0.0:
		return Vector2i(-1, -1)
	var _p := local - origin - originOffset
	var _x := (_p.x / halfW + _p.y / halfH) * 0.5
	var _y := (_p.y / halfH - _p.x / halfW) * 0.5
	var _cell := Vector2i(roundi(_x), roundi(_y))
	if _cell.x < 0 or _cell.y < 0 or _cell.x >= mapW or _cell.y >= mapH:
		return Vector2i(-1, -1)
	return _cell


func CellCenter(cell: Vector2i) -> Vector2:
	return origin + originOffset + Vector2(
		(cell.x - cell.y) * halfW,
		(cell.x + cell.y) * halfH
	)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var _cell := CellAt((event as InputEventMouseMotion).position)
		if _cell != hoverCell:
			hoverCell = _cell
			overlay.queue_redraw()
		return
	if event is InputEventMouseButton:
		var _button := event as InputEventMouseButton
		if _button.pressed and _button.button_index == MOUSE_BUTTON_LEFT:
			var _cell := CellAt(_button.position)
			if _cell.x >= 0:
				CellSelected.emit(_cell)
				accept_event()
