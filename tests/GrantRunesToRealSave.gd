extends Node

## 一次性：往真实账号（dev_openid → uid 1000000000001）背包发测试符文并上传服务器。
## 前置：XunHuanServer 已在 127.0.0.1:8791 运行；game.json 的 network.base_url 指向它。

const RUNES := ["雷符", "风符", "毒雾符"]
const QTY := 10

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	Kernel.Saves.SlotId = "grantRunesToRealSave"
	Check(await Kernel.Boot(), "Kernel.boot")
	var _login: Dictionary = await Kernel.Account.Login()
	Check(bool(_login.get("ok", false)), "登录成功")
	if not bool(_login.get("ok", false)):
		Finish()
		return
	var _loaded: Dictionary = await Kernel.Saves.LoadRemote()
	Check(bool(_loaded.get("ok", false)), "拉取真实云档")
	if not bool(_loaded.get("ok", false)):
		Finish()
		return
	var _data = Kernel.GetService("data")
	print("  uid=", Kernel.Account.Uid() if Kernel.Account.has_method("Uid") else "?", " rev=", Kernel.Saves.SaveRev)
	for _id in RUNES:
		var _before: int = _data.CountItem(_id)
		var _result: Dictionary = _data.AddItem(_id, QTY)
		Check(bool(_result.get("ok", false)), "发放 %s ×%d" % [_id, QTY])
		print("    %s: %d -> %d" % [_id, _before, _data.CountItem(_id)])
	Check(Kernel.Saves.Dirty, "发放后存档标脏")
	var _flushed: Dictionary = await Kernel.Saves.FlushAsync()
	Check(bool(_flushed.get("ok", false)) and bool(_flushed.get("uploaded", false)), "上传服务器")
	var _pulled: Dictionary = await Kernel.Net.GetSave()
	Check(bool(_pulled.get("ok", false)), "服务器回读成功")
	var _cloud: Dictionary = _pulled.get("data", {}) if _pulled.get("data", {}) is Dictionary else {}
	var _stacks: Array = (_cloud.get("board", []) as Array) + (_cloud.get("inventory", []) as Array)
	var _counts: Dictionary = {}
	for _raw in _stacks:
		if _raw is Dictionary:
			var _key := str((_raw as Dictionary).get("defId", ""))
			_counts[_key] = int(_counts.get(_key, 0)) + int((_raw as Dictionary).get("qty", 0))
	for _id in RUNES:
		print("    云档 %s = %d" % [_id, int(_counts.get(_id, 0))])
		Check(int(_counts.get(_id, 0)) >= QTY, "云档已含 " + _id)
	Finish()


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
