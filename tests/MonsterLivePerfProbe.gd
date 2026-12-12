extends Node

## 临时真运行探针（2026-11-15）：不关 WorldView._process，让世界自己跑 6 秒；
## 依赖 WorldView 里的 MONSTER_SCHEDULER / MONSTER_TICK_SLOW / MONSTER_SYNC_SLOW 诊断行。
## 用法：godot --headless --path . res://tests/MonsterLivePerfProbe.tscn

var view: Node = null
var frames := 0
var started := false


func _ready() -> void:
	if not await Kernel.Boot():
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	view = _packed.instantiate()
	add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if view.get("loaded") != true:
		if frames > 20000:
			print("PROBE timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().create_timer(0.8).timeout
	view.get("inputView").call("TeleportHero", Vector2i(132, 295))
	await get_tree().create_timer(6.0).timeout
	print("PROBE live perf done")
	get_tree().quit(0)
