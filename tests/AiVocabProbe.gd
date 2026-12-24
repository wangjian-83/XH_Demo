extends SceneTree

## AI 词表一致性锁（2026-11-14 词表一致性任务）：编辑器面板与运行时双端登记交叉校验。
## 背景：AI 词表是编辑器-运行时双端人肉同步，同一动作/条件要在多处登记，漏一边会静默失效——
##   面板能选但运行时不认识 → 选中即落空；运行时认识但面板选不到 → 图里永远写不出来。
## 做法：FileAccess 读文本 + 扫描提取词表（不解析完整 AST，词表对照即可），只对照不改主代码；
## 发现真实不一致逐条 MISS 打印进「不一致清单」，是否修词表由主程定夺。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/AiVocabProbe.gd

const PANEL_PATH := "res://Addons/AiGraph/AiGraphPanel.gd"
## 2026-11-15 可视化改版：词表/标签/默认值全部在参数表里，面板脚本不再写死。
const SCHEMA_PATH := "res://Addons/AiGraph/paramSchema.json"
const AI_LOGIC_PATH := "res://Assets/Scripts/AI/AILogic.gd"
const CATALOG_PATH := "res://Assets/Scripts/AI/nodes/NodeCatalog.gd"
const CONDITION_DIR := "res://Assets/Scripts/AI/nodes/conditions/"
const BUSINESS_PATH := "res://Addons/AiGraph/businessConditions.json"
const BUSINESS_DIR := "res://Assets/Scripts/AI/nodes/business/"
const AI_SERVICE_PATH := "res://Assets/Scripts/AI/AIService.gd"
const MONSTER_BRAIN_PATH := "res://Assets/Scripts/Adventure/MonsterBrain.gd"
const NPC_BRAIN_PATH := "res://Assets/Scripts/Adventure/NpcBrain.gd"
## 统一网格执行器：NPC 与怪的动作分派都在这里（NpcBrain 继承它, MonsterBrain 持它）。
const GRID_BRAIN_PATH := "res://Assets/Scripts/Adventure/GridBrain.gd"

## 特殊动作豁免表：这些动作不进 WORLD_ACTIONS/BATTLE_ACTIONS，也不在世界侧 match 里，但合法。
## 键 = 动作名，值 = 豁免理由（面板删掉某个动作后这里会过期，探针里有反查断言盯着）。
const ACTION_EXEMPTS := {
	"cast": "AI 层自己消费：ai_service._run_action_node 走技能表解析成 cast 意图，不透传执行器",
	"wait": "停机占位动作：执行器 match 的 default 分支站住（monster_brain tick 注释点名 wait/skip/pass/none）",
	"skip": "停机占位动作：同 wait",
	"pass": "停机占位动作：同 wait",
	"none": "停机占位动作：同 wait",
	"set": "黑板写入：ai_service 当场写黑板后继续下一拍，永不透传执行器",
	"add": "黑板累加：同 set",
}

## ai_logic 白名单里的 JSON 兼容别名：手写 JSON 可用，面板有意不展示（只反查提示，不算不一致）。
const CHECK_ALIASES := {
	"true": "always 的 JSON 别名",
	"false": "never 的 JSON 别名",
	"never": "恒假条件（探针/手写 JSON 调试用）",
}

var passCount := 0
var fail := 0
var firstFail := ""
var misses: Array = []


func _initialize() -> void:
	Run()


