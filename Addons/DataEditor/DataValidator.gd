@tool
extends RefCounted





# 数据表 schema 脚本, 提供表定义与字段定义.
const SCHEMA = preload("res://Addons/DataEditor/DataSchema.gd")

# 校验结果级别, 表示错误.
const LEVEL_ERROR := "error"
# 校验结果级别, 表示警告.
const LEVEL_WARNING := "warning"

# 技能效果里已知的效果类型.
const KNOWN_EFFECT_TYPES := [
	"damage", "trueDamage", "heal", "status", "restoreResource",
	"drainResource", "modifyAttribute", "shield",
]
# 法器效果里已知的效果类型.
const KNOWN_ARTIFACT_TYPES := ["roundStartShield", "roundStartDamage", "skillDamage"]
# 词条附加技能允许的触发时机.
const KNOWN_TRIGGER_TYPES := ["attack", "hit"]
# 技能消耗允许的资源类型.
const KNOWN_RESOURCES := ["mp", "rp", "hp"]
# 运行时按数字读取的键值对象字段.
const NUMERIC_FIELDS := ["stats", "mods", "nodeWeights", "cost"]
# 物品发放允许的发放类型.
const KNOWN_GRANT_TYPES := ["hero", "equipment", "skill", "artifact", "talent", "heartMethod", "buff"]

# 附魔与装备允许的全部部位名.
const ENCHANT_SLOTS := ["weapon", "weaponOff", "helmet", "shoulderL", "shoulderR", "armor",
	"gloveL", "gloveR", "belt", "legs", "boots", "necklace", "ring", "bracelet"]

# 所有配方表名, 配方引用需要在这些表里查找.
const RECIPE_TABLES := ["alchemyRecipes", "forgeRecipes", "tailorRecipes",
	"talismanRecipes", "synthRecipes", "enchantRecipes", "craftRecipes"]

# 合成类型格 match 里允许的条件键.
const COMPONENT_MATCH_KEYS := ["mergeKey", "category", "slot", "equipType",
	"materialType", "runeType", "final", "name", "tag"]


# 装备部位到应匹配装备类型的映射.
const SLOT_EQUIP_TYPE := {
	"weapon": "weapon", "weaponOff": "weapon",
	"helmet": "armor", "shoulderL": "armor", "shoulderR": "armor", "armor": "armor",
	"gloveL": "armor", "gloveR": "armor", "belt": "armor", "legs": "armor", "boots": "armor",
	"necklace": "accessory", "ring": "accessory", "bracelet": "accessory",
}
# 物品发放对象允许出现的字段.
const GRANT_KEYS := [
	"type", "heroId", "slot", "skillId", "skillIds", "affixPool",
	"artifactId", "talentId", "heartId",
	"buffId", "name", "durationSeconds", "mods",
]
# 物品发放字段到目标引用表的映射.
const GRANT_REF_FIELDS := {
	"heroId": "heroes",
	"skillId": "skills",
	"skillIds": "skills",
	"affixPool": "affixes",
	"artifactId": "artifacts",
	"talentId": "talents",
	"heartId": "heartMethods",
}
# 物品类别到应匹配发放类型的映射.
const CATEGORY_GRANT := {
	"character": "hero",
	"equipment": "equipment",
	"skill": "skill",
	"artifact": "artifact",
	"talent": "talent",
	"heart": "heartMethod",
}


# 校验全部表数据, 返回发现的问题列表.
static func Validate(tables: Dictionary, baseDir: String = "res://Assets/Config/data", fieldTypes: Dictionary = {}) -> Array:
	# 收集本次校验的全部问题.
	var _findings: Array = []
	# 建立各表行索引.
	var _indexes := BuildIndexes(tables, _findings)
	# 建立各表别名索引.
	var _aliases := BuildAliasIndexes(tables)
	# 遍历 schema 里的所有表.
	for _table in SCHEMA.AllTables():
		# 当前表的 id.
		var _tableId := str(_table.get("id", ""))
		# 当前表的已加载数据.
		var _data: Variant = tables.get(_tableId, null)
		if _data == null:
			Add(_findings, LEVEL_ERROR, _tableId, "", "", "表未加载")
			continue
		# 当前表定义的结构类型.
		var _kind := str(_table.get("kind", ""))
		if _kind == SCHEMA.KIND_DICT:
			ValidateDictTable(_table, _data as Dictionary, _indexes, _findings)
		elif _kind == SCHEMA.KIND_SINGLE:
			ValidateRow(_table, _data as Dictionary, "", _indexes, _aliases, fieldTypes, _findings)
		else:
			# 列表型表逐行校验对象项.
			for _row in (_data as Array):
				# 对象行才执行字段校验.
				if _row is Dictionary:
					ValidateRow(_table, _row, SCHEMA.RowId(_table, _row), _indexes, _aliases, fieldTypes, _findings)
		# 保留未知字段检查入口并按表分派专用校验.
		UnknownKeys(_table, _data, _findings)
		match _tableId:
			"items":
				# 物品表检查品阶, 下一阶和发放配置.
				ValidateItems(_data as Array, _indexes, _findings)
			"skills":
				ValidateSkills(_data as Array, _indexes, _findings)
			# 技能表检查射程, 效果和消耗.
			"enemies":
				ValidateEnemies(_data as Array, _indexes, _findings)
			"artifacts":
				# 法器表检查效果类型和稀有度.
				ValidateArtifacts(_data as Array, _findings)
			"heartMethods":
				ValidateHeartMethods(_data as Array, _findings)
			# 心法表检查节点上限和节点池.
			"talentTrees":
				ValidateTalentTrees(_data as Array, _aliases, _findings)
			"affixes":
				# 词条表检查触发时机, 附加技能和部位.
				ValidateAffixes(_data as Array, _indexes, _findings)
			"enchantRecipes":
				ValidateRecipes(_data as Array, _findings)
			# 采集节点表统一按采集校验处理.
			"herbNodes", "woodNodes":
				
				# 采集节点表的数据可能是数组或单对象, 统一成数组.
				var _gatherRows: Array = _data if _data is Array else ([_data] if _data is Dictionary else [])
				ValidateGatherNodes(_tableId, _gatherRows, _indexes, _findings)
			# 战斗规则表检查概率范围和防御公式.
			"combatRules":
				ValidateCombatRules(_data as Dictionary, _findings)
		if _tableId == "loot":
			ValidateLoot(_data as Dictionary, _indexes, _findings)
		if _tableId == "maps":
			ValidateMaps(_data as Array, _indexes, _findings)
		if _tableId == "sceneObjects":
			ValidateSceneObjects(_table, _data as Array, _findings)

	ValidateExternal(tables, _indexes, baseDir, _findings)
	return _findings


# 统计指定级别的问题数量.
static func CountLevel(findings: Array, level: String) -> int:
	# 计数初始为零.
	var _count := 0
	# 遍历全部问题.
	for _finding in findings:
		if str(_finding.get("level", "")) == level:
			_count += 1
	return _count


# 向问题列表追加一条校验发现.
static func Add(findings: Array, level: String, table: String, row: String, field: String, message: String) -> void:
	findings.append({
		"level": level,
		"table": table,
		"row": row,
		"field": field,
		"message": message,
	})


# 为各表建立行 id 到行对象的索引.
static func BuildIndexes(tables: Dictionary, findings: Array) -> Dictionary:
	# 汇总全部表的索引.
	var _indexes: Dictionary = {}
	# 遍历 schema 里的所有表.
	for _table in SCHEMA.AllTables():
		# 当前表的 id.
		var _tableId := str(_table.get("id", ""))
		# 当前表的行 id 索引.
		var _index: Dictionary = {}
		# 已出现过的行 id 集合, 用于查重.
		var _seen: Dictionary = {}
		# 当前表的已加载数据.
		var _data: Variant = tables.get(_tableId, null)
		if _data == null:
			_indexes[_tableId] = _index
			continue
		# 当前表定义的结构类型.
		var _kind := str(_table.get("kind", ""))
		if _kind == SCHEMA.KIND_DICT:
			# 字典型表按池名建立索引.
			for _key in (_data as Dictionary).keys():
				# 当前池名文本.
				var _pool := str(_key)
				if _pool.is_empty():
					Add(findings, LEVEL_ERROR, _tableId, "", "", "掉落池名为空")
					continue
				_index[_pool] = (_data as Dictionary)[_key]
		else:
			# 自定义编辑器规则表（值轴 / 知识库）不是行记录，没有行 id，不建行索引
			if _kind == SCHEMA.KIND_SINGLE and not str(_table.get("editor", "")).is_empty():
				_indexes[_tableId] = _index
				continue
			# 列表型表的行数组.
			var _rows: Array = []
			if _kind == SCHEMA.KIND_SINGLE:
				_rows = [_data]
			else:
				_rows = _data as Array
			# 逐行登记行 id 和行对象.
			for _row in _rows:
				if not (_row is Dictionary):
					continue
				# 当前行的行 id.
				var _rowId := SCHEMA.RowId(_table, _row)
				if _rowId.is_empty():
					# 空 id 报错并跳过当前行.
					Add(findings, LEVEL_ERROR, _tableId, "", "id", "ID 为空")
					continue
				if _seen.has(_rowId):
					Add(findings, LEVEL_ERROR, _tableId, _rowId, "id", "重复 ID")
					continue
				_seen[_rowId] = true
				_index[_rowId] = _row
		_indexes[_tableId] = _index
	return _indexes




