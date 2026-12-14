# 开发用探针（不进游戏）：无头运行，加载演示场景并重建一次，然后把指定格子单独再发一遍，
# 把它画的每个三角形（种类、三个顶点的格坐标和高度、屏幕坐标、面积）打印出来。
# 用来回答“这一格到底画了什么、谁画的”。
# 用法：godot --headless --path <项目目录> --script <本文件的绝对路径>
# 改下面的 CELLS 换格子。输出里每行一个三角形，面积小于 MIN_AREA 的省略。
extends SceneTree

const CELLS: Array[Vector2i] = [Vector2i(8, 20), Vector2i(9, 20), Vector2i(10, 22), Vector2i(11, 22), Vector2i(6, 20), Vector2i(7, 20)]
const MIN_AREA := 0.0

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
	var half_w: float = relief.get("half_w")
	var half_h: float = relief.get("half_h")
	for cell in CELLS:
		var buckets: Dictionary = {}
		relief.call("_emit_cell", cell, buckets)
		print("=== cell ", cell, "  level=", relief.call("get_level", cell), "  ramp=", relief.call("get_ramp", cell))
		var keys := buckets.keys()
		keys.sort()
		for key in keys:
			var b = buckets[key]
			var idx: PackedInt32Array = b.idx
			for t in range(0, idx.size(), 3):
				var pts := PackedVector2Array()
				var info := ""
				for k in 3:
					var v: Vector2 = b.verts[idx[t + k]]
					var uv: Vector2 = b.uvs[idx[t + k]]
					var wp := Vector2(v.x, v.y + float(key) * 0.25)
					pts.append(wp)
					var c: Color = b.cols[idx[t + k]]
					if k == 0:
						info += "(%d,%d,%d) " % [roundi(c.r * 255.0), roundi(c.g * 255.0), roundi(c.b * 255.0)]
					info += " [uv %.2f,%.0f]" % [uv.x, uv.y * 2048.0]
					info += "(%.0f,%.0f)" % [wp.x - 5200.0, wp.y]
				var area: float = absf((pts[1] - pts[0]).cross(pts[2] - pts[0])) * 0.5
				if area < MIN_AREA:
					continue
				print("  band %d  area %5.0f %s" % [key, area, info])
	return true
