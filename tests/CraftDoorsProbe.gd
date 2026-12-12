extends Node

## 临时探针：门类清单来自 craft_doors.json，新门类只加数据即可出现在清单/配方/查找里。

const CRAFT_RULES := preload("res://Assets/Scripts/Craft/CraftRules.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _ok: bool = await Kernel.Boot()
	Check(_ok, "Kernel.boot")
	if not _ok:
		Finish()
		return
	var _data = Kernel.GetService("data")
	var _doors: Array = _data.Table("craftDoors")
	Check(_doors is Array and (_doors as Array).size() >= 6, "craft_doors 表已加载（%d）" % ((_doors as Array).size() if _doors is Array else -1))
	var _list: Array = CRAFT_RULES.Doors(_data)
	Check(_list.size() >= 6, "CraftRules 读到门类（%d）" % _list.size())
	Check(not CRAFT_RULES.Recipes(_data, "alchemy").is_empty(), "旧门类配方仍可读")

	var _generic: Array = _data.Table("craftRecipes")
	Check(_generic is Array, "通用配方表已加载")
	if not (_generic is Array):
		Finish()
		return
	(_doors as Array).append({"id": "probeDoor", "name": "探针门类", "table": "craftRecipes", "order": 99})
	(_generic as Array).append({
		"id": 99901, "tag": "probeRecipe", "name": "探针配方", "door": "probeDoor",
		"output": {"conPotion": 1}, "materials": {"matWood": 1},
		"blueprint": "bpAlchemyMinorHealing", "durationSeconds": 0.1,
		"workbench": "none", "landing": "bag",
	})
	var _list2: Array = CRAFT_RULES.Doors(_data)
	var _hasDoor := false
	for _entry in _list2:
		if str((_entry as Dictionary).get("id", "")) == "probeDoor":
			_hasDoor = true
	Check(_hasDoor, "只加门类数据行即出现在清单")
	Check(CRAFT_RULES.Recipes(_data, "probeDoor").size() == 1, "新门类配方按 door 过滤")
	Check(not CRAFT_RULES.FindRecipe(_data, "probeRecipe").is_empty(), "按 tag 能跨门类找到新配方")
	Finish()


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("PASS " + label)
	else:
		fail += 1
		print("FAIL " + label)


func Finish() -> void:
	print("CRAFT_DOORS_PROBE checks=%d failed=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)