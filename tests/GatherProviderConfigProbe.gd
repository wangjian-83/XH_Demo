extends Node

## 采集 provider 配置化探针：森林树与采药不再写死物品和数量，统一从 gatherId 产出表读取。

const FOREST_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/ForestTreeProvider.gd")
const GATHER_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/GatherProvider.gd")

var passCount := 0
var fail := 0


class FakeService extends RefCounted:
	var granted: Array = []
	func GatherPool(kind: String) -> Array:
		if kind == "wood":
			return [{"Type": "item", "Id": "matWood", "Value": 3},
				{"Type": "item", "Id": "matPart", "Value": 1}]
		if kind == "herb":
			return [{"Type": "item", "Id": "matPeacebloom", "Value": 2},
				{"Type": "item", "Id": "matDreamdust", "Value": 1}]
		return []
	func BeginTimed(_duration: float, _title: String, action: Callable, _cancel: Callable) -> bool:
		action.call()
		return true
	func RemoveForestTree(_cell: Vector2i) -> bool:
		return true
	func GrantRewards(rows: Array) -> Array:
		granted = rows.duplicate(true)
		return ["配置产出"]
	func Notify(_text: String) -> void:
		pass
	func Events() -> Variant:
		return null


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _service := FakeService.new()
	var _forest := FOREST_PROVIDER.new()
	_forest.Interact(_service, {"type": "forestTree", "x": 1, "y": 2}, Vector2i.ZERO)
	Check(_service.granted.size() == 2
		and int((_service.granted[0] as Dictionary).get("Value", 0)) == 3
		and str((_service.granted[1] as Dictionary).get("Id", "")) == "matPart",
		"森林树走伐木整池掉落：池内配置的木材与零件都可能出现")
	var _gather := GATHER_PROVIDER.new()
	var _rows: Array = _gather.RowRewards(_service, "herb")
	Check(_rows.size() == 2
		and str((_rows[0] as Dictionary).get("Id", "")) == "matPeacebloom"
		and str((_rows[1] as Dictionary).get("Id", "")) == "matDreamdust",
		"采药走整池掉落：池内所有配置产出都可能出现")
	Finish()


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
