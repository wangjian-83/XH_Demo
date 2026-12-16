extends Node

## 真实战斗物品数据探针：验证 GDEditor 保存的投掷武器，灵符和 NPC 商店条目可被运行时读取。

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	await Kernel.Boot()
	var _data = Kernel.GetService("data")
	var _sword: Dictionary = _data.Item("青锋剑")
	var _rune: Dictionary = _data.Item("火攻灵符")
	Check(str((_sword.get("battleUse", {}) as Dictionary).get("action", "")) == "throwWeapon",
		"青锋剑读取到投掷配置")
	Check(str((_rune.get("battleUse", {}) as Dictionary).get("action", "")) == "rune",
		"火攻灵符读取到灵符配置")
	var _foundSword := false
	var _foundRune := false
	for _raw in _data.Table("npcShops"):
		if not (_raw is Dictionary) or str((_raw as Dictionary).get("tag", "")) != "行脚商人的货担" and str((_raw as Dictionary).get("name", "")) != "行脚商人的货担":
			continue
		for _good in (_raw as Dictionary).get("goods", []):
			if _good is Dictionary and str((_good as Dictionary).get("item", "")) == "青锋剑":
				_foundSword = true
			if _good is Dictionary and str((_good as Dictionary).get("item", "")) == "火攻灵符":
				_foundRune = true
	Check(_foundSword and _foundRune, "NPC 商店可买到投掷武器和灵符")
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
