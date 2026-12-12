extends Node

## 树姿探针：只有秋树带回正参数（约 -20°、轴心在树干落地点 13%）。
## 只读。运行：godot --headless --path <项目> res://tests/TreeTiltProbe.tscn

const STREAM_SCRIPT := preload("res://Assets/Scripts/Adventure/ObjectStreamLayer.gd")
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

var done := false


func _process(_delta: float) -> void:
	if done:
		return
	done = true
	Run()
	get_tree().quit(0)


func Run() -> void:
	var _stream = STREAM_SCRIPT.new()
	_stream.textureLoader = func(_path: String) -> Texture2D: return null
	_stream.fitTexture = func(size: Vector2, _tex: Texture2D, _off: Vector2) -> Rect2:
		return Rect2(Vector2.ZERO, size)
	_stream.propHeights = ADVENTURE_MODEL_DEFINE.PROP_HEIGHTS
	# 森林树：hash % 4 == 3 落到秋树（FOREST_TREES 第 4 项）
	for _hashValue in range(8):
		var _treeSpec: Dictionary = _stream.TreeSpec(_hashValue)
		var _treeKey := str(_treeSpec.get("key", ""))
		var _treeRot := float(_treeSpec.get("artRotation", 0.0))
		var _wantTilt := _treeKey == "tree:treeAutumn"
		var _treeOk := (is_equal_approx(_treeRot, deg_to_rad(-20.0)) if _wantTilt else is_zero_approx(_treeRot))
		print("%s 森林树 hash=%d %-12s 旋转 %6.1f°" % [
			"ok  " if _treeOk else "FAIL", _hashValue, _treeKey, rad_to_deg(_treeRot)])
	for _entry in [["treeAutumn", true], ["treeGreen", false], ["treePine", false],
			["treeWillow", false], ["treePink", false]]:
		var _spec: Dictionary = _stream.ObjectSpec({"type": "prop", "variant": str(_entry[0])})
		var _rot := float(_spec.get("artRotation", 0.0))
		var _pivotX := float(_spec.get("artPivotX", -1.0))
		var _ok := true
		if bool(_entry[1]):
			_ok = is_equal_approx(_rot, deg_to_rad(-20.0)) and is_equal_approx(_pivotX, 0.13)
		else:
			_ok = is_zero_approx(_rot) and _pivotX < 0.0
		print("%s %-14s 旋转 %6.1f° 轴心x %.2f" % [
			"ok  " if _ok else "FAIL", _entry[0], rad_to_deg(_rot), _pivotX])
	_stream.free()
