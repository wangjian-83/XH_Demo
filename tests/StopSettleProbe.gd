extends Node

## 停下后残余运动探针：走完最后一步之后的 20 帧里，
## 角色/镜头是否还在动、腿的摆动量衰减多少。看完即删。

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"

var view: Control = null
var frames := 0
var started := false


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
	for _y in range(6, _mapH - 6):
		for _x in range(6, _mapW - 8):
			var _ok := true
			for _i in range(4):
				if _grid.is_point_solid(Vector2i(_x + _i, _y)):
					_ok = false
					break
			if _ok:
				_start = Vector2i(_x, _y)
				break
		if _start.x >= 0:
			break
	if _start.x < 0:
		print("STOP no lane")
		get_tree().quit(1)
		return
	view.get("inputView").call("TeleportHero", _start)
	await get_tree().process_frame
	await get_tree().process_frame
	view.call("MoveHeroTo", _start + Vector2i(3, 0))
	var _token := view.get("heroView").get("_heroToken") as Control
	var _mapRoot := view.find_child("MapRoot", true, false) as Node2D
	var _leg := view.get("heroView").get("heroLegL") as Control
	var _prevToken := _token.position
	var _prevCam := _mapRoot.position
	var _tokenSteps: Array = []
	var _camSteps: Array = []
	var _screenSteps: Array = []
	var _wasMoving := false
	var _frames := 0
	while _frames < 500:
		await get_tree().process_frame
		_frames += 1
		var _nowToken := _token.position
		var _nowCam := _mapRoot.position
		_tokenSteps.append(_nowToken.distance_to(_prevToken))
		_camSteps.append(_nowCam.distance_to(_prevCam))
		_screenSteps.append((((_nowToken * _mapRoot.scale + _nowCam)
			- (_prevToken * _mapRoot.scale + _prevCam)).length()))
		_prevToken = _nowToken
		_prevCam = _nowCam
		if _wasMoving and not bool(view.get("heroView").get("_moving")):
			break
		_wasMoving = bool(view.get("heroView").get("_moving"))
	var _maxScreen := 0.0
	for _raw in _screenSteps:
		_maxScreen = maxf(_maxScreen, float(_raw))
	print("STOP frames=%d token_tail=%s cam_tail=%s screen_tail=%s max_screen=%.2f" % [
		_frames, str(_tokenSteps.slice(-4)), str(_camSteps.slice(-4)),
		str(_screenSteps.slice(-4)), _maxScreen])
	print("STOP amt=%.3f phase=%.2f leg=%.4f" % [
		float(view.get("heroView").get("walkAmount")), float(view.get("heroView").get("walkPhase")),
		_leg.rotation if _leg != null else 0.0])
	get_tree().quit(0)
