extends SceneTree

## 矿洞产出来源探针：唯一来源=数据编辑器「资源」表（kind/resource/variant + outputs）；
## 地图文档里的旧产出行（source/output_item/amount）不再生效；未配产出即无产出。
## 运行：godot --headless --path . --script res://tests/MineOutputProbe.gd

const SERVICE_SCRIPT := preload("res://Assets/Scripts/Adventure/InteractionService.gd")
const GATHER_NODE_STORE := preload("res://Assets/Scripts/Adventure/GatherNodeStore.gd")

var passCount := 0
var fail := 0


class FakeData extends RefCounted:
	var rows: Array = []

	func Table(tableName: String) -> Variant:
		return rows if tableName == "resources" else []


func MakeService(rows: Array):
	var _service = SERVICE_SCRIPT.new()
	var _data := FakeData.new()
	_data.rows = rows
	_service.set("_data", _data)
	return _service


func _initialize() -> void:
	# 1) 数据行配置了产出：以数据为准。
	var _service = MakeService([{
		"id": 1, "name": "矿洞", "kind": "mine", "mode": "fixed",
		"outputs": [{"item": "石料", "chance": 1.0, "quantityMode": "fixed", "min": 4, "max": 4}],
	}])
	var _rewards: Array = _service.call("RewardsFor", {"type": "mine", "resource": "ore"})
	Check(_rewards.size() == 1, "矿洞：数据行产出生效")
	if not _rewards.is_empty():
		Check(str((_rewards[0] as Dictionary).get("Id", "")) == "石料"
			and int((_rewards[0] as Dictionary).get("Value", 0)) == 4, "矿洞：石料 ×4")

	# 2) 逐条模式：动态条目按几率判定（可能不出）；固定条目必出。
	var _service2 = MakeService([{
		"id": 1, "name": "矿洞", "kind": "mine", "mode": "fixed",
		"outputs": [
			{"item": "石料", "mode": "random", "chance": 0.0, "quantityMode": "fixed", "min": 1, "max": 1},
			{"item": "铁矿石", "mode": "random", "chance": 1.0, "quantityMode": "fixed", "min": 2, "max": 2},
		],
	}])
	var _randomRewards: Array = _service2.call("RewardsFor", {"type": "mine", "resource": "ore"})
	Check(_randomRewards.size() == 1
		and str((_randomRewards[0] as Dictionary).get("Id", "")) == "铁矿石", "矿洞：动态条目按几率生效")

	# 2b) 行级动态 + 单条固定：固定条目不受几率影响，必出。
	var _service2b = MakeService([{
		"id": 1, "name": "矿洞", "kind": "mine", "mode": "random",
		"outputs": [
			{"item": "石料", "mode": "fixed", "chance": 0.0, "quantityMode": "fixed", "min": 1, "max": 1},
			{"item": "铁矿石", "mode": "random", "chance": 0.0, "quantityMode": "fixed", "min": 2, "max": 2},
		],
	}])
	var _fixedRewards: Array = _service2b.call("RewardsFor", {"type": "mine", "resource": "ore"})
	Check(_fixedRewards.size() == 1
		and str((_fixedRewards[0] as Dictionary).get("Id", "")) == "石料", "矿洞：固定条目不受几率影响")

	# 3) 常量已删除：数据行没配产出就无产出。
	var _service3 = MakeService([{"id": 1, "name": "矿洞", "kind": "mine"}])
	var _fallback: Array = _service3.call("RewardsFor", {"type": "mine", "resource": "ore"})
	Check(_fallback.is_empty(), "矿洞：未配产出时无产出（常量已删）")

	# 3b) 按 resource 精确匹配行；没有专行才用通用行。
	var _service3b = MakeService([
		{"id": 1, "name": "矿洞", "kind": "mine", "mode": "fixed",
			"outputs": [{"item": "石料", "mode": "fixed", "chance": 1.0, "quantityMode": "fixed", "min": 4, "max": 4}]},
		{"id": 2, "name": "矿洞·金币", "kind": "mine", "resource": "gold", "mode": "fixed",
			"outputs": [{"item": "gold", "mode": "fixed", "chance": 1.0, "quantityMode": "fixed", "min": 50, "max": 50}]},
	])
	var _goldMine: Array = _service3b.call("RewardsFor", {"type": "mine", "resource": "gold"})
	Check(_goldMine.size() == 1 and str((_goldMine[0] as Dictionary).get("Type", "")) == "gold"
		and int((_goldMine[0] as Dictionary).get("Value", 0)) == 50, "矿洞：金币专行按 resource 匹配")
	var _oreMine: Array = _service3b.call("RewardsFor", {"type": "mine", "resource": "ore"})
	Check(_oreMine.size() == 1
		and str((_oreMine[0] as Dictionary).get("Id", "")) == "石料", "矿洞：无专行时吃通用行")

	# 3c) 地图文档旧产出行（source/output_item/amount）不再生效：与数据行并存时只用数据行。
	var _service3c = MakeService([{
		"id": 1, "name": "矿洞", "kind": "mine", "mode": "fixed",
		"outputs": [{"item": "石料", "mode": "fixed", "chance": 1.0, "quantityMode": "fixed", "min": 4, "max": 4}],
	}])
	_service3c.set("interactables", {"resources": [{
		"source": "mine", "output_item": "铁矿石", "amount": 9, "refresh_minutes": 30,
	}]})
	var _merged: Array = _service3c.call("RewardsFor", {"type": "mine", "resource": "ore"})
	Check(_merged.size() == 1
		and str((_merged[0] as Dictionary).get("Id", "")) == "石料"
		and int((_merged[0] as Dictionary).get("Value", 0)) == 4, "矿洞：地图旧产出行被忽略，只用数据行")

	# 3d) 只有地图旧行、没有数据行：无产出（旧通道已删）。
	var _service3d = MakeService([])
	_service3d.set("interactables", {"resources": [{
		"source": "mine", "output_item": "铁矿石", "amount": 9,
	}]})
	var _oldOnly: Array = _service3d.call("RewardsFor", {"type": "mine", "resource": "ore"})
	Check(_oldOnly.is_empty(), "矿洞：只有地图旧行时不产出")

	# 4) 真实数据文件里矿洞/资源点/山石行已配产出。
	var _file := FileAccess.open("res://Assets/Config/data/resources.json", FileAccess.READ)
	var _parsed: Variant = JSON.parse_string(_file.get_as_text()) if _file != null else null
	var _configured := false
	var _resourceRows := 0
	var _stoneKinds: Dictionary = {}
	if _parsed is Array:
		for _raw in (_parsed as Array):
			if not (_raw is Dictionary):
				continue
			if str((_raw as Dictionary).get("kind", "")) == "mine":
				var _outputs: Variant = (_raw as Dictionary).get("outputs", [])
				if _outputs is Array and not (_outputs as Array).is_empty():
					_configured = true
			if str((_raw as Dictionary).get("kind", "")) == "resource":
				_resourceRows += 1
			var _kind := str((_raw as Dictionary).get("kind", ""))
			var _kindOutputs: Variant = (_raw as Dictionary).get("outputs", [])
			if (_kind == "rock" or _kind == "mountain" or _kind == "prop") \
					and _kindOutputs is Array and not (_kindOutputs as Array).is_empty():
				_stoneKinds[_kind] = true
	Check(_configured, "矿洞：resources.json 已配产出列表")
	Check(_resourceRows >= 2, "资源点：resources.json 已配资源点产出行（%d）" % _resourceRows)
	Check(_stoneKinds.size() == 3, "山石：rock/mountain/prop 行已配产出（%d/3）" % _stoneKinds.size())

	print("\n== 结果：%d 通过 / %d 失败 ==" % [passCount, fail])
	quit(0 if fail == 0 else 1)


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		print("  FAIL  " + label)
