extends Node

## 一次性截图探针：打开设置与按键面板，各存一张 PNG，用来检查版式。
## 运行：Godot_v4.5.2-stable_win64.exe --path <项目> res://tests/KeybindShot.tscn


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	Kernel.Saves.SlotId = "keybindShotSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	if not await Kernel.Boot():
		get_tree().quit(1)
		return
	UIMgr.Instance.OpenPopup(&"settings")
	await get_tree().create_timer(0.5).timeout
	var _settingsImage := get_viewport().get_texture().get_image()
	if _settingsImage != null:
		_settingsImage.save_png("res://tests/settingsShot.png")
		print("SHOT settings")
	UIMgr.Instance.OpenPopup(&"keybind")
	await get_tree().create_timer(0.5).timeout
	var _keybindImage := get_viewport().get_texture().get_image()
	if _keybindImage != null:
		_keybindImage.save_png("res://tests/keybindShot.png")
		print("SHOT keybind")
	get_tree().quit(0)
