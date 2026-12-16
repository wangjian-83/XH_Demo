extends RefCounted

## 把数据表里的 locomotion 字段解析成控制器直接读的模型.
##
## 数据形状(每项可缺省; 全缺省为地面步行 300 像素/秒, 与接入前一致) --
## {
##   "modes" 为 ["ground", "air"],
##   "active" 为 "ground",
##   "default" 为 "walk",
##   "tiers" 为 {"walk" 速度 300, "run" 速度 460},
##   "air" 为 {"default" 为 "fly", "tiers" 为 {"fly" 速度 420}}
## }
## 地面档写顶层; 其它介质写在与介质同名的对象里.

const DEFINE := preload("res://Assets/Scripts/Locomotion/LocomotionModelDefine.gd")

## 输出固定是这一个形状, 控制器只认它 --
## {"modes" 为 Array[String], "active" 为 String,
##  "byMode" 为 { modeId 对应 {"default" 为 String, "tiers" 为 {name 对应 {"speed" 为 float, "pose" 为 String}}} }}
static func Parse(raw: Variant) -> Dictionary:
	# 先把原始数据统一转成字典.
	var _data := AsDict(raw)
	# 地面档固定从数据顶层读取并解析.
	var _byMode := {DEFINE.MODE_GROUND: ParseMode(_data, DEFINE.MODE_GROUND, true)}
	# 记录实际可用的介质列表, 地面永远在第一位.
	var _modes := [DEFINE.MODE_GROUND]
	# 数据里显式声明的介质列表可能不存在.
	var _declared := _data.get("modes", null)
	# 收集需要解析的额外介质.
	var _wanted: Array = []
	if _declared is Array:
		# 有显式列表时逐个名字校验.
		for _item in _declared:
			# 去掉首尾空白后的介质名.
			var _id := str(_item).strip_edges()
			if DEFINE.MODE_NAMES.has(_id) and not _wanted.has(_id):
				_wanted.append(_id)
	else:
		# 没写列表时按内置顺序查找数据里出现的介质.
		for _rawId in DEFINE.MODES:
			# 当前候选介质名.
			var _id := str(_rawId)
			if _id != DEFINE.MODE_GROUND and _data.has(_id):
				_wanted.append(_id)
	# 逐个解析额外的介质并登记到结果里.
	for _rawId in _wanted:
		# 当前要解析的介质名.
		var _modeId := str(_rawId)
		if _modeId == DEFINE.MODE_GROUND:
			continue
		_byMode[_modeId] = ParseMode(_data, _modeId, false)
		_modes.append(_modeId)
	# 读当前介质, 缺省为地面.
	var _active := str(_data.get("active", DEFINE.MODE_GROUND)).strip_edges()
	if not _byMode.has(_active):
		_active = DEFINE.MODE_GROUND
	return {"modes": _modes, "active": _active, "byMode": _byMode}


## 从单位数据里取 locomotion 字段并解析成模型.
static func FromUnit(unit: Dictionary) -> Dictionary:
	return Parse(unit.get("locomotion", {}))


## 返回模型声明的介质列表副本, 防止调用方改到原模型.
static func Modes(model: Dictionary) -> Array:
	return (model.get("modes", []) as Array).duplicate()


## 判断模型是否声明了某个介质.
static func HasMode(model: Dictionary, modeId: String) -> bool:
	return (model.get("modes", []) as Array).has(modeId)


## 返回模型当前生效的介质名.
static func ActiveMode(model: Dictionary) -> String:
	return str(model.get("active", DEFINE.MODE_GROUND))


## 取某个介质在模型里的默认档与档位表.
static func ModeBlock(model: Dictionary, modeId: String) -> Dictionary:
	# 模型里的介质到参数块映射.
	var _byMode: Dictionary = model.get("byMode", {})
	return _byMode.get(modeId, {})


## 取某介质的默认档名, 数据没写时用内置缺省.
static func DefaultTier(model: Dictionary, modeId: String) -> String:
	# 内置的介质缺省档名.
	var _fallback := str(DEFINE.DEFAULT_TIER.get(modeId, DEFINE.TIER_WALK))
	return str(ModeBlock(model, modeId).get("default", _fallback))


