# 模拟广告后端 , 桌面与编辑器用 .
extends "AdBackend.gd"

# 按顺序消费的模拟结果 .
var Responses: Array = []


# 模拟后端始终可用 .
func IsAvailable() -> bool:
	return true


# 模拟展示激励视频 .
func ShowRewarded(_unit: String) -> void:
	# 模拟结果值 .
	var _entry := "ok"
	if not Responses.is_empty():
		_entry = str(Responses.pop_front())
	# 按模拟结果返回成功，错误或重复结果 .
	if _entry == "error":
		Shown.emit({"ok": false, "error": "mockAdError"})
		return
	if _entry == "duplicateOk":
		Shown.emit({"ok": true, "rewarded": true})
		Shown.emit({"ok": true, "rewarded": true})
		return
	Shown.emit({"ok": true, "rewarded": true})


# 模拟展示插屏 .
func ShowInterstitial(_unit: String) -> void:
	Shown.emit({"ok": true, "closed": true})


# 模拟展示横幅 .
func ShowBanner(_unit: String) -> Dictionary:
	return {"ok": true, "mode": "mock"}