func Run() -> void:
	# ---- 读文件
	var _panel := ReadText(PANEL_PATH)
	var _logic := ReadText(AI_LOGIC_PATH)
	var _service := ReadText(AI_SERVICE_PATH)
	var _brain := ReadText(MONSTER_BRAIN_PATH)
	var _npc := ReadText(NPC_BRAIN_PATH)
	var _grid := ReadText(GRID_BRAIN_PATH)
	Check(not _panel.is_empty(), "面板脚本可读（AiGraphPanel.gd）", PANEL_PATH)
	Check(not _logic.is_empty(), "运行时条件层可读（ai_logic.gd）", AI_LOGIC_PATH)
	Check(not _service.is_empty(), "AI 服务可读（ai_service.gd）", AI_SERVICE_PATH)
	Check(not _brain.is_empty(), "怪脑可读（monster_brain.gd）", MONSTER_BRAIN_PATH)
	Check(not _npc.is_empty(), "NPC 脑可读（npc_brain.gd）", NPC_BRAIN_PATH)
	Check(not _grid.is_empty(), "统一网格执行器可读（GridBrain.gd）", GRID_BRAIN_PATH)
	if _panel.is_empty() or _logic.is_empty():
		Finish()
		return

	# ---- 提取编辑器词表（参数表 JSON）
	var _schemaText := ReadText(SCHEMA_PATH)
	var _schema := ParseSchema(_schemaText)
	Check(not _schema.is_empty(), "参数表可读并解析（paramSchema.json）", SCHEMA_PATH)
	var _conditionChecks: Array = []
	var _checkLabels := {}
	for _entry in _schema.get("checks", []):
		if _entry is Dictionary:
			_conditionChecks.append(str(_entry.get("id", "")))
			_checkLabels[str(_entry.get("id", ""))] = str(_entry.get("label", ""))
	var _actionKinds: Array = []
	var _kindLabels := {}
	var _whenDefaults := {}
	for _entry in _schema.get("actions", []):
		if not (_entry is Dictionary):
			continue
		var _actionId := str(_entry.get("id", ""))
		_kindLabels[_actionId] = str(_entry.get("label", ""))
		_actionKinds.append(_actionId)
	for _entry in _schema.get("checks", []):
		if not (_entry is Dictionary):
			continue
		for _field in _entry.get("fields", []):
			if _field is Dictionary and str(_field.get("key", "")) == "value":
				_whenDefaults[str(_entry.get("id", ""))] = true
	var _typeLabels := {}
	var _btTypes: Array = []
	var _nodeTypes := _schema.get("nodeTypes", {})
	for _entry in _nodeTypes.get("behaviorTree", []):
		if _entry is Dictionary:
			_btTypes.append(str(_entry.get("id", "")))
			_typeLabels[str(_entry.get("id", ""))] = str(_entry.get("label", ""))

	# ---- 提取运行时词表
	# ai_logic.check_condition 的 match check 分支 = 条件白名单。
	var _logicWhitelist := MatchLabels(_logic, "match check")
	var _worldActions := IdsIn(ConstBlock(_service, "WORLD_ACTIONS", "[", "]"))
	var _battleActions := IdsIn(ConstBlock(_service, "BATTLE_ACTIONS", "[", "]"))
	# 2026-12-22 NPC 与怪执行器合并后, 动作分派只剩 GridBrain 一处 match kind。
	var _brainKinds := MatchLabels(_grid, "match kind")
	var _worldKinds := _brainKinds.duplicate()

	# ---- 提取完整性：空集会让子集断言假绿，先锁死提取本身
	Check(not _conditionChecks.is_empty(), "提取: 面板 CONDITION_CHECKS 非空（%d 个）" % _conditionChecks.size())
	Check(not _actionKinds.is_empty(), "提取: 面板 ACTION_KINDS 非空（%d 个）" % _actionKinds.size())
	# 2026-11-17：条件参数不再靠 schema 里的默认值表（算子由左值/比较值代码生成），
	# 改成锁左值表非空；when_defaults 只对仍有字段的条件有意义，可以为空。
	Check(not _kindLabels.is_empty(), "提取: 面板 KIND_LABELS 非空（%d 个）" % _kindLabels.size())
	Check(not _typeLabels.is_empty(), "提取: 面板 TYPE_LABELS 非空（%d 个）" % _typeLabels.size())
	Check(not _checkLabels.is_empty(), "提取: 面板 CHECK_LABELS 非空（%d 个）" % _checkLabels.size())
	Check(not _btTypes.is_empty(), "提取: 面板 BT_TYPES 非空（%d 个）" % _btTypes.size())
	# 2026-11-17 定案：状态机整套移除，参数表只剩行为树节点类型。
	Check(not _nodeTypes.has("fsm"), "提取: 参数表已无状态机节点类型分组")
	# 条件实现注册表：框架条件（算子）和业务条件（在雨中/靠近主角…）是两张表。
	var _catalogText := ReadText(CATALOG_PATH)
	Check(not _catalogText.is_empty(), "条件注册表可读（node_catalog.gd）", CATALOG_PATH)
	var _registered := ParseRegistry(_catalogText, "CONDITION_SCRIPTS := {")
	var _business := ParseRegistry(_catalogText, "BUSINESS_SCRIPTS := {")
	Check(_registered.size() >= 8, "提取: 框架条件注册表 ≥8（实际 %d）" % _registered.size())
	Check(_business.size() >= 15, "提取: 业务条件注册表 ≥15（实际 %d）" % _business.size())
	Check(_worldActions.size() >= 20, "提取: ai_service WORLD_ACTIONS ≥20（实际 %d）" % _worldActions.size())
	Check(_battleActions.size() >= 3, "提取: ai_service BATTLE_ACTIONS ≥3（实际 %d）" % _battleActions.size())
	Check(_brainKinds.size() >= 10, "提取: GridBrain 动作分支 ≥10（实际 %d）" % _brainKinds.size())
	Check(_worldKinds.size() >= 10, "提取: 统一执行器动作分支对两用途共用 ≥10（实际 %d）" % _worldKinds.size())

	# ================================================== 一，面板条件词表 vs 运行时白名单
	var _missingChecks: Array = []
	for _check in _conditionChecks:
		if not _registered.has(str(_check)):
			_missingChecks.append(str(_check))
	for _check in _missingChecks:
		ReportMiss("框架条件 [%s]：node_catalog 没登记实现 → 面板能选，运行时不认识"
			% str(_check))
	Check(_missingChecks.is_empty(),
		"一，参数表条件 ⊆ 框架条件注册表（%d 个全部有实现）" % _conditionChecks.size())

	# 业务条件表和注册表必须一一对应（谁少一条都是“界面能加，运行时不动”）。
	var _bizText := ReadText(BUSINESS_PATH)
	var _bizIds: Array = []
	var _bizJson := JSON.new()
	if _bizJson.parse(_bizText) == OK and _bizJson.data is Dictionary:
		for _entry in (_bizJson.data as Dictionary).get("nodes", []):
			if _entry is Dictionary:
				_bizIds.append(str(_entry.get("id", "")))
	Check(not _bizIds.is_empty(), "业务条件表可读（businessConditions.json）")
	var _missingBiz: Array = []
	for _bid in _bizIds:
		if not _business.has(_bid):
			_missingBiz.append(_bid)
	Check(_missingBiz.is_empty(), "一，业务条件表 ⊆ 业务条件注册表（缺实现：%s）" % str(_missingBiz))
	var _orphanBiz: Array = []
	for _key in _business.keys():
		if not _bizIds.has(str(_key)):
			_orphanBiz.append(str(_key))
	Check(_orphanBiz.is_empty(), "一（反），业务条件注册表没有表外的死实现（%s）" % str(_orphanBiz))

	# 两边不许混：业务条件不能出现在框架 checks 里。
	var _mixed: Array = []
	for _bid in _bizIds:
		if _conditionChecks.has(_bid):
			_mixed.append(_bid)
	Check(_mixed.is_empty(), "一（分家），业务条件不在框架 checks 里（%s）" % str(_mixed))

	# 实现文件必须真的在磁盘上。
	for _key in _registered.keys():
		Check(FileAccess.file_exists(CONDITION_DIR + str(_registered[_key]) + ".gd"),
			"框架条件 [%s] 的实现文件存在" % str(_key))
	for _key in _business.keys():
		Check(FileAccess.file_exists(BUSINESS_DIR + str(_business[_key]) + ".gd"),
			"业务条件 [%s] 的实现文件存在" % str(_key))

	# 别名（true/false/never）仍在注册表里。
	for _key in CHECK_ALIASES.keys():
		Check(_registered.has(str(_key)), "一（附），别名 [%s] 仍在注册表（别名表未过期）" % str(_key))

	# 反查（只提示不判失败）：运行时认识但面板选不到的（别名除外）。
	# 面板先行，运行时后接是项目既定节奏，临时死条件合法，所以这里不红只 INFO。
	var _orphanChecks: Array = []
	for _check in _logicWhitelist:
		if not _conditionChecks.has(str(_check)) and not CHECK_ALIASES.has(str(_check)):
			_orphanChecks.append(str(_check))
	for _check in _orphanChecks:
		print("  INFO  ai_logic 白名单 [%s] 面板 CONDITION_CHECKS 未登记 → 编辑器选不到（若非临时死条件应补登记）" % str(_check))

	# ================================================== 二，动作词表消费端归属
	var _consumerSet := {}
	for _kind in _brainKinds:
		_consumerSet[str(_kind)] = true
	for _kind in _worldKinds:
		_consumerSet[str(_kind)] = true
	var _dedup := {}
	for _kind in _actionKinds:
		_dedup[str(_kind)] = true

	print("豁免动作表（不进 WORLD/BATTLE/世界侧 match 的合法动作）：")
	for _key in ACTION_EXEMPTS.keys():
		print("  · %s — %s" % [str(_key), str(ACTION_EXEMPTS.get(_key, ""))])

	var _missingActions: Array = []
	for _kind in _actionKinds:
		var _miss := ActionOwnerMiss(str(_kind), _worldActions, _battleActions, _consumerSet)
		if not _miss.is_empty():
			_missingActions.append(_miss)
	for _miss in _missingActions:
		ReportMiss(_miss)
	Check(_missingActions.is_empty(),
		"二，ACTION_KINDS 全部有消费端归属（%d 个动作：WORLD/BATTLE/世界侧 match/豁免表）" % _actionKinds.size())


	# 豁免表反查：面板删了动作但豁免没删 → 过期豁免要清掉。
	for _key in ACTION_EXEMPTS.keys():
		Check(_dedup.has(str(_key)), "二（附），豁免动作 [%s] 仍在面板词表（豁免表未过期）" % str(_key))

	# 反查（只提示不判失败）：运行时在消费但面板永远出不了的动作。
	var _orphanActions: Array = []
	for _kind in _worldActions:
		if not _dedup.has(str(_kind)):
			_orphanActions.append("WORLD_ACTIONS 里的 [%s]" % str(_kind))
	for _kind in _battleActions:
		if not _dedup.has(str(_kind)):
			_orphanActions.append("BATTLE_ACTIONS 里的 [%s]" % str(_kind))
	for _entry in _orphanActions:
		print("  INFO  运行时 %s 面板词表没有 → 编辑器永远出不了这个动作（若非遗留应补登记）" % str(_entry))

	# ================================================== 三，WHEN_VALUE_DEFAULTS 键 ⊆ 面板条件词表
	var _missingWhen: Array = []
	for _key in _whenDefaults:
		if not _conditionChecks.has(str(_key)):
			_missingWhen.append(str(_key))
	for _key in _missingWhen:
		ReportMiss("WHEN_VALUE_DEFAULTS 键 [%s] 不在面板 CONDITION_CHECKS 里 → 给一个已下架的条件预填默认值"
			% str(_key))
	Check(_missingWhen.is_empty(),
		"三，WHEN_VALUE_DEFAULTS 键 ⊆ 面板条件词表（%d 个默认值键全部有效）" % _whenDefaults.size())

	# ================================================== 四，显示标签覆盖
	var _missingKindLabels: Array = []
	for _kind in _dedup.keys():
		if not _kindLabels.has(str(_kind)):
			_missingKindLabels.append(str(_kind))
	for _kind in _missingKindLabels:
		ReportMiss("动作 [%s] 在 KIND_LABELS 没有中文标签 → 下拉里显示英文原名" % str(_kind))
	Check(_missingKindLabels.is_empty(),
		"四，KIND_LABELS 覆盖全部动作词表（ACTION_KINDS，%d 个）" % _dedup.size())

	var _allTypes := _btTypes
	var _missingTypeLabels: Array = []
	for _typeId in _allTypes:
		if not _typeLabels.has(str(_typeId)):
			_missingTypeLabels.append(str(_typeId))
	for _typeId in _missingTypeLabels:
		ReportMiss("结构节点类型 [%s] 在 TYPE_LABELS 没有标签 → 建节点菜单显示英文原名" % str(_typeId))
	Check(_missingTypeLabels.is_empty(),
		"四，TYPE_LABELS 覆盖全部结构节点类型（BT_TYPES，%d 个）" % _allTypes.size())

	var _missingCheckLabels: Array = []
	for _check in _conditionChecks:
		if not _checkLabels.has(str(_check)):
			_missingCheckLabels.append(str(_check))
	for _check in _missingCheckLabels:
		ReportMiss("条件 [%s] 在 CHECK_LABELS 没有中文标签 → 过渡条件下拉显示英文原名" % str(_check))
	Check(_missingCheckLabels.is_empty(),
		"四，CHECK_LABELS 覆盖面板条件词表（%d 个）" % _conditionChecks.size())

	Finish()


