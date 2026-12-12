extends Node

## 一次性探针：全项目图片改走 WebP 后，两套内容是否等价、所有键是否取得到图、世界是否照常挂出物件。


const GRID := 96
const TEX_ROOT := "res://Assets/Resources/Texture"

var view: Node = null
var frames := 0
var started := false
var passCount := 0
var fail := 0
var fails: Array = []


func _ready() -> void:
	if not await Kernel.Boot():
		print("PROBE boot failed")
		get_tree().quit(1)
		return
	CheckPairs()
	CheckTableKeys()
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	view = _packed.instantiate()
	add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		if frames > 20000:
			print("PROBE timeout waiting world")
			Report()
		return
	started = true
	CheckWorld()
	Report()


## 每张 PNG 与同名 WebP：先比 96×96 alpha 网格逐格是否相等（运行时遮挡/浪花判定就吃这个）
func CheckPairs() -> void:
	var _pngs := Walk(TEX_ROOT, ".png")
	var _missing := 0
	var _alphaBad := 0
	var _rgbBad := 0
	var _clearRgbDiff := 0
	for _pngItem in _pngs:
		var _pngPath: String = str(_pngItem)
		var _webpPath: String = _pngPath.substr(0, _pngPath.length() - 4) + ".webp"
		if not ResourceLoader.exists(_webpPath):
			_missing += 1
			NoteFail("缺同名webp " + _webpPath)
			continue
		var _ta: Texture2D = load(_pngPath)
		var _tb: Texture2D = load(_webpPath)
		var _ia := GridImage(_ta)
		var _ib := GridImage(_tb)
		if _ia == null or _ib == null:
			NoteFail("取不到像素 " + _webpPath)
			continue
		var _cells := DiffCells(_ia.GetData(), _ib.GetData())
		if _cells != 0:
			_alphaBad += 1
			NoteFail("alpha网格不等 %s 差格=%d" % [_webpPath.get_file(), _cells])
		if _ia.GetData() != _ib.GetData() and _cells == 0:
			_clearRgbDiff += 1
		var _md := SolidRgbMaxdiff(_ta, _tb)
		if _md > 32:
			_rgbBad += 1
			NoteFail("实心区RGB差过大 %s max=%d" % [_webpPath.get_file(), _md])
		_ta = null
		_tb = null
		_ia = null
		_ib = null
	print("PAIR png=%d 缺webp=%d alpha不等=%d 实心RGB超阈=%d 仅透明区RGB有差=%d" % [
		_pngs.size(), _missing, _alphaBad, _rgbBad, _clearRgbDiff])
	Expect(_missing == 0, "每张PNG都有同名WebP")


func GridImage(tex: Texture2D) -> Image:
	if tex == null:
		return null
	var _src := tex.get_image()
	if _src == null or _src.is_empty():
		return null
	var _image := _src.duplicate()
	if _image.is_compressed():
		_image.decompress()
	_image.convert(Image.FORMAT_RGBA8)
	_image.resize(GRID, GRID, Image.INTERPOLATE_BILINEAR)
	return _image


func DiffCells(a: PackedByteArray, b: PackedByteArray) -> int:
	var _n := 0
	for _i in range(3, a.size(), 4):
		if a[_i] != b[_i]:
			_n += 1
	return _n


func SolidRgbMaxdiff(ta: Texture2D, tb: Texture2D) -> int:
	if ta == null or tb == null:
		return 255
	var _a := ta.get_image()
	var _b := tb.get_image()
	if _a == null or _b == null or _a.is_empty() or _b.is_empty():
		return 255
	_a.convert(Image.FORMAT_RGBA8)
	_b.convert(Image.FORMAT_RGBA8)
	if _a.get_size() != _b.get_size():
		return 255
	var _w := _a.get_width()
	var _h := _a.get_height()
	var _step := maxi(1, int(sqrt(float(_w * _h) / 20000.0)))
	var _maxd := 0
	var _y := 0
	while _y < _h:
		var _x := 0
		while _x < _w:
			var _ca := _a.get_pixel(_x, _y)
			if _ca.a > 0.5:
				var _cb := _b.get_pixel(_x, _y)
				_maxd = maxi(_maxd, maxi(int(abs(_ca.r - _cb.r) * 255.0), maxi(int(abs(_ca.g - _cb.g) * 255.0), int(abs(_ca.b - _cb.b) * 255.0))))
			_x += _step
		_y += _step
	return _maxd


