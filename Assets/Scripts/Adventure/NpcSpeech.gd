extends RefCounted

# NPC 对白层, 按台词编号取词并触发气泡显示, 台词数据由数据表驱动
# 取词顺序: 说话人自己的分块 (按当前状态名 / 情绪名 / 目标筛) -> 公共 lines 兜底
# 台词里的 {knowledge:类别id} 由知识库展开: 按说话人自己的类别→条目索引取内容, 没配说兜底句

# 知识库入口: 拔掉时空实现, 占位符原样保留
const KNOWLEDGE_MGR := preload("res://Assets/Scripts/AI/libraries/knowledge/KnowledgeMgr.gd")
# 性格库与关系库入口：对白候选按性格/心情打分、按关系值硬筛
const PERSONALITY_MGR := preload("res://Assets/Scripts/AI/libraries/personality/PersonalityMgr.gd")
const RELATION_MGR := preload("res://Assets/Scripts/AI/libraries/relation/RelationMgr.gd")
# 公共线性打分与取最高分纯计算
const AILOGIC := preload("res://Assets/Scripts/AI/AILogic.gd")
# 地点方位占位符前缀, 形如 {place:inn}
const PLACE_PREFIX := "{place:"
# 占位符结尾
const PLACE_SUFFIX := "}"

# 气泡默认显示时长, 单位秒
const BUBBLE_SECONDS := 3.2

# NPC 单位表, 按编号取单位数据
var units: Dictionary = {}
# 对白数据字典, 含按 NPC 分块与 lines 公共台词表
var data: Dictionary = {}
# 显示气泡的回调, 由视图注入
var say: Callable = Callable()
# 文本变体随机挑选用的随机数生成器
var rng := RandomNumberGenerator.new()
# 当前情绪回调, 输入 npcId 返回情绪名 (angry / calm / fear / happy / moved)
var emotionOf: Callable = Callable()
# 当前状态名回调, 输入 npcId 返回行为状态名 (provoke / soothe / hiding / peek …)
var stateOf: Callable = Callable()
# 地点方向回调: 输入 NPC 编号与地点种类, 返回「在东南边，大概 20 步远」这类描述
var placeDirOf: Callable = Callable()
# 情绪分值回调: 输入 NPC 编号, 返回 {情绪名: 当前值}, 供对白候选权重打分
var emotionValuesOf: Callable = Callable()


# 装配对白层, 保存单位表与数据并初始化随机种子
func Setup(units: Dictionary, data: Dictionary, say: Callable,
		emotionOf: Callable = Callable(), stateOf: Callable = Callable(),
		placeDirOf: Callable = Callable(), emotionValuesOf: Callable = Callable()) -> void:
	self.units = units
	self.data = data if data is Dictionary else {}
	self.say = say
	self.emotionOf = emotionOf
	self.stateOf = stateOf
	self.placeDirOf = placeDirOf
	self.emotionValuesOf = emotionValuesOf
	rng.randomize()


# 清空对白层里的单位表与数据
func Clear() -> void:
	units = {}
	placeDirOf = Callable()
	data = {}
	emotionOf = Callable()
	stateOf = Callable()
	emotionValuesOf = Callable()


