class_name KnowledgeService
extends RefCounted

# 知识库真实实现：types 是知识类别（id int / name 中文名），knowledge 是公共条目
# （id int / typeId 类别 id / name 中文名 / text 内容 / weights 可选分值权重），
# 知道者的索引是类别 id -> 候选条目 id 列表。全部 id 与引用都是 int，名称只作显示。
# 台词里的 {knowledge:类别id} 取该 NPC 该类别候选的第一条；念知识动作在同类别候选里按权重打分选一条。

# 公共打分纯计算（线性打分 / 取最高分） .
const AILOGIC := preload("res://Assets/Scripts/AI/AILogic.gd")
# 规则表路径（相对配置根） .
const KNOWLEDGE_PATH := "data/knowledge.json"
# 占位符前缀, 形如 {knowledge:类别id}
const TOKEN_PREFIX := "{knowledge:"
# 占位符结尾
const TOKEN_SUFFIX := "}"

# 规则表原文 .
var rules: Dictionary = {}
# 资源网关引用 .
var assets = null
# 类别定义：typeId -> {id, name}
var types: Dictionary = {}
# 公共条目定义：itemId -> {id, typeId, name, text, weights, baseScore}
var items: Dictionary = {}
# 每个 NPC 的类别→候选条目索引：npcId -> {typeId: [itemId, ...]}
var knowers: Dictionary = {}
# 类别 / 条目声明顺序 .
var typeOrder: Array = []
# 条目声明顺序 .
var itemOrder: Array = []


# 初始化：读知识规则表并按 int id 建索引，失败返回 false。
func Setup(assetsRef: Variant) -> bool:
	rules = {}
	assets = null
	types.clear()
	items.clear()
	knowers.clear()
	typeOrder = []
	itemOrder = []
	if assetsRef == null or not assetsRef.has_method("LoadJson"):
		return false
	var _raw: Variant = assetsRef.LoadJson(KNOWLEDGE_PATH, {})
	if not (_raw is Dictionary):
		return false
	rules = (_raw as Dictionary).duplicate(true)
	if not _BuildIndex(rules):
		rules = {}
		types.clear()
		items.clear()
		knowers.clear()
		typeOrder = []
		itemOrder = []
		return false
	assets = assetsRef
	return true


# 从规则原文建类别、条目与知道者索引；缺段或为空视为装载失败。
func _BuildIndex(raw: Dictionary) -> bool:
	var _rawTypes: Variant = raw.get("types", null)
	var _rawItems: Variant = raw.get("knowledge", null)
	if not (_rawTypes is Array) or _rawTypes.is_empty():
		return false
	if not (_rawItems is Array) or _rawItems.is_empty():
		return false
	for _rawType in (_rawTypes as Array):
		if not (_rawType is Dictionary):
			continue
		var _typeRow: Dictionary = _rawType
		var _typeId := _IntOf(_typeRow.get("id", 0))
		if _typeId <= 0 or types.has(_typeId):
			continue
		var _typeName := str(_typeRow.get("name", "")).strip_edges()
		if _typeName.is_empty():
			_typeName = str(_typeId)
		types[_typeId] = {"id": _typeId, "name": _typeName}
		typeOrder.append(_typeId)
	if types.is_empty():
		return false
	for _rawItem in (_rawItems as Array):
		if not (_rawItem is Dictionary):
			continue
		var _itemRow: Dictionary = _rawItem
		var _itemId := _IntOf(_itemRow.get("id", 0))
		var _typeId := _IntOf(_itemRow.get("typeId", 0))
		if _itemId <= 0 or items.has(_itemId) or not types.has(_typeId):
			continue
		var _itemName := str(_itemRow.get("name", "")).strip_edges()
		if _itemName.is_empty():
			_itemName = str(_itemId)
		var _weights: Dictionary = {}
		var _rawWeights: Variant = _itemRow.get("weights", null)
		if _rawWeights is Dictionary:
			_weights = (_rawWeights as Dictionary).duplicate(true)
		var _rawBase: Variant = _itemRow.get("baseScore", 0)
		var _baseScore := float(_rawBase) if (_rawBase is int or _rawBase is float) else 0.0
		items[_itemId] = {
			"id": _itemId,
			"typeId": _typeId,
			"name": _itemName,
			"text": str(_itemRow.get("text", "")),
			"weights": _weights,
			"baseScore": _baseScore,
		}
		itemOrder.append(_itemId)
	if items.is_empty():
		return false
	# 知道者索引：缺段时谁都不掌握；非法引用跳过，同类多候选去重保序
	var _rawKnowers: Variant = raw.get("knowers", null)
	if _rawKnowers is Array:
		for _rawKnower in (_rawKnowers as Array):
			if not (_rawKnower is Dictionary):
				continue
			var _row: Dictionary = _rawKnower
			var _npcId := _IntOf(_row.get("id", 0))
			if _npcId <= 0:
				continue
			var _map: Dictionary = knowers.get(_npcId, {})
			var _entries: Variant = _row.get("items", null)
			if _entries is Array:
				for _rawEntry in (_entries as Array):
					if not (_rawEntry is Dictionary):
						continue
					var _entry: Dictionary = _rawEntry
					var _entryType := _IntOf(_entry.get("typeId", 0))
					if not types.has(_entryType):
						continue
					var _candidates: Array = []
					var _rawIds: Variant = _entry.get("itemIds", null)
					if _rawIds is Array:
						for _rawId in (_rawIds as Array):
							var _itemId := _IntOf(_rawId)
							if _itemId <= 0 or _candidates.has(_itemId):
								continue
							if not items.has(_itemId):
								continue
							var _def: Dictionary = items[_itemId]
							if int(_def.get("typeId", 0)) != _entryType:
								continue
							_candidates.append(_itemId)
					if not _candidates.is_empty():
						_map[_entryType] = _candidates
			if not _map.is_empty():
				knowers[_npcId] = _map
	return true