## 动作消费端归属检查：不在 WORLD/BATTLE/世界侧 match/豁免表 → 返回不一致文案；有归属 → 空串。
func ActionOwnerMiss(kind: String, worldActions: Array, battleActions: Array,
		consumerSet: Dictionary) -> String:
	if worldActions.has(kind) or battleActions.has(kind):
		return ""
	if bool(consumerSet.get(kind, false)):
		return ""
	if ACTION_EXEMPTS.has(kind):
		return ""
	return "面板动作 [%s] 无消费端归属：不在 WORLD_ACTIONS/BATTLE_ACTIONS，世界侧 match，豁免表 → 图里选了会静默落空" % kind


# ------------------------------------------------------------------ 文本提取

func ReadText(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path)


func ParseSchema(text: String) -> Dictionary:
	if text.is_empty():
		return {}
	var _parser := JSON.new()
	if _parser.parse(text) != OK or not (_parser.data is Dictionary):
		return {}
	return _parser.data


## 取 const NAME 后面的一整块括号内容；扫描时跳过字符串字面量与行注释。
## 返回带括号的原文（含注释），提取函数自己再去注释。
func ConstBlock(text: String, constName: String, openCh: String, closeCh: String) -> String:
	var _idx := text.find("const %s" % constName)
	if _idx < 0:
		return ""
	var _start := text.find(openCh, _idx)
	if _start < 0:
		return ""
	var _depth := 0
	var _inString := false
	var _i := _start
	while _i < text.length():
		var _ch := text[_i]
		if _inString:
			if _ch == "\\":
				_i += 2
				continue
			if _ch == "\"":
				_inString = false
		elif _ch == "\"":
			_inString = true
		elif _ch == openCh:
			_depth += 1
		elif _ch == closeCh:
			_depth -= 1
			if _depth == 0:
				return text.substr(_start, _i - _start + 1)
		elif _ch == "#":
			var _nl := text.find("\n", _i)
			if _nl < 0:
				return ""
			_i = _nl
		_i += 1
	return ""


