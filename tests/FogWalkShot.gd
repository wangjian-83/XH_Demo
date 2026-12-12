extends Node

## 实机截图取证：主角朝未探索区域走，沿途按帧截屏，看"角色是不是进了黑雾"。
## 需要真实窗口（GL）；headless 拿不到画面。
##
## 用法：
##   Godot --path . res://tests/FogWalkShot.tscn

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const OUT_DIR := "res://tests/"
const SHOTS := [0, 20, 40, 70, 120, 200]

var view: Control = null
var frames := 0
var started := false
var heroToken: Control = null


func _ready() -> void:
	if not await Kernel.Boot():
		print("PROBE boot failed")
		get_tree().quit(1)
		return
	var _packed := load(WORLD_SCENE) as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	view = _packed.instantiate() as Control
	_host.add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		if frames > 20000:
			print("PROBE timeout waiting world load")
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	var _mapW := int(view.get("loader").get("_mapW"))
	var _mapH := int(view.get("loader").get("_mapH"))
	var _start := PickStart(_grid, _mapW, _mapH)
	var _target := LineTarget(_start, Vector2i(26, 0), _grid, _mapW, _mapH)
	if _start.x < 0 or _target.x < 0:
		print("PROBE no route %s -> %s" % [str(_start), str(_target)])
		get_tree().quit(1)
		return
	print("PROBE route %s -> %s" % [str(_start), str(_target)])
	view.get("inputView").call("TeleportHero", _start)
	await get_tree().process_frame
	await get_tree().process_frame
	heroToken = view.get("heroView").get("heroToken") as Control
	view.call("MoveHeroTo", _target)
	var _shotIndex := 0
	for _frame in range(240):
		await get_tree().process_frame
		if _shotIndex < SHOTS.size() and _frame == int(SHOTS[_shotIndex]):
			await RenderingServer.frame_post_draw
			Capture("_fog_walk_%d" % _frame)
			Report(_frame)
			_shotIndex += 1
		if not bool(view.get("heroView").get("_moving")):
			break
	if _shotIndex < SHOTS.size():
		await RenderingServer.frame_post_draw
		Capture("fogWalkEnd")
		Report(-1)
	print("PROBE done")
	get_tree().quit(0)


func Capture(name: String) -> void:
	var _image := get_viewport().get_texture().get_image()
	if _image == null:
		print("PROBE capture null %s" % name)
		return
	var _path := OUT_DIR + name + "_r6.png"
	_image.save_png(_path)
	print("PROBE shot %s" % _path)


## 打印：脚下格、是否已探索、角色屏幕位置、画面里他周围 3 格的 alpha（按 shader 同口径估算）。
func Report(frame: int) -> void:
	var _fog = view.get("_fogLayer")
	var _tile: Vector2 = view.get("TILE")
	var _mapW := int(view.get("loader").get("_mapW"))
	var _mapH := int(view.get("loader").get("_mapH"))
	var _cell := HeroCellAt(heroToken, _tile, _mapW, _mapH)
	var _explored := bool(_fog.call("IsExplored", _cell))
	var _screen := Vector2.ZERO
	if heroToken != null and view.get("MapRoot") != null:
		var _root: Node2D = view.get("MapRoot")
		_screen = heroToken.position * _root.scale + _root.position
	print("PROBE f=%d cell=%s explored=%s screen=%s moving=%s" % [
		frame, str(_cell), str(_explored), str(_screen.round()), str(view.get("heroView").get("_moving"))])


func HeroCellAt(token: Control, tile: Vector2, mapW: int, mapH: int) -> Vector2i:
	if token == null:
		return Vector2i(-1, -1)
	var _heroSize: Vector2 = view.get("HERO_SIZE")
	var _center := token.position + Vector2(_heroSize.x * 0.5, _heroSize.y - 6.0)
	return WorldLogic.CellAt(_center, mapW, mapH, tile)


func PickStart(grid: AStarGrid2D, mapW: int, mapH: int) -> Vector2i:
	for _y in range(10, mapH - 10):
		for _x in range(10, mapW - 10):
			var _ok := true
			for _dy in range(-10, 11):
				for _dx in range(-10, 11):
					var _cell := Vector2i(_x + _dx, _y + _dy)
					if not WorldLogic.InBounds(_cell, mapW, mapH) or grid.is_point_solid(_cell):
						_ok = false
						break
				if not _ok:
					break
			if _ok:
				return Vector2i(_x, _y)
	return Vector2i(-1, -1)


func LineTarget(start: Vector2i, delta: Vector2i, grid: AStarGrid2D,
		mapW: int, mapH: int) -> Vector2i:
	var _step := Vector2i(signi(delta.x), signi(delta.y))
	var _last := start
	for _i in range(1, maxi(absi(delta.x), absi(delta.y)) + 1):
		var _cell := start + _step * _i
		if not WorldLogic.InBounds(_cell, mapW, mapH) or grid.is_point_solid(_cell):
			break
		_last = _cell
	if _last == start:
		return Vector2i(-1, -1)
	return _last
