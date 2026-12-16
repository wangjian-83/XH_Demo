extends Node

## 一次性探针：聊天框 /m x,y 命令（中英文逗号，走路中传送，越界/格式错误）。


var view: Node = null
var frames := 0
var started := false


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
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		if frames > 12000:
			print("PROBE timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().process_frame
	# 1) 真·聊天框入口：塞文本 + 回车发送
	# 聊天入口 9.4 搬进 UI 件 hud_bar：输入框从 _hud 取，发送走 hud 的 _send_chat。
	var _hud: Node = view.get("hudView").get("hud")
	var _input: TextEdit = _hud.get("chatInput")
	_input.text = "/m 100,120"
	_hud.call("SendChat")
	await get_tree().create_timer(0.35).timeout
	print("PROBE en_comma hero=%s" % [str(view.get("heroView").get("_heroCell"))])
	# headless 下拿不到视口纹理：存图只在有窗口时做，功能断言不依赖它。
	if DisplayServer.get_name() != "headless":
		var _image := get_viewport().get_texture().get_image()
		if _image != null:
			_image.save_png("res://tests/teleportShot.png")
			print("PROBE saved res://tests/_teleport_shot.png")
	# 2) 中文逗号 + 空格
	_input.text = "/m 150，60"
	_hud.call("SendChat")
	await get_tree().process_frame
	print("PROBE cn_comma hero=%s" % [str(view.get("heroView").get("_heroCell"))])
	# 3) 普通消息不吞
	_input.text = "hello"
	_hud.call("SendChat")
	await get_tree().process_frame
	print("PROBE plain hero=%s" % [str(view.get("heroView").get("_heroCell"))])
	# 4) 格式错 / 越界不传送
	_input.text = "/m abc,3"
	_hud.call("SendChat")
	_input.text = "/m 0,5"
	_hud.call("SendChat")
	_input.text = "/m 999,5"
	_hud.call("SendChat")
	await get_tree().process_frame
	print("PROBE bad hero=%s" % [str(view.get("heroView").get("_heroCell"))])
	# 5) 走路途中传送：先迈一步，随后 /m 抢走
	var _grid = view.get("loader").get("_grid")
	var _hero: Vector2i = view.get("heroView").get("_heroCell")
	var _step := Vector2i(-1, -1)
	for _dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if not _grid.is_point_solid(_hero + _dir):
			_step = _hero + _dir
			break
	view.call("MoveHeroTo", _step)
	await get_tree().create_timer(0.01).timeout
	_input.text = "/m 10,10"
	_hud.call("SendChat")
	await get_tree().create_timer(0.3).timeout
	var _settled: Vector2i = view.get("heroView").get("_heroCell")
	var _token = view.get("heroView").get("_heroToken")
	var _expected: Vector2 = view.call("HeroPos", Vector2i(9, 9))
	var _posOk := _token is Control and (_token as Control).position.distance_to(_expected) < 1.0
	print("PROBE midmove hero=%s moving=%s pos_ok=%s" % [
		str(_settled), str(view.get("heroView").get("_moving")), str(_posOk)])
	print("PROBE done")
	get_tree().quit(0)
