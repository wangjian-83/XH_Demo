extends SceneTree

## 2026-12-03 资源产出补行（走数据编辑器保存链）：
## 常量删除后，把原先写死的金币/木材/矿石产出落到「资源」表行上。
##  - 矿洞·金币（resource=gold）：金币 ×50；
##  - 矿洞·木材（resource=sawmill）：木材 2~5 + 20% 通用零件；
##  - 资源点·金币（kind=resource, resource=gold）：金币 ×30；
##  - 资源点·矿石（kind=resource, resource=ore）：石料 ×2。
## 运行：godot --headless --path . --script res://tests/SeedResourceRewards20261203.gd

const DATA_STORE_SCRIPT := preload("res://Addons/DataEditor/DataStore.gd")
const DATA_VALIDATOR_SCRIPT := preload("res://Addons/DataEditor/DataValidator.gd")

const NEW_ROWS := [
	{
		"name": "矿洞·金币", "kind": "mine", "resource": "gold", "mode": "fixed",
		"outputs": [
			{"item": "gold", "mode": "fixed", "chance": 1.0, "quantityMode": "fixed", "min": 50, "max": 50},
		],
	},
	{
		"name": "矿洞·木材", "kind": "mine", "resource": "sawmill", "mode": "fixed",
		"outputs": [
			{"item": "木材", "mode": "fixed", "chance": 1.0, "quantityMode": "random", "min": 2, "max": 5},
			{"item": "通用零件", "mode": "random", "chance": 0.2, "quantityMode": "fixed", "min": 1, "max": 1},
		],
	},
	{
		"name": "资源点·金币", "kind": "resource", "resource": "gold", "mode": "fixed",
		"sprite": "",
		"outputs": [
			{"item": "gold", "mode": "fixed", "chance": 1.0, "quantityMode": "fixed", "min": 30, "max": 30},
		],
	},
	{
		"name": "资源点·矿石", "kind": "resource", "resource": "ore", "mode": "fixed",
		"sprite": "",
		"outputs": [
			{"item": "石料", "mode": "fixed", "chance": 1.0, "quantityMode": "fixed", "min": 2, "max": 2},
		],
	},
]


func _initialize() -> void:
	var _store = DATA_STORE_SCRIPT.new()
	var _loaded: Dictionary = _store.LoadAll()
	if not bool(_loaded.get("ok", false)):
		print("LOAD FAIL ", _loaded)
		quit(1)
		return
	var _rows: Array = _store.GetData("resources")
	if _rows == null:
		print("LOAD FAIL resources")
		quit(1)
		return
	var _names := {}
	var _maxId := 0
	for _raw in _rows:
		if _raw is Dictionary:
			_names[str((_raw as Dictionary).get("name", ""))] = true
			_maxId = maxi(_maxId, int((_raw as Dictionary).get("id", 0)))
	# 通用矿洞行的立绘给专用行做默认图（金币/木材矿洞外观一致）。
	var _mineSprite := ""
	for _raw in _rows:
		if _raw is Dictionary and str((_raw as Dictionary).get("kind", "")) == "mine" \
				and str((_raw as Dictionary).get("resource", "")).is_empty():
			_mineSprite = str((_raw as Dictionary).get("sprite", ""))
	var _added := 0
	for _spec in NEW_ROWS:
		if _names.has(str(_spec["name"])):
			continue
		_maxId += 1
		var _row: Dictionary = (_spec as Dictionary).duplicate(true)
		_row["id"] = _maxId
		if str(_row.get("kind", "")) == "mine" and str(_row.get("sprite", "")).is_empty():
			_row["sprite"] = _mineSprite
		_row["desc"] = str(_row.get("desc", "资源产出配置行。"))
		_rows.append(_row)
		_names[str(_row["name"])] = true
		_added += 1
	print("ADDED resource rows: ", _added)
	var _findings: Array = DATA_VALIDATOR_SCRIPT.Validate(_store.tables)
	for _finding in _findings:
		if str((_finding as Dictionary).get("level", "")) == "error":
			print("VALIDATE ERROR ", _finding)
			quit(1)
			return
	print("SAVE resources ", _store.SaveTable("resources"))
	quit(0)