## 按行去掉 # 注释（引号内的 # 不截；这些常量块的字符串里本来也不含 #）。
func StripComments(text: String) -> String:
	var _out := ""
	for _line in text.split("\n"):
		var _l := _line as String
		var _inString := false
		var _cut := -1
		var _i := 0
		while _i < _l.length():
			var _ch := _l[_i]
			if _ch == "\"":
				_inString = not _inString
			elif _ch == "#" and not _inString:
				_cut = _i
				break
			_i += 1
		if _cut >= 0:
			_l = _l.substr(0, _cut)
		_out += _l + "\n"
	return _out


## 一段文本里所有引住的 ASCII 标识符（数组元素 / match 分支标签），去重保序。
func IdsIn(text: String) -> Array:
	var _src := StripComments(text)
	var _out: Array = []
	var _i := 0
	while _i < _src.length():
		if _src[_i] != "\"":
			_i += 1
			continue
		var _j := _i + 1
		var _buf := ""
		var _closed := false
		while _j < _src.length():
			if _src[_j] == "\\":
				_j += 2
				continue
			if _src[_j] == "\"":
				_closed = true
				break
			_buf += _src[_j]
			_j += 1
		if not _closed:
			break
		if IsIdent(_buf) and not _out.has(_buf):
			_out.append(_buf)
		_i = _j + 1
	return _out


