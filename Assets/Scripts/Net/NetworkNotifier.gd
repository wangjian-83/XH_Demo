class_name NetworkNotifier
extends Node

## 把网络状态和网络错误事件转成界面提示。
## 提示界面自己做，这里只发 UI_TOAST 事件。
## 事件内容：{text: 提示文字, kind: "info" / "warn" / "error"}。
var kernel: Node = null
# 上一次的网络状态，用来判断有没有变化。
var lastState := ""


# 保存宿主节点引用，订阅网络状态和网络错误事件。
func Setup(kernelRef: Node) -> void:
	kernel = kernelRef
	kernel.Events.Subscribe(Topics.NETWORK_STATE, OnState, 0, false, self)
	kernel.Events.Subscribe(Topics.NETWORK_ERROR, OnError, 0, false, self)


# 网络状态变化：掉线提示，从掉线恢复也提示。
func OnState(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	# 这次事件里的新状态。
	var _state := str((payload as Dictionary).get("state", ""))
	# 变化前的状态。
	var _prev := lastState
	if _state == _prev:
		return
	lastState = _state
	if _state == "offline":
		Toast("网络断开，正在重连", "warn")
	elif _prev == "offline" and (_state == "online" or _state == "authed"):
# 从掉线恢复就提示，直接回到已登录也提示。
		Toast("网络已恢复", "info")


# 处理网络错误事件。有些错误别的模块会提示，这里跳过。
func OnError(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	# 这次事件的错误原因。
	var _error := str((payload as Dictionary).get("error", ""))
# tooLarge 由存档那边提示；noSave 和 revConflict 是正常情况；
# invalidToken 和 notAuthed 由存档流程重新登录并提示，这里不重复弹。
	if _error == "tooLarge" or _error == "noSave" or _error == "revConflict" \
			or _error == "invalidToken" or _error == "notAuthed":
		return
	Toast("网络异常，正在重试", "warn")


# 发一条界面提示。宿主不存在时跳过。
func Toast(text: String, kind: String) -> void:
	if kernel == null or kernel.Events == null:
		return
	kernel.Events.Dispatch(Topics.UI_TOAST, {"text": text, "kind": kind})
