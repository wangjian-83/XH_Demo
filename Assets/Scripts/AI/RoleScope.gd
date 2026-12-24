extends RefCounted

# 角色范围名单（受控角色 / NPC / 怪 / 精英）与目标类别（tag）的只读来源：
# 全部从数据表汇总，代码不点名具体 NPC、怪或角色；编辑器下拉、条件/动作取对象都用这一份。
# 身份键 = 表行 int id 的文本（ConstDefine.IdText）；name 是显示名，tag 是旧字符串标识（不参与索引）。
# 角色表 id 在 1001 号段，人物表 id 在 1.. 号段，两类不重号，四类共用一份唯一 id。

const DATA_DIR := "res://Assets/Config/data/"

# 可选的目标类别（tag）: value 写进节点参数，label 给编辑器显示 .
const TAG_ROWS := [
	{"value": "player", "label": "玩家角色"},
	{"value": "npc", "label": "居民"},
	{"value": "monster", "label": "怪"},
	{"value": "elite", "label": "精英怪"},
	{"value": "enemy", "label": "敌人"},
]


# 读表（JSON 数组），读不到给空数组 .
static func Rows(fileName: String) -> Array:
	var _path := DATA_DIR + fileName
	if not FileAccess.file_exists(_path):
		return []
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
	return _parsed if _parsed is Array else []


# 全部范围身份：{id, key, name, tag, kind, tags, duplicate} .
# key = IdText(id)；受控角色 = 角色表没配 dailyAi 的行；NPC = 人物表；怪/精英 = 角色表配了 dailyAi 的敌方角色（同名多只共享同一 id/身份）.
static func Roles() -> Array:
	var _out: Array = []
	var _seen: Dictionary = {}
	# 受控角色（玩家角色）：唯一身份
	for _raw in Rows("heroes.json"):
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		if str(_row.get("dailyAi", "")).strip_edges().is_empty():
			continue
		_appendRole(_out, _seen, _row, "player", ["player"], false)
	# NPC（人物表）：唯一身份
	for _raw in Rows("npcs.json"):
		if not (_raw is Dictionary):
			continue
		_appendRole(_out, _seen, _raw, "npc", ["npc"], false)
	# 怪 / 精英：角色表里配了 dailyAi 的敌方角色，同名多只共享同一身份（id）
	for _raw in Rows("heroes.json"):
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		if str(_row.get("dailyAi", "")).strip_edges().is_empty():
			continue
		_appendRole(_out, _seen, _row, "monster", ["monster", "enemy"], true)
	return _out


# 往结果追加一行角色（id 是 int，key 用 IdText 归一；缺 id/name 跳过）
static func _appendRole(out: Array, seen: Dictionary, row: Dictionary, kind: String,
		tags: Array, duplicate: bool) -> bool:
	var _idText := ConstDefine.IdText(row.get("id", ""))
	if _idText.is_empty():
		return false
	var _seenKey := kind + ":" + _idText
	if seen.has(_seenKey):
		return false
	seen[_seenKey] = true
	var _name := str(row.get("name", "")).strip_edges()
	if _name.is_empty():
		_name = _idText
	out.append({"id": int(row.get("id", 0)), "key": _idText, "name": _name,
		"label": _name, "tag": str(row.get("tag", "")), "kind": kind,
		"tags": tags, "duplicate": duplicate})
	return true


# 角色名/tag → 角色表 int id 文本 的缓存（数据表不改，运行期查一次）
static var _heroIdCache: Dictionary = {}


# 角色名 → 角色表 int id 的文本（IdText）；查不到返回空串 .
static func HeroIdOfName(displayName: String) -> String:
	var _wanted := displayName.strip_edges()
	if _wanted.is_empty():
		return ""
	if _heroIdCache.is_empty():
		for _raw in Rows("heroes.json"):
			if not (_raw is Dictionary):
				continue
			var _row: Dictionary = _raw
			var _idText := ConstDefine.IdText(_row.get("id", ""))
			if _idText.is_empty():
				continue
			var _name := str(_row.get("name", "")).strip_edges()
			if not _name.is_empty():
				_heroIdCache[_name] = _idText
			var _tag := str(_row.get("tag", "")).strip_edges()
			if not _tag.is_empty() and not _heroIdCache.has(_tag):
				_heroIdCache[_tag] = _idText
	return str(_heroIdCache.get(_wanted, ""))


# 范围身份下拉选项（数据选择器格式），首项留空 .
static func Options(emptyLabel: String = "（留空 = 未指定）") -> Array:
	var _out: Array = [{"value": "", "label": emptyLabel}]
	for _raw in Roles():
		var _role: Dictionary = _raw
		_out.append({"value": str(_role.get("key", "")),
			"label": "%s（%s）" % [str(_role.get("name", "")), KindLabel(str(_role.get("kind", "")))]})
	return _out


# 目标类别（tag）选项 .
static func TagOptions() -> Array:
	var _out: Array = []
	for _raw in TAG_ROWS:
		_out.append((_raw as Dictionary).duplicate(true))
	return _out


# 身份键查显示名，查不到回退键本身 .
static func LabelOf(key: String) -> String:
	var _wanted := ConstDefine.IdText(key)
	for _raw in Roles():
		if str((_raw as Dictionary).get("key", "")) == _wanted:
			return str((_raw as Dictionary).get("name", key))
	return key


# 种类的中文名 .
static func KindLabel(kind: String) -> String:
	match kind:
		"player":
			return "玩家角色"
		"npc":
			return "居民"
		"monster":
			return "怪/精英"
		"elite":
			return "精英怪"
	return kind