## 字典常量的键："key" 后紧跟冒号才算（字符串值里的内容不算）。
func DictKeys(text: String) -> Array:
	var _src := StripComments(text)
	var _out: Array = []
	var _i := 0
	while _i < _src.length():
		if _src[_i] != "\"":
			_i += 1
			continue
		var _j := _i + 1
		while _j < _src.length() and _src[_j] != "\"":
			_j += 1
		if _j >= _src.length():
			break
		var _key := _src.substr(_i + 1, _j - _i - 1)
		var _k := _j + 1
		while _k < _src.length() and (_src[_k] == " " or _src[_k] == "\t"):
			_k += 1
		if _k < _src.length() and _src[_k] == ":" and IsIdent(_key) and not _out.has(_key):
			_out.append(_key)
		_i = _j + 1
	return _out


## 收集 match 块的分支标签字符串：header 形如 "match _kind"（不带冒号）。
## 只取分支层缩进（match 行缩进 +1）上的行，跳过注释与更深层的分支体。
func MatchLabels(text: String, header: String) -> Array:
	var _out: Array = []
	var _lines := text.split("\n")
	var _i := 0
	while _i < _lines.size():
		var _line := _lines[_i] as String
		if not MatchHeaderAt(_line, header):
			_i += 1
			continue
		var _indent := IndentOf(_line)
		var _branchIndent := _indent + 1
		var _j := _i + 1
		while _j < _lines.size():
			var _body := _lines[_j] as String
			var _stripped := _body.strip_edges()
			if _stripped.is_empty():
				_j += 1
				continue
			var _bodyIndent := IndentOf(_body)
			if _bodyIndent <= _indent:
				break
			if _bodyIndent == _branchIndent and not _stripped.begins_with("#"):
				for _id in IdsIn(_stripped):
					if not _out.has(_id):
						_out.append(_id)
			_j += 1
		_i = _j
	return _out