# 按台词编号取词并显示一行。
# 取词优先级：公共 lines 里有这个编号就直接用（图里 say 指定的行 ID 必须照说），
# 没有该编号时才查说话人自己的分块（按状态 / 情绪 / 目标挑），最后落到 vendor.default。
func SayLine(speakerId: String, lineId: String, targetId: String) -> Dictionary:
	# 取出全部公共台词行
	var _lines: Dictionary = data.get("lines", {}) if data.has("lines") else {}
	# 该台词编号在公共表里的协议行 (expectsResponse / seconds / tone)
	var _protocol: Dictionary = {}
	if _lines.has(lineId) and _lines[lineId] is Dictionary:
		_protocol = _lines[lineId]
	# 命中的台词数据行
	var _row: Dictionary = {}
	# 实际命中的台词编号
	var _resolvedId := lineId
	# 公共表里有这个编号：按它说，不再被说话人分块的随机词覆盖
	if not _protocol.is_empty():
		_row = _protocol
	# 公共表里没有该编号：查说话人自己的分块
	if _row.is_empty():
		var _block: Dictionary = BlockOf(speakerId)
		if not _block.is_empty():
			_row = PickFromBlock(_block, speakerId, targetId)
	# 分块也没词就落到兜底行
	if _row.is_empty():
		if _lines.has("vendor.default") and _lines["vendor.default"] is Dictionary:
			_row = _lines["vendor.default"]
			_resolvedId = "vendor.default"
		else:
			return {}
	# 台词协议元数据优先取公共表该行, 保住对话链的事件 ID 与期待回应标记
	var _metaRow: Dictionary = _protocol if not _protocol.is_empty() else _row
	# 这句台词是否期待对方回应
	var _expects := bool(_metaRow.get("expectsResponse", false))
	# 从文本变体里挑一句台词（带权重/关系条件时按说话人与目标算分挑）
	var _text := PickText(_row.get("text", ""), speakerId, targetId)
	if _text.is_empty():
		return {"expectsResponse": _expects, "lineId": _resolvedId}
	# 知识占位符按说话人掌握情况展开（知识内容里可能带方位占位符）
	if KNOWLEDGE_MGR.Instance.HasToken(_text):
		_text = KNOWLEDGE_MGR.Instance.Expand(BlockKeyOf(speakerId), _text)
	# 地点方位占位符按当前地图实时布局展开（随机地图, 不能写死）
	if _text.contains(PLACE_PREFIX):
		_text = ExpandPlaceDirs(speakerId, _text)
	# 说话人的中文名
	var _speakerName := NameOf(speakerId)
	# 对话对象的中文名
	var _targetName := NameOf(targetId)
	# 气泡显示时长, 没配就用默认值
	var _seconds := float(_metaRow.get("seconds", BUBBLE_SECONDS))
	# 台词语气标记
	var _tone := str(_metaRow.get("tone", _row.get("tone", "")))
	if say.is_valid():
		say.call(speakerId, _text, _seconds, _tone, _speakerName, _targetName, targetId)
	return {"expectsResponse": _expects, "lineId": _resolvedId, "seconds": _seconds}


# 直接说一段现成文本（念知识动作用）：展开地点方位后走同一条气泡/聊天显示链路。
func SayText(speakerId: String, text: String, targetId: String,
		seconds: float = BUBBLE_SECONDS, tone: String = "") -> Dictionary:
	if text.strip_edges().is_empty():
		return {}
	var _text := ExpandPlaceDirs(speakerId, text)
	var _seconds := seconds if seconds > 0.0 else BUBBLE_SECONDS
	var _speakerName := NameOf(speakerId)
	var _targetName := NameOf(targetId)
	if say.is_valid():
		say.call(speakerId, _text, _seconds, tone, _speakerName, _targetName, targetId)
	return {"seconds": _seconds}


# 展开地点方位占位符：{place:inn} 换成「在东南边，大概 20 步远」。
# 视图没注入方向回调或查不到该地点时, 换成「不知道在哪」。
func ExpandPlaceDirs(speakerId: String, text: String) -> String:
	var _out := text
	var _guard := 0
	while _guard < 32:
		_guard += 1
		var _start := _out.find(PLACE_PREFIX)
		if _start < 0:
			break
		var _end := _out.find(PLACE_SUFFIX, _start + PLACE_PREFIX.length())
		if _end < 0:
			break
		# 地点种类 id
		var _kind := _out.substr(_start + PLACE_PREFIX.length(),
			_end - _start - PLACE_PREFIX.length()).strip_edges()
		# 方向描述, 查不到时说不清楚
		var _desc := "不知道在哪"
		if placeDirOf.is_valid():
			var _raw: Variant = placeDirOf.call(speakerId, _kind)
			if _raw is String and not str(_raw).is_empty():
				_desc = str(_raw)
		_out = _out.substr(0, _start) + _desc + _out.substr(_end + PLACE_SUFFIX.length())
	return _out


# 取 NPC 表 int id（知识库按它判断谁掌握什么）, 查不到回退传入编号的整数值。
func BlockKeyOf(npcId: String) -> int:
	if npcId.is_empty():
		return 0
	var _raw: Variant = units.get(npcId, null)
	if _raw is Dictionary:
		var _unit: Dictionary = _raw
		var _row: Dictionary = _unit.get("row", {})
		var _key := _IdOf(_row.get("id", _row.get("variant", "")))
		if _key > 0:
			return _key
		var _variant := _IdOf((_unit.get("obj", {}) as Dictionary).get("variant", ""))
		if _variant > 0:
			return _variant
	return _IdOf(npcId)


# 把数字或数字文本转 int id，非法返回 0 .
func _IdOf(raw: Variant) -> int:
	if raw is int or raw is float:
		return int(raw)
	if raw is String:
		var _text := str(raw).strip_edges()
		if _text.is_valid_int():
			return int(_text)
	return 0


