extends Node

## 轨迹预设窗口的截图探针：把窗口建起来，载入默认路线，截一张图。
## 用法（要真窗口，不能加 --headless）：
##   Godot --path . res://tests/PathWindowShot.tscn

const PATH_WINDOW := preload("res://Addons/AiGraph/PathPresetWindow.gd")


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _window = PATH_WINDOW.new()
	add_child(_window)
	await get_tree().process_frame
	_window.call("OpenFor", {})
	for _i in range(12):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var _image: Image = _window.get_texture().get_image()
	if _image != null and _image.get_width() > 0:
		var _path := "res://tests/pathWindowShot.png"
		_image.save_png(_path)
		print("SHOT %s %dx%d" % [_path, _image.get_width(), _image.get_height()])
	else:
		print("SHOT_FAILED")
	# 第二张：一条带弯曲与平滑的手画路线，验画布能把弧段画出来。
	var _canvas = _window.get("canvas")
	var _route := {
		"anchor": "view",
		"smooth": 0.6,
		"points": [[-11.5, 0.0], [-6.0, -2.5], [0.0, 1.5], [6.0, -1.0], [11.5, 0.0]],
		"bends": [0.4, -0.5, 0.5, -0.3],
	}
	_canvas.call("LoadRoute", _route, Vector2(1920, 1080), 0.5)
	for _i in range(6):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var _image2: Image = _window.get_texture().get_image()
	if _image2 != null and _image2.get_width() > 0:
		var _path2 := "res://tests/pathWindowShot2.png"
		_image2.save_png(_path2)
		print("SHOT %s %dx%d" % [_path2, _image2.get_width(), _image2.get_height()])
	get_tree().quit(0)
