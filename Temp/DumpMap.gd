extends SceneTree

## 临时探针：按截图参数生成 1024² 地图，存逐格地形 PNG，便于直观看湖的形状。

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const MAP_DOC := preload("res://Assets/Scripts/Adventure/MapDocument.gd")

const COLORS := {
	0: Color("cbddac"),
	1: Color("c9b38e"),
	2: Color("4d6b4d"),
	3: Color("18bac7"),
	4: Color("6e7c78"),
	5: Color("b0966e"),
	6: Color("beaa8c"),
	7: Color("8c8278"),
	8: Color("d2bea0"),
	9: Color("966e50"),
}


func _initialize() -> void:
	var _doc = MAP_DOC.new()
	if not _doc.open():
		printerr("模板打开失败")
		quit(1)
		return
	var _options: Dictionary = _doc.Options()
	_options["width"] = 1024
	_options["height"] = 1024
	_options["seed"] = 693658
	_options["water"] = 0.28
	_options["sea"] = 0.03
	var _job: Variant = GEN.CreateJob(_options)
	var _steps := 0
	while not bool(_job.get("done")):
		_job.call("Step")
		_steps += 1
		if _steps > 200000:
			printerr("超时")
			quit(1)
			return
	var _map: Dictionary = _job.get("map")
	var _tiles: Array = _map.get("tiles", [])
	var _w: int = int(_map.get("width", 0))
	var _h: int = int(_map.get("height", 0))
	var _counts := {}
	for _y in range(_h):
		for _x in range(_w):
			var _t := int(_tiles[_y][_x])
			_counts[_t] = int(_counts.get(_t, 0)) + 1
	var _image := Image.create(_w, _h, false, Image.FORMAT_RGB8)
	for _y in range(_h):
		for _x in range(_w):
			var _t := int(_tiles[_y][_x])
			_image.set_pixel(_x, _y, COLORS.get(_t, Color.MAGENTA))
	_image.save_png("res://Temp/_map_1024.png")
	var _total := _w * _h
	print("DUMP size=%d,%d steps=%d water=%d (%.2f%%)" % [
		_w, _h, _steps, int(_counts.get(3, 0)), float(_counts.get(3, 0)) * 100.0 / float(_total)])
	var _keys := _counts._keys()
	_keys.sort()
	for _k in _keys:
		print("  terrain %d -> %d (%.2f%%)" % [int(_k), int(_counts[_k]), float(_counts[_k]) * 100.0 / float(_total)])
	quit(0)