# 为各表建立别名索引, 收集 id, 标签, 名称等可引用文本.
static func BuildAliasIndexes(tables: Dictionary) -> Dictionary:
	# 汇总全部表的别名索引.
	var _aliases: Dictionary = {}
	# 遍历 schema 里的所有表.
	for _table in SCHEMA.AllTables():
		# 当前表的 id.
		var _tableId := str(_table.get("id", ""))
		# 当前表的别名集合.
		var _keys: Dictionary = {}
		_aliases[_tableId] = _keys
		# 当前表的已加载数据.
		var _data: Variant = tables.get(_tableId, null)
		if _data == null:
			continue
		if str(_table.get("kind", "")) == SCHEMA.KIND_DICT:
			# 字典型表把每个键当作别名.
			for _key in (_data as Dictionary).keys():
				_keys[str(_key)] = true
			continue
		# 列表型表的行数组.
		var _rows: Array = []
		if str(_table.get("kind", "")) == SCHEMA.KIND_SINGLE:
			_rows = [_data]
		else:
			_rows = _data as Array
		# 需要收集为别名的键字段列表.
		var _keyFields: Array = [str(_table.get("idKey", "id")), str(_table.get("tagKey", "tag"))]
		# 表定义里额外声明的名称键字段.
		var _nameKeys: Variant = _table.get("nameKeys", [])
		if _nameKeys is Array:
			_keyFields.append_array(_nameKeys)
		_keyFields.append(str(_table.get("nameKey", "name")))
		# 逐行收集别名文本.
		for _row in _rows:
			if not (_row is Dictionary):
				continue
			# 当前行的行 id.
			var _rowId := SCHEMA.RowId(_table, _row)
			if not _rowId.is_empty():
				_keys[_rowId] = true
			# 逐个键字段读取并登记别名.
			for _keyField in _keyFields:
				# 当前键字段去掉首尾空白后的文本.
				var _text := str((_row as Dictionary).get(str(_keyField), "")).strip_edges()
				if not _text.is_empty():
					_keys[_text] = true
	return _aliases


# 校验字典型表的每个掉落池.
static func ValidateDictTable(table: Dictionary, data: Dictionary, indexes: Dictionary, findings: Array) -> void:
	# 当前表 id.
	var _tableId := str(table.get("id", ""))
	# 遍历每个掉落池键.
	for _key in data.keys():
		# 当前掉落池名.
		var _pool := str(_key)
		if _pool.is_empty():
			Add(findings, LEVEL_ERROR, _tableId, "", "key", "掉落池名为空")
		if not (data[_key] is Array):
			Add(findings, LEVEL_ERROR, _tableId, _pool, "", "掉落池必须是数组")


# 按字段定义校验单行数据的各个字段.
static func ValidateRow(table: Dictionary, row: Dictionary, rowId: String, indexes: Dictionary, aliases: Dictionary, fieldTypes: Dictionary, findings: Array) -> void:
	# 当前表 id.
	var _tableId := str(table.get("id", ""))
	# 遍历表定义里的所有字段.
	for _field in SCHEMA.AllFields(table):
		# 当前字段键名.
		var _key := str(_field.get("key", ""))
		# 当前字段类型.
		var _type := str(_field.get("type", ""))
		if not row.has(_key):
			if _type == "id":
				Add(findings, LEVEL_ERROR, _tableId, rowId, _key, "缺少 ID")
			continue
		# 当前字段的值.
		var _value: Variant = row[_key]
		match _type:
			# 按字段声明类型逐项校验值.
			"id":
				if str(_value).strip_edges().is_empty():
					Add(findings, LEVEL_ERROR, _tableId, rowId, _key, "ID 为空")
			# 文本类字段检查类型和是否允许空文本.
			"string", "text", "icon", "image":
				if not (_value is String):
					Add(findings, LEVEL_ERROR, _tableId, rowId, _key, "应为文本")
				elif bool(_field.get("warnEmpty", false)) and str(_value).strip_edges().is_empty():
					Add(findings, LEVEL_WARNING, _tableId, rowId, _key, "文本为空")
			# AI 图字段检查文本类型且对应 JSON 文件存在.
			"aiGraph":
				if not (_value is String):
					Add(findings, LEVEL_ERROR, _tableId, rowId, _key, "应为文本")
				elif not str(_value).strip_edges().is_empty() and not FileAccess.file_exists("res://Assets/Config/ai/%s.json" % str(_value).strip_edges()):
					Add(findings, LEVEL_ERROR, _tableId, rowId, _key, "AI 图不存在：" + str(_value))
			# 颜色字段检查文本形式和六位十六进制.
			"color":
				if not (_value is String):
					Add(findings, LEVEL_ERROR, _tableId, rowId, _key, "应为颜色文本")
				elif not IsColorHex(str(_value)):
					Add(findings, LEVEL_WARNING, _tableId, rowId, _key, "颜色应为 6 位十六进制 RGB：" + str(_value))
			# 整数字段检查数字类型和是否为小数.
			"int":
				if not IsNumber(_value):
					Add(findings, LEVEL_ERROR, _tableId, rowId, _key, "应为数字")
				elif _value is float and not is_equal_approx(float(_value), roundf(float(_value))):
					Add(findings, LEVEL_WARNING, _tableId, rowId, _key, "应为整数，当前是小数")
			# 浮点字段只检查是否为数字.
			"float":
				if not IsNumber(_value):
					Add(findings, LEVEL_ERROR, _tableId, rowId, _key, "应为数字")
			# 布尔字段检查是否为 true 或 false.
			"bool":
				if not (_value is bool):
					Add(findings, LEVEL_ERROR, _tableId, rowId, _key, "应为 true/false")
			# 枚举字段检查取值是否在可选项内.
			"enum":
				if not SCHEMA.OptionValues(_field).has(SCHEMA.IdText(_value)):
					Add(findings, LEVEL_WARNING, _tableId, rowId, _key, "取值不在可选项内：" + SCHEMA.IdText(_value))
			# 引用字段走单个引用校验.
			"ref":
				CheckRef(_tableId, rowId, _key, SCHEMA.IdText(_value), str(_field.get("ref", "")), bool(_field.get("allowEmpty", true)), indexes, findings)
			# 引用列表字段走引用列表校验.
			"refList":
				CheckRefList(_tableId, rowId, _key, _value, str(_field.get("ref", "")), bool(_field.get("allowEmpty", true)), indexes, findings)
			# 文本数组字段走文本数组校验.
			"stringList":
				CheckStringList(_tableId, rowId, _key, _value, findings)
			# 数字数组字段走数字数组校验.
			"intList":
				CheckIntList(_tableId, rowId, _key, _value, findings)
			# 键值对象字段走带字段类型约束的校验.
			"numMap":
				CheckNumMap(_tableId, rowId, _key, _value, fieldTypes, findings)
			# 引用等级映射字段走引用等级校验.
			"refLevelMap":
				CheckRefLevelMap(_tableId, rowId, _key, _value, _field, aliases, findings)
			# 采集产出字段按采集产出规则校验.
			"gatherOutputs":
				
				if _tableId not in ["herbNodes", "woodNodes"]:
					CheckGatherOutputs(_tableId, rowId, _key, _value, _field, aliases, findings)
			"craftComponents":
				CheckCraftComponents(_tableId, rowId, _key, _value, indexes, findings)
			"structList":
				CheckStructList(_tableId, rowId, _key, _value, _field, aliases, findings)
			"json":
				CheckJson(_tableId, rowId, _key, _value, str(_field.get("expect", "")), findings)



# 判断文本是否是三位或六位的十六进制颜色.
static func IsColorHex(raw: String) -> bool:
	# 去掉首尾空白和井号前缀并转小写.
	var _text := raw.strip_edges().trim_prefix("#").to_lower()
	if _text.length() == 3:
		return true
	if _text.length() != 6:
		return false
	# 逐位检查六个字符是否都在十六进制字符集内.
	for _i in range(6):
		if not "0123456789abcdef".contains(_text[_i]):
			return false
	return true


# 校验单个引用是否非空且存在于目标表索引.
static func CheckRef(tableId: String, rowId: String, key: String, value: String, target: String, allowEmpty: bool, indexes: Dictionary, findings: Array) -> void:
	if value.strip_edges().is_empty():
		if not allowEmpty:
			Add(findings, LEVEL_ERROR, tableId, rowId, key, "引用不能为空")
		return
	if target.is_empty():
		return
	# 目标表的行索引.
	var _index: Dictionary = indexes.get(target, {})
	if not _index.has(value):
		Add(findings, LEVEL_ERROR, tableId, rowId, key, "引用不存在：%s / %s" % [target, value])


# 校验引用列表的非空, 重复和存在性.
static func CheckRefList(tableId: String, rowId: String, key: String, value: Variant, target: String, allowEmpty: bool, indexes: Dictionary, findings: Array) -> void:
	if not (value is Array):
		Add(findings, LEVEL_ERROR, tableId, rowId, key, "应为 ID 数组")
		return
	if (value as Array).is_empty():
		if not allowEmpty:
			Add(findings, LEVEL_ERROR, tableId, rowId, key, "引用列表为空")
		return
	# 目标表的行索引.
	var _index: Dictionary = indexes.get(target, {})
	# 本列表内已见过的引用 id.
	var _seen: Dictionary = {}
	# 遍历列表里的每个原始引用值.
	for _raw in (value as Array):
		# 当前引用值的文本形式.
		var _refId := SCHEMA.IdText(_raw)
		# 空引用 id 报错并跳过.
		if _refId.is_empty():
			Add(findings, LEVEL_ERROR, tableId, rowId, key, "存在空 ID")
			continue
		if _seen.has(_refId):
			Add(findings, LEVEL_WARNING, tableId, rowId, key, "重复引用：" + _refId)
			continue
		_seen[_refId] = true
		if not _index.has(_refId):
			Add(findings, LEVEL_ERROR, tableId, rowId, key, "引用不存在：%s / %s" % [target, _refId])


