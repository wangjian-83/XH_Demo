extends Node

## 建筑占地探针（只读）：验证"不可行走格只贴落地接触带，立绘透明处不封"。
##
## 判据（全部用产品自己的 ObjectFootprint 出结果，再用独立的全分辨率 alpha 采样核对，
## 不复刻产品的那套落地带算法，避免循环论证）：
##   A. 返回的占地格必须都压在立绘上：每格菱形里至少有一个不透明像素。
##      整格全透明的格子是"立绘中间的大透明部分"，按用户 11-04 口径必须可走。
##   B. 合成一张底面中间开大口子的立绘：口子那一格不得进占地。
##   C. 防退化：每座建筑占地非空，含锚点（瞭望塔除外），且不超过 24 格。
##
## 运行：
##   godot --headless --path <项目> res://tests/BuildingFpProbe.tscn
## 全过退出码 0，任一失败 1。只读贴图与本件内存，不写盘，不开世界场景。

const STREAM_LAYER := "res://Assets/Scripts/Adventure/ObjectStreamLayer.gd"
const TEX_ROOT := "res://Assets/Resources/Texture/world"
const TILE := Vector2(176.0, 88.0)
const ART_SCALE := 1.4
const BUILDING_PROPS := ["cottage", "inn", "pavilion", "temple", "tower"]
const PROP_HEIGHTS := {
	"inn": 320.0, "pavilion": 280.0, "cottage": 260.0, "temple": 240.0,
	"watchtower": 340.0, "tower": 360.0,
}
const MAX_CELLS := 24
const FRAME_LIMIT := 600

var layer: Node2D = null
var frames := 0
var done := false
var failed := 0
var passed := 0
var dump := false
var alphaCache: Dictionary = {}


func _ready() -> void:
	print("PROBE building_fp boot")
	dump = OS.get_cmdline_user_args().has("--dump")
	layer = load(STREAM_LAYER).new()
	layer.set("tileW", TILE.x)
	layer.set("tileH", TILE.y)
	# 旧实现要靠这个 Callable；新实现不读它。两边都能跑同一份探针。
	layer.set("alphaAt", Callable(self, "Alpha96"))


func _process(_delta: float) -> void:
	frames += 1
	if done:
		return
	done = true
	Run()
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)


func Run() -> void:
	CheckRealBuilding("town", "towns/townBlue.webp", 380.0, 560.0)
	CheckRealBuilding("prop:inn", "props/inn.webp", PROP_HEIGHTS["inn"], 430.0)
	CheckRealBuilding("prop:cottage", "props/cottage.webp", PROP_HEIGHTS["cottage"], 430.0)
	CheckRealBuilding("prop:pavilion", "props/pavilion.webp", PROP_HEIGHTS["pavilion"], 430.0)
	CheckRealBuilding("prop:temple", "props/temple.webp", PROP_HEIGHTS["temple"], 430.0)
	CheckRealBuilding("prop:tower", "props/tower.webp", PROP_HEIGHTS["tower"], 430.0)
	CheckRealBuilding("prop:watchtower", "props/watchtower.webp", PROP_HEIGHTS["watchtower"], 430.0)
	CheckSyntheticSlot()


func CheckRealBuilding(label: String, rel: String, baseHeight: float, widthCap: float) -> void:
	var _texture := LoadTexture(rel)
	if _texture == null:
		Fail(label, "贴图缺失 " + rel)
		return
	var _size := SpecSize(_texture, baseHeight * ART_SCALE, widthCap * ART_SCALE)
	var _spec := {"texture": _texture, "drawn": Rect2(Vector2.ZERO, _size), "size": _size}
	var _kind := {"type": "prop", "variant": label.trim_prefix("prop:")}
	if label == "town":
		_kind = {"type": "town", "owner": "blue"}
	var _offsets: Array = []
	var _started := Time.get_ticks_usec()
	_offsets = layer.call("ObjectFootprint", _kind, _spec)
	var _elapsed := Time.get_ticks_usec() - _started
	var _tag := "%s@%s(%dus)" % [label, str(_size), _elapsed]
	var _before := failed
	if _offsets.is_empty():
		Fail(_tag, "占地为空")
	if _offsets.is_empty():
		return
	var _anchor := _size * 0.5
	_anchor.y = _size.y
	var _hasAnchor := false
	for _raw in _offsets:
		var _off: Vector2i = _raw
		if _off == Vector2i.ZERO:
			_hasAnchor = true
		if InkFraction(_texture, _spec, _off, _anchor) <= 0.0:
			Fail(_tag, "整格透明的格子被封：%s" % str(_off))
	# 锚点格只在立绘下半身确实压到它时才封；整格透明的是画出来的空地，不封。
	# 这里用 25% 的宽口径（独立全分辨率核对），避免和产品的 96×96 缩略图口径打架。
	if label != "prop:watchtower" and not _hasAnchor \
			and LowerHalfFraction(_texture, _spec, Vector2i.ZERO, _anchor) >= 0.25:
		Fail(_tag, "缺少锚点格")
	if _offsets.size() > MAX_CELLS:
		Fail(_tag, "占地 %d 格，超过 %d 格上限" % [_offsets.size(), MAX_CELLS])
	if failed == _before:
		print("  ok %s cells=%d" % [_tag, _offsets.size()])
		passed += 1
	if dump:
		PrintOffsets(_tag, _offsets)


