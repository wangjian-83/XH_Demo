extends Node

## 佛龛走位探针：打印立绘矩形 / 交互点 / 点所在格 / 地面投影格 / 当前走位落点，
## 看“点佛龛走到它身后”到底是点落在哪一格。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/ShrineWalkProbe.tscn

const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")

var view: Node = null
var rooms: Array = []


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	if not await Kernel.Boot():
		print("SHRINE_PROBE boot fail")
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	add_child(_host)
	view = _packed.instantiate()
	_host.add_child(view)
	var _deadline := Time.get_ticks_msec() + 90000
	while not bool(view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	if not bool(view.get("loaded")):
		print("SHRINE_PROBE timeout")
		get_tree().quit(1)
		return
	await get_tree().create_timer(0.4).timeout
	Kernel.Events.Subscribe(Topics.ROOM_ENTER_REQUESTED,
		func(payload: Dictionary) -> void: rooms.append(payload), 0, false, self)

	var _store = view.get("loader").get("objectStore")
	var _interaction = view.get("loader").get("interaction")
	for _variant in ["shrine", "cottage", "inn", "temple"]:
		var _obj := FindProp(_store, _variant)
		if _obj.is_empty():
			print("SHRINE_PROBE 没有 %s" % _variant)
			continue
		var _id: String = _interaction.call("ObjectId", _obj)
		var _info: Variant = _interaction.get("pointInfo").get(_id, null)
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		var _art: Rect2 = _interaction.call("ArtRectOf", _obj)
		print("SHRINE_PROBE == %s id=%s anchor=%s art=%s" % [_variant, _id, str(_cell), str(_art)])
		if _info == null:
			print("SHRINE_PROBE   (没有交互点)")
			continue
		var _inner: Vector2 = _info["innerWorld"]
		var _outer: Vector2 = _info["outerWorld"]
		print("SHRINE_PROBE   inner=%s outer=%s inner_cell=%s ground_y=%.1f" % [
			str(_inner), str(_outer),
			str(_interaction.call("WorldCell", _inner)),
			_art.position.y + _art.size.y])
		var _door: Variant = _info.get("doorWorld", null)
		var _doorCell := Vector2i(-1, -1)
		if _door is Vector2:
			_doorCell = _interaction.call("WorldCell", _door)
		print("SHRINE_PROBE   门(world)=%s 门格=%s" % [str(_door), str(_doorCell)])
		var _standNow: Vector2i = _interaction.call("NearestWalkable", _obj, _cell + Vector2i(3, -3), true)
		var _standWorld: Vector2 = _interaction.call("CellWorld", _standNow)
		print("SHRINE_PROBE   走位落点=%s 格心=%s 落地线下面=%s 就是门格=%s" % [
			str(_standNow), str(_standWorld),
			str(_standWorld.y >= _art.position.y + _art.size.y - 44.0),
			str(_standNow == _doorCell)])
		if _variant == "inn":
			print("SHRINE_PROBE   [inn详] anchor=%s art_bottom=%.0f doorCell=%s door_w=%s stand=%s" % [
				str(_cell), _art.position.y + _art.size.y, str(_doorCell), str(_door), str(_standNow)])
			for _k in range(0, 4):
				var _probeCell := _doorCell + Vector2i(_k, _k)
				print("SHRINE_PROBE   [inn详] %s walk=%s" % [str(_probeCell),
					str(view.call("InteractionCellWalkable", _probeCell))])
			# 从后方路过：沿屋后一排逐格走，不应触发进房间。
			rooms.clear()
			for _dx in range(-3, 2):
				_interaction.call("UpdateHeroCell", Vector2i(_cell.x + _dx, _cell.y - 3), true)
			print("SHRINE_PROBE   屋后一排路过：进房间次数=%d" % rooms.size())
			var _backStand := Vector2i(_cell.x, _cell.y - 3)
			var _click: Dictionary = _interaction.call("HandleCellClick", _cell, _backStand, true)
			print("SHRINE_PROBE   屋后点建筑：handled=%s walk_to=%s" % [
				str(_click.get("handled", false)), str(_click.get("walkTo", Vector2i(-1, -1)))])
			_interaction.call("UpdateHeroCell", _backStand, false)
	await Shot("res://tests/shrineScene.png")
	print("SHRINE_PROBE done")
	get_tree().quit(0)


func FindProp(store, variant: String) -> Dictionary:
	for _raw in store.All():
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "prop" \
				and str((_raw as Dictionary).get("variant", "")) == variant:
			return _raw
	return {}


func Shot(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
