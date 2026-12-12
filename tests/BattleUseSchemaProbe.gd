extends Node

## 物品编辑器战斗使用字段探针。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/BattleUseSchemaProbe.tscn

const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _table: Dictionary = SCHEMA.GetTable("items")
	var _found := false
	for _group in _table.get("groups", []):
		for _field in (_group as Dictionary).get("fields", []):
			if str((_field as Dictionary).get("key", "")) == "battleUse":
				_found = true
				Check(str(_field.get("type", "")) == "json" and str(_field.get("expect", "")) == "object",
					"battle_use 是对象配置字段")
	Check(_found, "物品编辑器暴露战斗使用配置")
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
