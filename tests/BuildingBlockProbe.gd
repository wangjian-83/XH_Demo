extends Node

## 建筑封格探针：真世界里找建筑，核对编辑器里画的红格（blocked）在运行时是否真的不可走。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/BuildingBlockProbe.tscn

const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")

var view: Node = null
var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	if not await Kernel.Boot():
		FailNow("Kernel 启动失败")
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
		FailNow("世界装载超时")
		return
	await get_tree().create_timer(0.5).timeout

	var _store = view.get("loader").get("ObjectStore")
	var _shapes: Dictionary = view.get("loader").get("interactShapes")
	var _footprints: Dictionary = view.get("loader").get("gridFootprints")
	print("PROBE shapes keys=%d footprints=%d" % [_shapes.size(), _footprints.size()])

	for _variant in ["inn", "cottage", "temple", "watchtower", "pavilion", "tower"]:
		var _obj := FindProp(_store, _variant)
		if _obj.is_empty():
			print("PROBE 地图没有 %s，跳过" % _variant)
			continue
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		var _key := INTERACT_SHAPES.KeyOf(_obj)
		var _shape: Dictionary = INTERACT_SHAPES.ShapeOf(_shapes, _key)
		var _blocked: Array = INTERACT_SHAPES.BlockedOf(_shape)
		var _fp: Array = _footprints.get(_anchor, [])
		var _solidCount := 0
		for _raw in _blocked:
			if _raw is Vector2i and bool(view.call("InteractionCellWalkable", _anchor + (_raw as Vector2i))) == false:
				_solidCount += 1
		print("PROBE %s anchor=%s key=%s blocked=%d 实封=%d footprint=%s" % [
			_variant, str(_anchor), _key, _blocked.size(), _solidCount, str(_fp)])
		Check(not _blocked.is_empty(), "%s 在数据里有红格" % _variant)
		Check(_fp.size() > 0, "%s 运行时算了占地（%d 格）" % [_variant, _fp.size()])
		Check(_solidCount == _blocked.size(),
			"%s 红格全部不可走（%d/%d）" % [_variant, _solidCount, _blocked.size()])
	Finish()


func FindProp(store, variant: String) -> Dictionary:
	for _raw in store.All():
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "prop" \
				and str((_raw as Dictionary).get("variant", "")) == variant:
			return _raw
	return {}


func FailNow(text: String) -> void:
	Check(false, text)
	Finish()


func Finish() -> void:
	print("PROBE building_block done pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		print("PROBE %s FAIL" % label)
