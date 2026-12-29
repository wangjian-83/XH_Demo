extends SceneTree

## AI 参数消费链探针（2026-11-15 框架补全）：
##   · 参数表里每个动作/条件的字段，必须有明确消费端（执行器/服务/纯计算层）；
##   · 每个动作必须声明用途（units），且字段只能落在该用途的执行器来源里；
##   · 新增字段忘了接执行器时，这里直接红。
## 只读代码与参数表，不改任何数据。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/AiParamProbe.gd

const SCHEMA_PATH := "res://Addons/AiGraph/paramSchema.json"
const NPU := "res://Assets/Scripts/Adventure/NpcBrain.gd"
const MONSTER := "res://Assets/Scripts/Adventure/MonsterBrain.gd"
## 统一网格执行器（2026-12-22 合并后 NPC 与怪的走格动作实现全在这里）。
const GRID_UNIT := "res://Assets/Scripts/Adventure/GridBrain.gd"
const BIRD := "res://Assets/Scripts/Adventure/BirdBrain.gd"
const GRID := "res://Assets/Scripts/Battle/core/GridBattle.gd"
const SERVICE := "res://Assets/Scripts/AI/AIService.gd"
const LOGIC := "res://Assets/Scripts/AI/AILogic.gd"
const PATH_TASK := "res://Assets/Scripts/Adventure/PathTask.gd"
## 共用的走格纯计算件（wander 试点起，动作字段读取在这里算数）。
const WALK := "res://Assets/Scripts/Adventure/WalkLogic.gd"

## 动作 -> 字段（point 字段记 x/y；bbValue 记 value）。字段必须在这里登记才允许出现在参数表。
const FIELDS := {
	"cast": ["skillId", "tag", "target"],
	"wait": [], "skip": [], "pass": [], "none": [],
	"cruise": ["speed", "alt", "duration"],
	"circle": ["speed", "alt"],
	"land": ["kinds", "maxDist"],
	"perch": ["duration"],
	"takeoff": ["alt"],
	"flee": ["speed", "duration", "from", "target", "targetTags", "dist"],
	"wander": ["radius", "radiusRef", "radiusScale", "anchor", "pause", "speed"],
	"chase": ["target", "targetTags", "dist", "speed", "repath", "stop", "leash"],
	"engage": ["target", "targetTags", "dist", "speed"],
	"home": ["speed"],
	"goto": ["x", "y", "place", "arrive", "speed"],
	"follow": ["target", "targetTags", "dist", "stop", "repath", "speed"],
	"approach": ["target", "targetTags", "dist", "reach", "speed"],
	"set": ["key", "value"],
	"add": ["key", "value"],
	"patrolRoute": ["points", "wait", "speed"],
	"guardPoint": ["x", "y", "alert", "speed", "target", "targetTags", "dist"],
	"face": ["target", "targetTags", "dist", "x", "y"],
	"sit": ["x", "y", "place", "duration"], "sleep": ["x", "y", "place", "duration"],
	"work": ["x", "y", "place", "duration"], "eat": ["x", "y", "place", "duration"],
	"useObject": ["x", "y", "place", "duration"],
	"talk": ["dist", "target", "targetTags"],
	"provoke": ["target", "targetTags", "dist", "reach", "hold", "focus", "event", "selfEvent", "once", "repeat"],
	"soothe": ["target", "targetTags", "dist", "reach", "hold", "focus", "event", "once", "repeat"],
	"perform": ["type", "anim", "target", "targetTags", "targetFilter", "dist", "reach", "hold", "focus",
		"event", "selfEvent", "line", "once", "repeat"],
	"vandalize": ["dist", "reach", "hold", "witness", "event", "once", "repeat"],
	"hide": [],
	"say": ["line", "target", "dist", "needTarget"],
	"recite": ["category", "target", "targetTags", "dist", "hold"],
	"defend": [],
	"retreat": [],
	"useItem": ["item"],
	"bt": ["tree"],
	"path": ["to", "pick", "shape", "length", "speed", "alt", "duration", "smooth"],
}

## 编辑器/窗口写进去的元字段，运行时有意不读；显式列出来，不算遗漏。
const SOURCE_EXEMPTS := {
	"path": ["pick"],
}

## 动作字段应该能在这些来源里找到（按用途；多个来源取并集）。
const UNIT_SOURCES := {
	# 2026-11-17 用户定案：用途只分日常/战斗。日常 = 原人物+怪+飞鸟三套执行器取并集。
	"daily": [GRID_UNIT, NPU, MONSTER, BIRD, SERVICE, LOGIC, PATH_TASK, WALK],
	"battle": [GRID, SERVICE, LOGIC],
}

var passCount := 0
var fail := 0
var firstFail := ""
var sources: Dictionary = {}


func _initialize() -> void:
	Run()


