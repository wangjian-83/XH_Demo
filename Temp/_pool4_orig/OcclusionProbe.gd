extends Node

## 只读：建筑遮挡半隐的前后口径验收。
## ① 门前台阶：不半隐、不出描边；② 建筑后面：半隐 0.40 + 描边；③ 侧面：不半隐。

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const FRAME_LIMIT := 40000

var view: Control = null
var frames := 0
var started := false


func _ready() -> void:
	if not await Kernel.Boot():
		print("OC boot fail")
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
		if frames > FRAME_LIMIT:
			print("OC timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func InnToken() -> Control:
	for _child in view.get("_objects").call("ObjectChildrenFlat"):
		if _child is Control and str(_child.get_meta("poolKey", "")).begins_with("prop:inn"):
			return _child
	return null


func Probe(label: String, cell: Vector2i, token: Control) -> void:
	view.get("inputView").call("TeleportHero", cell)
	view.get("_objects").call("UpdateOcclusion")
	var _occ := float(token.get_meta("occAlpha", 1.0))
	var _xray := bool(view.get("heroView").get("xrayOn"))
	var _tex = token.get_meta("tex")
	var _drawn: Rect2 = token.get_meta("drawnRect")
	var _covered := bool(view.call("TokenCoversHero", token, _tex, _drawn)) if _tex != null else false
	var _behind := bool(view.call("ArtBelowFeet", token, _tex, _drawn)) if _tex != null else false
	print("OC %s cell=%s covered=%s behind=%s occ_alpha=%.2f faded=%s xray=%s" % [
		label, str(cell), str(_covered), str(_behind), _occ, str(_occ < 0.99), str(_xray)])


func Run() -> void:
	await get_tree().process_frame
	await get_tree().create_timer(0.6).timeout
	var _token := InnToken()
	if _token == null:
		print("OC no inn token")
		get_tree().quit(1)
		return
	var _store = view.get("loader").get("objectStore")
	var _inn := {}
	for _raw in _store.All():
		if _raw is Dictionary and str((_raw as Dictionary).get("variant", "")) == "inn":
			_inn = _raw
			break
	var _anchor := Vector2i(int(_inn.get("x", -1)), int(_inn.get("y", -1)))
	Probe("frontStep", _anchor + Vector2i(-2, 0), _token)
	Probe("behind", _anchor + Vector2i(-2, -3), _token)
	Probe("sideRight", _anchor + Vector2i(1, 0), _token)
	Probe("farFront", _anchor + Vector2i(-2, 2), _token)
	Probe("steps", _anchor, _token)
	Probe("leftLow", _anchor + Vector2i(-3, 1), _token)
	get_tree().quit(0)
