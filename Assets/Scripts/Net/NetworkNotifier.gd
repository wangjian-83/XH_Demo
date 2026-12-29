class_name NetworkNotifier
extends Node

## 把网络状态和网络错误事件转成界面提示。
## 提示界面自己做，这里只发 UI_TOAST 事件。
## 事件内容：{text: 提示文字, kind: "info" / "warn" / "error"}。
var kernel: Node = null
# 上一次的网络状态，用来判断有没有变化。
var lastState := ""
# 是否正在处理顶号/鉴权失效退回登录屏（防重复弹窗与重复切场景）。
var redirectingToLogin := false


# 保存宿主节点引用，订阅网络状态、网络错误与系统踢线事件。
func Setup(kernelRef: Node) -> void:
	kernel = kernelRef
	kernel.Events.Subscribe(Topics.NETWORK_STATE, OnState, 0, false, self)
	kernel.Events.Subscribe(Topics.NETWORK_ERROR, OnError, 0, false, self)
	kernel.Events.Subscribe(Topics.CHAT_SYSTEM_NOTICE, OnChatSystemNotice, 0, false, self)
	kernel.Events.Subscribe(Topics.PLAYER_LOADED, OnPlayerLoaded, 0, false, self)


# 新账号成功水合存档后重置退回登录屏防重锁。
func OnPlayerLoaded(_payload: Variant = null) -> void:
	redirectingToLogin = false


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
	if _error == "sessionReplaced":
		RedirectToLogin("账号已在其他设备登录，请重新登录")
		return
	if _error == "minorRestricted":
		Toast("当前处于未成年人防沉迷限制时段（仅周五至周日及法定节假日 20:00–21:00 可游玩）", "warn")
		return
	Toast("网络异常，正在重试", "warn")


# 处理聊天长连接发出的被踢或终态鉴权失效通知。
func OnChatSystemNotice(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	var _notice: Dictionary = payload
	var _type := str(_notice.get("type", ""))
	var _reason := str(_notice.get("reason", ""))
	var _terminal := bool(_notice.get("terminal", false))
	if _reason == "accountBanned":
		RedirectToLogin("账号已被封禁，请联系客服")
	elif _reason == "accountDeleted":
		RedirectToLogin("账号已注销，请重新注册")
	elif _reason == "minorRestricted":
		RedirectToLogin("当前处于未成年人防沉迷限制时段，已退出游戏")
	elif _reason == "realnameRequired":
		RedirectToLogin("请先完成实名认证")
	elif _type == "system.kicked" or _reason == "replaced" or _reason == "sessionReplaced":
		RedirectToLogin("账号已在其他设备登录，请重新登录")
	elif _type == "auth.expired" and _terminal:
		RedirectToLogin("登录状态已过期，请重新登录")


# 统一退回登录屏并清理旧会话（带防重锁，避免并发重复切换）。
func RedirectToLogin(message: String) -> void:
	if redirectingToLogin:
		return
	redirectingToLogin = true
	Toast(message, "error")
	if kernel == null:
		return
	if kernel.Social != null and kernel.Social.has_method("DisconnectChat"):
		kernel.Social.DisconnectChat("sessionLost")
	if kernel.Account != null and kernel.Account.has_method("Clear"):
		kernel.Account.Clear()
	# 关掉残留的商城/弹窗等界面, 避免被顶后还叠在登录页上 .
	if UIMgr.IsLive():
		UIMgr.Instance.CloseAll()
	if kernel.Scene != null and str(kernel.Scene.CurrentPath) != ConstDefine.SCENE_LOGIN:
		await kernel.Scene.ChangeScene(ConstDefine.SCENE_LOGIN)
	# 切回登录屏后允许下一次会话重新触发。
	redirectingToLogin = false


# 发一条界面提示。宿主不存在时跳过。
func Toast(text: String, kind: String) -> void:
	if kernel == null or kernel.Events == null:
		return
	kernel.Events.Dispatch(Topics.UI_TOAST, {"text": text, "kind": kind})
