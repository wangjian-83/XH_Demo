extends Node

## 遮挡口径探针：山体/碎石/矿洞/树不半隐（保持 1.0），建筑/城镇等仍然半隐（0.40）。
## 只读。运行：godot --headless --path <项目> res://tests/OccludeAlphaProbe.tscn

const WORLD_VIEW := preload("res://Assets/Scripts/Adventure/WorldObjectView.gd")

var done := false


func _process(_delta: float) -> void:
	if done:
		return
	done = true
	Run()
	get_tree().quit(0)


func Run() -> void:
	var _view = WORLD_VIEW.new()
	var _cases := [
		["mountain:big", 1.0], ["mountain:small", 1.0],
		["rock:group", 1.0], ["rock:one", 1.0],
		["mine:gold", 1.0], ["mine:ore", 1.0],
		["tree:tree_pine", 1.0], ["prop:tree_green:land", 1.0],
		["prop:inn:land", 0.4], ["prop:cottage:land", 0.4],
		["town:gold", 0.4], ["prop:rockery:land", 0.4],
	]
	for _entry in _cases:
		var _token := Control.new()
		_token.set_meta("poolKey", str(_entry[0]))
		var _got: float = _view.TokenOccludeAlpha(_token)
		var _want := float(_entry[1])
		print("%s %s -> %.2f（期望 %.2f）" % [
			"ok  " if is_equal_approx(_got, _want) else "FAIL", _entry[0], _got, _want])
		_token.free()
	_view.free()
