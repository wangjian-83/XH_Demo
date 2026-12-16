extends Control

# 大地图标记层,只画已探索格里点名的物件,包括城镇,矿洞,资源点,宝箱和房子 .
# 绘制顺序,按建筑,资源,宝箱,矿洞,城镇依次叠画 .
const DRAW_ORDER := ["building", "resource", "chest", "mine", "town"]
# 资源点颜色表,按资源类型取填充色 .
const FILL := {
	"gold": Color("f6c650"),
	"sawmill": Color("b07a3c"),
	"ore": Color("9ea8b2"),
	"crystal": Color("6cdaff"),
}
# 城镇归属配色表,按 owner 取阵营填充色 .
const TOWN_FILL := {
	"blue": Color("528cf0"),
	"red": Color("c0584c"),
}
# 城镇无归属或未知归属时的中立填充色 .
const TOWN_NEUTRAL := Color("beb8a4")

# 当前要绘制的标记条目列表,每项是带 kind 和 cell 的字典 .
var items: Array = []
# 世界地图的格尺寸,宽和高用于把格坐标换算成 uv .
var mapSize := Vector2i.ZERO


# 设置标记数据和地图尺寸,然后请求重绘 .
func SetMarkers(items: Array, mapSize: Vector2i) -> void:
	self.items = items
	self.mapSize = mapSize
	queue_redraw()


# 返回世界格尺寸,宽和高,给平移件做鼠标坐标反解用 .
func MapSize() -> Vector2i:
	return mapSize


# 清空所有标记并请求重绘 .
func ClearMarkers() -> void:
	items.clear()
	queue_redraw()


# 控件尺寸变化时重新绘制标记 .
func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


# 绘制全部标记,先按类型顺序遍历,再按条目逐个画 .
func _draw() -> void:
	if items.is_empty() or mapSize.x <= 0 or mapSize.y <= 0:
		return
	if size.x <= 0.0 or size.y <= 0.0:
		return
	# 按绘制顺序逐类处理,保证后画的类型盖在上面 .
	for _kind in DRAW_ORDER:
		# 遍历每个标记条目,跳过不是字典的脏数据 .
		for _raw in items:
			if not (_raw is Dictionary):
				continue
			# 当前标记条目,已确认是字典 .
			var _item: Dictionary = _raw
			if str(_item.get("kind", "")) != _kind:
				continue
			# 标记所在的世界格坐标 .
			var _cell: Vector2i = _item.get("cell", Vector2i.ZERO)
			# 当前标记在控件内对应的屏幕中心点 .
			var _center := CellUv(_cell) * size
			# 按标记类型分发到对应的绘制函数 .
			match _kind:
				"building":
					DrawBuilding(_center)
				"resource":
					DrawResource(_center, str(_item.get("resource", "")))
				# 宝箱,矿洞和城镇分别调用自己的绘制函数 .
				"chest":
					DrawChest(_center)
				"mine":
					DrawMine(_center)
				"town":
					DrawTown(_center, str(_item.get("owner", "")))


# 把格坐标换算成 0 到 1 的地图 uv,采用斜向等距投影 .
func CellUv(cell: Vector2i) -> Vector2:
	# 地图总跨度,防止除零 .
	var _span := float(maxi(mapSize.x + mapSize.y, 1))
	return Vector2(
		(float(cell.x) - float(cell.y) + float(mapSize.y)) / _span,
		(float(cell.x) + float(cell.y) + 1.0) / _span)


# 画房子图标,深色屋顶加米白墙面 .
func DrawBuilding(center: Vector2) -> void:
	# 外层屋顶三角形的三个顶点 .
	var _roof := PackedVector2Array([
		center + Vector2(0.0, -4.0),
		center + Vector2(-3.5, -1.0),
		center + Vector2(3.5, -1.0),
	])
	draw_colored_polygon(_roof, Color("1e160e"))
	# 内层屋顶三角形的三个顶点 .
	var _roofInner := PackedVector2Array([
		center + Vector2(0.0, -3.0),
		center + Vector2(-2.5, -1.2),
		center + Vector2(2.5, -1.2),
	])
	draw_colored_polygon(_roofInner, Color("aa6842"))
	draw_rect(Rect2(center + Vector2(-2.5, -1.2), Vector2(5.0, 4.5)), Color("1e160e"), true)
	draw_rect(Rect2(center + Vector2(-1.8, -0.6), Vector2(3.6, 3.3)), Color("ece4d0"), true)


# 画资源点图标,外圈深色描边,内圈按资源类型填色 .
func DrawResource(center: Vector2, resource: String) -> void:
	draw_circle(center, 3.4, Color("0e1218"))
	draw_circle(center, 2.5, FILL.get(resource, Color("f0f0f0")))


# 画宝箱图标,金色箱体加一条横向锁缝 .
func DrawChest(center: Vector2) -> void:
	draw_rect(Rect2(center + Vector2(-3.0, -3.0), Vector2(6.0, 6.0)), Color("281c08"), true)
	draw_rect(Rect2(center + Vector2(-2.2, -2.2), Vector2(4.4, 4.4)), Color("ecbc3e"), true)
	draw_line(center + Vector2(-2.2, -0.2), center + Vector2(2.2, -0.2), Color("784814"), 1.0)


# 画矿洞图标,菱形外框加描边 .
func DrawMine(center: Vector2) -> void:
	# 菱形矿洞轮廓的四个顶点 .
	var _diamond := PackedVector2Array([
		center + Vector2(0.0, -4.0),
		center + Vector2(4.0, 0.0),
		center + Vector2(0.0, 4.0),
		center + Vector2(-4.0, 0.0),
	])
	draw_colored_polygon(_diamond, Color("de9c36"))
	_diamond.append(_diamond[0])
	draw_polyline(_diamond, Color("26180a"), 1.0)


# 画城镇图标,按归属填色,上方三个城垛,下方一个门洞 .
func DrawTown(center: Vector2, owner: String) -> void:
	# 按归属取城镇填充色,没有记录时用中立色 .
	var _fill: Color = TOWN_FILL.get(owner, TOWN_NEUTRAL)
	draw_rect(Rect2(center + Vector2(-6.5, -4.0), Vector2(13.0, 9.0)), Color("0a0d12"), true)
	draw_rect(Rect2(center + Vector2(-5.5, -3.0), Vector2(11.0, 7.0)), _fill, true)
	# 依次画三个城垛,每个城垛都是深色外框加填色内芯 .
	for _k in [-3.5, 0.0, 3.5]:
		draw_rect(Rect2(center + Vector2(_k - 1.5, -7.0), Vector2(3.0, 4.0)),
			Color("0a0d12"), true)
		draw_rect(Rect2(center + Vector2(_k - 1.0, -6.5), Vector2(2.0, 3.0)), _fill, true)
	draw_rect(Rect2(center + Vector2(-1.5, 0.0), Vector2(3.0, 4.0)), Color("1c1812"), true)