# 开发用出图台（不进游戏）：加载演示场景，清空起伏，按参数程序生成几块台地，截图后退出。
# 用法：godot --path <项目目录> --script <本文件的绝对路径> -- seed=3 x=19 y=6 r=5 lv=1 layers=1 sat=2 zoom=0.6 out=<png> [keep=1]
# keep 等于 1 时不清空示例地形，只在旁边加一块。带 w 参数时在台地边上试摆楼梯贴图（后面做）。
extends SceneTree

var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _arg(args: PackedStringArray, key: String, fallback: float) -> float:
	for a in args:
		if a.begins_with(key + "="):
			return float(a.trim_prefix(key + "="))
	return fallback


func _run() -> void:
	# 启动参数。
	var args := OS.get_cmdline_user_args()
	var demo: Node = (load("res://Modules/TerrainRelief/demo/ReliefDemo.tscn") as PackedScene).instantiate()
	root.add_child(demo)
	for i in 8:
		await process_frame
	var relief = demo.get("relief")
	if _arg(args, "keep", 0.0) < 0.5:
		relief.call("clear")
		demo.call("_clear_objects")
	var cells: Array = []
	if _arg(args, "bw", 0.0) > 0.5:
		# 调试：摆一块方方正正的土坡台地，看直边上坡带的形状.
		var bx := int(_arg(args, "bx", 19))
		var by := int(_arg(args, "by", 7))
		for yy in range(by, by + int(_arg(args, "bh", 3))):
			for xx in range(bx, bx + int(_arg(args, "bw", 3))):
				var c := Vector2i(xx, yy)
				relief.call("set_level", c, int(_arg(args, "lv", 1)))
				relief.call("set_soft", c, _arg(args, "soft", 1.0) > 0.5)
				cells.append(c)
	else:
		cells = relief.call("grow_plateau",
			Vector2i(int(_arg(args, "x", 19)), int(_arg(args, "y", 7))),
			_arg(args, "r", 5.0), int(_arg(args, "lv", 1)), int(_arg(args, "seed", -1)),
			int(_arg(args, "sat", 2)), int(_arg(args, "layers", 1)))
	print("grow_plateau seed=%d cells=%d" % [relief.get("plateau_seed"), cells.size()])
	relief.call("rebuild")
	if _arg(args, "printmap", 0.0) > 0.5:
		var ms: Vector2i = relief.get("map_size")
		for yy in range(ms.y):
			var line := "%2d " % yy
			for xx in range(ms.x):
				var cc := Vector2i(xx, yy)
				var ch := "."
				if relief.call("get_level", cc) > 0:
					ch = str(relief.call("get_level", cc))
					if relief.call("is_ramp", cc):
						ch = "r"
					elif relief.call("is_soft", cc):
						ch = ch.to_lower()
				line += ch
			print(line)
		var hdr := "   "
		for xx in range(ms.x):
			hdr += str(xx % 10)
		print(hdr)
	if demo.get("help_panel") != null:
		demo.help_panel.visible = false
	for s in demo.get("signs"):
		s[0].visible = false
	# 镜头对准这块台地。
	var cam: Camera2D = demo.get("camera")
	var zoom := _arg(args, "zoom", 0.6)
	cam.zoom = Vector2(zoom, zoom)
	cam.position = relief.call("surface_pos", Vector2(_arg(args, "x", 19), _arg(args, "y", 7)))
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var out := ""
	for a in args:
		if a.begins_with("out="):
			out = a.trim_prefix("out=")
	if out == "":
		out = "E:/GodotProject/WebGameGD/XunHuanGD/Modules/TerrainRelief/shots/_plateau_lab.png"
	var image := root.get_viewport().get_texture().get_image()
	image.save_png(out)
	print("saved ", out)
	# 调试：把土坡带的三角形按条带导出(绝对屏幕位置), 拿去画图查接缝.
	for a in args:
		if a.begins_with("dump="):
			_dump_banks(relief, a.trim_prefix("dump="), cam)
	quit()


func _dump_banks(relief: Node, path: String, cam: Camera2D) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	var first := true
	var bands: Node = relief.get("_bands_root")
	for node in bands.get_children():
		if not node is MeshInstance2D:
			continue
		var mesh: ArrayMesh = node.mesh
		var arrays := mesh.surface_get_arrays(0)
		var verts: PackedVector2Array = arrays[Mesh.ARRAY_VERTEX]
		var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var off: Vector2 = node.position
		for t in range(0, idx.size(), 3):
			var ok := true
			for k in 3:
				if absf(cols[idx[t + k]].r - 0.125) > 0.01:
					ok = false
			if not ok:
				continue
			if first:
				f.store_string("CAM %.2f %.2f %.2f
" % [cam.global_position.x, cam.global_position.y, cam.zoom.x])
				first = false
			var line := "T %d" % int(roundi(off.y * 4.0))
			for k in 3:
				var vi := idx[t + k]
				line += " %.2f %.2f %.3f %.3f %.3f %.3f" % [
					verts[vi].x + off.x, verts[vi].y + off.y, cols[vi].a,
					uvs[vi].x, uvs[vi].y, cols[vi].b]
			f.store_string(line + "\n")
	f.close()
	print("dumped ", path)
