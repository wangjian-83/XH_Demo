extends Node

## 战斗物品独立面板探针：药品/战斗道具两类、列表过滤、选择回调。

const PANEL_SCENE := preload("res://Assets/Resources/UI/Battle/BattleItemPanel.tscn")

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	Check(PANEL_SCENE != null, "独立战斗物品面板场景存在")
	if PANEL_SCENE == null:
		Finish()
		return
	var _panel = PANEL_SCENE.instantiate()
	add_child(_panel)
	var _picked: Array = []
	_panel.Open({
		"items": [
			{"id": "potion", "name": "小血瓶", "qty": 2, "type": "medicine", "desc": "回复生命"},
			{"id": "rune", "name": "雷符", "qty": 1, "type": "rune", "desc": "范围伤害"},
		],
		"onSelect": func(itemId: String) -> void: _picked.append(itemId),
	}, null)
	await get_tree().process_frame
	Check(_panel.has_method("SelectCategory"), "面板提供分类切换")
	Check(_panel.call("ItemCount") == 1, "默认只显示药品")
	_panel.call("SelectCategory", "battle")
	Check(_panel.call("ItemCount") == 1, "战斗道具分类只显示战斗物品")
	var _firstRow = _panel.get("list").get_child(0)
	Check(_firstRow is Button, "战斗道具分类显示物品按钮")
	_panel.call("ChooseItem", "rune")
	Check(_picked == ["rune"], "选择战斗道具触发回调")
	_panel.queue_free()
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
