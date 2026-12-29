# 战斗权威接口。界面只认开始，取状态和战斗结束信号。
class_name BattleAuthority
extends RefCounted

#region 变量
# 公共常量 .
const PROTOCOL := preload("res://Assets/Scripts/Core/authority/AuthorityModel.gd")

# 战斗结束时发出 .
signal Finished(result: Dictionary)

# 战斗状态 .
var state: Dictionary = {}
#endregion


#region 函数
# 开始一场战斗 , 基类不做实现 .
func Start(_request: Dictionary) -> Dictionary:
	return {"ok": false, "error": "notImplemented"}


# 取当前战斗状态 .
func GetState() -> Dictionary:
	return state


# 当前是什么模式（本地还是远端）。
func AuthorityMode() -> String:
	return PROTOCOL.AUTH_LOCAL


# 记录一个战斗动作 , 基类不保存 .
func RecordAction(_action: Dictionary) -> void:
	pass


# 生成结算包 , 基类不做实现 .
func Settle(_payload: Dictionary) -> Dictionary:
	return {"ok": false, "error": "notImplemented"}


# 按排序键递归序列化 , 保证相同内容得到相同字节 .
static func CanonicalJson(value: Variant) -> String:
	var _type: int = typeof(value)
	if _type == TYPE_NIL:
		return "null"
	if _type == TYPE_BOOL:
		if bool(value):
			return "true"
		return "false"
	if _type == TYPE_INT:
		return str(int(value))
	if _type == TYPE_FLOAT:
		return JSON.stringify(float(value))
	if _type == TYPE_STRING or _type == TYPE_STRING_NAME:
		return JSON.stringify(str(value))
	if _type == TYPE_DICTIONARY:
		var _dict: Dictionary = value
		var _keys: Array = _dict.keys()
		_keys.sort_custom(func(_left, _right): return str(_left) < str(_right))
		var _entries: PackedStringArray = PackedStringArray()
		for _key in _keys:
			var _encodedKey: String = JSON.stringify(str(_key))
			var _encodedValue: String = CanonicalJson(_dict[_key])
			_entries.append(_encodedKey + ":" + _encodedValue)
		return "{" + ",".join(_entries) + "}"
	if _type == TYPE_ARRAY:
		var _array: Array = value
		var _items: PackedStringArray = PackedStringArray()
		for _item in _array:
			_items.append(CanonicalJson(_item))
		return "[" + ",".join(_items) + "]"
	return JSON.stringify(str(value))


# 计算结算摘要 , 只覆盖 seed / roster / actions / result .
static func ComputeSettlementDigest(packet: Dictionary) -> String:
	var _payload: Dictionary = {
		"seed": int(packet.get("seed", 0)),
		"roster": packet.get("roster", {}),
		"actions": packet.get("actions", []),
		"result": packet.get("result", {}),
	}
	return CanonicalJson(_payload).sha256_text()


# 组装冻结的 5 键结算包并写入摘要 .
static func BuildSettlementPacket(seed: int, roster: Dictionary, actions: Array, resultData: Dictionary) -> Dictionary:
	var _packet: Dictionary = {
		"seed": seed,
		"roster": roster.duplicate(true),
		"actions": actions.duplicate(true),
		"result": resultData.duplicate(true),
		"digest": "",
	}
	_packet["digest"] = ComputeSettlementDigest(_packet)
	return _packet


# 递归检查数据结构中是否包含浮点数（跨语言摘要禁裸浮点） .
static func HasFloatValue(value: Variant) -> bool:
	var _type: int = typeof(value)
	if _type == TYPE_FLOAT:
		return true
	if _type == TYPE_DICTIONARY:
		for _key in (value as Dictionary).keys():
			if HasFloatValue((value as Dictionary)[_key]):
				return true
		return false
	if _type == TYPE_ARRAY:
		for _item in (value as Array):
			if HasFloatValue(_item):
				return true
		return false
	return false


# 校验结算包的键 / 类型与摘要 .
static func ValidateSettlementPacket(packet: Dictionary) -> Dictionary:
	var _requiredKeys: Array = ["seed", "roster", "actions", "result", "digest"]
	for _key in _requiredKeys:
		if not packet.has(_key):
			return {"ok": false, "error": "missingKeys"}
	if typeof(packet["seed"]) != TYPE_INT:
		return {"ok": false, "error": "invalidSeed"}
	if typeof(packet["roster"]) != TYPE_DICTIONARY:
		return {"ok": false, "error": "invalidRoster"}
	if typeof(packet["actions"]) != TYPE_ARRAY:
		return {"ok": false, "error": "invalidActions"}
	if typeof(packet["result"]) != TYPE_DICTIONARY:
		return {"ok": false, "error": "invalidResult"}
	if typeof(packet["digest"]) != TYPE_STRING:
		return {"ok": false, "error": "invalidDigest"}
	if HasFloatValue(packet["roster"]) or HasFloatValue(packet["actions"]) or HasFloatValue(packet["result"]):
		return {"ok": false, "error": "floatNotAllowed"}
	var _expectedDigest: String = str(packet["digest"])
	if ComputeSettlementDigest(packet) != _expectedDigest:
		return {"ok": false, "error": "digestMismatch"}
	return {"ok": true}
#endregion