# 校验文本数组字段.
static func CheckStringList(tableId: String, rowId: String, key: String, value: Variant, findings: Array) -> void:
	if not (value is Array):
		Add(findings, LEVEL_ERROR, tableId, rowId, key, "应为文本数组")
		return
	# 遍历数组里的每个原始项.
	for _raw in (value as Array):
		if not (_raw is String):
			Add(findings, LEVEL_ERROR, tableId, rowId, key, "存在非文本项")
			return


# 校验数字数组字段.
static func CheckIntList(tableId: String, rowId: String, key: String, value: Variant, findings: Array) -> void:
	if not (value is Array):
		Add(findings, LEVEL_ERROR, tableId, rowId, key, "应为整数数组")
		return
	# 遍历数组里的每个原始项.
	for _raw in (value as Array):
		if not IsNumber(_raw):
			Add(findings, LEVEL_ERROR, tableId, rowId, key, "存在非数字项")
			return


# 校验键值对象字段, 支持字段类型约束.
static func CheckNumMap(tableId: String, rowId: String, key: String, value: Variant, fieldTypes: Dictionary, findings: Array) -> void:
	if not (value is Dictionary):
		Add(findings, LEVEL_ERROR, tableId, rowId, key, "应为键值对象")
		return
	# 遍历键值对象的每个键.
	for _mapKey in (value as Dictionary).keys():
		# 当前键对应的值.
		var _mapValue: Variant = (value as Dictionary)[_mapKey]
		# 查找当前键的自定义类型描述.
		var _spec := TypeSpec(fieldTypes, tableId, key, str(_mapKey))
		if _spec.is_empty():
			if not IsNumber(_mapValue):
				Add(findings, LEVEL_ERROR, tableId, rowId, key, "键 %s 的值不是数字" % str(_mapKey))
			continue
		# 类型描述里的类型名.
		var _typeName := str(_spec.get("type", ""))
		match _typeName:
			# 按 int 定义检查数字和整数性.
			"int":
				if not IsNumber(_mapValue):
					Add(findings, LEVEL_ERROR, tableId, rowId, key, "键 %s 按 int 定义，值不是整数" % str(_mapKey))
				elif _mapValue is float and not is_equal_approx(float(_mapValue), roundf(float(_mapValue))):
					Add(findings, LEVEL_ERROR, tableId, rowId, key, "键 %s 按 int 定义，值不是整数" % str(_mapKey))
			# 按 float 定义检查是否为数字.
			"float":
				if not IsNumber(_mapValue):
					Add(findings, LEVEL_ERROR, tableId, rowId, key, "键 %s 按 float 定义，值不是数字" % str(_mapKey))
			# 按 string 定义检查是否为文本.
			"string":
				if not (_mapValue is String):
					Add(findings, LEVEL_ERROR, tableId, rowId, key, "键 %s 按 string 定义，值不是文本" % str(_mapKey))
			# 按 enum 定义检查文本和选项范围.
			"enum":
				if not (_mapValue is String):
					Add(findings, LEVEL_ERROR, tableId, rowId, key, "键 %s 按 enum 定义，值不是文本" % str(_mapKey))
				else:
					# 取出枚举类型定义的选项列表.
					var _options := TypeOptions(_spec)
					if _options.is_empty():
						Add(findings, LEVEL_WARNING, tableId, rowId, key, "键 %s 的 enum 还没有选项" % str(_mapKey))
					elif not _options.has(str(_mapValue)):
						Add(findings, LEVEL_ERROR, tableId, rowId, key, "键 %s 不在 enum 选项内：%s" % [str(_mapKey), str(_mapValue)])
			_:
				Add(findings, LEVEL_WARNING, tableId, rowId, key, "键 %s 的类型定义未知：%s" % [str(_mapKey), _typeName])
		if NUMERIC_FIELDS.has(key) and (_typeName == "string" or _typeName == "enum"):
			Add(findings, LEVEL_WARNING, tableId, rowId, key, "键 %s 运行时按数字读取；string/enum 可能导致读取失败" % str(_mapKey))


# 从字段类型表里取出指定键的类型描述.
static func TypeSpec(fieldTypes: Dictionary, tableId: String, fieldKey: String, mapKey: String) -> Dictionary:
	# 指定表的字段类型配置.
	var _table: Variant = fieldTypes.get(tableId, null)
	if not (_table is Dictionary):
		return {}
	# 指定字段下的键映射.
	var _field: Variant = (_table as Dictionary).get(fieldKey, null)
	if not (_field is Dictionary):
		return {}
	# 指定键的类型描述值.
	var _spec: Variant = (_field as Dictionary).get(mapKey, null)
	return _spec if _spec is Dictionary else {}


# 把类型描述里的枚举选项整理为文本数组.
static func TypeOptions(spec: Dictionary) -> Array:
	# 类型描述里的原始选项值.
	var _options: Variant = spec.get("options", [])
	if not (_options is Array):
		return []
	# 整理后的枚举选项列表.
	var _result: Array = []
	# 逐个把枚举选项转成文本.
	for _option in (_options as Array):
		_result.append(str(_option))
	return _result


# 按期望类型校验 JSON 字段的根节点.
static func CheckJson(tableId: String, rowId: String, key: String, value: Variant, expect: String, findings: Array) -> void:
	if expect == "array" and not (value is Array):
		Add(findings, LEVEL_ERROR, tableId, rowId, key, "应为 JSON 数组")
	elif expect == "object" and not (value is Dictionary):
		Add(findings, LEVEL_ERROR, tableId, rowId, key, "应为 JSON 对象")



# 校验对象列表字段及列表项里的子字段.
static func CheckStructList(tableId: String, rowId: String, key: String, value: Variant, field: Dictionary, aliases: Dictionary, findings: Array) -> void:
	if not (value is Array):
		Add(findings, LEVEL_ERROR, tableId, rowId, key, "应为对象列表")
		return
	# 字段定义里的子字段说明列表.
	var _specs: Array = field.get("fields", []) if field.get("fields") is Array else []
	# 遍历对象列表的每一项.
	for _index in range((value as Array).size()):
		# 当前列表项原始值.
		var _raw: Variant = (value as Array)[_index]
		# 当前列表项的字段名, 带序号后缀.
		var _itemField := "%s[%d]" % [key, _index + 1]
		if not (_raw is Dictionary):
			Add(findings, LEVEL_ERROR, tableId, rowId, _itemField, "列表项应为对象")
			continue
		# 当前列表项对象.
		var _entry: Dictionary = _raw
		# 遍历子字段说明.
		for _rawSpec in _specs:
			if not (_rawSpec is Dictionary):
				continue
			# 当前子字段说明对象.
			var _spec: Dictionary = _rawSpec
			# 当前子字段键名.
			var _subKey := str(_spec.get("key", ""))
			if not _entry.has(_subKey):
				continue
			CheckStructValue(tableId, rowId, "%s.%s" % [_itemField, _subKey],
				str(_spec.get("type", "")), _entry[_subKey], _spec, aliases, findings)


# 按类型校验对象列表里的单个子字段值.
static func CheckStructValue(tableId: String, rowId: String, fieldName: String, type: String, value: Variant, spec: Dictionary, aliases: Dictionary, findings: Array) -> void:
	match type:
		# 引用类型走单个引用校验.
		"ref":
			CheckRef(tableId, rowId, fieldName, SCHEMA.IdText(value), str(spec.get("ref", "")),
				bool(spec.get("allowEmpty", true)), aliases, findings)
		# 配方引用类型走配方引用校验.
		"recipe":
			CheckRecipeRef(tableId, rowId, fieldName, value, bool(spec.get("allowEmpty", true)), aliases, findings)
		# 整数类型检查数字和整数性.
		"int":
			if not IsNumber(value):
				Add(findings, LEVEL_ERROR, tableId, rowId, fieldName, "应为数字")
			elif value is float and not is_equal_approx(float(value), roundf(float(value))):
				Add(findings, LEVEL_WARNING, tableId, rowId, fieldName, "应为整数，当前是小数")
		# 浮点类型只检查是否为数字.
		"float":
			if not IsNumber(value):
				Add(findings, LEVEL_ERROR, tableId, rowId, fieldName, "应为数字")
		# 文本类型检查是否为文本.
		"string", "text", "icon", "image":
			if not (value is String):
				Add(findings, LEVEL_ERROR, tableId, rowId, fieldName, "应为文本")
		# 布尔类型检查是否为 true 或 false.
		"bool":
			if not (value is bool):
				Add(findings, LEVEL_ERROR, tableId, rowId, fieldName, "应为 true/false")
		# 枚举类型检查取值是否在可选项内.
		"enum":
			if not SCHEMA.OptionValues(spec).has(SCHEMA.IdText(value)):
				Add(findings, LEVEL_WARNING, tableId, rowId, fieldName, "取值不在可选项内：" + SCHEMA.IdText(value))
		# 文本数组类型走文本数组校验.
		"stringList":
			CheckStringList(tableId, rowId, fieldName, value, findings)



# 校验配方引用是否存在于任意一张配方表.
static func CheckRecipeRef(tableId: String, rowId: String, fieldName: String, value: Variant, allowEmpty: bool, aliases: Dictionary, findings: Array) -> void:
	if not (value is String):
		Add(findings, LEVEL_ERROR, tableId, rowId, fieldName, "应为配方引用文本")
		return
	# 去掉首尾空白的引用 id.
	var _refId := (value as String).strip_edges()
	if _refId.is_empty():
		if not allowEmpty:
			Add(findings, LEVEL_ERROR, tableId, rowId, fieldName, "引用不能为空")
		return
	# 逐张配方表查找引用.
	for _tableName in RECIPE_TABLES:
		# 当前配方表的别名集合.
		var _alias: Dictionary = aliases.get(_tableName, {})
		if _alias.has(_refId):
			return
	Add(findings, LEVEL_ERROR, tableId, rowId, fieldName, "配方引用不存在：%s（7 张配方表均无）" % _refId)



