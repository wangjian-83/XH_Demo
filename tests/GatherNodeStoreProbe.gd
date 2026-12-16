extends Node

## 采集产出列表探针：每条记录独立判定——固定模式必出，随机模式逐项按几率摇，数量可固定或按区间随机。
## 直接测生产路径共用的 GatherNodeStore.EvaluateOutputs（草药/伐木/矿洞/挖掘都走它）。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/GatherNodeStoreProbe.tscn

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _herbPath := "user://gatherHerbProbe.json"
	var _woodPath := "user://gatherWoodProbe.json"
	WriteJson(_herbPath, [
		{"id": "herbFixed", "name": "固定药草", "mode": "fixed", "outputs": [
			{"item": "matA", "chance": 1.0, "quantityMode": "fixed", "min": 2, "max": 9},
			{"item": "matB", "chance": 1.0, "quantityMode": "random", "min": 1, "max": 3},
		]},
		{"id": "herbRandom", "name": "随机药草", "mode": "random", "outputs": [
			{"item": "matA", "chance": 1.0, "quantityMode": "random", "min": 2, "max": 2},
			{"item": "matB", "chance": 0.0, "quantityMode": "fixed", "min": 1, "max": 1},
		]},
	])
	WriteJson(_woodPath, [])
	var _storeScript := load("res://Assets/Scripts/Adventure/GatherNodeStore.gd")
	Check(_storeScript != null, "采集资源运行时脚本存在")
	if _storeScript == null:
		Finish()
		return
	var _store = _storeScript.new()
	_store.Setup(_herbPath, _woodPath)
	Check(_store.LoadAll(), "采集资源表加载成功")
	Check(_store.Ids("herb").has("herbFixed") and _store.Ids("wood").is_empty(), "采药与伐木分类独立")
	var _rng := RandomNumberGenerator.new()
	_rng.seed = 7
	var _fixedRow: Dictionary = _store.Node("herbFixed")
	var _randomRow: Dictionary = _store.Node("herbRandom")
	var _fixed: Array = _storeScript.EvaluateOutputs(
		_fixedRow.get("outputs", []), str(_fixedRow.get("mode", "fixed")), _rng)
	Check(Qty(_fixed, "matA") == 2 and Qty(_fixed, "matB") >= 1 and Qty(_fixed, "matB") <= 3,
		"固定模式每样都出，数量分别按固定/随机配置")
	var _random: Array = _storeScript.EvaluateOutputs(
		_randomRow.get("outputs", []), str(_randomRow.get("mode", "random")), _rng)
	Check(Qty(_random, "matA") == 2 and Qty(_random, "matB") == 0,
		"随机模式逐项判定，不出现在列表外 hardcode 物品")
	var _boosted: Array = _storeScript.EvaluateOutputs(
		_randomRow.get("outputs", []), str(_randomRow.get("mode", "random")), _rng,
		func(itemId: String, base: float) -> float: return 1.0 if itemId == "matB" else base)
	Check(Qty(_boosted, "matB") == 1, "任务概率装饰器可替换采集物品概率")
	Finish()


func WriteJson(path: String, rows: Array) -> void:
	var _file := FileAccess.open(path, FileAccess.WRITE)
	_file.store_string(JSON.stringify(rows, "\t"))


func Qty(rows: Array, itemId: String) -> int:
	for _raw in rows:
		if _raw is Dictionary and str((_raw as Dictionary).get("Id", "")) == itemId:
			return int((_raw as Dictionary).get("Value", 0))
	return 0


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
