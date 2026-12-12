extends Control

## 临时探针入口：runner 挂 root，切场景后仍存活。跑完删除三个 _tmp 文件。

func _ready() -> void:
	var _runner := Node.new()
	_runner.name = "TmpRosterRunner"
	_runner.set_script(load("res://tests/TmpRosterRunner.gd"))
	get_tree().root.add_child.call_deferred(_runner)