# 校验引用到等级或数量的键值对象字段.
static func CheckRefLevelMap(tableId: String, rowId: String, key: String, value: Variant, field: Dictionary, aliases: Dictionary, findings: Array) -> void:
	if not (value is Dictionary):
		Add(findings, LEVEL_ERROR, tableId, rowId, key, "应为键值对象")
		return
	# 引用目标表名.
	var _target := str(field.get("ref", ""))
	# 目标表的别名集合.
	var _alias: Dictionary = aliases.get(_target, {})
	# 遍历键值对象的每个引用键.
	for _rawKey in (value as Dictionary).keys():
		# 当前引用键的文本形式.
		var _refId := SCHEMA.IdText(_rawKey)
		if _refId.strip_edges().is_empty():
			Add(findings, LEVEL_ERROR, tableId, rowId, key, "存在空引用")
			continue
		if not _target.is_empty() and not _alias.has(_refId):
			Add(findings, LEVEL_ERROR, tableId, rowId, key, "引用不存在：%s / %s" % [_target, _refId])
		# 当前引用键对应的等级或数量值.
		var _level: Variant = (value as Dictionary)[_rawKey]
		if not IsNumber(_level):
			Add(findings, LEVEL_ERROR, tableId, rowId, key, "键 %s 的数量/等级不是数字" % _refId)
		elif float(_level) <= 0.0:
			Add(findings, LEVEL_WARNING, tableId, rowId, key, "键 %s 的数量/等级应大于 0" % _refId)



# 校验采集产出列表的物品引用, 概率和数量范围.
static func CheckGatherOutputs(tableId: String, rowId: String, key: String, value: Variant, field: Dictionary, aliases: Dictionary, findings: Array) -> void:
	if not (value is Array):
		Add(findings, LEVEL_ERROR, tableId, rowId, key, "应为产出列表")
		return
	# 是否允许使用 gold 作为特殊产出物品.
	var _goldAllowed := false
	# 字段定义里额外允许的候选配置.
	var _extra: Variant = field.get("extraCandidates", [])
	if _extra is Array:
		# 在额外候选里查找 gold 项.
		for _rawCandidate in (_extra as Array):
			if _rawCandidate is Dictionary and str((_rawCandidate as Dictionary).get("key", "")) == "gold":
				_goldAllowed = true
	# 物品表的别名索引.
	var _itemAlias: Dictionary = aliases.get("items", {})
	# 遍历产出列表的每一项.
	for _index in range((value as Array).size()):
		# 当前产出项原始值.
		var _rawEntry: Variant = (value as Array)[_index]
		# 当前产出项的字段名, 带序号后缀.
		var _itemField := "%s[%d]" % [key, _index + 1]
		if not (_rawEntry is Dictionary):
			Add(findings, LEVEL_ERROR, tableId, rowId, _itemField, "产出项应为对象")
			continue
		# 当前产出项对象.
		var _entry: Dictionary = _rawEntry
		# 当前产出项的物品 id 文本.
		var _itemId := SCHEMA.IdText(_entry.get("item", ""))
		if _itemId.strip_edges().is_empty():
			Add(findings, LEVEL_ERROR, tableId, rowId, _itemField + ".item", "产出物品不能为空")
		elif not _itemAlias.has(_itemId) and not (_goldAllowed and _itemId == "gold"):
			Add(findings, LEVEL_ERROR, tableId, rowId, _itemField + ".item", "引用不存在：items / " + _itemId)
		if _entry.has("chance"):
			# 当前产出项的出现概率值.
			var _chance: Variant = _entry["chance"]
			if not IsNumber(_chance):
				Add(findings, LEVEL_ERROR, tableId, rowId, _itemField + ".chance", "概率应为数字")
			elif float(_chance) < 0.0 or float(_chance) > 1.0:
				Add(findings, LEVEL_WARNING, tableId, rowId, _itemField + ".chance", "概率应在 0~1：" + str(_chance))
		# 遍历产出模式和数量模式两个键.
		for _modeKey in ["mode", "quantityMode"]:
			if _entry.has(_modeKey) and str(_entry[_modeKey]) not in ["fixed", "random"]:
				Add(findings, LEVEL_WARNING, tableId, rowId, "%s.%s" % [_itemField, _modeKey],
					"应为 fixed 或 random：" + str(_entry[_modeKey]))
		# 最小数量值, 缺省为 1.
		var _minValue: Variant = _entry.get("min", 1)
		# 最大数量值, 缺省与最小数量相同.
		var _maxValue: Variant = _entry.get("max", _minValue)
		if not IsNumber(_minValue) or not IsNumber(_maxValue):
			Add(findings, LEVEL_ERROR, tableId, rowId, _itemField, "数量范围应为数字")
		elif int(_minValue) < 1 or int(_maxValue) < int(_minValue):
			Add(findings, LEVEL_WARNING, tableId, rowId, _itemField, "数量范围应满足 1 <= 最小 <= 最大")



# 校验合成盒类型格列表的条件和阈值.
static func CheckCraftComponents(tableId: String, rowId: String, key: String, value: Variant, indexes: Dictionary, findings: Array) -> void:
	if not (value is Array):
		Add(findings, LEVEL_ERROR, tableId, rowId, key, "应为类型格列表")
		return
	# 收集物品表里实际使用过的类别, 材料类型和符文类型.
	var _used: Dictionary = {"category": {}, "materialType": {}, "runeType": {}}
	# 物品表的行索引.
	var _itemsIndex: Dictionary = indexes.get("items", {})
	# 遍历物品表的每一行.
	for _rawItem in _itemsIndex.values():
		if not (_rawItem is Dictionary):
			continue
		# 遍历需要收集使用情况的属性键.
		for _usedKey in _used.keys():
			# 当前物品在该属性上的取值文本.
			var _itemValue := str((_rawItem as Dictionary).get(str(_usedKey), "")).strip_edges()
			if not _itemValue.is_empty():
				(_used[_usedKey] as Dictionary)[_itemValue] = true
	# 遍历类型格列表的每一项.
	for _index in range((value as Array).size()):
		# 当前类型格原始值.
		var _rawEntry: Variant = (value as Array)[_index]
		# 当前类型格的字段名, 带序号后缀.
		var _slotField := "%s[%d]" % [key, _index + 1]
		if not (_rawEntry is Dictionary):
			Add(findings, LEVEL_ERROR, tableId, rowId, _slotField, "类型格应为对象")
			continue
		# 当前类型格对象.
		var _entry: Dictionary = _rawEntry
		# 类型格里的 match 条件原始值.
		var _matchRaw: Variant = _entry.get("match", {})
		if not (_matchRaw is Dictionary):
			Add(findings, LEVEL_ERROR, tableId, rowId, _slotField + ".match", "match 应为对象")
		elif (_matchRaw as Dictionary).is_empty():
			Add(findings, LEVEL_ERROR, tableId, rowId, _slotField + ".match", "match 不能为空")
		else:
			# 转为字典后的 match 条件.
			var _matchDef: Dictionary = _matchRaw
			# 遍历 match 条件里的每个键.
			for _rawMatchKey in _matchDef.keys():
				# 当前条件键的文本.
				var _matchKey := str(_rawMatchKey)
				if not COMPONENT_MATCH_KEYS.has(_matchKey):
					Add(findings, LEVEL_WARNING, tableId, rowId, _slotField + ".match", "未知条件键：" + _matchKey)
					continue
				if not _used.has(_matchKey):
					continue
				# 当前条件值的文本形式.
				var _matchValue := str(_matchDef[_rawMatchKey]).strip_edges()
				if _matchValue.is_empty():
					Add(findings, LEVEL_WARNING, tableId, rowId, _slotField + ".match", "%s 的值为空" % _matchKey)
				elif not (_used[_matchKey] as Dictionary).has(_matchValue):
					Add(findings, LEVEL_WARNING, tableId, rowId, _slotField + ".match",
						"没有物品使用该 %s 值：%s" % [_matchKey, _matchValue])
		if _entry.has("threshold"):
			# 类型格的品质点数阈值.
			var _threshold: Variant = _entry["threshold"]
			if not IsNumber(_threshold):
				Add(findings, LEVEL_ERROR, tableId, rowId, _slotField + ".threshold", "阈值应为数字")
			elif float(_threshold) < 0.0:
				Add(findings, LEVEL_WARNING, tableId, rowId, _slotField + ".threshold", "阈值不能为负")
		if _entry.has("qualityMin"):
			# 类型格的品质要求档位.
			var _qualityMin: Variant = _entry["qualityMin"]
			if not IsNumber(_qualityMin):
				Add(findings, LEVEL_ERROR, tableId, rowId, _slotField + ".qualityMin", "品质要求应为数字")
			elif int(_qualityMin) < 0 or int(_qualityMin) > 7:
				Add(findings, LEVEL_WARNING, tableId, rowId, _slotField + ".qualityMin",
					"品质要求应在 0~7：" + str(_qualityMin))




# 保留的未知字段检查入口, 当前不做任何事.
static func UnknownKeys(_table: Dictionary, _data: Variant, _findings: Array) -> void:
	return