# 取说话人自己的分块, 顶层按人物表编号 id 分块 (如 4 …), 找不到返回空
func BlockOf(speakerId: String) -> Dictionary:
	if speakerId.is_empty():
		return {}
	# 从单位表取 NPC 表 id
	var _raw: Variant = units.get(speakerId, null)
	var _key := ""
	if _raw is Dictionary:
		var _unit: Dictionary = _raw
		var _row: Dictionary = _unit.get("row", {})
		_key = ConstDefine.IdText(_row.get("id", _row.get("variant", "")))
		if _key.is_empty():
			_key = str((_unit.get("obj", {}) as Dictionary).get("variant", ""))
	if _key.is_empty():
		_key = speakerId
	# 顶层按 id 命中的分块
	var _block: Variant = data.get(_key, null)
	return _block if _block is Dictionary else {}


# 目标 id 换算成 targets 子块的键 (NPC 表 id), 查不到用原值
func TargetKeyOf(targetId: String) -> String:
	if targetId.is_empty():
		return ""
	var _raw: Variant = units.get(targetId, null)
	if _raw is Dictionary:
		var _unit: Dictionary = _raw
		var _row: Dictionary = _unit.get("row", {})
		var _key := ConstDefine.IdText(_row.get("id", _row.get("variant", "")))
		if not _key.is_empty():
			return _key
		var _variant := str((_unit.get("obj", {}) as Dictionary).get("variant", ""))
		if not _variant.is_empty():
			return _variant
	return targetId


# 从带 states / emotions 的块里按括号里的键名取句子, 非空返回文本候选, 没配返回 null
func _SectionText(block: Dictionary, section: String, key: String) -> Variant:
	if key.is_empty():
		return null
	var _table: Variant = block.get(section, null)
	if _table is Dictionary and (_table as Dictionary).has(key):
		var _raw: Variant = (_table as Dictionary)[key]
		if _ContainsText(_raw):
			return _raw
	return null


# 在块里按 状态 -> 情绪 的优先级取一段文本, 都没有返回 null
func _TextOfBlock(block: Dictionary, state: String, emotion: String) -> Variant:
	var _raw: Variant = _SectionText(block, "states", state)
	if _raw != null:
		return _raw
	_raw = _SectionText(block, "emotions", emotion)
	if _raw != null:
		return _raw
	# 状态名也当情绪键试一次, 状态枚举与情绪枚举有重叠
	if not state.is_empty() and state != emotion:
		return _SectionText(block, "emotions", state)
	return null


# 文本候选是否非空, 字符串 / 候选字典或非空数组
func _ContainsText(raw: Variant) -> bool:
	if raw is String:
		return not str(raw).strip_edges().is_empty()
	if raw is Dictionary:
		return not str((raw as Dictionary).get("text", "")).strip_edges().is_empty()
	if raw is Array:
		for _entry in raw as Array:
			if _ContainsText(_entry):
				return true
	return false


# 按目标子块 -> 整块的顺序, 块内按状态 -> 情绪取文本, 命中返回带 text 的行
func PickFromBlock(block: Dictionary, speakerId: String, targetId: String) -> Dictionary:
	# 当前状态名
	var _state := ""
	if stateOf.is_valid():
		_state = str(stateOf.call(speakerId)).strip_edges()
	# 当前情绪名
	var _emotion := ""
	if emotionOf.is_valid():
		_emotion = str(emotionOf.call(speakerId)).strip_edges()
	# 目标子块优先
	if not targetId.is_empty():
		var _targets: Variant = block.get("targets", null)
		if _targets is Dictionary:
			var _tkey := TargetKeyOf(targetId)
			var _tblock: Dictionary = {}
			if (_targets as Dictionary).has(_tkey) and (_targets as Dictionary)[_tkey] is Dictionary:
				_tblock = (_targets as Dictionary)[_tkey]
			elif (_targets as Dictionary).has(targetId) and (_targets as Dictionary)[targetId] is Dictionary:
				_tblock = (_targets as Dictionary)[targetId]
			if not _tblock.is_empty():
				var _traw: Variant = _TextOfBlock(_tblock, _state, _emotion)
				if _traw != null:
					return {"text": _traw}
	# 再看整块
	var _raw: Variant = _TextOfBlock(block, _state, _emotion)
	if _raw != null:
		return {"text": _raw}
	return {}


