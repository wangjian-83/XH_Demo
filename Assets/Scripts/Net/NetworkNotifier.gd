class_name NetworkNotifier
extends Node

## 网络状态玩家提示（总纲 B2）：订阅 NETWORK_STATE/NETWORK_ERROR → UI_TOAST。
## 提示界面 tscn 由用户做（D3），本服务只发事件。装配由主会话在 kernel.gd 接。
## UI_TOAST payload 约定：{text:String, kind:"info"|"warn"|"error"}。
var kernel: Node = null
var lastState := ""


func Setup(kernelRef: Node) -> void:
	kernel = kernelRef
	kernel.Events.Subscribe(Topics.NETWORK_STATE, OnState, 0, false, self)
	kernel.Events.Subscribe(Topics.NETWORK_ERROR, OnError, 0, false, self)


func OnState(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	var _state := str((payload as Dictionary).get("state", ""))
	var _prev := lastState
	if _state == _prev:
		return
	lastState = _state
	if _state == "offline":
		Toast("网络断开，正在重连", "warn")
	elif _prev == "offline" and (_state == "online" or _state == "authed"):
		# 从掉线恢复就提示，哪怕直接回到已登录态。
		Toast("网络已恢复", "info")


func OnError(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	var _error := str((payload as Dictionary).get("error", ""))
	# tooLarge 由存档侧专管；noSave/revConflict 是协议正常分支；
	# invalidToken/notAuthed 由存档侧重登+提示，避免双提示。
	if _error == "tooLarge" or _error == "noSave" or _error == "revConflict" \
			or _error == "invalidToken" or _error == "notAuthed":
		return
	Toast("网络异常，正在重试", "warn")


func Toast(text: String, kind: String) -> void:
	if kernel == null or kernel.Events == null:
		return
	kernel.Events.Dispatch(Topics.UI_TOAST, {"text": text, "kind": kind})