func Run() -> void:
	var _schema := LoadSchema()
	Check(not _schema.is_empty(), "参数表可解析")
	if _schema.is_empty():
		Finish()
		return
	for _path in [GRID_UNIT, NPU, MONSTER, BIRD, GRID, SERVICE, LOGIC, PATH_TASK, WALK]:
		sources[_path] = Read(_path)
		Check(not str(sources[_path]).is_empty(), "消费端源码可读：" + _path.get_file())
	var _actions: Array = _schema.get("actions", [])
	var _checks: Array = _schema.get("checks", [])
	Check(_actions.size() >= 30, "动作词表非空（%d）" % _actions.size())
	Check(_checks.size() >= 8, "框架条件词表非空（%d，全部是算子）" % _checks.size())
	var _units: Array = _schema.get("unitTypes", [])
	var _unitIds: Array = []
	for _entry in _units:
		if _entry is Dictionary:
			_unitIds.append(str(_entry.get("id", "")))
	Check(_unitIds.size() == 2, "用途表就是 日常/战斗 两种（%d）" % _unitIds.size())
	# 业务条件单独一张表：不能混进框架 checks。
	var _bizParser := JSON.new()
	var _bizOk := _bizParser.parse(FileAccess.get_file_as_string("res://Addons/AiGraph/businessConditions.json")) == OK
	Check(_bizOk, "业务条件表可解析（businessConditions.json）")
	if _bizOk and _bizParser.data is Dictionary:
		var _bizNodes: Array = (_bizParser.data as Dictionary).get("nodes", [])
		Check(_bizNodes.size() >= 15, "业务条件表非空（%d）" % _bizNodes.size())
		var _mixed: Array = []
		for _entry in _bizNodes:
			if not (_entry is Dictionary):
				continue
			var _bid := str((_entry as Dictionary).get("id", ""))
			for _check in _checks:
				if _check is Dictionary and str((_check as Dictionary).get("id", "")) == _bid:
					_mixed.append(_bid)
			for _unitId in (_entry as Dictionary).get("units", []):
				Check(_unitIds.has(str(_unitId)), "业务条件 [%s] 用途 [%s] 合法" % [_bid, str(_unitId)])
		Check(_mixed.is_empty(), "业务条件没有混进框架 checks（%s）" % str(_mixed))

	# 算子左值：参数表登记了哪些，运行时 left_value.gd 就得认哪些（漏一个就是选了不生效）。
	var _lefts: Array = _schema.get("leftValues", [])
	var _leftSrc := FileAccess.get_file_as_string("res://Assets/Scripts/AI/nodes/LeftValue.gd")
	Check(_lefts.size() >= 8, "左值表非空（%d）" % _lefts.size())
	for _entry in _lefts:
		if not (_entry is Dictionary):
			continue
		var _lid := str((_entry as Dictionary).get("id", ""))
		Check(_leftSrc.contains("\"%s\":" % _lid), "左值 [%s] 在 left_value.gd 里有实现" % _lid)
	for _entry in _actions:
		if not (_entry is Dictionary):
			continue
		var _action: Dictionary = _entry
		var _id := str(_action.get("id", ""))
		var _actionUnits: Array = _action.get("units", [])
		Check(not _actionUnits.is_empty(), "动作 [%s] 声明了用途" % _id)
		for _unitId in _actionUnits:
			Check(_unitIds.has(str(_unitId)), "动作 [%s] 用途 [%s] 合法" % [_id, str(_unitId)])
		Check(FIELDS.has(_id), "动作 [%s] 在字段登记表里" % _id)
		var _allowed: Array = (FIELDS.get(_id, []) as Array).duplicate()
		for _unitId in _actionUnits:
			for _common in _schema.get("commonActionFields", {}).get(_unitId, []):
				if _common is Dictionary:
					_allowed.append(str(_common.get("key", "")))
		var _sources := SourcesFor(_actionUnits)
		var _exempts: Array = SOURCE_EXEMPTS.get(_id, [])
		for _field in _action.get("fields", []):
			if not (_field is Dictionary):
				continue
			var _key := str(_field.get("key", ""))
			var _keys := [_key]
			if str(_field.get("type", "")) == "point":
				_keys = [str(_field.get("xKey", "x")), str(_field.get("yKey", "y"))]
			for _probeKey in _keys:
				Check(_allowed.has(_probeKey),
					"动作 [%s] 字段 [%s] 已登记消费端" % [_id, _probeKey])
				if not _exempts.has(_probeKey):
					Check(SourceHas(_sources, _probeKey),
						"动作 [%s] 字段 [%s] 在用途执行器里有读取" % [_id, _probeKey])
	for _entry in _checks:
		if not (_entry is Dictionary):
			continue
		var _check: Dictionary = _entry
		var _id := str(_check.get("id", ""))
		var _checkUnits: Array = _check.get("units", [])
		Check(not _checkUnits.is_empty(), "条件 [%s] 声明了用途" % _id)
		for _unitId in _checkUnits:
			Check(_unitIds.has(str(_unitId)), "条件 [%s] 用途 [%s] 合法" % [_id, str(_unitId)])
		for _field in _check.get("fields", []):
			if not (_field is Dictionary):
				continue
			var _key := str(_field.get("key", ""))
			Check(_key in ["value", "key", "includeSelf"],
				"条件 [%s] 字段 [%s] 是 AILogic 通用字段" % [_id, _key])
		Check(str(sources.get(LOGIC, "")).contains("func CheckCondition"),
			"条件 [%s] 的运行时判定在 AILogic" % _id)
	Finish()


func SourcesFor(units: Array) -> Array:
	var _out: Array = []
	for _unitId in units:
		for _path in UNIT_SOURCES.get(str(_unitId), []):
			if not _out.has(_path):
				_out.append(_path)
	return _out


func SourceHas(paths: Array, needle: String) -> bool:
	var _quoted := '"' + needle + '"'
	for _path in paths:
		if str(sources.get(_path, "")).contains(_quoted):
			return true
	return false


func LoadSchema() -> Dictionary:
	if not FileAccess.file_exists(SCHEMA_PATH):
		return {}
	var _parser := JSON.new()
	if _parser.parse(FileAccess.get_file_as_string(SCHEMA_PATH)) != OK:
		return {}
	return _parser.data if _parser.data is Dictionary else {}


func Read(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("  FAIL  " + label)


func Finish() -> void:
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
