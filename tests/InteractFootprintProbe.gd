extends Node

## 运行时占地探针：手画障碍覆盖自动占地；只设交互点不覆盖；没配置走自动。
## 运行：godot --headless --path <项目> res://tests/InteractFootprintProbe.tscn

const STREAM_LAYER := preload("res://Assets/Scripts/Adventure/ObjectStreamLayer.gd")
const SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const TEX_ROOT := "res://Assets/Resources/Texture/world"
const TILE := Vector2(176.0, 88.0)

var layer = null
var passed := 0
var failed := 0
var done := false


func _ready() -> void:
	layer = STREAM_LAYER.new()
	layer.set("tileW", TILE.x)
	layer.set("tileH", TILE.y)
	layer.set("AlphaAt", Callable(self, "Alpha"))


func _process(_delta: float) -> void:
	if done:
		return
	done = true
	Run()
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)


func Run() -> void:
	var _inn: Dictionary = Spec("props/inn.webp", 320.0 * 1.4, 430.0 * 1.4)
	if _inn.is_empty():
		Check(false, "inn 贴图缺失")
		return
	var _innObj := {"type": "prop", "variant": "inn", "block": true}

	layer.SetInteractShapes({})
	var _auto: Array = layer.ObjectFootprint(_innObj, _inn)
	Check(not _auto.is_empty(), "无配置时走自动占地（%d 格）" % _auto.size())

	layer.SetInteractShapes({"version": 1, "shapes": {
		"prop:inn": {"blocked": [[0, 0], [1, 0]]},
	}})
	var _manual: Array = layer.ObjectFootprint(_innObj, _inn)
	Check(_manual.size() == 2 and _manual.has(Vector2i(0, 0)) and _manual.has(Vector2i(1, 0)),
		"手画障碍覆盖自动占地（%d 格）" % _manual.size())

	layer.SetInteractShapes({"version": 1, "shapes": {
		"prop:inn": {"point": [0, 1]},
	}})
	var _pointOnly: Array = layer.ObjectFootprint(_innObj, _inn)
	Check(_pointOnly.size() == _auto.size(), "只设交互点仍走自动占地（%d 格）" % _pointOnly.size())

	layer.SetInteractShapes({"version": 1, "shapes": {
		"prop:inn": {"blocked": []},
	}})
	var _none: Array = layer.ObjectFootprint(_innObj, _inn)
	Check(_none.is_empty(), "手动障碍为空 = 不额外封格")

	var _tree: Dictionary = Spec("props/treePine.webp", 250.0, 430.0)
	var _treeObj := {"type": "prop", "variant": "treePine", "block": true}
	layer.SetInteractShapes({})
	var _treeAuto: Array = layer.ObjectFootprint(_treeObj, _tree)
	Check(_treeAuto.is_empty(), "树默认无外扩占地")
	layer.SetInteractShapes({"version": 1, "shapes": {
		"prop:treePine": {"blocked": [[1, 0], [0, 1]]},
	}})
	var _treeManual: Array = layer.ObjectFootprint(_treeObj, _tree)
	Check(_treeManual.size() == 2, "树手画障碍 2 格")

	var _mine: Dictionary = Spec("towns/mine.webp", 260.0 * 1.4, 0.0)
	var _mineObj := {"type": "mine", "resource": "gold"}
	layer.SetInteractShapes({})
	var _mineAuto: Array = layer.ObjectFootprint(_mineObj, _mine)
	var _pairs: Array = []
	for _raw in _mineAuto:
		_pairs.append("[%d,%d]" % [(_raw as Vector2i).x, (_raw as Vector2i).y])
	print("  INFO mine_auto=[%s]" % ",".join(_pairs))
	layer.SetInteractShapes({"version": 1, "shapes": {
		"mine": {"blocked": [[0, 0]]},
	}})
	var _mineManual: Array = layer.ObjectFootprint(_mineObj, _mine)
	Check(_mineManual.size() == 1 and _mineManual[0] == Vector2i.ZERO, "矿洞手画障碍生效")


func Spec(rel: String, targetH: float, cap: float) -> Dictionary:
	var _image := Image.load_from_file("%s/%s" % [TEX_ROOT, rel])
	if _image == null or _image.is_empty():
		return {}
	var _texture := ImageTexture.create_from_image(_image)
	var _size := Vector2(targetH * float(_image.get_width()) / float(_image.get_height()), targetH)
	if cap > 0.0 and _size.x > cap:
		_size.x = cap
		_size.y = cap * float(_image.get_height()) / float(_image.get_width())
	return {"texture": _texture, "drawn": Rect2(Vector2.ZERO, _size), "size": _size}


func Alpha(_texture: Texture2D, _drawn: Rect2, _local: Vector2) -> float:
	return 1.0


func Check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
		print("  ok %s" % message)
	else:
		failed += 1
		print("  FAIL %s" % message)
