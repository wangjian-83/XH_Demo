extends SceneTree

## 编辑器画布与运行时物件层对同一个 key 取的立绘尺寸必须一致：
## 不一致的话，同一个 UV 在两边算出的世界点就会差一截（用户 11-05 的复报）。

const CANVAS_SCRIPT := preload("res://Addons/DataEditor/InteractShapeCanvas.gd")
const SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const STREAM_LAYER := preload("res://Assets/Scripts/Adventure/ObjectStreamLayer.gd")
const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

var passCount := 0
var fail := 0


func _initialize() -> void:
	# 自动加载在 _initialize 之后才 ready，先让一帧再拿 Kernel。
	await process_frame
	# --script 探针里不能静态引用 Kernel 自动加载；运行时从根节点拿。
	var _kernel: Node = get_root().get_node_or_null("Kernel")
	if _kernel == null:
		print("RESULT: 0 passed, 1 failed（Kernel 未就绪）")
		quit(1)
		return
	var _assets: Variant = _kernel.get("Assets")
	if _assets == null:
		print("RESULT: 0 passed, 1 failed（Kernel.Assets 未就绪）")
		quit(1)
		return
	var _loader: Callable = _assets.LoadTexture
	var _sizes: Dictionary = SHAPES.LoadArtSizes()
	var _sprites: Dictionary = SHAPES.LoadSprites()
	var _layer = STREAM_LAYER.new()
	_layer.set("_mapH", 64)
	_layer.set("_tile", Vector2(176.0, 88.0))
	_layer.set("propHeights", MODEL_DEFINE.PROP_HEIGHTS)
	_layer.set("artSizes", _sizes)
	_layer.set("artOverrides", _sprites)
	_layer.set("textureLoader", _loader)
	_layer.set("fitTexture", WORLD_LOGIC.FitTexture)

	var _cases := [
		["prop:temple", {"type": "prop", "variant": "temple"}, "art/world/props/temple.webp"],
		["prop:inn", {"type": "prop", "variant": "inn"}, "art/world/props/inn.webp"],
		["prop:tree_pine_large", {"type": "prop", "variant": "treePineLarge"}, "art/world/props/tree_pine_large.webp"],
		["mine", {"type": "mine"}, "art/world/towns/mine.webp"],
		["town", {"type": "town", "owner": "gold"}, "art/world/towns/townGold.webp"],
	]
	for _raw in _cases:
		var _case: Array = _raw
		var _key := str(_case[0])
		var _obj: Dictionary = (_case[1] as Dictionary).duplicate()
		_obj["x"] = 10
		_obj["y"] = 10
		var _texture: Texture2D = _loader.call(str(_case[2]))
		var _canvas = CANVAS_SCRIPT.new()
		_canvas.SetEntry(SHAPES.CanvasEntry(_key), _texture)
		var _editorSize: Vector2 = _canvas.ArtDisplaySize()
		_canvas.free()
		var _rect: Rect2 = _layer.ArtRectOf(_obj)
		Check(_rect.size.distance_to(_editorSize) < 0.51,
			"%s 编辑器 %.1fx%.1f = 运行时 %.1fx%.1f" % [
				_key, _editorSize.x, _editorSize.y, _rect.size.x, _rect.size.y])
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	quit(1 if fail > 0 else 0)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  ok " + label)
	else:
		fail += 1
		print("  FAIL " + label)
