extends Node

## 小地图偏移复核：走路途中采样英雄点相对小地图中心的位置。

var view: Node = null
var loader = null
var input = null

func _ready() -> void:
	call_deferred("Run")

func Wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func Run() -> void:
	if not await Kernel.Boot():
		print("M8 boot FAIL")
		get_tree().quit(2)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	add_child(_host)
	view = _packed.instantiate()
	_host.add_child(view)
	var _deadline := Time.get_ticks_msec() + 180000
	while Time.get_ticks_msec() < _deadline:
		if bool(view.get("loaded")): break
		await get_tree().process_frame
	await Wait(1.5)
	loader = view.get("loader")
	input = view.get("InputView")
	var _data: Dictionary = Kernel.Saves.Data
	if _data.get("settings") is Dictionary:
		(_data["settings"] as Dictionary)["moveMode"] = "direct"
	var _fog = loader.get("FogLayer")
	var _logic = load("res://Assets/Scripts/Adventure/WorldLogic.gd")

	# 找一条 6~8 格长的可走直线
	var _from: Vector2i = loader.HeroCell
	var _to := Vector2i(-1, -1)
	for _off: Vector2i in [Vector2i(8, 0), Vector2i(0, 8), Vector2i(6, 6), Vector2i(-8, 0), Vector2i(0, -8)]:
		var _cand := _from + _off
		if loader.InteractionCellWalkable(_cand):
			_to = _cand
			break
	print("M8 from=", _from, " to=", _to, " moving=", view.get("HeroView").get("moving"))
	print("M8 moveMode=", input.EffectiveMoveMode())
	input.MoveHeroTo(_to)
	for _i in range(60):
		await get_tree().process_frame
		var _mini = _fog.get("Minimap")
		var _dot = _fog.get("MiniHero")
		var _center: Vector2 = _mini.get_global_rect().get_center()
		var _dotCenter: Vector2 = _dot.get_global_rect().get_center()
		var _ground: Vector2 = view.HeroGroundPoint()
		var _floatCell: Vector2 = _logic.CellAtFloat(_ground, loader.MapH, view.get("TILE"))
		print("M8 t=", _i, " moving=", view.get("HeroView").get("moving"),
			" heroCell=", loader.HeroCell,
			" floatCell=(%.2f,%.2f)" % [_floatCell.x, _floatCell.y],
			" viewCenter=(%.2f,%.2f)" % [_fog.get("miniViewCenter").x, _fog.get("miniViewCenter").y],
			" dotOffsetPx=(%.1f,%.1f)" % [_dotCenter.x - _center.x, _dotCenter.y - _center.y])
	await Wait(0.5)
	var _mini2 = _fog.get("Minimap")
	var _dot2 = _fog.get("MiniHero")
	print("M8 stopped heroCell=", loader.HeroCell,
		" dotOffsetPx=(%.1f,%.1f)" % [
			_dot2.get_global_rect().get_center().x - _mini2.get_global_rect().get_center().x,
			_dot2.get_global_rect().get_center().y - _mini2.get_global_rect().get_center().y])
	print("M8 done")
	get_tree().quit(0)
