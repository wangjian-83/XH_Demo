extends Control

# 大地图标记层,只画「已探索」格里点名的物件——城镇/矿洞/资源点/宝箱/房子 .
# 常量: draworder .
const DRAW_ORDER := ["building", "resource", "chest", "mine", "town"]
# 常量: 填充 .
const FILL := {
	"gold": Color("f6c650"),
	"sawmill": Color("b07a3c"),
	"ore": Color("9ea8b2"),
	"crystal": Color("6cdaff"),
}
# 常量: town填充 .
const TOWN_FILL := {
	"blue": Color("528cf0"),
	"red": Color("c0584c"),
}
# 常量: town中立 .
const TOWN_NEUTRAL := Color("beb8a4")

# 条目 .
var items: Array = []
# 地图尺寸 .
var mapSize := Vector2i.ZERO


# 设置标记 .
func SetMarkers(items: Array, mapSize: Vector2i) -> void:
	self.items = items
	self.MapSize = mapSize
	queue_redraw()


# 世界格尺寸（宽×高），给平移件做鼠标坐标反解用 .
func MapSize() -> Vector2i:
	return mapSize


# 清空标记 .
func ClearMarkers() -> void:
	items.clear()
	queue_redraw()


# 通知 .
func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


# draw .
func _draw() -> void:
	if items.is_empty() or mapSize.x <= 0 or mapSize.y <= 0:
		return
	if size.x <= 0.0 or size.y <= 0.0:
		return
	for _kind in DRAW_ORDER:
		for _raw in items:
			if not (_raw is Dictionary):
				continue
			var _item: Dictionary = _raw
			if str(_item.get("kind", "")) != _kind:
				continue
			var _cell: Vector2i = _item.get("cell", Vector2i.ZERO)
			var _center := CellUv(_cell) * size
			match _kind:
				"building":
					DrawBuilding(_center)
				"resource":
					DrawResource(_center, str(_item.get("resource", "")))
				"chest":
					DrawChest(_center)
				"mine":
					DrawMine(_center)
				"town":
					DrawTown(_center, str(_item.get("owner", "")))


# 格uv .
func CellUv(cell: Vector2i) -> Vector2:
	var _span := float(maxi(mapSize.x + mapSize.y, 1))
	return Vector2(
		(float(cell.x) - float(cell.y) + float(mapSize.y)) / _span,
		(float(cell.x) + float(cell.y) + 1.0) / _span)


# drawbuilding .
func DrawBuilding(center: Vector2) -> void:
	var _roof := PackedVector2Array([
		center + Vector2(0.0, -4.0),
		center + Vector2(-3.5, -1.0),
		center + Vector2(3.5, -1.0),
	])
	draw_colored_polygon(_roof, Color("1e160e"))
	var _roofInner := PackedVector2Array([
		center + Vector2(0.0, -3.0),
		center + Vector2(-2.5, -1.2),
		center + Vector2(2.5, -1.2),
	])
	draw_colored_polygon(_roofInner, Color("aa6842"))
	draw_rect(Rect2(center + Vector2(-2.5, -1.2), Vector2(5.0, 4.5)), Color("1e160e"), true)
	draw_rect(Rect2(center + Vector2(-1.8, -0.6), Vector2(3.6, 3.3)), Color("ece4d0"), true)


# drawresource .
func DrawResource(center: Vector2, resource: String) -> void:
	draw_circle(center, 3.4, Color("0e1218"))
	draw_circle(center, 2.5, FILL.get(resource, Color("f0f0f0")))


# drawchest .
func DrawChest(center: Vector2) -> void:
	draw_rect(Rect2(center + Vector2(-3.0, -3.0), Vector2(6.0, 6.0)), Color("281c08"), true)
	draw_rect(Rect2(center + Vector2(-2.2, -2.2), Vector2(4.4, 4.4)), Color("ecbc3e"), true)
	draw_line(center + Vector2(-2.2, -0.2), center + Vector2(2.2, -0.2), Color("784814"), 1.0)


# drawmine .
func DrawMine(center: Vector2) -> void:
	var _diamond := PackedVector2Array([
		center + Vector2(0.0, -4.0),
		center + Vector2(4.0, 0.0),
		center + Vector2(0.0, 4.0),
		center + Vector2(-4.0, 0.0),
	])
	draw_colored_polygon(_diamond, Color("de9c36"))
	_diamond.append(_diamond[0])
	draw_polyline(_diamond, Color("26180a"), 1.0)


# drawtown .
func DrawTown(center: Vector2, owner: String) -> void:
	var _fill: Color = TOWN_FILL.get(owner, TOWN_NEUTRAL)
	draw_rect(Rect2(center + Vector2(-6.5, -4.0), Vector2(13.0, 9.0)), Color("0a0d12"), true)
	draw_rect(Rect2(center + Vector2(-5.5, -3.0), Vector2(11.0, 7.0)), _fill, true)
	for _k in [-3.5, 0.0, 3.5]:
		draw_rect(Rect2(center + Vector2(_k - 1.5, -7.0), Vector2(3.0, 4.0)),
			Color("0a0d12"), true)
		draw_rect(Rect2(center + Vector2(_k - 1.0, -6.5), Vector2(2.0, 3.0)), _fill, true)
	draw_rect(Rect2(center + Vector2(-1.5, 0.0), Vector2(3.0, 4.0)), Color("1c1812"), true)