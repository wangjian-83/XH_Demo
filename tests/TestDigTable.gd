extends SceneTree

## 挖掘数据层自测：类型只有宝藏/遗珍两类，各等级产出在等级表里、可被运行时索引。
## 运行：godot --headless --path <项目> --script res://tests/TestDigTable.gd

const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const STORE := preload("res://Addons/DataEditor/DataStore.gd")
const VALIDATOR := preload("res://Addons/DataEditor/DataValidator.gd")
const DATA_LOGIC := preload("res://Assets/Scripts/Data/DataLogic.gd")

var passCount := 0
var fail := 0


func _initialize() -> void:
	print("=== 挖掘表自测 ===")
	var _store := STORE.new()
	var _loaded: Dictionary = _store.LoadAll()
	Check(bool(_loaded.get("ok", false)), "所有表读取成功（失败：%s）" % str(_loaded.get("errors", {})))
	var _types: Variant = _store.tables.get("dig", null)
	Check(_types is Array, "数据编辑器包含挖掘类型表")
	var _typeTags: Dictionary = {}
	if _types is Array:
		for _raw in _types:
			if _raw is Dictionary:
				var _tag := str((_raw as Dictionary).get("tag", "")).strip_edges()
				Check(not _tag.is_empty(), "类型有 tag：%s" % str((_raw as Dictionary).get("name", "?")))
				_typeTags[_tag] = true
		Check(_typeTags.size() == 2, "挖掘类型只有两类（实测 %d）" % _typeTags.size())
		Check(_typeTags.has("宝藏"), "包含宝藏")
		Check(_typeTags.has("遗珍"), "包含遗珍")
		Check(not _typeTags.has("oreDeposit") and not _typeTags.has("gemVein"), "不再有矿石类地下类型")

	var _levels: Variant = _store.tables.get("digLevels", null)
	Check(_levels is Array and not (_levels as Array).is_empty(), "挖掘等级表有数据")
	var _pools: Variant = _store.tables.get("loot", {})
	if _levels is Array:
		for _raw in _levels:
			if not (_raw is Dictionary):
				continue
			var _row: Dictionary = _raw
			var _typeId := str(_row.get("type", ""))
			Check(_typeTags.has(_typeId), "等级行挂到已知类型：%s" % str(_row.get("name", "?")))
			Check(int(_row.get("hits", 0)) >= 1, "挖掘次数至少 1：%s" % str(_row.get("name", "?")))
			var _pool := str(_row.get("loot", ""))
			Check(_pools is Dictionary and (_pools as Dictionary).has(_pool),
				"掉落池存在：%s -> %s" % [str(_row.get("name", "?")), _pool])
			Check(int(_row.get("levelMax", 0)) >= int(_row.get("levelMin", 0)), "等级区间合法：%s" % str(_row.get("name", "?")))

	var _findings: Array = VALIDATOR.Validate(_store.tables, _store.baseDir)
	var _errors: Array = []
	for _finding in _findings:
		if str(_finding.get("level", "")) == VALIDATOR.LEVEL_ERROR:
			_errors.append("%s/%s：%s" % [str(_finding.get("table", "")), str(_finding.get("row", "")), str(_finding.get("message", ""))])
	Check(_errors.is_empty(), "真实数据 0 错误（%s）" % " | ".join(_errors))

	var _indexes: Dictionary = DATA_LOGIC.BuildIndexes(_store.tables)
	Check(not (_indexes.get("dig", {}) as Dictionary).is_empty(), "运行时索引能按 tag 找到挖掘类型")
	Check(not (_indexes.get("digLevels", {}) as Dictionary).is_empty(), "运行时索引能按 id 找到挖掘等级")

	print("\nRESULT: %d passed, %d failed" % [passCount, fail])
	quit(0 if fail == 0 else 1)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)