# 从原始文本里挑一句：支持字符串、字符串数组，或候选字典数组
# 候选字典 {text, weights?, baseScore?, relation?}；先按关系值硬筛，再按性格/心情权重线性打分取最高；
# 全是普通字符串（或都没有权重/基础分）时保持原来的随机选法。
func PickText(raw: Variant, speakerId: String = "", targetId: String = "") -> String:
	if raw is String:
		return str(raw).strip_edges()
	if not (raw is Array):
		return ""
	var _candidates: Array = []
	var _anyScored := false
	for _entry in (raw as Array):
		var _text := ""
		var _weights: Dictionary = {}
		var _base := 0.0
		var _scored := false
		if _entry is String:
			_text = str(_entry).strip_edges()
		elif _entry is Dictionary:
			var _candidate: Dictionary = _entry
			if not _RelationPass(_candidate, speakerId, targetId):
				continue
			_text = str(_candidate.get("text", "")).strip_edges()
			var _rawWeights: Variant = _candidate.get("weights", null)
			if _rawWeights is Dictionary and not (_rawWeights as Dictionary).is_empty():
				_weights = (_rawWeights as Dictionary).duplicate(true)
				_scored = true
			if _candidate.has("baseScore"):
				_base = AILOGIC.Num(_candidate.get("baseScore"), 0.0)
				_scored = true
		if _text.is_empty():
			continue
		if _scored:
			_anyScored = true
		_candidates.append({"text": _text, "weights": _weights, "baseScore": _base})
	if _candidates.is_empty():
		return ""
	if not _anyScored:
		return str(_candidates[rng.randi_range(0, _candidates.size() - 1)]["text"])
	var _values := ScoreValuesOf(speakerId)
	var _scores: Array = []
	for _rawCandidate in _candidates:
		var _candidate: Dictionary = _rawCandidate
		_scores.append(AILOGIC.LinearScore(float(_candidate.get("baseScore", 0.0)),
			_candidate.get("weights", {}), _values))
	var _best := AILOGIC.BestScoreIndex(_scores)
	return str(_candidates[_best]["text"])


# 对白候选的关系硬条件：{axis, compare, value, direction=self|other}；没写 relation 视为通过
func _RelationPass(candidate: Dictionary, speakerId: String, targetId: String) -> bool:
	var _raw: Variant = candidate.get("relation", null)
	if not (_raw is Dictionary):
		return true
	var _rel: Dictionary = _raw
	var _axis := str(_rel.get("axis", "")).strip_edges()
	if _axis.is_empty():
		return true
	if targetId.is_empty():
		return false
	var _speakerKey := str(BlockKeyOf(speakerId))
	var _targetKey := TargetKeyOf(targetId)
	if _speakerKey == "0" or _targetKey.is_empty():
		return false
	var _direction := str(_rel.get("direction", "self")).strip_edges().to_lower()
	var _board: Dictionary = {}
	if _direction == "other":
		_board = RELATION_MGR.Instance.Values(_targetKey, _speakerKey)
	else:
		_board = RELATION_MGR.Instance.Values(_speakerKey, _targetKey)
	var _value := float(_board.get(_axis, 0.0))
	var _threshold := AILOGIC.Num(_rel.get("value", 0), 0.0)
	match str(_rel.get("compare", "gte")).strip_edges().to_lower():
		"gt":
			return _value > _threshold
		"lt":
			return _value < _threshold
		"lte":
			return _value <= _threshold
		"eq":
			return is_equal_approx(_value, _threshold)
		"neq":
			return not is_equal_approx(_value, _threshold)
		_:
			return _value >= _threshold


# 当前说话人的打分维度值表：emotion.<情绪名> / personality.<维度id>
func ScoreValuesOf(speakerId: String) -> Dictionary:
	var _emotionValues: Dictionary = {}
	if emotionValuesOf.is_valid():
		var _raw: Variant = emotionValuesOf.call(speakerId)
		if _raw is Dictionary:
			_emotionValues = _raw
	var _personalityValues: Dictionary = {}
	var _npcId := BlockKeyOf(speakerId)
	if _npcId > 0:
		_personalityValues = PERSONALITY_MGR.Instance.Scores(_npcId)
	return AILOGIC.ScoreValuesOf(_emotionValues, _personalityValues)


# 取 NPC 的中文名, 从单位表的 obj.name 读取, 编号为空时返回空串
func NameOf(npcId: String) -> String:
	if npcId.is_empty():
		return ""
	# 按编号取单位记录
	var _raw: Variant = units.get(npcId, null)
	if not (_raw is Dictionary):
		return ""
	return str((_raw as Dictionary).get("obj", {}).get("name", ""))