# 校验物品表的品阶, 下一阶和发放配置.
static func ValidateItems(rows: Array, indexes: Dictionary, findings: Array) -> void:
	# 物品表的行索引.
	var _items: Dictionary = indexes.get("items", {})
	# 遍历物品表的每一行.
	for _row in rows:
		if not (_row is Dictionary):
			continue
		# 当前物品对象.
		var _item: Dictionary = _row
		# 当前物品 id.
		var _itemId := str(_item.get("id", ""))
		# 是否已是最终形态.
		var _final := bool(_item.get("final", false))
		# 下一阶物品 id.
		var _nextId := str(_item.get("next", ""))
		# 当前阶数.
		var _tier := int(_item.get("tier", 0))
		# 最大阶数.
		var _maxTier := int(_item.get("maxTier", 0))
		if _final and not _nextId.is_empty():
			Add(findings, LEVEL_WARNING, "items", _itemId, "next", "最终形态不应再有下一阶")
		if not _final and _nextId.is_empty() and _tier < _maxTier:
			Add(findings, LEVEL_WARNING, "items", _itemId, "next", "非最终形态但没有下一阶")
		if not _nextId.is_empty() and _items.has(_nextId):
			# 下一阶物品对应的行数据.
			var _nextRow: Dictionary = _items[_nextId]
			if str(_nextRow.get("category", "")) != str(_item.get("category", "")):
				Add(findings, LEVEL_WARNING, "items", _itemId, "next", "下一阶类别与当前物品不一致")
			if int(_nextRow.get("tier", 0)) <= _tier:
				Add(findings, LEVEL_WARNING, "items", _itemId, "next", "下一阶的阶数没有提高")
		# 物品附带的发放配置原始值.
		var _grant: Variant = _item.get("grant", {})
		if _grant is Dictionary and not (_grant as Dictionary).is_empty():
			ValidateGrant(_itemId, _item, _grant as Dictionary, indexes, findings)
			
			# 发放配置里的装备部位文本.
			var _slot := str((_grant as Dictionary).get("slot", "")).strip_edges()
			if not _slot.is_empty():
				# 槽位对应的预期装备类型.
				var _expectType := str(SLOT_EQUIP_TYPE.get(_slot, ""))
				# 物品自身配置的装备类型文本.
				var _storedType := str(_item.get("equipType", "")).strip_edges()
				if not _expectType.is_empty() and not _storedType.is_empty() and _storedType != _expectType:
					Add(findings, LEVEL_WARNING, "items", _itemId, "equipType",
						"装备类型与槽位不符：槽位 %s 应为 %s" % [_slot, _expectType])


# 校验物品发放配置的类型, 字段和引用.
static func ValidateGrant(itemId: String, item: Dictionary, grant: Dictionary, indexes: Dictionary, findings: Array) -> void:
	# 当前发放类型.
	var _grantType := str(grant.get("type", ""))
	if not KNOWN_GRANT_TYPES.has(_grantType):
		Add(findings, LEVEL_ERROR, "items", itemId, "grant", "未知发放类型：" + _grantType)
		return
	# 物品自身类别.
	var _category := str(item.get("category", ""))
	if CATEGORY_GRANT.has(_category) and str(CATEGORY_GRANT[_category]) != _grantType:
		Add(findings, LEVEL_WARNING, "items", itemId, "grant", "物品类别与发放类型不一致：%s / %s" % [_category, _grantType])
	# 遍历发放配置里的每个字段键.
	for _key in grant.keys():
		if not GRANT_KEYS.has(str(_key)):
			Add(findings, LEVEL_WARNING, "items", itemId, "grant", "未登记的发放字段：" + str(_key))
	# 当前发放类型必须提供的字段键.
	var _requiredKey := ""
	# 按发放类型确定必须提供的字段键.
	match _grantType:
		"hero":
			_requiredKey = "heroId"
		# 装备发放要求槽位字段.
		"equipment":
			_requiredKey = "slot"
		"skill":
			# 技能发放要求技能 id 字段.
			_requiredKey = "skillId"
		"artifact":
			_requiredKey = "artifactId"
		# 天赋发放要求天赋 id 字段.
		"talent":
			_requiredKey = "talentId"
		"heartMethod":
			# 心法发放要求心法 id 字段.
			_requiredKey = "heartId"
		"buff":
			# 增益发放要求增益 id 字段.
			_requiredKey = "buffId"
	# 缺少必需字段键时报错.
	if not _requiredKey.is_empty() and not grant.has(_requiredKey):
		Add(findings, LEVEL_ERROR, "items", itemId, "grant", "发放类型 %s 缺少 %s" % [_grantType, _requiredKey])
	if _grantType == "buff":
		if not IsNumber(grant.get("durationSeconds")):
			Add(findings, LEVEL_ERROR, "items", itemId, "grant", "增益发放缺少有效时长 duration_seconds")
		elif float(grant.get("durationSeconds")) <= 0.0:
			Add(findings, LEVEL_ERROR, "items", itemId, "grant", "增益时长必须大于 0")
		if not (grant.get("mods", {}) is Dictionary):
			Add(findings, LEVEL_ERROR, "items", itemId, "grant", "增益字段 mods 必须是对象")
	# 遍历所有需要检查引用的发放字段.
	for _key in GRANT_REF_FIELDS.keys():
		if not grant.has(_key):
			continue
		# 当前发放字段对应的目标引用表名.
		var _target := str(GRANT_REF_FIELDS[_key])
		# 当前发放字段的值.
		var _value: Variant = grant[_key]
		# 目标表的行索引.
		var _index: Dictionary = indexes.get(_target, {})
		if _value is Array:
			# 值为数组时逐个检查引用.
			for _raw in (_value as Array):
				if not _index.has(SCHEMA.IdText(_raw)):
					Add(findings, LEVEL_ERROR, "items", itemId, "grant", "%s 引用不存在：%s / %s" % [_key, _target, SCHEMA.IdText(_raw)])
		elif SCHEMA.IdText(_value) not in _index:
			Add(findings, LEVEL_ERROR, "items", itemId, "grant", "%s 引用不存在：%s / %s" % [_key, _target, SCHEMA.IdText(_value)])


# 校验技能表的射程, 效果和消耗配置.
static func ValidateSkills(rows: Array, indexes: Dictionary, findings: Array) -> void:
	# 状态表的行索引.
	var _statuses: Dictionary = indexes.get("statuses", {})
	# 遍历技能表的每一行.
	for _row in rows:
		if not (_row is Dictionary):
			continue
		# 当前技能对象.
		var _skill: Dictionary = _row
		# 当前技能 id.
		var _skillId := str(_skill.get("id", ""))
		# 技能自身等级, 缺省 1, 最低 1 .
		if _skill.has("level"):
			if not IsNumber(_skill["level"]):
				Add(findings, LEVEL_ERROR, "skills", _skillId, "level", "技能等级应为数字")
			elif int(_skill["level"]) < 1:
				Add(findings, LEVEL_WARNING, "skills", _skillId, "level", "技能等级应不小于 1：" + str(_skill["level"]))
		# 最小射程.
		var _minRange := int(_skill.get("minRange", 0))
		# 最大射程.
		var _maxRange := int(_skill.get("maxRange", 9))
		if _minRange > _maxRange:
			Add(findings, LEVEL_WARNING, "skills", _skillId, "minRange", "最小射程大于最大射程")
		if int(_skill.get("maxTargets", 1)) < 1:
			Add(findings, LEVEL_WARNING, "skills", _skillId, "maxTargets", "最大目标数小于 1")
		if str(_skill.get("mode", "")).is_empty() and str(_skill.get("targetMode", "")).is_empty():
			Add(findings, LEVEL_WARNING, "skills", _skillId, "mode", "没有选敌模式")
		# 技能效果列表原始值.
		var _effects: Variant = _skill.get("effects", [])
		if _effects is Array:
			# 遍历技能效果列表的每一项.
			for _rawEffect in (_effects as Array):
				if not (_rawEffect is Dictionary):
					Add(findings, LEVEL_ERROR, "skills", _skillId, "effects", "效果项不是对象")
					continue
				# 当前效果对象.
				var _effect: Dictionary = _rawEffect
				# 规范化后的效果类型.
				var _effectType := NormalizeEffectType(str(_effect.get("type", "")))
				if _effectType.is_empty():
					Add(findings, LEVEL_ERROR, "skills", _skillId, "effects", "效果缺少 type")
					continue
				if not KNOWN_EFFECT_TYPES.has(_effectType):
					Add(findings, LEVEL_WARNING, "skills", _skillId, "effects", "未知效果类型：" + _effectType)
				if _effectType == "status":
					# 状态效果引用的状态 id.
					var _statusId := str(_effect.get("status", ""))
					if _statusId.is_empty():
						Add(findings, LEVEL_ERROR, "skills", _skillId, "effects", "状态效果缺少 status")
					elif not _statuses.has(_statusId):
						Add(findings, LEVEL_ERROR, "skills", _skillId, "effects", "状态引用不存在：" + _statusId)
				if _effect.has("chance") and IsNumber(_effect["chance"]):
					# 当前效果的概率值.
					var _chance := float(_effect["chance"])
					if _chance < 0.0 or _chance > 1.0:
						Add(findings, LEVEL_WARNING, "skills", _skillId, "effects", "概率应在 0~1：" + str(_chance))
				if _effect.has("duration") and IsNumber(_effect["duration"]) and float(_effect["duration"]) < 0.0:
					Add(findings, LEVEL_WARNING, "skills", _skillId, "effects", "持续时间不能为负")
		# 技能消耗列表原始值.
		var _costs: Variant = _skill.get("costs", [])
		if _costs is Array:
			# 遍历消耗列表的每一项.
			for _rawCost in (_costs as Array):
				if not (_rawCost is Dictionary):
					Add(findings, LEVEL_ERROR, "skills", _skillId, "costs", "消耗项不是对象")
					continue
				# 当前消耗对象.
				var _cost: Dictionary = _rawCost
				# 消耗的资源名, 兼容 attribute 字段写法.
				var _resource := str(_cost.get("resource", _cost.get("attribute", "")))
				if not KNOWN_RESOURCES.has(_resource):
					Add(findings, LEVEL_WARNING, "skills", _skillId, "costs", "未知资源类型：" + _resource)
				if _cost.has("amount") and IsNumber(_cost["amount"]) and float(_cost["amount"]) < 0.0:
					Add(findings, LEVEL_WARNING, "skills", _skillId, "costs", "资源消耗不能为负")