## 数据表与代码用到的键
func CheckTableKeys() -> void:
	for _listName in ["heroes", "enemies"]:
		var _table: Variant = DataMgr.Instance.Table(_listName)
		var _rows: Array = _table if _table is Array else []
		for _row in _rows:
			var _path := str((_row as Dictionary).get("sprite", ""))
			var _tex: Texture2D = Kernel.Assets.LoadTexture(_path)
			Expect(_tex != null, "sprite键 %s" % _path)
			Expect(_tex != null and "webp" in str(_tex.resource_path), "来源是webp %s" % _path)
	for _unitName in ["swordsmanMale", "clamSpirit", "foxSpirit", "baize", "shanxiao", "qilin",
			"yaoguaiBrute", "yaoguaiEnchantress", "swordswomanFemale"]:
		var _tok: Texture2D = Kernel.Assets.LoadTexture("art/units/battle/%s.webp" % _unitName)
		Expect(_tok != null, "棋子图 %s" % _unitName)
	for _suffix in ["_upper", "_legL", "_legR"]:
		var _rig: Texture2D = Kernel.Assets.LoadTexture("art/units/rig/swordsmanMale%s.webp" % _suffix)
		Expect(_rig != null, "走路层 %s" % _suffix)
	for _dirName in ["props", "mountains", "towns", "terrain"]:
		var _keys := Walk(TEX_ROOT.path_join("world").path_join(_dirName), ".webp")
		var _bad := 0
		for _kVariant in _keys:
			var _k: String = str(_kVariant)
			var _rel: String = "art/" + _k.substr(TEX_ROOT.length() + 1)
			var _tex: Texture2D = Kernel.Assets.LoadTexture(_rel)
			if _tex == null:
				_bad += 1
				NoteFail("物件取不到 " + _rel)
		print("DIR %-9s webp=%d 取不到=%d" % [_dirName, _keys.size(), _bad])


## 世界实例内部：主角三层、已登记物件贴图路径全部 .webp 且贴图非空
func CheckWorld() -> void:
	var _upper: TextureRect = view.get("heroView").get("heroUpper")
	var _legL: TextureRect = view.get("heroView").get("heroLegL")
	var _legR: TextureRect = view.get("heroView").get("heroLegR")
	Expect(_upper != null and _upper.texture != null, "世界主角上身贴图")
	Expect(_legL != null and _legL.texture != null, "世界主角左腿贴图")
	Expect(_legR != null and _legR.texture != null, "世界主角右腿贴图")
	var _stream: Node = view.get("loader").get("objectStream")
	Expect(_stream != null, "物件流式件存在")
	if _stream == null:
		return
	var _paths: Dictionary = _stream.get("texturePaths")
	var _nonWebp := 0
	for _k in _paths:
		if not str(_k).ends_with(".webp"):
			_nonWebp += 1
			NoteFail("登记路径不是webp " + str(_k))
	print("WORLD 登记贴图种数=%d 非webp=%d" % [_paths.size(), _nonWebp])
	Expect(_nonWebp == 0, "登记路径全为webp")
	var _specs: Dictionary = _stream.call("Specs")
	var _specPaths := 0
	var _texNull := 0
	for _key in _specs:
		var _s: Variant = _specs[_key]
		var _items: Array = []
		if _s is Dictionary:
			_items = [_s]
		elif _s is Array:
			_items = _s
		for _item in _items:
			if not (_item is Dictionary):
				continue
			var _spec: Dictionary = _item
			var _pth := str(_spec.get("path", ""))
			if _pth.length() > 0:
				_specPaths += 1
				if _spec.get("texture") == null:
					_texNull += 1
					NoteFail("物件无贴图 " + _pth)
	print("WORLD spec条目=%d 带path=%d 其中无贴图=%d" % [_specs.size(), _specPaths, _texNull])
	Expect(_texNull == 0, "已生成物件贴图齐全")


func Walk(root: String, ext: String) -> Array:
	var _out: Array = []
	var _da := DirAccess.open(root)
	if _da == null:
		return _out
	_da.list_dir_begin()
	var _item := _da.get_next()
	while _item != "":
		if not _item.begins_with("."):
			if _da.current_is_dir():
				_out.append_array(Walk(root.path_join(_item), ext))
			elif _item.to_lower().ends_with(ext):
				_out.append(root.path_join(_item))
		_item = _da.get_next()
	_da.list_dir_end()
	return _out


func Expect(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
	else:
		NoteFail(label)


func NoteFail(label: String) -> void:
	fail += 1
	if fails.size() < 40:
		fails.append(label)


func Report() -> void:
	for _f in fails:
		print("FAIL: %s" % _f)
	print("PROBE RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
