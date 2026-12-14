# 开发用探针（不进游戏）：打印土丘一带每条格边是不是崖沿（两端角点有没有高差），
# 以及这条边中点处两侧的高差（两端没高差但中间有高差 = 会被整条漏掉的崖沿）。
# 用法：godot --headless --path <项目目录> --script <本文件的绝对路径>
extends SceneTree

const FROM := Vector2i(5, 15)
const TO := Vector2i(15, 25)

var _demo: Node = null
var _done := false


func _process(_delta: float) -> bool:
	if _done:
		return true
	if _demo == null:
		_demo = (load("res://Modules/TerrainRelief/demo/ReliefDemo.tscn") as PackedScene).instantiate()
		root.add_child(_demo)
		return false
	if Engine.get_process_frames() < 6:
		return false
	_done = true
	var relief = _demo.get("relief")
	relief.call("rebuild")
	# 竖边（沿 y）：格子 (x,y) 的左边，对面是 (x-1,y)
	print("--- vertical edges: cell | other | d(p0) d(mid) d(p1)   (level of each)")
	for y in range(FROM.y, TO.y + 1):
		var row := ""
		for x in range(FROM.x, TO.x + 1):
			var c := Vector2i(x, y)
			var o := Vector2i(x - 1, y)
			var p0 := Vector2(x - 0.5, y - 0.5)
			var pm := Vector2(x - 0.5, y)
			var p1 := Vector2(x - 0.5, y + 0.5)
			var d0: float = relief.call("surface_height", c, p0) - relief.call("surface_height", o, p0)
			var dm: float = relief.call("surface_height", c, pm) - relief.call("surface_height", o, pm)
			var d1: float = relief.call("surface_height", c, p1) - relief.call("surface_height", o, p1)
			var e: Object = relief.call("_side_edge", c, 3)
			var cliff: bool = e.get("cliff")
			row += "%2d/%-2d %s %3d %3d %3d   " % [relief.call("get_level", c), relief.call("get_level", o),
				"C" if cliff else ".", roundi(d0), roundi(dm), roundi(d1)]
		print("y=%2d  %s" % [y, row])
	# 横边（沿 x）：格子 (x,y) 的上边，对面是 (x,y-1)
	print("--- horizontal edges: cell/other | d(p0) d(mid) d(p1)")
	for y in range(FROM.y, TO.y + 1):
		var row := ""
		for x in range(FROM.x, TO.x + 1):
			var c := Vector2i(x, y)
			var o := Vector2i(x, y - 1)
			var p0 := Vector2(x - 0.5, y - 0.5)
			var pm := Vector2(x, y - 0.5)
			var p1 := Vector2(x + 0.5, y - 0.5)
			var d0: float = relief.call("surface_height", c, p0) - relief.call("surface_height", o, p0)
			var dm: float = relief.call("surface_height", c, pm) - relief.call("surface_height", o, pm)
			var d1: float = relief.call("surface_height", c, p1) - relief.call("surface_height", o, p1)
			var e: Object = relief.call("_side_edge", c, 0)
			var cliff: bool = e.get("cliff")
			row += "%2d/%-2d %s %3d %3d %3d   " % [relief.call("get_level", c), relief.call("get_level", o),
				"C" if cliff else ".", roundi(d0), roundi(dm), roundi(d1)]
		print("y=%2d  %s" % [y, row])
	return true