# 校验敌人编队表的队长, 队员和波次配置.
static func ValidateEnemies(rows: Array, indexes: Dictionary, findings: Array) -> void:
	# 英雄表的行索引.
	var _heroes: Dictionary = indexes.get("heroes", {})
	# 遍历编队表的每一行.
	for _row in rows:
		if not (_row is Dictionary):
			continue
		# 当前编队对象.
		var _team: Dictionary = _row
		# 当前编队标识, 依次取 tag, name, id.
		var _teamId := str(_team.get("tag", _team.get("name", _team.get("id", ""))))
		# 编队队长引用 id.
		var _leader := SCHEMA.IdText(_team.get("leader", ""))
		if _leader.is_empty():
			Add(findings, LEVEL_ERROR, "enemies", _teamId, "leader", "队长不能为空")
		elif not _heroes.has(_leader):
			Add(findings, LEVEL_ERROR, "enemies", _teamId, "leader", "队长引用不存在：" + _leader)

		# 队员候选列表原始值.
		var _members: Variant = _team.get("members", [])
		if not (_members is Array):
			Add(findings, LEVEL_ERROR, "enemies", _teamId, "members", "队员候选必须是数组")
			_members = []
		# 遍历队员候选列表的每一项.
		for _rawMember in (_members as Array):
			# 当前队员候选的引用 id.
			var _member := SCHEMA.IdText(_rawMember)
			if _member.is_empty():
				Add(findings, LEVEL_ERROR, "enemies", _teamId, "members", "队员引用不能为空")
			elif not _heroes.has(_member):
				Add(findings, LEVEL_ERROR, "enemies", _teamId, "members", "队员引用不存在：" + _member)

		# 队员选择模式.
		var _mode := str(_team.get("memberMode", "fixed"))
		if _mode not in ["fixed", "random"]:
			Add(findings, LEVEL_ERROR, "enemies", _teamId, "memberMode", "队员模式应为 fixed 或 random")
		elif _mode == "random":
			# 随机模式下的最少队员数.
			var _loValue: Variant = _team.get("memberMin", 1)
			# 随机模式下的最多队员数.
			var _hiValue: Variant = _team.get("memberMax", _loValue)
			if not IsNumber(_loValue) or not IsNumber(_hiValue):
				Add(findings, LEVEL_ERROR, "enemies", _teamId, "memberRange", "队员数量范围必须是数字")
			else:
				# 转为整数的最少队员数.
				var _lo := int(_loValue)
				# 转为整数的最多队员数.
				var _hi := int(_hiValue)
				if _lo < 1 or _hi < _lo or _hi > (_members as Array).size():
					Add(findings, LEVEL_ERROR, "enemies", _teamId, "memberRange", "队员数量范围应满足 1 <= 最小 <= 最大 <= 候选数")

		if not (_team.get("waves", []) is Array):
			Add(findings, LEVEL_ERROR, "enemies", _teamId, "waves", "波次必须是数组")


# 校验法器表的效果类型和稀有度.
static func ValidateArtifacts(rows: Array, findings: Array) -> void:
	# 遍历法器表的每一行.
	for _row in rows:
		if not (_row is Dictionary):
			continue
		# 当前法器对象.
		var _artifact: Dictionary = _row
		# 当前法器 id.
		var _artifactId := str(_artifact.get("id", ""))
		# 法器效果配置原始值.
		var _effect: Variant = _artifact.get("effect", {})
		if _effect is Dictionary:
			# 法器效果类型文本.
			var _type := str((_effect as Dictionary).get("type", ""))
			if _type.is_empty():
				Add(findings, LEVEL_ERROR, "artifacts", _artifactId, "effect", "效果缺少 type")
			elif not KNOWN_ARTIFACT_TYPES.has(_type):
				Add(findings, LEVEL_WARNING, "artifacts", _artifactId, "effect", "未知法器效果：" + _type)
			if (_effect as Dictionary).has("value") and not IsNumber((_effect as Dictionary)["value"]):
				Add(findings, LEVEL_ERROR, "artifacts", _artifactId, "effect", "value 不是数字")
		if int(_artifact.get("rarity", 1)) < 1:
			Add(findings, LEVEL_WARNING, "artifacts", _artifactId, "rarity", "稀有度小于 1")


# 校验心法表的节点上限和节点池.
static func ValidateHeartMethods(rows: Array, findings: Array) -> void:
	# 遍历心法表的每一行.
	for _row in rows:
		if not (_row is Dictionary):
			continue
		# 当前心法对象.
		var _heart: Dictionary = _row
		# 当前心法 id.
		var _heartId := str(_heart.get("id", ""))
		if int(_heart.get("maxNodes", 1)) < 1:
			Add(findings, LEVEL_WARNING, "heartMethods", _heartId, "maxNodes", "节点上限小于 1")
		# 心法节点池原始值.
		var _pool: Variant = _heart.get("nodePool", [])
		if not (_pool is Array):
			continue
		# 遍历节点池的每一项.
		for _rawNode in (_pool as Array):
			if not (_rawNode is Dictionary):
				Add(findings, LEVEL_ERROR, "heartMethods", _heartId, "nodePool", "节点项不是对象")
				continue
			# 当前节点对象.
			var _node: Dictionary = _rawNode
			if str(_node.get("effect", "")).is_empty():
				Add(findings, LEVEL_ERROR, "heartMethods", _heartId, "nodePool", "节点缺少 effect")
			if _node.has("value") and not IsNumber(_node["value"]):
				Add(findings, LEVEL_ERROR, "heartMethods", _heartId, "nodePool", "节点 value 不是数字")


# 校验天赋树表的档位, 节点 id 和重复情况.
static func ValidateTalentTrees(rows: Array, aliases: Dictionary, findings: Array) -> void:
	# 天赋树表的 schema 定义.
	var _table := SCHEMA.GetTable("talentTrees")
	# 天赋节点表的别名集合.
	var _nodeKeys: Dictionary = aliases.get("talentNodes", {})
	# 遍历天赋树表的每一行.
	for _row in rows:
		if not (_row is Dictionary):
			continue
		# 当前天赋树对象.
		var _tree: Dictionary = _row
		# 当前天赋树 id.
		var _treeId := SCHEMA.RowId(_table, _tree)
		# 天赋树档位列表原始值.
		var _nodes: Variant = _tree.get("nodes", [])
		if not (_nodes is Array):
			continue
		# 记录已出现过的激活等级.
		var _levels: Dictionary = {}
		# 遍历档位列表的每一项.
		for _raw in (_nodes as Array):
			if not (_raw is Dictionary):
				Add(findings, LEVEL_ERROR, "talentTrees", _treeId, "nodes", "档位行应为对象")
				continue
			# 当前档位对象.
			var _tier: Dictionary = _raw
			# 当前档位的激活等级.
			var _level := int(_tier.get("level", 0))
			if _level < 1:
				Add(findings, LEVEL_ERROR, "talentTrees", _treeId, "nodes", "激活等级应为正整数")
			if _levels.has(_level):
				Add(findings, LEVEL_WARNING, "talentTrees", _treeId, "nodes", "激活等级重复：%d" % _level)
			_levels[_level] = true
			# 当前档位的节点 id 列表.
			var _ids: Variant = _tier.get("nodeIds", [])
			if not (_ids is Array):
				Add(findings, LEVEL_ERROR, "talentTrees", _treeId, "nodes", "nodeIds 应为数组")
				continue
			if (_ids as Array).size() > 5:
				Add(findings, LEVEL_WARNING, "talentTrees", _treeId, "nodes", "一行超过 5 个节点")
			# 本档位内已出现过的节点 id.
			var _seen: Dictionary = {}
			# 遍历本档位的节点 id 列表.
			for _rawId in (_ids as Array):
				# 当前节点 id 文本.
				var _nodeId := SCHEMA.IdText(_rawId)
				# 空节点 id 报错并跳过.
				if _nodeId.is_empty():
					Add(findings, LEVEL_ERROR, "talentTrees", _treeId, "nodes", "存在空节点 ID")
					continue
				if _seen.has(_nodeId):
					Add(findings, LEVEL_WARNING, "talentTrees", _treeId, "nodes", "同一档重复节点：" + _nodeId)
					continue
				_seen[_nodeId] = true
				if not _nodeKeys.has(_nodeId):
					Add(findings, LEVEL_ERROR, "talentTrees", _treeId, "nodes", "节点不存在：talentNodes / " + _nodeId)


