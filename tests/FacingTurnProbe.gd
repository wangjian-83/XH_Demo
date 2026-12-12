extends Node

## 朝向跟随探针：走一条 L 形路，第一段向东（屏幕右），第二段向南（屏幕左）。
## 立绘应在踏进拐点那一格时翻面，而不是等整条路走完；每帧检查 flip_h 与朝向同步。

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"

var view: Control = null
var frames := 0
var started := false
var passCount := 0
var fail := 0


func _ready() -> void:
	if not await Kernel.Boot():
		get_tree().quit(1)
		return
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	view = (load(WORLD_SCENE) as PackedScene).instantiate() as Control
	_host.add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().process_frame
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	var _mapW := int(view.get("loader").get("_mapW"))
	var _mapH := int(view.get("loader").get("_mapH"))
	var _start := Vector2i(-1, -1)
	for _y in range(6, _mapH - 8):
		for _x in range(6, _mapW - 8):
			if _grid.is_point_solid(Vector2i(_x, _y)):
				continue
			if _grid.is_point_solid(Vector2i(_x + 1, _y)):
				continue
			if _grid.is_point_solid(Vector2i(_x + 1, _y + 1)):
				continue
			_start = Vector2i(_x, _y)
			break
		if _start.x >= 0:
			break
	if _start.x < 0:
		print("FACE no corner")
		get_tree().quit(1)
		return
	var _east := _start + Vector2i(1, 0)
	var _south := _east + Vector2i(0, 1)
	view.get("inputView").call("TeleportHero", _start)
	await get_tree().process_frame
	await get_tree().process_frame
	var _upper := view.get("heroView").get("heroSprite") as Control
	view.get("inputView").call("StartHeroPath", [_start, _east, _south])
	var _seenEast := false
	var _seenSouth := false
	var _flipSync := true
	var _finishFrame := -1
	for _i in range(600):
		await get_tree().process_frame
		var _facing := int(view.get("heroView").get("heroFacing"))
		var _cell: Vector2i = view.get("heroView").get("_heroCell")
		if _upper != null and _upper.flip_h != (_facing > 0):
			_flipSync = false
		if _cell == _start and _facing > 0:
			_seenEast = true
		if _cell == _east and _facing < 0:
			_seenSouth = true
			if _finishFrame < 0:
				_finishFrame = _i
		if not bool(view.get("heroView").get("_moving")) and _cell == _south:
			break
	print("FACE seen_east=%s seen_south=%s flip_sync=%s turn_frame=%d" % [
		str(_seenEast), str(_seenSouth), str(_flipSync), _finishFrame])
	Check(_seenEast, "第一段朝屏幕右")
	Check(_seenSouth, "踏进拐点就朝屏幕左")
	Check(_flipSync, "立绘 flip_h 与朝向同帧")
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
	else:
		fail += 1
	print("  %s %s" % ["PASS" if ok else "FAIL", label])
