extends Node

## 采药探针：资源点被采集 provider 认领，产出来自采药资源表，不再按坐标写死药材。
## 运行：godot --headless --path . --script res://tests/HerbGatherProbe.gd

const INTERACTION_SERVICE_SCRIPT := preload("res://Assets/Scripts/Adventure/InteractionService.gd")
const GATHER_PROVIDER_SCRIPT := preload("res://Assets/Scripts/Adventure/interactions/GatherProvider.gd")
const OBJECT_STREAM_SCRIPT := preload("res://Assets/Scripts/Adventure/ObjectStreamLayer.gd")
const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _passCount := 0
	var _failCount := 0
	var _firstFail := ""
	var _checks: Array = []
	_checks.append([str(MODEL_DEFINE.RESOURCE_NAMES.get("herb", "")) == "草药", "资源名：草药"])
	var _service = INTERACTION_SERVICE_SCRIPT.new()
	_service.Setup(null, null, null, Callable(), Callable())
	var _obj := {"type": "resource", "resource": "herb", "x": 7, "y": 11, "name": "草药"}
	var _rewards: Array = _service.GatherPool("herb")
	var _qty := {}
	var _allInPool := true
	var _poolItems := {"宁神花": true, "银叶草": true, "梦境之尘": true, "魔皇草": true}
	for _raw in _rewards:
		if _raw is Dictionary:
			var _itemId := str((_raw as Dictionary).get("Id", ""))
			_qty[_itemId] = int(_qty.get(_itemId, 0)) + int((_raw as Dictionary).get("Value", 0))
			if not _poolItems.has(_itemId):
				_allInPool = false
	_checks.append([int(_qty.get("宁神花", 0)) >= 1 and int(_qty.get("宁神花", 0)) <= 3,
		"几率池：宁神花必出且数量 1~3"])
	_checks.append([int(_qty.get("梦境之尘", 0)) >= 1 and int(_qty.get("梦境之尘", 0)) <= 2,
		"几率池：梦境之尘必出（旧第二行产出已并入池）"])
	_checks.append([_allInPool and not _rewards.is_empty(), "几率池：产出只来自池内配置"])
	var _provider = GATHER_PROVIDER_SCRIPT.new()
	_checks.append([bool(_provider.call("Matches", _obj)), "采集：资源点被采集 provider 认领"])
	_checks.append([str(_provider.call("SourceKey", _obj)) == "herb", "采集：来源识别为 herb"])
	var _stream = OBJECT_STREAM_SCRIPT.new()
	_checks.append([str(_stream.call("ResourceIcon", "herb")) == "lotus-flower", "渲染：草药图标 lotus-flower"])
	_stream.free()
	for _raw in _checks:
		if bool(_raw[0]):
			_passCount += 1
			print("  PASS  " + str(_raw[1]))
		else:
			_failCount += 1
			if _firstFail.is_empty():
				_firstFail = str(_raw[1])
			print("  FAIL  " + str(_raw[1]))
	print("RESULT: %d passed, %d failed" % [_passCount, _failCount])
	if not _firstFail.is_empty():
		print("FIRST FAIL: " + _firstFail)
	get_tree().quit(0 if _failCount == 0 else 1)