# 校验采集节点表的产出模式, 概率和数量.
static func ValidateGatherNodes(tableId: String, rows: Array, indexes: Dictionary, findings: Array) -> void:
	# 遍历采集节点表的每一行.
	for _row in rows:
		if not (_row is Dictionary):
			continue
		# 当前采集节点对象.
		var _node: Dictionary = _row
		# 当前采集节点 id.
		var _rowId := str(_node.get("id", ""))
		# 节点产出模式.
		var _mode := str(_node.get("mode", "fixed"))
		if _mode not in ["fixed", "random"]:
			Add(findings, LEVEL_ERROR, tableId, _rowId, "mode", "产出模式应为 fixed 或 random")
		# 节点产出列表原始值.
		var _outputs: Variant = _node.get("outputs", [])
		if not (_outputs is Array) or (_outputs as Array).is_empty():
			Add(findings, LEVEL_ERROR, tableId, _rowId, "outputs", "至少配置一项产出")
			continue
		# 遍历节点产出列表的每一项.
		for _output in _outputs:
			if not (_output is Dictionary):
				Add(findings, LEVEL_ERROR, tableId, _rowId, "outputs", "产出项应为对象")
				continue
			# 当前产出项对象.
			var _entry: Dictionary = _output
			CheckRef(tableId, _rowId, "outputs", SCHEMA.IdText(_entry.get("item", "")), "items", false, indexes, findings)
			# 当前产出项的出现概率.
			var _chance := float(_entry.get("chance", 1.0))
			if _chance < 0.0 or _chance > 1.0:
				Add(findings, LEVEL_WARNING, tableId, _rowId, "outputs", "出现概率应在 0~1")
			if str(_entry.get("quantityMode", "fixed")) not in ["fixed", "random"]:
				Add(findings, LEVEL_ERROR, tableId, _rowId, "outputs", "数量模式应为 fixed 或 random")
			# 当前产出项的最小数量.
			var _minQty := int(_entry.get("min", 1))
			# 当前产出项的最大数量.
			var _maxQty := int(_entry.get("max", _minQty))
			if _minQty < 1 or _maxQty < _minQty:
				Add(findings, LEVEL_ERROR, tableId, _rowId, "outputs", "数量范围应满足 1 <= 最小 <= 最大")


# 校验词条表的触发时机, 附加技能和部位.
static func ValidateAffixes(rows: Array, indexes: Dictionary, findings: Array) -> void:
	# 技能表的行索引.
	var _skills: Dictionary = indexes.get("skills", {})
	# 遍历词条表的每一行.
	for _row in rows:
		if not (_row is Dictionary):
			continue
		# 当前词条对象.
		var _affix: Dictionary = _row
		# 当前词条 id.
		var _affixId := str(_affix.get("id", ""))
		# 触发时机原始值.
		var _triggerVariant: Variant = _affix.get("trigger", "")
		if not (_triggerVariant is String):
			Add(findings, LEVEL_ERROR, "affixes", _affixId, "trigger", "触发时机应为字符串")
			continue
		# 去掉首尾空白的触发时机文本.
		var _trigger := str(_triggerVariant).strip_edges()
		# 附加技能列表原始值.
		var _skillsVariant: Variant = _affix.get("skills", [])
		if not (_skillsVariant is Array):
			Add(findings, LEVEL_ERROR, "affixes", _affixId, "skills", "附加技能应为列表")
			continue
		# 转为数组的附加技能列表.
		var _skillRows: Array = _skillsVariant
		# 词条的属性加成对象.
		var _mods: Dictionary = _affix.get("mods", {}) as Dictionary
		if _skillRows.is_empty() and _mods.is_empty():
			Add(findings, LEVEL_WARNING, "affixes", _affixId, "mods", "词条没有属性加成也没有附加技能")
		# 遍历附加技能列表的每一项.
		for _rawSkill in _skillRows:
			if not (_rawSkill is Dictionary):
				Add(findings, LEVEL_ERROR, "affixes", _affixId, "skills", "附加技能行应为对象")
				continue
			# 当前附加技能对象.
			var _skillRow: Dictionary = _rawSkill
			# 当前附加技能引用的技能 id.
			var _skillId := SCHEMA.IdText(_skillRow.get("skillId", ""))
			if _skillId.is_empty():
				Add(findings, LEVEL_ERROR, "affixes", _affixId, "skills", "附加技能缺少 skillId")
			elif not _skills.has(_skillId):
				Add(findings, LEVEL_ERROR, "affixes", _affixId, "skills", "技能引用不存在：" + _skillId)
			if _skillRow.has("chance") and IsNumber(_skillRow["chance"]):
				# 当前附加技能的触发几率.
				var _skillChance := float(_skillRow["chance"])
				if _skillChance < 0.0 or _skillChance > 1.0:
					Add(findings, LEVEL_WARNING, "affixes", _affixId, "skills", "技能触发几率应在 0~1：" + str(_skillChance))
			if _skillRow.has("level"):
				if not IsNumber(_skillRow["level"]):
					Add(findings, LEVEL_ERROR, "affixes", _affixId, "skills", "技能等级应为数字")
				elif int(_skillRow["level"]) < 1:
					Add(findings, LEVEL_WARNING, "affixes", _affixId, "skills", "技能等级应不小于 1：" + str(_skillRow["level"]))
		if not _skillRows.is_empty() and not KNOWN_TRIGGER_TYPES.has(_trigger):
			Add(findings, LEVEL_ERROR, "affixes", _affixId, "trigger", "有附加技能时触发时机应为 attack 或 hit")
		# 词条绑定的装备部位文本.
		var _slot := str(_affix.get("slot", "")).strip_edges()
		if not _slot.is_empty() and not ENCHANT_SLOTS.has(_slot):
			Add(findings, LEVEL_ERROR, "affixes", _affixId, "slot", "装备部位无效")
		if _slot.is_empty() and not _trigger.is_empty():
			Add(findings, LEVEL_WARNING, "affixes", _affixId, "trigger", "散装词条不绑定部位，触发时机只在附魔用法下生效")



# 校验场景物体表的物体键非空和唯一性.
static func ValidateSceneObjects(table: Dictionary, rows: Array, findings: Array) -> void:
	# 记录已占用的场景物体键及占用行名.
	var _seen: Dictionary = {}
	# 遍历场景物体表的每一行原始值.
	for _raw in rows:
		if not (_raw is Dictionary):
			continue
		# 当前场景物体对象.
		var _row: Dictionary = _raw
		# 当前场景物体行 id.
		var _rowId := SCHEMA.RowId(table, _row)
		# 去掉首尾空白的场景物体键.
		var _massKey := str(_row.get("worldKey", "")).strip_edges()
		# 空物体键报错并跳过.
		if _massKey.is_empty():
			Add(findings, LEVEL_ERROR, "sceneObjects", _rowId, "worldKey", "场景物体键为空")
			continue
		if _seen.has(_massKey):
			Add(findings, LEVEL_WARNING, "sceneObjects", _rowId, "worldKey",
				"场景物体键重复：%s 已由「%s」占用，这一行只会盖掉它的立绘，红格不生效"
					% [_massKey, str(_seen[_massKey])])
			continue
		_seen[_massKey] = str(_row.get("name", "")).strip_edges()


# 校验配方表的消耗材料名和数值.
static func ValidateRecipes(rows: Array, findings: Array) -> void:
	# 遍历配方表的每一行.
	for _row in rows:
		if not (_row is Dictionary):
			continue
		# 当前配方对象.
		var _recipe: Dictionary = _row
		# 当前配方 id.
		var _recipeId := str(_recipe.get("id", ""))
		# 配方消耗配置原始值.
		var _cost: Variant = _recipe.get("cost", {})
		if not (_cost is Dictionary):
			continue
		# 遍历消耗配置里的每个材料键.
		for _key in (_cost as Dictionary).keys():
			if str(_key) != "enchantDust":
				Add(findings, LEVEL_WARNING, "enchantRecipes", _recipeId, "cost", "未知消耗材料：" + str(_key))
			if IsNumber((_cost as Dictionary)[_key]) and float((_cost as Dictionary)[_key]) < 0.0:
				Add(findings, LEVEL_WARNING, "enchantRecipes", _recipeId, "cost", "消耗不能为负")


# 校验战斗规则表的概率范围和防御公式.
static func ValidateCombatRules(rules: Dictionary, findings: Array) -> void:
	# 战斗规则 id.
	var _ruleId := str(rules.get("id", ""))
	CheckRange(findings, "combatRules", _ruleId, rules, "minHitRate", "maxHitRate", "命中率")
	CheckRange(findings, "combatRules", _ruleId, rules, "minCritRate", "maxCritRate", "暴击率")
	# 遍历需要检查 0 到 1 范围的概率和比例键.
	for _key in ["counterChance", "comboChanceBase", "comboChanceStep", "comboChanceMin", "reactChance", "comboMinRatio", "skillLevelBonus"]:
		if rules.has(_key) and IsNumber(rules[_key]):
			# 当前键对应的数值.
			var _value := float(rules[_key])
			if _value < 0.0 or _value > 1.0:
				Add(findings, LEVEL_WARNING, "combatRules", _ruleId, _key, "概率/比例应在 0~1：" + str(_value))
	if int(rules.get("maxCombo", 1)) < 1:
		Add(findings, LEVEL_WARNING, "combatRules", _ruleId, "maxCombo", "最大连击段数小于 1")
	if str(rules.get("defenseMode", "")).to_lower() not in ["divide", "subtract"]:
		Add(findings, LEVEL_WARNING, "combatRules", _ruleId, "defenseMode", "未知防御公式：" + str(rules.get("defenseMode", "")))


