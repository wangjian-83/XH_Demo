extends Node

## 登录链路探针：本地服务 + mock 登录，确认能拿到 uid/token 并拉档。
## 运行：Godot --headless --path <项目> res://tests/LoginProbe.tscn --quit-after 1200

func _ready() -> void:
	Run.call_deferred()

func Run() -> void:
	var _ok: bool = await Kernel.Boot()
	print("BOOT %s" % str(_ok))
	var _account = Kernel.Account
	print("ACCOUNT %s" % str(_account != null))
	var _result: Dictionary = await _account.Login()
	print("LOGIN %s" % str(_result))
	if bool(_result.get("ok", false)):
		print("UID %d" % int(_result.get("uid", 0)))
		var _save: Dictionary = await Kernel.Saves.LoadRemote()
		print("LOAD_REMOTE %s" % str(_save))
	get_tree().quit(0)
