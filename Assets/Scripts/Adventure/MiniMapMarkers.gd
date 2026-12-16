extends Control

# 小地图标记,画城镇和房子图标,怪物红点以及 NPC 绿点 .
# 绘制顺序,先城镇再房子,最后单位和 NPC .
const DRAW_ORDER := ["town", "building", "monster", "npc"]
# 怪物圆点的填充色 .
const MONSTER_COLOR := Color("e53935")
# NPC 圆点的填充色 .
const NPC_COLOR := Color("57c84d")
# 图标和圆点的深色描边色 .
const OUTLINE_COLOR := Color("0e1218")
# 房子图标墙面填充色 .
const HOUSE_WALL := Color("ece4d0")
# 房子图标屋顶填充色 .
const HOUSE_ROOF := Color("aa6842")
# 城镇归属配色表,按 owner 取阵营填充色 .
const TOWN_FILL := {
	"blue": Color("528cf0"),
	"red": Color("c0584c"),
}
# 城镇无归属或未知归属时的中立填充色 .
const TOWN_NEUTRAL := Color("beb8a4")

# 当前要绘制的标记条目列表,每项是带 kind 和 uv 的字典 .
var items: Array = []


# 设置标记数据并请求重绘 .
func SetMarkers(items: Array) -> void:
	self.items = items
	queue_redraw()


# 清空所有标记并请求重绘 .
func ClearMarkers() -> void:
	items.clear()
	queue_redraw()


# 控件尺寸变化时重新绘制标记 .
func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


# 绘制全部标记,按类型顺序遍历,再按条目逐个画 .
func _draw() -> void:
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
			# 标记在小地图上的相对坐标,范围是零到一 .
			var _uv: Vector2 = _item.get("uv", Vector2(-1.0, -1.0))
			if _uv.x < 0.0 or _uv.x > 1.0 or _uv.y < 0.0 or _uv.y > 1.0:
				continue
			# 标记在小地图控件里的中心点 .
			var _center := _uv * size
			# 小地图是圆形的,图标中心只画在内切圆里,建筑还留一点边距 .
			if _center.distance_to(size * 0.5) > size.x * 0.5 - 6.0:
				continue
			match _kind:
				"town":
					DrawTown(_center, str(_item.get("owner", "")))
				"building":
					DrawBuilding(_center)
				_:
					DrawUnit(_center, NPC_COLOR if _kind == "npc" else MONSTER_COLOR)


# 画单位圆点,深色外圈加彩色内芯 .
func DrawUnit(center: Vector2, color: Color) -> void:
	draw_circle(center, 3.4, OUTLINE_COLOR)
	draw_circle(center, 2.6, color)


# 画城镇图标,按归属填色,上方三个城垛,下方一个门洞 .
func DrawTown(center: Vector2, owner: String) -> void:
	# 按归属取城镇填充色,没有记录时用中立色 .
	var _fill: Color = TOWN_FILL.get(owner, TOWN_NEUTRAL)
	draw_rect(Rect2(center + Vector2(-4.5, -3.0), Vector2(9.0, 6.0)), OUTLINE_COLOR, true)
	draw_rect(Rect2(center + Vector2(-3.8, -2.3), Vector2(7.6, 4.6)), _fill, true)
	# 依次画三个城垛,每个城垛都是深色外框加填色内芯 .
	for _k in [-2.6, 0.0, 2.6]:
		draw_rect(Rect2(center + Vector2(_k - 1.0, -4.6), Vector2(2.0, 2.2)), OUTLINE_COLOR, true)
		draw_rect(Rect2(center + Vector2(_k - 0.6, -4.2), Vector2(1.2, 1.6)), _fill, true)
	draw_rect(Rect2(center + Vector2(-1.0, 0.2), Vector2(2.0, 2.6)), OUTLINE_COLOR, true)


# 画房子图标,深色屋顶加米白墙面 .
func DrawBuilding(center: Vector2) -> void:
	# 外层屋顶三角形的三个顶点 .
	var _roof := PackedVector2Array([
		center + Vector2(0.0, -3.0),
		center + Vector2(-2.8, -0.2),
		center + Vector2(2.8, -0.2),
	])
	draw_colored_polygon(_roof, OUTLINE_COLOR)
	# 内层屋顶三角形的三个顶点 .
	var _roofInner := PackedVector2Array([
		center + Vector2(0.0, -2.2),
		center + Vector2(-2.0, -0.5),
		center + Vector2(2.0, -0.5),
	])
	draw_colored_polygon(_roofInner, HOUSE_ROOF)
	draw_rect(Rect2(center + Vector2(-1.9, -0.2), Vector2(3.8, 3.2)), OUTLINE_COLOR, true)
	draw_rect(Rect2(center + Vector2(-1.3, 0.2), Vector2(2.6, 2.4)), HOUSE_WALL, true)
