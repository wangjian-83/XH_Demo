extends Node

## 连续点击改道的镜头回弹探针：角色前进途中用真实点击链改点更远目标，
## 逐帧量"角色在屏幕上的位置"与镜头倒退量。镜头若先吸回上一格，这两个数会跳。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/MoveInterruptCameraProbe.tscn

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
		if frames > 20000:
			print("PROBE load timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().process_frame
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	var _mapW := int(view.get("loader").get("_mapW"))
	var _mapH := int(view.get("loader").get("_mapH"))
	var _start := PickStart(_grid, _mapW, _mapH)
	if _start.x < 0:
		print("PROBE no straight line")
		get_tree().quit(1)
		return
	view.get("inputView").call("TeleportHero", _start)
	await get_tree().process_frame
	await get_tree().process_frame
	view.call("MoveHeroTo", _start + Vector2i(6, 0))
	var _begun := Time.get_ticks_msec()
	while not bool(view.get("heroView").get("_moving")) and Time.get_ticks_msec() - _begun < 2000:
		await get_tree().process_frame
	for _i in range(15):
		await get_tree().process_frame
	if not bool(view.get("heroView").get("_moving")):
		print("PROBE never started")
		get_tree().quit(1)
		return
	var _token := view.get("heroView").get("_heroToken") as Control
	var _mapRoot := view.find_child("MapRoot", true, false) as Node2D
	if _token == null or _mapRoot == null:
		print("PROBE missing nodes token=", _token, " root=", _mapRoot)
		get_tree().quit(1)
		return
	var _prevScreen := _token.position * _mapRoot.scale + _mapRoot.position
	var _prevCam := _mapRoot.position
	var _prevPhase := float(view.get("heroView").get("walkPhase"))
	var _maxScreen := 0.0
	var _maxCamBack := 0.0
	var _maxPhaseStep := 0.0
	# 真实点击链：中途点同一条线更远处的那一格。
	view.call("TryPlayerMove", _start + Vector2i(12, 0))
	for _i in range(90):
		await get_tree().process_frame
		var _nowScreen := _token.position * _mapRoot.scale + _mapRoot.position
		var _nowCam := _mapRoot.position
		var _nowPhase := float(view.get("heroView").get("walkPhase"))
		var _phaseStep := absf(_nowPhase - _prevPhase)
		_phaseStep = minf(_phaseStep, TAU - _phaseStep)
		_maxPhaseStep = maxf(_maxPhaseStep, _phaseStep)
		_prevPhase = _nowPhase
		_maxScreen = maxf(_maxScreen, (_nowScreen - _prevScreen).length())
		# 向 +x 行进时镜头 x 应持续变小；变大就是往回弹。
		_maxCamBack = maxf(_maxCamBack, _nowCam.x - _prevCam.x)
		_prevScreen = _nowScreen
		_prevCam = _nowCam
	print("PROBE max_screen_step=%.2f max_cam_back=%.2f max_phase_step=%.3f cell=%s moving=%s" % [
		_maxScreen, _maxCamBack, _maxPhaseStep,
		str(view.get("heroView").get("_heroCell")), str(view.get("heroView").get("_moving"))])
	Check(_maxScreen < 4.0, "角色在屏幕上没有跳帧", "%.2f px" % _maxScreen)
	Check(_maxCamBack < 4.0, "镜头没有往回弹", "%.2f px" % _maxCamBack)
	Check(_maxPhaseStep < 0.6, "改道时腿的相位不跳", "%.3f rad/帧" % _maxPhaseStep)
	print("")
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func Check(ok: bool, label: String, detail := "") -> void:
	if ok:
		passCount += 1
	else:
		fail += 1
	print("  %s %s%s" % ["PASS" if ok else "FAIL", label, "" if detail.is_empty() else " | " + detail])


## 找一条 14 格全空的横向直线，且起点四周也空，避免绕路干扰。
func PickStart(grid: AStarGrid2D, mapW: int, mapH: int) -> Vector2i:
	for _y in range(6, mapH - 6):
		for _x in range(6, mapW - 15):
			var _ok := true
			for _i in range(14):
				if grid.is_point_solid(Vector2i(_x + _i, _y)):
					_ok = false
					break
			if _ok:
				return Vector2i(_x, _y)
	return Vector2i(-1, -1)
