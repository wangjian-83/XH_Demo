extends Node

## 一次性探针：开雨 + 强风，截图看倾斜与是否报错。

var view: Node = null
var frames := 0
var readyDone := false
var shot := 0


func _ready() -> void:
	# Kernel.boot 已移出 WorldView（10.2 搬家）：探针自己先起底座再装世界。
	if not await Kernel.Boot():
		print("PROBE boot failed")
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	view = _packed.instantiate()
	add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null:
		return
	if not readyDone:
		if not bool(view.get("loaded")):
			if frames > 6000:
				print("PROBE timeout")
				get_tree().quit(1)
			return
		readyDone = true
		view.get("_env").call("SetWeather", &"lightRain")
		view.set("windTarget", 2.0)
		view.set("wind", 2.0)
		view.set("windApplied", -1.0)
		frames = 0
		return
	if shot == 0 and frames > 90:
		shot = 1
		Save()
		view.set("windTarget", 0.0)
		view.set("wind", 0.0)
		view.set("windApplied", -1.0)
		frames = 0
	elif shot == 1 and frames > 90:
		shot = 2
		Save()
		print("PROBE done")
		get_tree().quit(0)


func Save() -> void:
	# headless 下拿不到视口纹理：存图只在有窗口时做。
	var _image := get_viewport().get_texture().get_image()
	var _path := "res://tests/windPower.png" if shot == 0 else "res://tests/windCalm.png"
	if _image != null:
		_image.save_png(_path)
		print("PROBE saved %s" % _path)
