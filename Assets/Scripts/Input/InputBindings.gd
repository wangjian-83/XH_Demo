# 键位绑定 , 负责默认键、存档键与 InputMap 的唯一写入 .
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
	var _out: Dictionary = {}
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
	var _keys: Array = bindings.get(action, [])
	if slot < 0 or slot >= _keys.size():
		return "未绑定"
	var _code := int(_keys[slot])
	if _code <= 0:
		return "未绑定"
	return INPUT_MODEL.KeyLabel(_code)


# 改一个槽位 , 返回被清掉的冲突动作 .
func SetKey(action: StringName, slot: int, keycode: int) -> Array:
	var _removed: Array = []
	if keycode <= 0 or not bindings.has(action):
		return _removed
	var _keys: Array = bindings[action]
	if slot < 0 or slot >= _keys.size():
		return _removed
	if int(_keys[slot]) == keycode:
		return _removed
	for _other in INPUT_MODEL.ACTION_ORDER:
		if _other == action or not bindings.has(_other):
			continue
		if INPUT_MODEL.AllowsSharedKey(action, _other, keycode):
			continue
		var _otherKeys: Array = bindings[_other]
		var _hit := false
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
	for _action in INPUT_MODEL.ACTION_ORDER:
		var _actionName := INPUT_MODEL.InputActionName(_action)
		if _actionName == &"":
			continue
		if not InputMap.has_action(_actionName):
			InputMap.add_action(_actionName)
		InputMap.action_erase_events(_actionName)
		var _keys: Array = bindings.get(_action, [])
		for _rawCode in _keys:
			var _code := int(_rawCode)
			if _code <= 0:
				continue
			var _event := InputEventKey.new()
			_event.physical_keycode = _code
			InputMap.action_add_event(_actionName, _event)


# 确保 InputMap 里已有全部动作 .
func EnsureActions() -> void:
	for _action in INPUT_MODEL.ACTION_ORDER:
		var _actionName := INPUT_MODEL.InputActionName(_action)
		if _actionName != &"" and not InputMap.has_action(_actionName):
			InputMap.add_action(_actionName)


# 从存档读键位 , 缺失时用默认表 .
func Load() -> Dictionary:
	var _out := Defaults()
	if saves == null:
		return _out
	var _raw: Variant = saves.GetValue(SAVE_PATH, null)
	if not (_raw is Dictionary):
		return _out
	for _action in INPUT_MODEL.ACTION_ORDER:
		var _saved: Variant = (_raw as Dictionary).get(String(_action), null)
		if not (_saved is Array):
			continue
		var _slots := INPUT_MODEL.DefaultSlotCount(_action)
		var _keys: Array = []
		for _i in range(_slots):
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
	var _out: Dictionary = {}
	for _action in bindings.keys():
		_out[String(_action)] = (bindings[_action] as Array).duplicate()
	saves.SetValue(SAVE_PATH, _out)
