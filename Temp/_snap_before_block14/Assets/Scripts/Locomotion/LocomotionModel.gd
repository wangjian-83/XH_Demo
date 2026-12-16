extends RefCounted

## 把数据表里的 locomotion 字段解析成控制器直接读的模型。
##
## 数据形状（每项可缺省；全缺省 = 地面步行 300 像素/秒，与接入前一致）：
## {
##   "modes": ["ground", "air"],
##   "active": "ground",
##   "default": "walk",
##   "tiers": {"walk": {"speed": 300}, "run": {"speed": 460}},
##   "air": {"default": "fly", "tiers": {"fly": {"speed": 420}}}
## }
## 地面档写顶层；其它介质写在与介质同名的对象里。

const DEFINE := preload("res://Assets/Scripts/Locomotion/LocomotionModelDefine.gd")

## 输出固定是这一个形状，控制器只认它：
## {"modes": Array[String], "active": String,
##  "byMode": { modeId: {"default": String, "tiers": {name: {"speed": float, "pose": String}}} }}
static func Parse(raw: Variant) -> Dictionary:
	var _data := AsDict(raw)
	var _byMode := {DEFINE.MODE_GROUND: ParseMode(_data, DEFINE.MODE_GROUND, true)}
	var _modes := [DEFINE.MODE_GROUND]
	var _declared := _data.get("modes", null)
	var _wanted: Array = []
	if _declared is Array:
		for _item in _declared:
			var _id := str(_item).strip_edges()
			if DEFINE.MODE_NAMES.has(_id) and not _wanted.has(_id):
				_wanted.append(_id)
	else:
		for _rawId in DEFINE.MODES:
			var _id := str(_rawId)
			if _id != DEFINE.MODE_GROUND and _data.has(_id):
				_wanted.append(_id)
	for _rawId in _wanted:
		var _modeId := str(_rawId)
		if _modeId == DEFINE.MODE_GROUND:
			continue
		_byMode[_modeId] = ParseMode(_data, _modeId, false)
		_modes.append(_modeId)
	var _active := str(_data.get("active", DEFINE.MODE_GROUND)).strip_edges()
	if not _byMode.has(_active):
		_active = DEFINE.MODE_GROUND
	return {"modes": _modes, "active": _active, "byMode": _byMode}


static func FromUnit(unit: Dictionary) -> Dictionary:
	return Parse(unit.get("locomotion", {}))


static func Modes(model: Dictionary) -> Array:
	return (model.get("modes", []) as Array).duplicate()


static func HasMode(model: Dictionary, modeId: String) -> bool:
	return (model.get("modes", []) as Array).has(modeId)


static func ActiveMode(model: Dictionary) -> String:
	return str(model.get("active", DEFINE.MODE_GROUND))


static func ModeBlock(model: Dictionary, modeId: String) -> Dictionary:
	var _byMode: Dictionary = model.get("byMode", {})
	return _byMode.get(modeId, {})


static func DefaultTier(model: Dictionary, modeId: String) -> String:
	var _fallback := str(DEFINE.DEFAULT_TIER.get(modeId, DEFINE.TIER_WALK))
	return str(ModeBlock(model, modeId).get("default", _fallback))


## tierName 留空 = 该介质的默认档；写了但数据里没有，用这一档自己的缺省；
## 写了不属于这个介质的档，回落到介质默认档。
static func Tier(model: Dictionary, modeId: String, tierName := "") -> Dictionary:
	var _block := ModeBlock(model, modeId)
	var _tiers: Dictionary = _block.get("tiers", {})
	var _name := ResolvedTierName(model, modeId, tierName)
	if _tiers.has(_name):
		var _entry: Dictionary = _tiers[_name]
		return _entry.duplicate()
	return MergedTier(_name, {})


## 按上面的回落规则算出实际生效的档名，调用方要“改这一档的速度”时先问它。
static func ResolvedTierName(model: Dictionary, modeId: String, tierName := "") -> String:
	var _block := ModeBlock(model, modeId)
	var _defaultName := str(_block.get("default", DEFINE.DEFAULT_TIER.get(modeId, DEFINE.TIER_WALK)))
	var _name := tierName.strip_edges()
	if _name.is_empty():
		_name = _defaultName
	var _allowed: Array = DEFINE.TIERS_BY_MODE.get(modeId, [])
	if not _allowed.has(_name):
		_name = _defaultName
	return _name


static func SetActive(model: Dictionary, modeId: String) -> bool:
	if not HasMode(model, modeId):
		return false
	model["active"] = modeId
	return true


static func ParseMode(data: Dictionary, modeId: String, fromTop: bool) -> Dictionary:
	var _block := data
	if not fromTop:
		_block = AsDict(data.get(modeId, {}))
	var _tiers := {}
	var _rawTiers := AsDict(_block.get("tiers", {}))
	for _rawName in _rawTiers.keys():
		var _name := str(_rawName).strip_edges()
		if _name.is_empty():
			continue
		_tiers[_name] = MergedTier(_name, AsDict(_rawTiers[_rawName]))
	var _fallback := str(DEFINE.DEFAULT_TIER.get(modeId, DEFINE.TIER_WALK))
	var _defaultTier := str(_block.get("default", _fallback)).strip_edges()
	if _defaultTier.is_empty():
		_defaultTier = _fallback
	if not _tiers.has(_defaultTier):
		_tiers[_defaultTier] = MergedTier(_defaultTier, {})
	return {"default": _defaultTier, "tiers": _tiers}


static func MergedTier(name: String, raw: Dictionary) -> Dictionary:
	var _base: Dictionary = DEFINE.DEFAULT_TIERS.get(name, {})
	_base = _base.duplicate()
	if _base.is_empty():
		_base = {"speed": 300.0, "pose": "walk"}
	var _speed := float(raw.get("speed", _base.get("speed", 300.0)))
	if _speed > 0.0:
		_base["speed"] = _speed
	var _pose := str(raw.get("pose", _base.get("pose", "walk"))).strip_edges()
	if not _pose.is_empty():
		_base["pose"] = _pose
	return _base


static func AsDict(raw: Variant) -> Dictionary:
	if raw is Dictionary:
		return raw
	if raw is String:
		var _text := str(raw).strip_edges()
		if _text.is_empty():
			return {}
		var _parsed: Variant = JSON.parse_string(_text)
		if _parsed is Dictionary:
			return _parsed
	return {}
