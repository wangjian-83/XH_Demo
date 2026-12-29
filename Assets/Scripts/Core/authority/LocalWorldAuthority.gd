# 本地世界执行块 , 状态与事件由本机运算 .
class_name LocalWorldAuthority
extends "res://Assets/Scripts/Core/authority/WorldAuthority.gd"

var sim: Variant = null


# 当前是什么模式（本地还是远端）。
func AuthorityMode() -> String:
	return PROTOCOL.AUTH_LOCAL


# 绑定模拟对象 , 把它的状态与事件转接给本执行块 .
func Bind(simRef: Variant) -> void:
	Unbind()
	if simRef == null:
		return
	sim = simRef
	if sim.has_signal('EventsOut'):
		sim.connect('EventsOut', EventsOut.emit)
	if sim.has_signal('StateChanged'):
		sim.connect('StateChanged', StateChanged.emit)


# 断开模拟对象的事件连接并解除绑定 .
func Unbind() -> void:
	if sim != null:
		if sim.has_signal('EventsOut') and sim.is_connected('EventsOut', EventsOut.emit):
			sim.disconnect('EventsOut', EventsOut.emit)
		if sim.has_signal('StateChanged') and sim.is_connected('StateChanged', StateChanged.emit):
			sim.disconnect('StateChanged', StateChanged.emit)
	sim = null


# 返回当前绑定的模拟对象 , 未绑定时为 null .
func Sim() -> Variant:
	return sim


func ApplyCommand(cmd: Dictionary) -> Dictionary:
	if sim == null:
		return super.ApplyCommand(cmd)
	return sim.call('ApplyCommand', cmd)


func GetState() -> Dictionary:
	if sim == null:
		return {}
	return sim.call('GetState')


func Tick(dt: float) -> Array:
	if sim == null:
		return []
	return sim.call('Tick', dt)
