extends Node

## 附魔部位界面探针：列表按“部位·类型”显示，详情明确目标部位，不再出现怪物技能名。

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	await Kernel.Boot()
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	var _data = Kernel.GetService("data")
	for _blueprint in ["bpEnchantTestAgility", "bpEnchantTestLifesteal", "bpEnchantTestFrost", "bpEnchantTestThunder"]:
		_data.LearnRecipe(_blueprint)
	var _ui = Kernel.GetService("ui")
	var _view = _ui.OpenPopup(&"craft", {"door": "enchant"}, false)
	if _view == null:
		Check(false, "附魔制作面板打开")
		Finish()
		return
	await get_tree().process_frame
	var _labels: Array = []
	var _agilityButton: Button = null
	for _child in _view.get("recipeBox").get_children():
		if _child is Button:
			var _text := str((_child as Button)._text)
			_labels.append(_text)
			if _text.contains("左手套") and _text == "左手套 · 属性":
				_agilityButton = _child
	Check(_labels.has("左手套 · 属性"), "列表显示左手套属性附魔")
	Check(_labels.has("胸甲 · 触发效果"), "列表显示胸甲触发效果")
	Check(_labels.has("腰带 · 属性"), "列表显示腰带属性附魔")
	Check(_labels.has("靴子 · 触发效果"), "列表显示靴子触发效果")
	var _hasLegacyName := false
	for _label in _labels:
		if _label.contains("雷罚") or _label.contains("烈焰") or _label.contains("霜寒"):
			_hasLegacyName = true
	Check(not _hasLegacyName, "列表不再显示旧怪物技能名")
	if _agilityButton != null:
		_agilityButton.pressed.emit()
		await get_tree().process_frame
	Check(str(_view.get("detailName")._text).contains("左手套")
		and str(_view.get("detailName")._text).contains("属性"), "详情显示部位与类型")
	Check(str(_view.get("enchantTargetLabel")._text).contains("左手套"), "目标提示明确左手套")
	_view.Close()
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
