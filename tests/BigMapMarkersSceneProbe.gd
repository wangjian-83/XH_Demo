extends Node

## 大地图标记层场景探针（11-10 大地图改版第 2 步）：
## 加载 BigMap.tscn，断言 %BigMapMarkers 存在、顺序在 BigMapImage 之后 / BigMapHero 之前、
## 铺满 Stage；灌几条假标记不报错。运行：
## Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/BigMapMarkersSceneProbe.tscn

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _packed := load("res://Assets/Resources/UI/World/BigMap.tscn") as PackedScene
	Check(_packed != null, "BigMap.tscn 可加载")
	if _packed == null:
		Finish()
		return
	var _bigMap := _packed.instantiate()
	add_child(_bigMap)
	_bigMap.size = Vector2(1280.0, 720.0)
	_bigMap.show()
	await get_tree().process_frame
	await get_tree().process_frame
	var _markers := _bigMap.get_node_or_null("%BigMapMarkers")
	Check(_markers != null, "%BigMapMarkers 存在")
	if _markers == null:
		Finish()
		return
	Check(_markers is Control, "标记层是 Control")
	Check(_markers.mouse_filter == Control.MOUSE_FILTER_IGNORE, "标记层不吃鼠标")
	var _image := _bigMap.get_node("%BigMapImage")
	var _hero := _bigMap.get_node("%BigMapHero")
	Check(_markers.get_parent() == _image.get_parent(), "标记层与底图同挂 Stage")
	Check(_image.get_index() < _markers.get_index() and _markers.get_index() < _hero.get_index(),
		"层序：底图 < 标记层 < 英雄点")
	Check(_markers.size == _image.size, "标记层铺满底图（%s / %s）" % [str(_markers.size), str(_image.size)])
	Check(_markers.size.x > 100.0 and _markers.size.y > 100.0, "Stage 有真实尺寸 %s" % str(_markers.size))
	var _heroPanel := _hero as Panel
	var _heroStyle: StyleBoxFlat = null
	if _heroPanel != null:
		_heroStyle = _heroPanel.get_theme_stylebox("panel") as StyleBoxFlat
	Check(_heroStyle != null and _heroStyle.bg_color.is_equal_approx(Color.WHITE), "英雄点样式是白点")
	Check(_heroPanel != null and _heroPanel.size.is_equal_approx(Vector2(8.0, 8.0)),
		"英雄点尺寸 8×8（%s）" % (str(_heroPanel.size) if _heroPanel != null else "null"))
	_markers.call("SetMarkers", [
		{"cell": Vector2i(2, 71), "kind": "town", "owner": "blue"},
		{"cell": Vector2i(5, 74), "kind": "mine", "resource": "ore"},
		{"cell": Vector2i(6, 72), "kind": "resource", "resource": "gold"},
		{"cell": Vector2i(7, 70), "kind": "chest"},
		{"cell": Vector2i(8, 75), "kind": "building"},
		{"cell": Vector2i(9, 76), "kind": "monster"},
	], Vector2i(256, 512))
	Check(true, "set_markers 不报错")
	_markers.call("ClearMarkers")
	Check(true, "clear_markers 不报错")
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