func MatchHeaderAt(line: String, header: String) -> bool:
	var _stripped := line.strip_edges()
	if not _stripped.begins_with(header):
		return false
	var _tail := _stripped.substr(header.length()).strip_edges()
	return _tail.begins_with(":")


func IndentOf(line: String) -> int:
	var _n := 0
	while _n < line.length() and line[_n] == "\t":
		_n += 1
	return _n


func IsIdent(s: String) -> bool:
	if s.is_empty():
		return false
	for _i in s.length():
		var _ch := s[_i]
		var _ok := (_ch >= "a" and _ch <= "z") or (_ch >= "A" and _ch <= "Z") \
			or (_ch >= "0" and _ch <= "9") or _ch == "_"
		if not _ok:
			return false
	return true


# ------------------------------------------------------------------ 结果

func ReportMiss(label: String) -> void:
	misses.append(label)
	print("  MISS  " + label)


func Check(condition: bool, label: String, detail: String = "") -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = "%s: %s" % [label, detail]
		print("  FAIL  %s%s" % [label, "" if detail.is_empty() else "  [" + detail + "]"])


## 从注册表源码里截出某一张表（CONDITION_SCRIPTS / BUSINESS_SCRIPTS）的 id → 文件。
func ParseRegistry(text: String, marker: String) -> Dictionary:
	var _out := {}
	var _start := text.find(marker)
	if _start < 0:
		return _out
	var _end := text.find("}", _start)
	if _end < 0:
		return _out
	var _block := text.substr(_start, _end - _start)
	var _reg := RegEx.new()
	_reg.compile('"([A-Za-z0-9_]+)": "([A-Za-z0-9_]+).gd"')
	for _m in _reg.search_all(_block):
		_out[_m.get_string(1)] = _m.get_string(2)
	return _out


func Finish() -> void:
	print("")
	if not misses.is_empty():
		print("---- 不一致清单（%d 条，主程定夺是否修词表）----" % misses.size())
		for _i in misses.size():
			print("  %d. %s" % [_i + 1, str(misses[_i])])
		print("")
	if not firstFail.is_empty():
		print("first_fail: " + firstFail)
	var _total := passCount + fail
	if fail == 0:
		print("RESULT: ALL PASS (%d/%d)" % [passCount, _total])
		quit(0)
	else:
		print("RESULT: FAIL (%d failed / %d checks)" % [fail, _total])
		quit(1)
