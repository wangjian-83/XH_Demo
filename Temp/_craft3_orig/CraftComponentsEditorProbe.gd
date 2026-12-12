extends SceneTree

## 合成盒类型格控件自检：增删组、换类型清子类、序列化保持结构。
## 运行：godot --headless --path . --script res://tests/_craft_components_editor_probe.gd

const COMPONENTS_EDITOR := preload("res://Addons/DataEditor/CraftComponentsEditor.gd")

var passCount := 0
var fail := 0


func _initialize() -> void:
	var _row := {"components": [
		{"match": {"category": "material", "materialType": "ore"}, "threshold": 2, "qualityMin": 0},
	]}
	var _editor = COMPONENTS_EDITOR.new()
	_editor.setup(_row,
		[["material", "材料"], ["equipment", "装备"], ["rune", "符文"]],
		{
			"equipment": [["armor", "护甲"], ["weapon", "武器"]],
			"material": [["ore", "矿石"], ["herb", "草药"]],
			"rune": [["thunder", "雷符"]],
		})
	Check(_editor.components().size() == 1, "初始一条")
	_editor.AddComponent()
	Check(_editor.components().size() == 2, "添加后两条")
	_editor.SetMatchValue(0, "category", "equipment")
	var _rows: Array = _editor.components()
	Check(str(_rows[0]["match"]["category"]) == "equipment", "换类型生效")
	Check(not (_rows[0]["match"] as Dictionary).has("materialType"), "换类型清掉旧子类")
	_editor.SetMatchValue(0, "equipType", "armor")
	_rows = _editor.components()
	Check(str(_rows[0]["match"]["equipType"]) == "armor", "选装备类型")
	_editor.SetComponentValue(0, "threshold", 3)
	_editor.SetComponentValue(0, "qualityMin", 2)
	_rows = _editor.components()
	Check(int(_rows[0]["threshold"]) == 3 and int(_rows[0]["qualityMin"]) == 2, "阈值/品质要求")
	_editor.RemoveComponent(1)
	Check(_editor.components().size() == 1, "删除后一条")
	print("\n== 结果：%d 通过 / %d 失败 ==" % [passCount, fail])
	quit(0 if fail == 0 else 1)


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		print("  FAIL  " + label)
