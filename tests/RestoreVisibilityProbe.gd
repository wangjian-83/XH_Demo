extends Node

## 读档可见性回归探针：复现“雾灌回前挂好的 token 永远不可见”。
## 步骤：新图正常铺 token → 人为把这些 token 置隐性（等价于雾灌回前挂出）
##      → 用 import_explored 灌同一份雾（不逐格发揭雾）→ 断言 token 仍隐性（缺陷前置）
##      → 调 stream.refresh_visibility() → 断言全部翻可见。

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
	var _packed := load(WORLD_SCENE) as PackedScene
	view = _packed.instantiate() as Control
	_host.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		if frames > 40000:
			print("VIS timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().create_timer(1.0).timeout
	var _hero: Vector2i = view.get("heroView").get("_heroCell")
	var _stream = view.get("loader").get("objectStream")
	var _fog = view.get("_fogLayer")
	var _cellTokens: Dictionary = _stream.get("cellTokens")
	var _sampled: Array = []
	for _cell in _cellTokens.keys():
		var _c: Vector2i = _cell
		if absi(_c.x - _hero.x) > 12 or absi(_c.y - _hero.y) > 12:
			continue
		if not bool(_fog.call("IsExplored", _c)):
			continue
		for _rawToken in _cellTokens[_cell]:
			var _token := _rawToken as Control
			if _token != null and is_instance_valid(_token) and _token.visible:
				_sampled.append({"cell": _c, "token": _token})
				break
		if _sampled.size() >= 20:
			break
	Check(_sampled.size() > 0, "找到 %d 个已探索且可见的 token" % _sampled.size())
	if _sampled.is_empty():
		Finish()
		return
	for _entry in _sampled:
		(_entry["token"] as Control).visible = false
	var _fogCopy: Dictionary = _fog.call("ExportExplored")
	_fog.call("ImportExplored", _fogCopy)
	await get_tree().process_frame
	var _stillHidden := 0
	for _entry in _sampled:
		var _token := _entry["token"] as Control
		if is_instance_valid(_token) and not _token.visible:
			_stillHidden += 1
	Check(_stillHidden == _sampled.size(), "灌雾后 token 仍隐性（%d/%d，缺陷可复现）" % [_stillHidden, _sampled.size()])
	Check(_stream.has_method("RefreshVisibility"), "物件件提供 refresh_visibility")
	if _stream.has_method("RefreshVisibility"):
		_stream.call("RefreshVisibility")
		await get_tree().process_frame
		var _restored := 0
		for _entry in _sampled:
			var _token := _entry["token"] as Control
			if is_instance_valid(_token) and _token.visible:
				_restored += 1
		Check(_restored == _sampled.size(), "重算可见性后全部恢复（%d/%d）" % [_restored, _sampled.size()])
	Finish()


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
