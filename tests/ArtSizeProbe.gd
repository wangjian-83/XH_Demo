extends SceneTree

## 临时：验证立绘尺寸能写入表，运行时按表尺寸出 spec。

const SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const STREAM_LAYER := preload("res://Assets/Scripts/Adventure/ObjectStreamLayer.gd")
const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const TEMP := "user://probe_art_size.json"

var passCount := 0
var fail := 0


func _initialize() -> void:
	var _rows: Array = [{
		"id": 6, "name": "庙宇", "variant": "temple", "tag": "temple",
		"artWidth": 600.0, "artHeight": 420.0,
	}]
	var _file := FileAccess.open(TEMP, FileAccess.WRITE)
	_file.store_string(JSON.stringify(_rows, "  ", false))
	_file.close()
	var _sizes: Dictionary = SHAPES.LoadArtSizes(TEMP, TEMP)
	Check(_sizes.has("prop:temple"), "load_art_sizes 找到 prop:temple")
	if _sizes.has("prop:temple"):
		var _size: Vector2 = _sizes["prop:temple"]
		Check(is_equal_approx(_size.x, 600.0) and is_equal_approx(_size.y, 420.0),
			"尺寸读出 600x420（实际 %s）" % str(_size))

	var _layer = STREAM_LAYER.new()
	_layer.set("tileW", 176.0)
	_layer.set("tileH", 88.0)
	_layer.set("artOverrides", {})
	_layer.set("artSizes", {"prop:temple": Vector2(600.0, 420.0)})
	_layer.set("propHeights", MODEL_DEFINE.PROP_HEIGHTS)
	_layer.set("texturePaths", {})
	_layer.set("textureLoader", Callable(self, "Texture"))
	_layer.set("fitTexture", Callable(self, "Fit"))
	var _spec: Dictionary = _layer.ObjectSpec({"type": "prop", "variant": "temple"})
	var _specSize: Vector2 = _spec.get("size", Vector2.ZERO)
	Check(is_equal_approx(_specSize.x, 600.0) and is_equal_approx(_specSize.y, 420.0),
		"运行时 spec 用 600x420（实际 %s）" % str(_specSize))
	Check((_spec.get("drawn", Rect2()) as Rect2).size == Vector2(600.0, 420.0), "drawn 同步 600x420")

	# 交互点用的立绘矩形：底边中心必须压在锚点格中心，尺寸与表里一致。
	_layer.set("_mapH", 64)
	_layer.set("_tile", Vector2(176.0, 88.0))
	var _rect: Rect2 = _layer.ArtRectOf({"type": "prop", "variant": "temple", "x": 10, "y": 10})
	var _centerWorld := Vector2((10 - 10) * 88.0 + 64 * 88.0, (10 + 10) * 44.0 + 44.0)
	Check(is_equal_approx(_rect.size.x, 600.0) and is_equal_approx(_rect.size.y, 420.0),
		"art_rect_of 尺寸=600x420（实际 %s）" % str(_rect.size))
	Check(is_equal_approx(_rect.position.x + _rect.size.x * 0.5, _centerWorld.x)
		and is_equal_approx(_rect.position.y + _rect.size.y, _centerWorld.y),
		"art_rect_of 底边中心压在锚点格中心（实际 %s）" % str(_rect))

	var _file2 := FileAccess.open(TEMP, FileAccess.READ)
	_file2.close()
	DirAccess.remove_absolute(TEMP)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	quit(1 if fail > 0 else 0)


func Texture(rel: String) -> Texture2D:
	var _image := Image.load_from_file("res://Assets/Resources/Texture/" + rel)
	if _image == null or _image.is_empty():
		return null
	return ImageTexture.create_from_image(_image)


func Fit(size: Vector2, _texture: Texture2D, _offset: Vector2) -> Rect2:
	return Rect2(Vector2.ZERO, size)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  ok " + label)
	else:
		fail += 1
		print("  FAIL " + label)