# 取 raw 值里的整数 id：数字直接取整，数字文本转 int，其余给兜底 .
static func _IntOf(raw: Variant, fallback: int = 0) -> int:
	if raw is int or raw is float:
		return int(raw)
	if raw is String:
		var _text := str(raw).strip_edges()
		if _text.is_valid_int():
			return int(_text)
	return fallback


# 全部知识类别 id（按数据表顺序） .
func TypeIds() -> Array:
	return typeOrder.duplicate()


# 类别定义 .
func TypeDef(typeId: int) -> Dictionary:
	var _def: Variant = types.get(typeId, null)
	return _def if _def is Dictionary else {}


# 类别中文名，没配回退 id 文本 .
func TypeName(typeId: int) -> String:
	var _def := TypeDef(typeId)
	if _def.is_empty():
		return str(typeId)
	return str(_def.get("name", typeId))


# 某类别下的全部公共条目 id（按数据表顺序） .
func ItemIdsOfType(typeId: int) -> Array:
	var _out: Array = []
	for _rawItemId in itemOrder:
		var _itemId := int(_rawItemId)
		if int((items[_itemId] as Dictionary).get("typeId", 0)) == typeId:
			_out.append(_itemId)
	return _out


# 全部知识条目 id .
func ItemIds() -> Array:
	return itemOrder.duplicate()


# 单条知识定义 .
func ItemDef(itemId: int) -> Dictionary:
	var _def: Variant = items.get(itemId, null)
	return _def if _def is Dictionary else {}


# 条目中文名 .
func ItemLabel(itemId: int) -> String:
	var _def := ItemDef(itemId)
	return str(_def.get("name", itemId)) if not _def.is_empty() else str(itemId)


# 条目内容（NPC 说出来时替换进去的文本） .
func ItemText(itemId: int) -> String:
	var _def := ItemDef(itemId)
	return str(_def.get("text", "")) if not _def.is_empty() else ""


# 条目所属的类别 id（不存在返回 0） .
func ItemTypeId(itemId: int) -> int:
	var _def := ItemDef(itemId)
	return int(_def.get("typeId", 0)) if not _def.is_empty() else 0


# 某 NPC 在某类别下的全部候选条目 id（保序；无候选返回空数组） .
func CandidatesOf(npcId: int, typeId: int) -> Array:
	if npcId <= 0 or not types.has(typeId):
		return []
	var _map: Variant = knowers.get(npcId, null)
	if not (_map is Dictionary):
		return []
	var _raw: Variant = (_map as Dictionary).get(typeId, null)
	if not (_raw is Array):
		return []
	var _out: Array = []
	for _rawId in (_raw as Array):
		var _itemId := int(_rawId)
		var _def: Variant = items.get(_itemId, null)
		if _def is Dictionary and int((_def as Dictionary).get("typeId", 0)) == typeId:
			_out.append(_itemId)
	return _out


