extends Node

## 地震代价复现（临时件）：在镜像里加载世界，手动打一次地震，直接量总耗时。
## 判据：如果这里也是几百毫秒 → 就在灾件代码里定位；如果只有几毫秒 → 那 339 毫秒
## 不在灾件，而在运行环境（编辑器控制台/调试器之类）。

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _path := "user://saves/worldSlot.json"
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Kernel.Saves.SlotId = "worldSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	if not await Kernel.Boot():
		print("QUAKE boot_failed")
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	var _view := _packed.instantiate()
	_host.add_child(_view)
	var _deadline := Time.get_ticks_msec() + 60000
	while not bool(_view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	if not bool(_view.get("loaded")):
		print("QUAKE load_failed")
		get_tree().quit(1)
		return
	for _i in range(10):
		await get_tree().process_frame
	var _hero: Vector2i = _view.call("HeroCellNow")
	print("QUAKE hero=%s" % str(_hero))
	await Measure(_view, _hero, &"quake")
	await Measure(_view, _hero + Vector2i(6, 3), &"quake")
	await Measure(_view, _hero + Vector2i(-5, 4), &"volcano")
	await Measure(_view, _hero + Vector2i(4, -6), &"typhoon")
	var _stats: Dictionary = Kernel.Jobs.call("Stats")
	print("QUAKE jobs=%s" % str(_stats))
	print("QUAKE done")
	get_tree().quit(0)


func Measure(view: Node, center: Vector2i, kind: StringName) -> void:
	var _t0 := Time.get_ticks_usec()
	view.get("_env").call("TriggerDisasterAt", kind, center, 3)
	var _dt := Time.get_ticks_usec() - _t0
	print("QUAKE kind=%s center=%s cost_ms=%.2f" % [str(kind), str(center), float(_dt) / 1000.0])
	await get_tree().process_frame