## tierName 留空表示该介质的默认档; 写了但数据里没有, 用这一档自己的缺省;
## 写了不属于这个介质的档, 回落到介质默认档.
static func Tier(model: Dictionary, modeId: String, tierName := "") -> Dictionary:
	# 取该介质的参数块.
	var _block := ModeBlock(model, modeId)
	# 该介质已解析的档位表.
	var _tiers: Dictionary = _block.get("tiers", {})
	# 按回落规则算出真正生效的档名.
	var _name := ResolvedTierName(model, modeId, tierName)
	if _tiers.has(_name):
		# 命中数据里的档位参数.
		var _entry: Dictionary = _tiers[_name]
		return _entry.duplicate()
	return MergedTier(_name, {})


## 按上面的回落规则算出实际生效的档名, 调用方要"改这一档的速度"时先问它.
static func ResolvedTierName(model: Dictionary, modeId: String, tierName := "") -> String:
	# 取该介质的参数块.
	var _block := ModeBlock(model, modeId)
	# 数据或内置表给出的介质默认档名.
	var _defaultName := str(_block.get("default", DEFINE.DEFAULT_TIER.get(modeId, DEFINE.TIER_WALK)))
	# 清掉调用方传入档名的首尾空白.
	var _name := tierName.strip_edges()
	if _name.is_empty():
		_name = _defaultName
	# 该介质允许使用的档位列表.
	var _allowed: Array = DEFINE.TIERS_BY_MODE.get(modeId, [])
	if not _allowed.has(_name):
		_name = _defaultName
	return _name


## 切换模型当前介质, 只有已声明的介质才允许切换.
static func SetActive(model: Dictionary, modeId: String) -> bool:
	if not HasMode(model, modeId):
		return false
	model["active"] = modeId
	return true


## 解析单个介质块, fromTop 决定从顶层读还是从同名对象读.
static func ParseMode(data: Dictionary, modeId: String, fromTop: bool) -> Dictionary:
	# 地面档从顶层数据块读取.
	var _block := data
	if not fromTop:
		_block = AsDict(data.get(modeId, {}))
	# 汇总这个介质下所有档位的参数.
	var _tiers := {}
	# 数据里写的档位表.
	var _rawTiers := AsDict(_block.get("tiers", {}))
	# 逐个档名合并缺省参数.
	for _rawName in _rawTiers.keys():
		# 清理后的档名.
		var _name := str(_rawName).strip_edges()
		if _name.is_empty():
			continue
		_tiers[_name] = MergedTier(_name, AsDict(_rawTiers[_rawName]))
	# 内置的介质缺省档名.
	var _fallback := str(DEFINE.DEFAULT_TIER.get(modeId, DEFINE.TIER_WALK))
	# 数据指定的默认档, 缺省回落到内置值.
	var _defaultTier := str(_block.get("default", _fallback)).strip_edges()
	if _defaultTier.is_empty():
		_defaultTier = _fallback
	if not _tiers.has(_defaultTier):
		_tiers[_defaultTier] = MergedTier(_defaultTier, {})
	return {"default": _defaultTier, "tiers": _tiers}


## 把数据里某一档的参数合并到内置缺省参数上.
static func MergedTier(name: String, raw: Dictionary) -> Dictionary:
	# 先取这一档的内置缺省参数.
	var _base: Dictionary = DEFINE.DEFAULT_TIERS.get(name, {})
	_base = _base.duplicate()
	if _base.is_empty():
		_base = {"speed": 300.0, "pose": "walk"}
	# 数据没写速度时沿用缺省速度.
	var _speed := float(raw.get("speed", _base.get("speed", 300.0)))
	if _speed > 0.0:
		_base["speed"] = _speed
	# 数据没写姿态时沿用缺省姿态.
	var _pose := str(raw.get("pose", _base.get("pose", "walk"))).strip_edges()
	if not _pose.is_empty():
		_base["pose"] = _pose
	return _base


## 把字典或 JSON 字符串统一转成字典, 其它输入返回空字典.
static func AsDict(raw: Variant) -> Dictionary:
	if raw is Dictionary:
		return raw
	if raw is String:
		# 去掉 JSON 文本首尾空白.
		var _text := str(raw).strip_edges()
		if _text.is_empty():
			return {}
		# 尝试把文本解析成 JSON 值.
		var _parsed: Variant = JSON.parse_string(_text)
		if _parsed is Dictionary:
			return _parsed
	return {}