func PrintOffsets(tag: String, offsets: Array) -> void:
	var _pairs: Array = []
	for _raw in offsets:
		var _off: Vector2i = _raw
		_pairs.append("[%d,%d]" % [_off.x, _off.y])
	print("    offsets=[%s]" % ",".join(_pairs))
	var _cells := {}
	for _raw in offsets:
		_cells[_raw as Vector2i] = true
	var _xs: Array = []
	var _ys: Array = []
	for _raw in offsets:
		var _off: Vector2i = _raw
		_xs.append(_off.x)
		_ys.append(_off.y)
	if _xs.is_empty():
		return
	var _minX := int(_xs.min())
	var _maxX := int(_xs.max())
	var _minY := int(_ys.min())
	var _maxY := int(_ys.max())
	for _dy in range(_minY, _maxY + 1):
		var _line := "    dy=%+d " % _dy
		for _dx in range(_minX, _maxX + 1):
			_line += "#" if _cells.has(Vector2i(_dx, _dy)) else "."
		print(_line)


## 合成一件"底面中间开大口子"的建筑：贴图 800×300，底面 40..760，口子 150..330 到底。
## 口子那一整格必须可走；口子左右两侧的实心底面必须封。
func CheckSyntheticSlot() -> void:
	var _image := Image.create(800, 300, false, Image.FORMAT_RGBA8)
	_image.fill(Color(0, 0, 0, 0))
	for _y in range(200, 300):
		for _x in range(40, 760):
			if _x >= 150 and _x < 330:
				continue
			_image.set_pixel(_x, _y, Color(0.6, 0.5, 0.4, 1.0))
	var _texture := ImageTexture.create_from_image(_image)
	var _size := Vector2(800, 300)
	var _spec := {"texture": _texture, "drawn": Rect2(Vector2.ZERO, _size), "size": _size}
	var _offsets: Array = layer.call("ObjectFootprint", {"type": "prop", "variant": "temple"}, _spec)
	var _anchor := Vector2(400.0, 300.0)
	var _slotCell := Vector2i(-2, 0)
	var _slotBlocked := _offsets.has(_slotCell)
	var _leftOk := false
	var _rightOk := false
	for _raw in _offsets:
		var _off: Vector2i = _raw
		var _fx := _anchor.x + float(_off.x - _off.y) * TILE.x * 0.5
		if _fx < 150.0:
			_leftOk = true
		if _fx > 500.0:
			_rightOk = true
	if _slotBlocked:
		Fail("synthetic", "透明口子那一格 %s 被算成障碍" % str(_slotCell))
	elif not _leftOk or not _rightOk:
		Fail("synthetic", "口子两侧的实心底面没有封（left=%s right=%s）" % [_leftOk, _rightOk])
	else:
		print("  ok synthetic cells=%d" % _offsets.size())
		passed += 1


func SpecSize(texture: Texture2D, targetHeight: float, widthCap: float) -> Vector2:
	var _texSize := texture.get_size()
	var _h := targetHeight
	var _w := _h * _texSize.x / maxf(_texSize.y, 1.0)
	if _w > widthCap:
		_w = widthCap
		_h = _w * _texSize.y / maxf(_texSize.x, 1.0)
	return Vector2(_w, _h)


