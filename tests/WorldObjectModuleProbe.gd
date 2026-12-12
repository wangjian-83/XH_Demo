extends Node

## 物件视图模块自测：fake host + fake 迷雾件，证明层序/揭雾/透明采样只认注入。
## 跑法：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/WorldObjectModuleProbe.tscn

const WORLD_OBJECT_VIEW := preload("res://Assets/Scripts/Adventure/WorldObjectView.gd")

var passCount := 0
var fail := 0


class FogSpy extends Node:
	signal cellsRevealed(cells: Array)

	var revealedCalls := 0
	var lastObjects: Array = []

	func RevealBuildings(objects: Array, _starts: Array) -> void:
		revealedCalls += 1
		lastObjects = objects


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestEmptyHost()
	TestLayerChildrenAndReveal()
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)


func TestEmptyHost() -> void:
	var _view = WORLD_OBJECT_VIEW.new()
	_view.name = "ObjectProbe"
	add_child(_view)
	_view.Setup({})
	Check(not is_instance_valid(_view.ObjectStream), "未注入流式层时流式调用安全")
	_view.UpdateStreaming()
	Check(_view.ObjectChildrenFlat().is_empty(), "没层/没流式时拍平枚举为空")
	Check(_view.AlphaAt(null, Rect2(), Vector2.ZERO) == 1.0, "空纹理透明采样退回 1.0")
	_view.UpdateOcclusion()
	Check(true, "没有英雄 token 时遮挡更新安全")
	_view.queue_free()


func TestLayerChildrenAndReveal() -> void:
	var _layer := Control.new()
	_layer.name = "ObjectsLayerSpy"
	add_child(_layer)
	var _a := Control.new()
	_layer.add_child(_a)
	var _fog := FogSpy.new()
	add_child(_fog)
	var _view = WORLD_OBJECT_VIEW.new()
	_view.name = "ObjectProbeWired"
	add_child(_view)
	_view.Setup({
		"objectsLayer": func(): return _layer,
		"fogLayer": func(): return _fog,
		"map": func() -> Dictionary: return {"objects": [{"id": "o1"}], "starts": []},
	})
	_view.AttachFog(_fog)
	_view.UpdateStreaming()
	Check(_view.ObjectChildrenFlat().size() == 1, "物件层子节点进入拍平枚举")
	_view.RevealBuildings()
	Check(_fog.revealedCalls == 1, "揭雾转发到迷雾件（一次）")
	Check(_fog.lastObjects.size() == 1, "揭雾带出地图物件清单")
	_view.queue_free()
	_layer.queue_free()
	_fog.queue_free()
