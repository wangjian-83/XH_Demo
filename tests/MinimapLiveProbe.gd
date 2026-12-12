extends Node

## 小地图局部窗口实时性：移动途中窗口滚动或点移动，不能等走到终点才跳。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/MinimapLiveProbe.tscn

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _path := "user://saves/worldSlot.json"
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Kernel.Saves.SlotId = "worldSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	Check(await Kernel.Boot(), "Kernel.boot")
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	Check(_packed != null, "世界场景可加载")
	if _packed == null:
		Finish()
		return
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	var _view := _packed.instantiate()
	_host.add_child(_view)
	var _deadline := Time.get_ticks_msec() + 60000
	while not bool(_view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	Check(bool(_view.get("loaded")), "世界加载完成")
	if not bool(_view.get("loaded")):
		Finish()
		return
	var _miniHero := _view.get("hudView").get("MiniHero") as Panel
	Check(_miniHero != null, "小地图英雄点存在")
	var _miniTex := _view.get("hudView").get("MiniTexture") as TextureRect
	Check(_miniTex != null, "小地图底图节点存在")
	if _miniHero == null or _miniTex == null:
		Finish()
		return
	var _miniMaterial := _miniTex.material as ShaderMaterial
	Check(_miniMaterial != null, "小地图材质存在")
	if _miniMaterial == null:
		Finish()
		return
	await get_tree().process_frame
	var _heroCell: Vector2i = _view.get("heroView").get("_heroCell")
	var _rangeCells: Dictionary = _view.get("inputView").call("ComputeMoveRange", _heroCell)
	var _target := PickFar(_rangeCells, _heroCell, 4)
	Check(_target.x >= 0, "找到远目标 %s" % str(_target))
	if _target.x < 0:
		Finish()
		return
	var _start := _miniHero.position
	var _startCenter: Vector2 = _miniMaterial.get_shader_parameter("viewCenter")
	_view.call("MoveHeroTo", _target)
	for _i in range(8):
		await get_tree().process_frame
	Check(bool(_view.get("heroView").get("_moving")), "第 8 帧仍在移动")
	var _during := _miniHero.position
	var _duringCenter: Vector2 = _miniMaterial.get_shader_parameter("viewCenter")
	Check(_during.distance_to(_start) > 0.01 or _duringCenter.distance_to(_startCenter) > 0.01,
		"移动途中点或窗口已更新（点差 %.2f / 窗差 %.2f）" % [
			_during.distance_to(_start), _duringCenter.distance_to(_startCenter)])
	var _moveDeadline := Time.get_ticks_msec() + 30000
	while bool(_view.get("heroView").get("_moving")) and Time.get_ticks_msec() < _moveDeadline:
		await get_tree().process_frame
	Check(not bool(_view.get("heroView").get("_moving")), "移动结束")
	var _arrived := _miniHero.position
	var _arrivedCenter: Vector2 = _miniMaterial.get_shader_parameter("viewCenter")
	Check(_arrived.distance_to(_start) > 0.01 or _arrivedCenter.distance_to(_startCenter) > 0.01,
		"终点与起点不同")
	Check(_arrivedCenter.distance_to(_duringCenter) > 0.01 or _arrived.distance_to(_during) > 0.01,
		"终点已刷新")
	Check(_view.get("heroView").get("_heroCell") == _target, "英雄到达目标格 %s" % str(_target))
	Finish()


func PickFar(cells: Dictionary, hero: Vector2i, minDist: int) -> Vector2i:
	var _best := Vector2i(-1, -1)
	var _bestDist := minDist - 1
	for _raw in cells.keys():
		var _cell: Vector2i = _raw
		var _dist: int = maxi(absi(_cell.x - hero.x), absi(_cell.y - hero.y))
		if _dist > _bestDist:
			_bestDist = _dist
			_best = _cell
	return _best


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)