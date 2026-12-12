extends Node

## 帧内触发地震（临时件）：还原实机时序——在 _process 里调灾变，量"地表上传"的真实代价。
## 判据：如果这里也是几百毫秒，就证明是上传时机（帧中间）造成的驱动同步，而不是上传本身。

var frame := 0
var done := false
var t0 := 0
var view: Node = null
var armed := false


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
		print("QFRAME boot_failed")
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	var _view := _packed.instantiate()
	_host.add_child(_view)
	view = _view
	var _deadline := Time.get_ticks_msec() + 60000
	while not bool(_view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	if not bool(_view.get("loaded")):
		print("QFRAME load_failed")
		get_tree().quit(1)
		return
	for _i in range(8):
		await get_tree().process_frame
	armed = true
	print("QFRAME loaded")


func _process(_delta: float) -> void:
	frame += 1
	if done or not armed:
		return
	var _view := view
	if _view == null or not is_instance_valid(_view):
		return
	done = true
	var _hero: Vector2i = _view.call("HeroCellNow")
	t0 = Time.get_ticks_usec()
	_view.get("_env").call("TriggerDisasterAt", &"quake", _hero + Vector2i(7, 4), 3)
	print("QFRAME quake_in_process cost_ms=%.2f" % (float(Time.get_ticks_usec() - t0) / 1000.0))
	get_tree().create_timer(1.0).timeout.connect(Finish)


func Finish() -> void:
	print("QFRAME done")
	get_tree().quit(0)
