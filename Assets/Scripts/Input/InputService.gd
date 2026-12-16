# 统一输入路由 , 把按键按通道与顺位分发给输入单元 .
extends Node

# 输入词表 .
const INPUT_MODEL := preload("res://Assets/Scripts/Input/InputModel.gd")
# 键位绑定器 .
const INPUT_BINDINGS := preload("res://Assets/Scripts/Input/InputBindings.gd")

# 事件总线 .
var events: EventBus = null
# 键位绑定器实例 .
var bindings = null
# 已注册输入单元 .
var units: Array[Dictionary] = []
# 注册序号 .
var seq := 0


# 装配事件总线，键位与两条输入通道 .
func Setup(eventsRef: EventBus, saves: SaveStore = null) -> void:
	# 设置面板会暂停游戏树 , 输入路由必须常驻 .
	process_mode = Node.PROCESS_MODE_ALWAYS
	events = eventsRef
	bindings = INPUT_BINDINGS.new()
	bindings.Setup(saves)
	set_process_input(true)
	set_process_unhandled_input(true)


# 注册一个输入单元 , priority 小于 0 时问单元自己 .
func Register(unit: Node, priority: int = -1) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	if not unit.has_method("HandleInput"):
		return
	# 查重已注册单元 .
	for _entry in units:
		if _entry["unit"] == unit:
			return
	# 最终顺位 .
	var _rank := priority
	if _rank < 0 and unit.has_method("InputPriority"):
		_rank = int(unit.call("InputPriority"))
	seq += 1
	units.append({"unit": unit, "priority": _rank, "seq": seq})
	units.sort_custom(Before)
	if unit.has_method("BindEvents"):
		unit.call("BindEvents", events)


# 注销一个输入单元 .
func Unregister(unit: Node) -> void:
	# 倒序遍历查找 .
	for _i in range(units.size() - 1, -1, -1):
		if units[_i]["unit"] == unit:
			units.remove_at(_i)


# 判断单元是否已注册 .
func IsRegistered(unit: Node) -> bool:
	# 查找已注册单元 .
	for _entry in units:
		if _entry["unit"] == unit:
			return true
	return false


# 取某动作某槽的显示键名 .
func KeyText(action: StringName, slot: int) -> String:
	if bindings == null:
		# 默认键位列表 .
		var _keys: Array = INPUT_MODEL.DEFAULT_KEYS.get(action, [])
		if slot >= 0 and slot < _keys.size():
			return INPUT_MODEL.KeyLabel(int(_keys[slot]))
		return "未绑定"
	return bindings.KeyText(action, slot)


# 改一个键位槽 .
func SetKey(action: StringName, slot: int, keycode: int) -> Array:
	if bindings == null:
		return []
	return bindings.SetKey(action, slot, keycode)


# 恢复默认键位 .
func ResetBindings() -> void:
	if bindings != null:
		bindings.ResetDefaults()


# 拉档后从服务器档重放键位 .
func ReloadBindings() -> void:
	if bindings != null:
		bindings.Reload()


# 取某动作当前绑定的键 .
func BindingKeys(action: StringName) -> Array:
	if bindings == null:
		return []
	return bindings.KeysOf(action)


# 排序规则：顺位高的先收 , 同顺位后注册的先收 .
func Before(a: Dictionary, b: Dictionary) -> bool:
	if int(a["priority"]) != int(b["priority"]):
		return int(a["priority"]) > int(b["priority"])
	return int(a["seq"]) > int(b["seq"])


# GUI 之前的输入通道 .
func _input(event: InputEvent) -> void:
	DispatchEvent(event, INPUT_MODEL.STAGE_PRE_GUI)


# GUI 之后的输入通道 .
func _unhandled_input(event: InputEvent) -> void:
	DispatchEvent(event, INPUT_MODEL.STAGE_UNHANDLED)


# 按通道与顺位把事件交给输入单元 .
func DispatchEvent(event: InputEvent, stage: int) -> void:
	if units.is_empty():
		return
	# 已失效的单元条目 .
	var _stale: Array[Dictionary] = []
	# 遍历已注册单元 .
	for _entry in units:
		# 输入单元节点 .
		var _unit: Variant = _entry["unit"]
		if _unit == null or not is_instance_valid(_unit):
			_stale.append(_entry)
			continue
		if _unit.has_method("InputStage") and int(_unit.call("InputStage")) != stage:
			continue
		if _unit.has_method("InputActive") and not bool(_unit.call("InputActive")):
			continue
		# 暂停时只让常驻单元收键 .
		if _unit is Node and not (_unit as Node).can_process():
			continue
		if bool(_unit.call("HandleInput", event)):
			# 当前视口 .
			var _viewport := get_viewport()
			if _viewport != null:
				_viewport.set_input_as_handled()
			return
	# 清掉失效单元 .
	for _entry in _stale:
		units.erase(_entry)
