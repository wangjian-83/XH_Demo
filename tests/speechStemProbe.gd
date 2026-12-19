extends Node

const markersScript := preload("res://Assets/Scripts/Adventure/WorldMarkers.gd")


func _ready() -> void:
	var failures := 0
	for sample in [[10.0, 20.0, 1.0, -1.0], [20.0, 10.0, -1.0, 1.0],
			[10.0, 10.0, -1.0, -1.0], [10.5, 10.0, 1.0, 1.0]]:
		var side: float = markersScript.speechSide(Vector2(sample[0], 0), Vector2(sample[1], 0), sample[2])
		var start := Vector2(20.0, 0.0)
		var end := Vector2(20.0, 12.0)
		var control := markersScript.speechStemControl(start, end, side)
		var bend := control - start.lerp(end, 0.5)
		if side != sample[3] or not is_equal_approx(bend.x, side * markersScript.SPEECH_STEM_CURVE) \
				or not is_zero_approx(bend.y):
			failures += 1
			push_error("连接线弧向不正确")
	var first := Control.new()
	var second := Control.new()
	add_child(first)
	add_child(second)
	first.position = Vector2(100, 100)
	second.position = Vector2(300, 100)
	first.size = Vector2(100, 100)
	second.size = Vector2(100, 100)
	var markers = markersScript.new()
	markers.Setup(self, {"a": {"token": first}, "b": {"token": second}},
		Callable(), Callable(), Callable(), Callable(), Callable(), Callable(), Vector2(100, 100), 100)
	markers.Say("a", "左侧", 3.0, "", "b")
	markers.Say("b", "右侧", 3.0, "", "a")
	markers.TickSpeech(0.0)
	for id in ["a", "b"]:
		var line: Line2D = markers.speech[id]["line"]
		var chord := line.points[0].lerp(line.points[8], 0.5)
		var bend := line.points[4].x - chord.x
		if (id == "a" and bend >= 0.0) or (id == "b" and bend <= 0.0):
			failures += 1
			push_error("角色相对位置与弧向不一致")
	first.position = Vector2(200, 50)
	second.position = Vector2(200, 200)
	markers.TickSpeech(0.0)
	for id in ["a", "b"]:
		var line: Line2D = markers.speech[id]["line"]
		var chord := line.points[0].lerp(line.points[8], 0.5)
		var bend := line.points[4].x - chord.x
		if (id == "a" and bend >= 0.0) or (id == "b" and bend <= 0.0):
			failures += 1
			push_error("上下对齐时弧向不正确")
	if markersScript.speechSide(Vector2.ZERO, Vector2.ZERO, -1.0) != -1.0:
		failures += 1
		push_error("重合时未保留备用方向")
	markers.Clear()
	print("SPEECH_STEM failures=", failures)
	get_tree().quit(1 if failures else 0)
