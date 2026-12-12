extends Node
func _ready() -> void: Run.call_deferred()
func Run() -> void:
	await Kernel.Boot()
	var _raw = FileAccess.get_file_as_string("user://save.json")
	print("user save exists=", FileAccess.file_exists("user://save.json"))
	get_tree().quit()
