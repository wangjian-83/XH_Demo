extends Node

## 复现探针（B11）：加载玩家 16:37 的"全消失"存档，真窗口截图 + 检查物件流状态。
## 走 res://Temp/ 场景 → 快照读写照常；外层先备份 world.bin，跑完按字节还原。

const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")

var view: Node = null


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	if not await Kernel.Boot():
		get_tree().quit(2)
		return
	if Kernel.Account != null:
		Kernel.Account.uid = 1000000000001
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1908, 962)
	add_child(_host)
	view = _packed.instantiate()
	_host.add_child(view)
	var _deadline := Time.get_ticks_msec() + 180000
	while Time.get_ticks_msec() < _deadline:
		var _v: Variant = view.get("loaded")
		if _v != null and bool(_v):
			break
		await get_tree().process_frame
	var _v2: Variant = view.get("loaded")
	if _v2 == null or not bool(_v2):
		print("PROBE load timeout")
		get_tree().quit(2)
		return
	var _snapMod = view.get("snapshot")
	print("PROBE restored=", _snapMod.IsRestored() if _snapMod != null else "?",
		" hero=", str(view.call("HeroCellNow")))
	await get_tree().create_timer(2.5).timeout
	DumpStream()
	await RenderingServer.frame_post_draw
	var _image := get_viewport().get_texture().get_image()
	_image.save_png("res://Temp/_b11_crash_shot.png")
	print("PROBE shot saved")
	get_tree().quit(0)


func DumpStream() -> void:
	var _loader = view.get("loader")
	var _stream = _loader.get("objectStream")
	var _store = _loader.get("objectStore")
	var _pool = _stream.Pool()
	print("PROBE world_frozen=", view.get("worldFrozen"),
		" battle=", view.get("battle").get("battleActive"),
		" hero=", str(view.call("HeroCellNow")))
	print("PROBE stream_rect=", _stream.get("streamRect"),
		" stream_cells=", (_stream.get("streamCells") as Dictionary).size(),
		" cell_tokens=", (_stream.CellTokens() as Dictionary).size())
	if _pool != null and _pool.has_method("Stats"):
		print("PROBE pool=", _pool.Stats())
	# 出生城 + 城门 + 附近物件逐格核对 token
	var _hero: Vector2i = view.call("HeroCellNow")
	var _checked := 0
	for _raw in _store.all():
		if _checked >= 14:
			break
		var _o: Dictionary = _raw
		var _cell := Vector2i(int(_o.get("x", -1)), int(_o.get("y", -1)))
		if _cell.x < 0 or maxi(absi(_cell.x - _hero.x), absi(_cell.y - _hero.y)) > 12:
			continue
		_checked += 1
		var _tokens: Array = _stream.CellTokens().get(_cell, [])
		var _details: Array = []
		for _rawT in _tokens:
			if _rawT == null or not is_instance_valid(_rawT):
				continue
			var _sprite = _rawT.get_node_or_null("sprite")
			_details.append("%s vis=%s sprite_vis=%s tex=%s" % [
				str(_rawT.get_meta("poolKey", "")), str(_rawT.visible),
				str(_sprite.visible) if _sprite != null else "?",
				str(_sprite.texture != null) if _sprite != null else "?"])
		print("PROBE obj %s %s@%s spec=%s tokens=%s" % [str(_o.get("type", "")),
			str(_o.get("variant", "")), str(_cell),
			str(_stream.get("_specs").has(_cell)), str(_details)])
	# 实例着色器槽位占用统计（GLES3 全局 4096 槽）
	var _windSprites := 0
	var _fishSprites := 0
	var _otherSprites := 0
	for _rawCell in _stream.CellTokens().keys():
		for _rawT in _stream.CellTokens()[_rawCell]:
			if _rawT == null or not is_instance_valid(_rawT):
				continue
			var _sp = _rawT.get_node_or_null("sprite")
			if _sp != null and _sp.material is ShaderMaterial:
				var _sh: Shader = (_sp.material as ShaderMaterial).shader
				var _shp := _sh.resource_path if _sh != null else ""
				if _shp.ends_with("WeatherWind.gdshader"):
					_windSprites += 1
				elif _shp.contains("fish_"):
					_fishSprites += 1
				else:
					_otherSprites += 1
	print("PROBE inst_sprites wind=", _windSprites, " fish=", _fishSprites, " other=", _otherSprites)