# 校验掉落表的池条目和物品引用.
static func ValidateLoot(loot: Dictionary, indexes: Dictionary, findings: Array) -> void:
	# 物品表的行索引.
	var _items: Dictionary = indexes.get("items", {})
	# 遍历掉落表的每个掉落池键.
	for _poolKey in loot.keys():
		# 当前掉落池名.
		var _poolName := str(_poolKey)
		# 当前掉落池的条目列表原始值.
		var _entries: Variant = loot[_poolKey]
		if not (_entries is Array):
			continue
		if (_entries as Array).is_empty():
			Add(findings, LEVEL_WARNING, "loot", _poolName, "", "掉落池为空")
			continue
		# 池里是否出现固定文本条目.
		var _hasStrings := false
		# 池里是否出现权重对象条目.
		var _hasDicts := false
		# 遍历掉落池的每个条目.
		for _rawEntry in (_entries as Array):
			if _rawEntry is String:
				_hasStrings = true
				# 文本条目的物品 id.
				var _itemId := str(_rawEntry)
				if not _items.has(_itemId):
					Add(findings, LEVEL_ERROR, "loot", _poolName, "", "物品引用不存在：" + _itemId)
			elif _rawEntry is Dictionary:
				_hasDicts = true
				# 当前权重对象条目.
				var _entry: Dictionary = _rawEntry
				# 权重条目的物品 id.
				var _itemId := str(_entry.get("id", ""))
				# 缺少 id 或引用不存在时报错.
				if _itemId.is_empty():
					Add(findings, LEVEL_ERROR, "loot", _poolName, "", "掉落项缺少 id")
				elif not _items.has(_itemId):
					Add(findings, LEVEL_ERROR, "loot", _poolName, "", "物品引用不存在：" + _itemId)
				# 权重必须是不小于 1 的整数.
				if _entry.has("weight") and IsNumber(_entry["weight"]) and int(_entry["weight"]) < 1:
					Add(findings, LEVEL_WARNING, "loot", _poolName, "", "权重小于 1：" + _itemId)
			else:
				Add(findings, LEVEL_ERROR, "loot", _poolName, "", "掉落项既不是 ID 也不是对象")
		if _hasStrings and _hasDicts:
			Add(findings, LEVEL_WARNING, "loot", _poolName, "", "同一池混用固定条目与权重条目")


# 校验地图表的起点范围和节点引用.
static func ValidateMaps(rows: Array, indexes: Dictionary, findings: Array) -> void:
	# 遍历地图表的每一行.
	for _row in rows:
		if not (_row is Dictionary):
			continue
		# 当前地图对象.
		var _mapData: Dictionary = _row
		# 当前地图 id.
		var _mapId := str(_mapData.get("id", ""))
		# 地图宽度.
		var _width := int(_mapData.get("width", 0))
		# 地图高度.
		var _height := int(_mapData.get("height", 0))
		# 地图起点坐标原始值.
		var _start: Variant = _mapData.get("start", [])
		if _start is Array and (_start as Array).size() == 2 and _width > 0 and _height > 0:
			# 地图总格数.
			var _cellCount := _width * _height
			# 遍历起点坐标的每个分量.
			for _raw in (_start as Array):
				if IsNumber(_raw) and (int(_raw) < 0 or int(_raw) >= _cellCount):
					Add(findings, LEVEL_WARNING, "maps", _mapId, "start", "起点格超出网格范围")
					break
		# 地图节点列表原始值.
		var _nodes: Variant = _mapData.get("nodes", [])
		if not (_nodes is Array):
			continue
		# 已登记的节点 id 集合.
		var _nodeIds: Dictionary = {}
		# 第一遍遍历节点列表, 收集并检查 id 重复.
		for _rawNode in (_nodes as Array):
			if _rawNode is Dictionary:
				# 当前节点 id 文本.
				var _nodeId := str((_rawNode as Dictionary).get("id", ""))
				if _nodeId.is_empty():
					Add(findings, LEVEL_ERROR, "maps", _mapId, "nodes", "节点缺少 id")
				elif _nodeIds.has(_nodeId):
					Add(findings, LEVEL_ERROR, "maps", _mapId, "nodes", "节点重复 id：" + _nodeId)
				else:
					_nodeIds[_nodeId] = true
		# 第二遍遍历节点列表, 检查 next 引用.
		for _rawNode in (_nodes as Array):
			if not (_rawNode is Dictionary):
				continue
			# 当前节点对象.
			var _node: Dictionary = _rawNode
			# 当前节点 id.
			var _nodeId := str(_node.get("id", ""))
			# 节点 next 列表原始值.
			var _nextList: Variant = _node.get("next", [])
			if _nextList is Array:
				# 遍历节点 next 列表的每个引用.
				for _rawNext in (_nextList as Array):
					if not _nodeIds.has(str(_rawNext)):
						Add(findings, LEVEL_ERROR, "maps", _mapId, "nodes", "节点 %s 的 next 引用不存在：%s" % [_nodeId, str(_rawNext)])


# 校验外部 JSON 文件里对表数据的引用.
static func ValidateExternal(_tables: Dictionary, indexes: Dictionary, baseDir: String, findings: Array) -> void:
	# 读取外部地图图数据文件.
	var _graphMaps := ReadExternal(baseDir, "graph_maps.json")
	if _graphMaps is Array:
		# 遍历外部地图列表的每一项.
		for _rawMap in (_graphMaps as Array):
			if not (_rawMap is Dictionary):
				continue
			# 当前地图对象.
			var _mapData: Dictionary = _rawMap
			# 当前地图 id.
			var _mapId := str(_mapData.get("id", ""))
			CheckExternalRef(findings, "graphMaps", _mapId, "loot", str(_mapData.get("loot", "")), "loot", indexes)
			# 地图 Boss 掉落池列表原始值.
			var _bossPool: Variant = _mapData.get("bossPool", [])
			if _bossPool is Array:
				# 遍历 Boss 掉落池列表的每一项.
				for _rawEnemy in (_bossPool as Array):
					CheckExternalRef(findings, "graphMaps", _mapId, "bossPool", str(_rawEnemy), "enemies", indexes)
			# 地图怪物名单列表原始值.
			var _roster: Variant = _mapData.get("monsterRoster", [])
			if _roster is Array:
				# 遍历怪物名单列表的每一项.
				for _rawMonster in (_roster as Array):
					if _rawMonster is Dictionary:
						CheckExternalRef(findings, "graphMaps", _mapId, "monsterRoster", str((_rawMonster as Dictionary).get("id", "")), "enemies", indexes)
	# 读取外部节点类型数据文件.
	var _nodeTypes := ReadExternal(baseDir, "node_types.json")
	if _nodeTypes is Array:
		# 遍历节点类型列表的每一项.
		for _rawType in (_nodeTypes as Array):
			if not (_rawType is Dictionary):
				continue
			# 当前节点类型对象.
			var _nodeType: Dictionary = _rawType
			# 当前节点类型 id.
			var _typeId := str(_nodeType.get("id", ""))
			# 节点参数对象原始值.
			var _params: Variant = _nodeType.get("params", {})
			if not (_params is Dictionary):
				continue
			# 转为字典后的节点参数.
			var _paramsData: Dictionary = _params
			if _paramsData.has("rewardTable"):
				CheckExternalRef(findings, "nodeTypes", _typeId, "params.reward_table", str(_paramsData["rewardTable"]), "loot", indexes)
			if _paramsData.get("rewardTables") is Array:
				# 遍历奖励表列表的每个奖励池名.
				for _rawPool in (_paramsData["rewardTables"] as Array):
					CheckExternalRef(findings, "nodeTypes", _typeId, "params.reward_tables", str(_rawPool), "loot", indexes)


# 校验外部文件里的单个引用是否存在于目标表索引.
static func CheckExternalRef(findings: Array, table: String, row: String, field: String, refId: String, target: String, indexes: Dictionary) -> void:
	refId = SCHEMA.IdText(refId)
	if refId.is_empty():
		return
	# 目标表的行索引.
	var _index: Dictionary = indexes.get(target, {})
	if not _index.has(refId):
		Add(findings, LEVEL_WARNING, table, row, field, "引用不存在：%s / %s" % [target, refId])


# 读取外部 JSON 文件, 不存在或解析失败时返回空.
static func ReadExternal(baseDir: String, fileName: String) -> Variant:
	# 外部文件的完整路径.
	var _path := baseDir.path_join(fileName)
	if not FileAccess.file_exists(_path):
		return null
	# 用于解析外部 JSON 的解析器.
	var _parsed := JSON.new()
	if _parsed.parse(FileAccess.get_file_as_string(_path)) != OK:
		return null
	return _parsed.data


# 校验数值对象里下限不大于上限.
static func CheckRange(findings: Array, table: String, row: String, data: Dictionary, lowKey: String, highKey: String, label: String) -> void:
	if not data.has(lowKey) or not data.has(highKey):
		return
	if not IsNumber(data[lowKey]) or not IsNumber(data[highKey]):
		return
	if float(data[lowKey]) > float(data[highKey]):
		Add(findings, LEVEL_WARNING, table, row, lowKey, "%s下限大于上限" % label)


# 把效果类型文本规范化成已知的驼峰写法.
static func NormalizeEffectType(rawType: String) -> String:
	# 转小写并把空格换成下划线后的规范化文本.
	var _normalized := rawType.to_lower().replace(" ", "_")
	# 把旧写法映射到标准驼峰类型名.
	match _normalized:
		# 真实伤害类型.
		"truedamage":
			return "trueDamage"
		# 恢复资源类型.
		"restoreresource":
			return "restoreResource"
		# 汲取资源类型.
		"drainresource":
			return "drainResource"
		# 修改属性类型.
		"modifyattribute":
			return "modifyAttribute"
		# 施加状态类型.
		"applystatus":
			return "status"
	# 其他类型原样返回.
	return _normalized


# 判断值是否是整数或浮点数.
static func IsNumber(value: Variant) -> bool:
	return value is int or value is float
