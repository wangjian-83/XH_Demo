# 键位绑定 , 负责默认键，存档键与 InputMap 的唯一写入 .
extends RefCounted

# 输入词表 .
const INPUT_MODEL := preload("res://Assets/Scripts/Input/InputModel.gd")
# 键位存档路径 .
const SAVE_PATH := "settings/keybinds"

# 存档仓库 .
var saves: SaveStore = null
# 当前键位表 .
var bindings: Dictionary = {}


# 装配存档并重放键位 .
func Setup(savesRef: SaveStore = null) -> void:
	saves = savesRef
	EnsureActions()
	Reload()


# 从存档重读并应用键位 .
func Reload() -> void:
	bindings = Load()
	Apply()


# 取默认键表的可变副本 .
func Defaults() -> Dictionary:
	# 默认键表副本 .
	var _out: Dictionary = {}
	# 遍历全部动作 .
	for _action in INPUT_MODEL.ACTION_ORDER:
		_out[_action] = (INPUT_MODEL.DEFAULT_KEYS[_action] as Array).duplicate()
	return _out


# 取当前键位表副本 .
func Bindings() -> Dictionary:
	return bindings.duplicate(true)


# 取某个动作的键位列表 .
func KeysOf(action: StringName) -> Array:
	return (bindings.get(action, []) as Array).duplicate()


# 取某个动作某个槽的显示键名 .
func KeyText(action: StringName, slot: int) -> String:
	# 该动作的键位槽列表 .
	var _keys: Array = bindings.get(action, [])
	if slot < 0 or slot >= _keys.size():
		return "未绑定"
	# 槽位键码 .
	var _code := int(_keys[slot])
	if _code <= 0:
		return "未绑定"
	return INPUT_MODEL.KeyLabel(_code)


# 改一个槽位 , 返回被清掉的冲突动作 .
func SetKey(action: StringName, slot: int, keycode: int) -> Array:
	# 被清掉的冲突动作 .
	var _removed: Array = []
	if keycode <= 0 or not bindings.has(action):
		return _removed
	# 当前动作的键位槽 .
	var _keys: Array = bindings[action]
	if slot < 0 or slot >= _keys.size():
		return _removed
	if int(_keys[slot]) == keycode:
		return _removed
	# 检查其他动作的冲突键 .
	for _other in INPUT_MODEL.ACTION_ORDER:
		if _other == action or not bindings.has(_other):
			continue
		if INPUT_MODEL.AllowsSharedKey(action, _other, keycode):
			continue
		# 其他动作的键位槽 .
		var _otherKeys: Array = bindings[_other]
		# 是否清掉了该动作的键 .
		var _hit := false
		# 遍历其他动作的键位槽 .
		for _i in range(_otherKeys.size()):
			if int(_otherKeys[_i]) == keycode:
				_otherKeys[_i] = 0
				_hit = true
		if _hit:
			_removed.append(_other)
	# 同一动作的另一个槽也占着这个键时清掉重复 .
	for _i in range(_keys.size()):
		if _i != slot and int(_keys[_i]) == keycode:
			_keys[_i] = 0
	_keys[slot] = keycode
	bindings[action] = _keys
	Save()
	Apply()
	return _removed


# 恢复默认键位 .
func ResetDefaults() -> void:
	bindings = Defaults()
	Save()
	Apply()


# 把当前键位表重放进 InputMap .
func Apply() -> void:
	# 遍历全部动作 .
	for _action in INPUT_MODEL.ACTION_ORDER:
		# 对应 InputMap 动作名 .
		var _actionName := INPUT_MODEL.InputActionName(_action)
		if _actionName == &"":
			continue
		if not InputMap.has_action(_actionName):
			InputMap.add_action(_actionName)
		InputMap.action_erase_events(_actionName)
		# 当前动作的键位槽列表 .
		var _keys: Array = bindings.get(_action, [])
		# 逐个槽位键码 .
		for _rawCode in _keys:
			# 键码整数 .
			var _code := int(_rawCode)
			if _code <= 0:
				continue
			# 新建按键事件 .
			var _event := InputEventKey.new()
			_event.physical_keycode = _code as Key
			InputMap.action_add_event(_actionName, _event)


# 确保 InputMap 里已有全部动作 .
func EnsureActions() -> void:
	# 遍历全部动作 .
	for _action in INPUT_MODEL.ACTION_ORDER:
		# 对应 InputMap 动作名 .
		var _actionName := INPUT_MODEL.InputActionName(_action)
		if _actionName != &"" and not InputMap.has_action(_actionName):
			InputMap.add_action(_actionName)


# 从存档读键位 , 缺失时用默认表 .
func Load() -> Dictionary:
	# 默认键表副本 .
	var _out := Defaults()
	if saves == null:
		return _out
	# 存档里的键位原始值 .
	var _raw: Variant = saves.GetValue(SAVE_PATH, null)
	if not (_raw is Dictionary):
		return _out
	# 遍历全部动作 .
	for _action in INPUT_MODEL.ACTION_ORDER:
		# 该动作的存档键位 .
		var _saved: Variant = (_raw as Dictionary).get(String(_action), null)
		if not (_saved is Array):
			continue
		# 该动作默认槽数 .
		var _slots := INPUT_MODEL.DefaultSlotCount(_action)
		# 重建的键位槽 .
		var _keys: Array = []
		# 按默认槽数补齐 .
		for _i in range(_slots):
			# 槽位键码 .
			var _code := 0
			if _i < (_saved as Array).size():
				_code = int((_saved as Array)[_i])
			_keys.append(maxi(_code, 0))
		_out[_action] = _keys
	return _out


# 把当前键位表写进存档 .
func Save() -> void:
	if saves == null:
		return
	# 写进存档的键位表 .
	var _out: Dictionary = {}
	# 遍历已绑定动作 .
	for _action in bindings.keys():
		_out[String(_action)] = (bindings[_action] as Array).duplicate()
	saves.SetValue(SAVE_PATH, _out)