# 某 NPC 在某类别下的第一个候选条目 id（台词占位符默认取第一条）；没有返回 0 .
func ItemOfType(npcId: int, typeId: int) -> int:
	var _candidates := CandidatesOf(npcId, typeId)
	return int(_candidates[0]) if not _candidates.is_empty() else 0


# 某 NPC 是否在某类别下配了有效候选 .
func KnowsType(npcId: int, typeId: int) -> bool:
	return not CandidatesOf(npcId, typeId).is_empty()


# 某 NPC 在某类别下能说出的第一段非空内容；没有或内容为空返回空串 .
func TextOfType(npcId: int, typeId: int) -> String:
	for _rawId in CandidatesOf(npcId, typeId):
		var _text := ItemText(int(_rawId))
		if not _text.strip_edges().is_empty():
			return _text
	return ""


# 某 NPC 在某类别下按打分基准值选一条内容：每条条目按 weights 线性打分，取最高分（同分取候选顺序靠前）
func PickText(npcId: int, typeId: int, scoreValues: Dictionary = {}) -> String:
	var _candidates := CandidatesOf(npcId, typeId)
	var _valid: Array = []
	var _scores: Array = []
	for _rawId in _candidates:
		var _itemId := int(_rawId)
		var _text := ItemText(_itemId)
		if _text.strip_edges().is_empty():
			continue
		var _def := ItemDef(_itemId)
		var _score := AILOGIC.LinearScore(float(_def.get("baseScore", 0.0)),
			_def.get("weights", {}), scoreValues)
		_valid.append(_itemId)
		_scores.append(_score)
	if _valid.is_empty():
		return ""
	return ItemText(int(_valid[AILOGIC.BestScoreIndex(_scores)]))


# 某 NPC 的类别→候选条目索引副本 .
func KnownOf(npcId: int) -> Dictionary:
	var _map: Variant = knowers.get(npcId, null)
	if not (_map is Dictionary):
		return {}
	var _out: Dictionary = {}
	for _rawTypeId in (_map as Dictionary).keys():
		_out[int(_rawTypeId)] = ((_map as Dictionary)[_rawTypeId] as Array).duplicate()
	return _out


# 说不上来时用的那句 .
func UnknownLine() -> String:
	return str(rules.get("unknownLine", "这个我可说不上来。"))


# 展开台词里的知识占位符：{knowledge:类别id} 按说话人自己的索引取候选第一条条目内容，没配则换兜底句。
# 一句里有多个占位符时逐个处理；类别 id 非数字或不存在也按没掌握处理。
func Expand(npcId: int, text: String) -> String:
	if text.is_empty() or not text.contains(TOKEN_PREFIX):
		return text
	var _out := text
	var _guard := 0
	while _guard < 32:
		_guard += 1
		var _start := _out.find(TOKEN_PREFIX)
		if _start < 0:
			break
		var _end := _out.find(TOKEN_SUFFIX, _start + TOKEN_PREFIX.length())
		if _end < 0:
			break
		var _token := _out.substr(_start + TOKEN_PREFIX.length(),
			_end - _start - TOKEN_PREFIX.length()).strip_edges()
		var _typeId := _IntOf(_token)
		var _replacement := TextOfType(npcId, _typeId)
		if _replacement.strip_edges().is_empty():
			_replacement = UnknownLine()
		_out = _out.substr(0, _start) + _replacement + _out.substr(_end + TOKEN_SUFFIX.length())
	return _out


# 台词里是否含知识占位符 .
func HasToken(text: String) -> bool:
	return text.contains(TOKEN_PREFIX)


# 快照（某 NPC 的类别→候选条目索引, 调试用） .
func Snapshot(npcId: int) -> Dictionary:
	var _known := KnownOf(npcId)
	var _labels: Dictionary = {}
	for _rawTypeId in _known.keys():
		var _typeId := int(_rawTypeId)
		var _names: Array = []
		for _rawItemId in (_known[_rawTypeId] as Array):
			_names.append(ItemLabel(int(_rawItemId)))
		_labels[TypeName(_typeId)] = _names
	return {"known": _known, "labels": _labels}


# 清空（规则保留） .
func Clear() -> void:
	pass


# 知识索引来自规则表, 运行期不改, 因此没有运行时状态要存。
func ExportState() -> Dictionary:
	return {}


# 读档时不需要恢复知识（重新读规则表即可）。
func ImportState(_state: Dictionary) -> void:
	pass
