extends Control

# 小地图标记,城镇/房子图标，怪红点,NPC 绿点 .
# 常量: draworder .
const DRAW_ORDER := ["town", "building", "monster", "npc"]
# 常量: 怪物color .
const MONSTER_COLOR := Color("e53935")
# 常量: NPCcolor .
const NPC_COLOR := Color("57c84d")
# 常量: outlinecolor .
const OUTLINE_COLOR := Color("0e1218")
# 常量: housewall .
const HOUSE_WALL := Color("ece4d0")
# 常量: houseroof .
const HOUSE_ROOF := Color("aa6842")
# 常量: town填充 .
const TOWN_FILL := {
	"blue": Color("528cf0"),
	"red": Color("c0584c"),
}
# 常量: town中立 .
const TOWN_NEUTRAL := Color("beb8a4")

# 条目 .
var items: Array = []


# 设置标记 .
func SetMarkers(items: Array) -> void:
	self.items = items
	queue_redraw()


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
	if size.x <= 0.0 or size.y <= 0.0:
		return
	for _kind in DRAW_ORDER:
		for _raw in items:
			if not (_raw is Dictionary):
				continue
			var _item: Dictionary = _raw
			if str(_item.get("kind", "")) != _kind:
				continue
			var _uv: Vector2 = _item.get("uv", Vector2(-1.0, -1.0))
			if _uv.x < 0.0 or _uv.x > 1.0 or _uv.y < 0.0 or _uv.y > 1.0:
				continue
			var _center := _uv * size
			# 圆形小图：图标中心只画在内切圆里（建筑留一点边距）。
			if _center.distance_to(size * 0.5) > size.x * 0.5 - 6.0:
				continue
			match _kind:
				"town":
					DrawTown(_center, str(_item.get("owner", "")))
				"building":
					DrawBuilding(_center)
				_:
					DrawUnit(_center, NPC_COLOR if _kind == "npc" else MONSTER_COLOR)


# draw单位 .
func DrawUnit(center: Vector2, color: Color) -> void:
	draw_circle(center, 3.4, OUTLINE_COLOR)
	draw_circle(center, 2.6, color)


# drawtown .
func DrawTown(center: Vector2, owner: String) -> void:
	var _fill: Color = TOWN_FILL.get(owner, TOWN_NEUTRAL)
	draw_rect(Rect2(center + Vector2(-4.5, -3.0), Vector2(9.0, 6.0)), OUTLINE_COLOR, true)
	draw_rect(Rect2(center + Vector2(-3.8, -2.3), Vector2(7.6, 4.6)), _fill, true)
	for _k in [-2.6, 0.0, 2.6]:
		draw_rect(Rect2(center + Vector2(_k - 1.0, -4.6), Vector2(2.0, 2.2)), OUTLINE_COLOR, true)
		draw_rect(Rect2(center + Vector2(_k - 0.6, -4.2), Vector2(1.2, 1.6)), _fill, true)
	draw_rect(Rect2(center + Vector2(-1.0, 0.2), Vector2(2.0, 2.6)), OUTLINE_COLOR, true)


# drawbuilding .
func DrawBuilding(center: Vector2) -> void:
	var _roof := PackedVector2Array([
		center + Vector2(0.0, -3.0),
		center + Vector2(-2.8, -0.2),
		center + Vector2(2.8, -0.2),
	])
	draw_colored_polygon(_roof, OUTLINE_COLOR)
	var _roofInner := PackedVector2Array([
		center + Vector2(0.0, -2.2),
		center + Vector2(-2.0, -0.5),
		center + Vector2(2.0, -0.5),
	])
	draw_colored_polygon(_roofInner, HOUSE_ROOF)
	draw_rect(Rect2(center + Vector2(-1.9, -0.2), Vector2(3.8, 3.2)), OUTLINE_COLOR, true)
	draw_rect(Rect2(center + Vector2(-1.3, 0.2), Vector2(2.6, 2.4)), HOUSE_WALL, true)
