extends Node

## 一次性探针：验证雨遮罩指纹（_visible_token_hash）的敏感性。
## 断言三件事：
##  1) 静止场景：连续两拍指纹相同（跳过重画的前提）；
##  2) 换位：两个立绘互换位置，指纹必须变（求和式哈希会漏这个）；
##  3) 换贴图 / 显隐 / 尺寸：每一样单独变化都要被指纹捕捉。

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	await get_tree().process_frame
	if not await Kernel.Boot():
		print("PROBE boot failed")
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _view = _packed.instantiate()
	add_child(_view)
	for _i in range(20000):
		if bool(_view.get("loaded")):
			break
		await get_tree().process_frame
	if not bool(_view.get("loaded")):
		print("PROBE timeout")
		get_tree().quit(1)
		return
	var _layer = _view.get("WeatherLayer")
	if _layer == null:
		print("PROBE no weather layer")
		get_tree().quit(1)
		return
	var _objects := _view.get_node("%Objects") as Node2D

	# 2026-11-11 分组后 Objects 直挂类型组容器：token 表走拍平枚举。
	var _stream = _view.get("loader").get("ObjectStream")
	var _flat: Array = _stream.call("OrderChildren") if _stream != null else _objects.get_children()
	var _tokens: Array[Control] = []
	for _child in _flat:
		var _c := _child as Control
		if _c != null and _c.has_meta("tex") and _c.visible:
			_tokens.append(_c)
	if _tokens.size() < 2:
		print("PROBE too few tokens: %d" % _tokens.size())
		get_tree().quit(1)
		return

	# 1) 静止：两拍应一致
	var _h1: int = _layer.call("VisibleTokenHash", _tokens)
	var _h2: int = _layer.call("VisibleTokenHash", _tokens)
	Expect(_h1 == _h2, "静止场景指纹稳定 (%d)" % _h1)

	# 2) 换位
	var _a := _tokens[0]
	var _b := _tokens[1]
	var _pa := _a.position
	var _pb := _b.position
	_a.position = _pb
	_b.position = _pa
	var _h3: int = _layer.call("VisibleTokenHash", _tokens)
	Expect(_h3 != _h1, "互换位置后指纹改变")
	_a.position = _pa
	_b.position = _pb
	var _h4: int = _layer.call("VisibleTokenHash", _tokens)
	Expect(_h4 == _h1, "换回原位后指纹复原")

	# 3a) 换贴图
	var _tex := _a.get_meta("tex")
	var _probeTex := ImageTexture.create_from_image(
		Image.create(4, 4, false, Image.FORMAT_RGBA8))
	_a.set_meta("tex", _probeTex)
	var _h5: int = _layer.call("VisibleTokenHash", _tokens)
	Expect(_h5 != _h1, "换贴图后指纹改变")
	_a.set_meta("tex", _tex)

	# 3b) 显隐
	_a.visible = false
	var _h6: int = _layer.call("VisibleTokenHash", _tokens)
	Expect(_h6 != _h1, "隐藏一只后指纹改变")
	_a.visible = true

	# 3c) 尺寸
	var _size := _a.size
	_a.size = _size + Vector2(1, 0)
	var _h7: int = _layer.call("VisibleTokenHash", _tokens)
	Expect(_h7 != _h1, "改尺寸后指纹改变")
	_a.size = _size

	var _h8: int = _layer.call("VisibleTokenHash", _tokens)
	Expect(_h8 == _h1, "全部复原后指纹回到原值")

	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func Expect(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS %s" % label)
	else:
		fail += 1
		print("  FAIL %s" % label)
