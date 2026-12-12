extends Node

## 采集立绘运行时探针：资源物件从采药/伐木表读取立绘和尺寸，不再只显示固定图标。

const OBJECT_LAYER_SCRIPT := preload("res://Assets/Scripts/Adventure/ObjectStreamLayer.gd")
const GATHER_STORE_SCRIPT := preload("res://Assets/Scripts/Adventure/GatherNodeStore.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _store = GATHER_STORE_SCRIPT.new()
	_store.LoadAll()
	var _layer = OBJECT_LAYER_SCRIPT.new()
	_layer.set("textureLoader", Callable(self, "Texture"))
	_layer.set("fitTexture", Callable(self, "Fit"))
	Check(_layer.has_method("SetGatherNodes"), "物件层支持采集资源表")
	if _layer.has_method("SetGatherNodes"):
		_layer.SetGatherNodes(_store)
	var _spec: Dictionary = _layer.ObjectSpec({"type": "resource", "resource": "herb", "x": 2, "y": 3})
	Check(str(_spec.get("path", "")) == "art/world/props/bushClump.webp", "采药物件读取资源立绘")
	Check(is_equal_approx(float(_spec.get("size", Vector2.ZERO).x), 120.0)
		and is_equal_approx(float(_spec.get("size", Vector2.ZERO).y), 90.0), "采药物件读取立绘尺寸")
	var _treeSpec: Dictionary = _layer.TreeSpec(0)
	Check(str(_treeSpec.get("path", "")) == "art/world/props/treePine.webp"
		and is_equal_approx(float(_treeSpec.get("size", Vector2.ZERO).y), 240.0), "森林树读取伐木资源立绘与尺寸")
	var _treePaths := {}
	for _i in range(8):
		_treePaths[str(_layer.TreeSpec(_i).get("path", ""))] = true
	Check(_treePaths.size() >= 4, "森林树至少轮换 4 种立绘")
	var _autumnSpec: Dictionary = _layer.TreeSpec(1)
	Check(_autumnSpec.has("artRotation") and is_equal_approx(rad_to_deg(float(_autumnSpec.get("artRotation", 0.0))), -20.0),
		"秋树保留向左回正 -20°")
	_layer.free()
	Finish()


func Texture(_path: String) -> Texture2D:
	return null


func Fit(size: Vector2, _texture: Texture2D, _offset: Vector2) -> Rect2:
	return Rect2(Vector2.ZERO, size)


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
