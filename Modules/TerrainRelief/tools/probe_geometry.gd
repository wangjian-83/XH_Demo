# 开发用探针（不进游戏）：无头运行，加载演示场景，把起伏网格按条带顺序软件光栅化成纯色图，
# 并把几个屏幕点上的三角形按绘制顺序打印出来。用来核对几何和遮挡关系。
# 用法：godot --headless --path <项目目录> --script <本文件的绝对路径>
# 改下面的 CAM_CELL / ZOOM / SCREEN_POINTS 换观察点。
extends SceneTree

const CAM_CELL := Vector2(18.0, 10.0)
const ZOOM := 3.0
const OUT := "E:/GodotProject/WebGameGD/XunHuanGD/Modules/TerrainRelief/shots/_probe_render.png"
const SCREEN_POINTS: Array[Vector2] = [Vector2(865, 390), Vector2(880, 336), Vector2(790, 270)]

var _demo: Node = null
var _done := false


static func _cross(a: Vector2, b: Vector2, c: Vector2) -> float:
	return (b - a).cross(c - a)


static func _in_tri(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var d1 := _cross(a, b, p)
	var d2 := _cross(b, c, p)
	var d3 := _cross(c, a, p)
	var neg := d1 < -0.01 or d2 < -0.01 or d3 < -0.01
	var pos := d1 > 0.01 or d2 > 0.01 or d3 > 0.01
	return not (neg and pos)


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
	var cam: Vector2 = relief.call("surface_pos", Vector2(CAM_CELL))
	var origin: Vector2 = relief.get("origin")
	var half_w: float = relief.get("half_w")
	var half_h: float = relief.get("half_h")
	var probes := PackedVector2Array()
	for sp in SCREEN_POINTS:
		probes.append(cam + (sp - Vector2(640, 360)) / ZOOM)
	var names := {0.0: "top", 0.25: "strip", 0.5: "wall"}
	var img := Image.create(1280, 720, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.12, 0.12, 0.14))
	var bands: Array = relief.call("band_nodes")
	for bi in bands.size():
		var band: Node2D = bands[bi]
		var mesh: ArrayMesh = band.mesh
		if mesh.get_surface_count() <= 0:
			continue
		var arrays := mesh.surface_get_arrays(0)
		var verts: PackedVector2Array = arrays[Mesh.ARRAY_VERTEX]
		var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var band_y := band.position.y
		for t in range(0, idx.size(), 3):
			var ids: Array[int] = [idx[t], idx[t + 1], idx[t + 2]]
			var pts := PackedVector2Array()
			var tri := PackedVector2Array()
			for k in 3:
				var v := verts[ids[k]]
				var wp := Vector2(v.x, v.y + band_y)
				pts.append(wp)
				tri.append(Vector2(640.0, 360.0) + (wp - cam) * ZOOM)
			if absf(_cross(pts[0], pts[1], pts[2])) < 0.5:
				continue
			var c: Color = cols[ids[0]]
			var col := Color(0.45, 0.78, 0.36)
			if c.r < 0.125:
				var qc := Vector2i(int(floorf(uvs[ids[0]].x + 0.5)), int(floorf(uvs[ids[0]].y + 0.5)))
				if c.b > 0.5:
					# 石阶格里的梯道
					col = Color(0.35, 0.65, 1.0)
				elif relief.call("is_stair", qc):
					# 石阶格里的肩台
					col = Color(0.2, 0.35, 0.6)
				elif relief.call("is_ramp", qc):
					col = Color(1.0, 0.1, 0.1)
			elif c.r < 0.375:
				col = Color(0.1, 0.9, 0.95) if c.b > 0.75 else (Color(1.0, 0.9, 0.1) if c.b > 0.25 else Color(0.05, 0.3, 0.08))
			else:
				col = Color(0.78, 0.14, 0.9) if c.g < 0.25 else Color(0.62, 0.36, 0.16)
			var x0 := maxi(int(floorf(minf(tri[0].x, minf(tri[1].x, tri[2].x)))), 0)
			var x1 := mini(int(ceilf(maxf(tri[0].x, maxf(tri[1].x, tri[2].x)))), 1279)
			var y0 := maxi(int(floorf(minf(tri[0].y, minf(tri[1].y, tri[2].y)))), 0)
			var y1 := mini(int(ceilf(maxf(tri[0].y, maxf(tri[1].y, tri[2].y)))), 719)
			for py in range(y0, y1 + 1):
				for px in range(x0, x1 + 1):
					if _in_tri(Vector2(px + 0.5, py + 0.5), tri[0], tri[1], tri[2]):
						img.set_pixel(px, py, col)
			for pi in probes.size():
				if not _in_tri(probes[pi], pts[0], pts[1], pts[2]):
					continue
				var line := "P%d band#%d tri%d %s" % [pi, bi, t / 3, names.get(c.r, "r=%f" % c.r)]
				for k in 3:
					var dx: float = (pts[k].x - origin.x) / half_w
					var s: float = (pts[k].y - half_h) / half_h
					line += "   [x%d=%.2f s=%.2f h=%.0f g=%.2f]" % [
						k, dx, s, uvs[ids[k]].y * 2048.0, cols[ids[k]].g]
				print(line)
	img.save_png(OUT)
	print("saved ", OUT)
	return true