## 独立核对：这一格菱形里被立绘"下半身"盖住的比例（全分辨率原图，9×9 菱形采样）。
func LowerHalfFraction(texture: Texture2D, spec: Dictionary, off: Vector2i, anchor: Vector2) -> float:
	var _image := FullImage(texture)
	if _image == null:
		return 0.0
	var _drawn: Rect2 = spec["drawn"]
	var _tw := _image.get_width()
	var _th := _image.get_height()
	var _bandTop := _drawn.position.y + _drawn.size.y * 0.5
	var _good := 0
	var _total := 0
	for _iy in range(9):
		for _ix in range(9):
			var _u := -1.0 + 2.0 * (float(_ix) + 0.5) / 9.0
			var _v := -1.0 + 2.0 * (float(_iy) + 0.5) / 9.0
			if absf(_u) + absf(_v) > 1.0:
				continue
			_total += 1
			var _local := anchor + Vector2(
				float(off.x - off.y) * TILE.x * 0.5 + _u * TILE.x * 0.5,
				float(off.x + off.y) * TILE.y * 0.5 + _v * TILE.y * 0.5)
			if _local.y < _bandTop:
				continue
			var _tx := int((_local.x - _drawn.position.x) / _drawn.size.x * float(_tw))
			var _ty := int((_local.y - _drawn.position.y) / _drawn.size.y * float(_th))
			if _tx < 0 or _ty < 0 or _tx >= _tw or _ty >= _th:
				continue
			if _image.get_pixel(_tx, _ty).a > 0.5:
				_good += 1
	if _total == 0:
		return 0.0
	return float(_good) / float(_total)


## 独立核对：这一格菱形里有没有任何不透明像素（全分辨率原图，9×9 菱形采样）。
func InkFraction(texture: Texture2D, spec: Dictionary, off: Vector2i, anchor: Vector2) -> float:
	var _image := FullImage(texture)
	if _image == null:
		return 0.0
	var _drawn: Rect2 = spec["drawn"]
	var _tw := _image.get_width()
	var _th := _image.get_height()
	var _good := 0
	var _total := 0
	for _iy in range(9):
		for _ix in range(9):
			var _u := -1.0 + 2.0 * (float(_ix) + 0.5) / 9.0
			var _v := -1.0 + 2.0 * (float(_iy) + 0.5) / 9.0
			if absf(_u) + absf(_v) > 1.0:
				continue
			_total += 1
			var _local := anchor + Vector2(
				float(off.x - off.y) * TILE.x * 0.5 + _u * TILE.x * 0.5,
				float(off.x + off.y) * TILE.y * 0.5 + _v * TILE.y * 0.5)
			var _tx := int((_local.x - _drawn.position.x) / _drawn.size.x * float(_tw))
			var _ty := int((_local.y - _drawn.position.y) / _drawn.size.y * float(_th))
			if _tx < 0 or _ty < 0 or _tx >= _tw or _ty >= _th:
				continue
			if _image.get_pixel(_tx, _ty).a > 0.5:
				_good += 1
	if _total == 0:
		return 0.0
	return float(_good) / float(_total)


func FullImage(texture: Texture2D) -> Image:
	var _id := texture.get_instance_id()
	if alphaCache.has(_id):
		return alphaCache[_id]
	var _image := texture.get_image()
	if _image == null or _image.is_empty():
		alphaCache[_id] = null
		return null
	if _image.is_compressed():
		_image.decompress()
	alphaCache[_id] = _image
	return _image


## 旧实现用的 96×96 alpha 采样（与 WorldView._alpha_at 同口径），只在跑旧代码时被调用。
func Alpha96(texture: Texture2D, drawn: Rect2, local: Vector2) -> float:
	if not drawn.has_point(local):
		return 0.0
	var _id := texture.get_instance_id()
	var _key := "a96:%d" % _id
	var _image: Image = alphaCache.get(_key)
	if _image == null:
		var _source := FullImage(texture)
		if _source == null:
			return 1.0
		_image = _source.duplicate()
		_image.resize(96, 96, Image.INTERPOLATE_BILINEAR)
		alphaCache[_key] = _image
	var _uv := (local - drawn.position) / drawn.size
	var _px := clampi(int(_uv.x * float(_image.get_width())), 0, _image.get_width() - 1)
	var _py := clampi(int(_uv.y * float(_image.get_height())), 0, _image.get_height() - 1)
	return _image.get_pixel(_px, _py).a


func LoadTexture(rel: String) -> Texture2D:
	var _path := "%s/%s" % [TEX_ROOT, rel]
	var _image := Image.load_from_file(_path)
	if _image == null or _image.is_empty():
		return null
	return ImageTexture.create_from_image(_image)


func Fail(tag: String, message: String) -> void:
	failed += 1
	print("  FAIL %s: %s" % [tag, message])
