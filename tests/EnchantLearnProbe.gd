extends Node

## 附魔学习探针：四条测试附魔必须能从 NPC 传授列表学会，扣金币并写入已学会。
## 运行：godot --headless --path . res://tests/EnchantLearnProbe.tscn

const CRAFT_RULES := preload("res://Assets/Scripts/Craft/CraftRules.gd")
const VIEW_SCENE := "res://Assets/Resources/UI/Npc/LearnListView.tscn"
const TARGETS := {
	"左手套·属性附魔": "左手套·属性附魔图纸",
	"胸甲·触发效果": "胸甲·触发效果图纸",
	"靴子·触发效果": "靴子·触发效果图纸",
	"腰带·属性附魔": "腰带·属性附魔图纸",
}

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _ok: bool = await Kernel.Boot()
	Check(_ok, "kernelBoot")
	if not _ok:
		Finish()
		return
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false
	var _data = Kernel.GetService("data")
	var _teach: Dictionary = _data.NpcTeach("百草堂 · 传授")
	Check(not _teach.is_empty(), "百草堂传授表存在")
	var _offered: Dictionary = {}
	var _prices: Dictionary = {}
	for _raw in (_teach.get("offers", []) as Array):
		if _raw is Dictionary:
			var _recipeTag := str((_raw as Dictionary).get("recipe", ""))
			_offered[_recipeTag] = true
			_prices[_recipeTag] = maxi(0, int((_raw as Dictionary).get("price", 0)))
	for _recipeTag in TARGETS.keys():
		Check(_offered.has(str(_recipeTag)), "传授列表包含：" + str(_recipeTag))
		var _blueprint := str(TARGETS[_recipeTag])
		Check(not _data.Item(_blueprint).is_empty(), "图纸物品存在：" + _blueprint)
		var _recipe: Dictionary = _data.EnchantRecipe(str(_recipeTag))
		Check(str(_recipe.get("blueprint", "")) == _blueprint, "配方引用图纸：" + str(_recipeTag))

	var _scene: PackedScene = load(VIEW_SCENE)
	Check(_scene != null, "学习列表场景可加载")
	if _scene == null:
		Finish()
		return
	var _view = _scene.instantiate()
	add_child(_view)
	_view.Open({"teach": "百草堂 · 传授"}, null)
	await get_tree().process_frame
	_data.AddCurrency("gold", 100)
	for _recipeTag in TARGETS.keys():
		var _blueprint := str(TARGETS[_recipeTag])
		var _recipe: Dictionary = _data.EnchantRecipe(str(_recipeTag))
		var _price := int(_prices.get(str(_recipeTag), 0))
		var _before: int = _data.GetCurrency("gold")
		var _entry := {"recipe": str(_recipeTag), "price": _price}
		await _view.call("Learn", _entry, _recipe)
		Check(_data.IsRecipeLearned(_blueprint), "NPC 学习写入已学会：" + _blueprint)
		Check(int(_data.GetCurrency("gold")) == _before - _price, "NPC 学习扣金币：" + _blueprint)
		var _check: Dictionary = CRAFT_RULES.Check(_data, _recipe, [])
		Check(bool(_check.get("ok", false)), "学会后制作校验通过：" + str(_recipeTag))
	_view.queue_free()
	Finish()


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	if not firstFail.is_empty():
		print("FIRST FAIL: " + firstFail)
	get_tree().quit(0 if fail == 0 else 1)
