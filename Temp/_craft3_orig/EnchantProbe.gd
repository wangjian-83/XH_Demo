extends Node

## 附魔探针（WOW 口径）：
##  1) 附魔带属性词条：穿上后英雄属性按词条叠加。
##  2) 附魔带触发：攻击后真伤/每三次真伤/概率状态/吸血/概率技能都能在战斗核心里执行。
##  3) 只认已学会图纸；一件装备一个附魔位；重附覆盖旧附魔。
##  4) 制作面板附魔页：列出已学会配方、选已穿戴目标、完成附魔。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/_enchant_probe.tscn

const GRID_BATTLE_SCRIPT := preload("res://Assets/Scripts/Battle/core/GridBattle.gd")

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _bootOk: bool = await Kernel.Boot()
	Check(_bootOk, "kernelBoot")
	if not _bootOk:
		Finish()
		return
	var _data = Kernel.GetService("data")
	var _meta = Kernel.GetService("meta")
	ProbeContent(_data)
	ProbeMetaMods(_meta, _data)
	ProbeBlueprintGate(_meta, _data)
	await ProbeCraftPanel(_meta, _data)
	ProbeBattleTriggers()
	Finish()


func ProbeContent(data) -> void:
	var _attribute: Dictionary = data.Enchantment("主手武器·属性附魔")
	Check((_attribute.get("mods", {}) as Dictionary).get("atk", 0) == 4, "数据：烈焰属性附魔带 atk 4 词条")
	var _recipe: Dictionary = data.EnchantRecipe("主手武器·触发效果")
	Check(str(_recipe.get("blueprint", "")) == "主手武器·触发效果图纸", "数据：烈焰配方要图纸")
	Check(not data.Item("主手武器·触发效果图纸").is_empty(), "数据：附魔图纸物品存在")
	Check(str(_recipe.get("door", "")) == "enchant", "数据：配方门类为附魔")


func ProbeMetaMods(meta, data) -> void:
	ResetSave()
	data.AddItem("青锋剑", 1)
	var _uid := FindUid(data, "青锋剑")
	var _worn: Dictionary = meta.EquipFromStack("剑客", _uid)
	Check(bool(_worn.get("ok", false)), "穿戴：武器已穿上")
	var _equipUid := str(_worn.get("uid", ""))
	var _before: Dictionary = meta.HeroSummary("剑客")
	var _applied: Dictionary = meta.ApplyEnchant(_equipUid, "主手武器·属性附魔")
	Check(bool(_applied.get("ok", false)), "附魔：属性附魔写入成功")
	var _afterAttribute: Dictionary = meta.HeroSummary("剑客")
	Check(is_equal_approx(float(_afterAttribute.get("atk", 0.0)) - float(_before.get("atk", 0.0)), 4.0),
		"属性：附魔 atk 词条叠加到英雄（%.1f → %.1f）" % [
			float(_before.get("atk", 0.0)), float(_afterAttribute.get("atk", 0.0))])
	Check(str((meta.EquipmentInstance(_equipUid) as Dictionary).get("enchantId", "")) == "主手武器·属性附魔",
		"附魔位：装备记录属性附魔")
	var _effectApplied: Dictionary = meta.ApplyEnchant(_equipUid, "主手武器·触发效果")
	Check(bool(_effectApplied.get("ok", false)), "重附：效果附魔覆盖成功")
	var _afterEffect: Dictionary = meta.HeroSummary("剑客")
	Check(is_equal_approx(float(_afterEffect.get("atk", 0.0)), float(_before.get("atk", 0.0))),
		"重附：旧属性附魔被覆盖")
	Check(str((meta.EquipmentInstance(_equipUid) as Dictionary).get("enchantId", "")) == "主手武器·触发效果",
		"重附：只保留一个效果附魔位")
	var _unit := HeroUnit(meta.BuildWorldParty(), "剑客")
	var _triggers: Array = _unit.get("triggers", [])
	Check(_triggers.size() == 1 and str((_triggers[0] as Dictionary).get("type", "")) == "onAttackTrueDamage",
		"战斗单位：附魔触发已带入")
	var _reapply: Dictionary = meta.ApplyEnchant(_equipUid, "主手武器·属性附魔")
	Check(bool(_reapply.get("ok", false)), "重附：属性附魔覆盖效果附魔")
	Check(str((meta.EquipmentInstance(_equipUid) as Dictionary).get("enchantId", "")) == "主手武器·属性附魔",
		"重附：只保留一个附魔位")
	var _unitAfter := HeroUnit(meta.BuildWorldParty(), "剑客")
	Check((_unitAfter.get("triggers", []) as Array).is_empty(), "重附：旧触发效果被覆盖")


func ProbeBlueprintGate(meta, data) -> void:
	ResetSave()
	data.AddItem("青锋剑", 1)
	var _uid := FindUid(data, "青锋剑")
	var _worn: Dictionary = meta.EquipFromStack("剑客", _uid)
	var _equipUid := str(_worn.get("uid", ""))
	var _locked: Dictionary = meta.CraftEnchant(_equipUid, "主手武器·触发效果")
	Check(str(_locked.get("error", "")) == "blueprintLocked", "图纸：未学会时拦下附魔")
	data.LearnRecipe("主手武器·触发效果图纸")
	data.AddCurrency("enchantDust", 10)
	var _dustBefore: int = data.GetCurrency("enchantDust")
	var _ok: Dictionary = meta.CraftEnchant(_equipUid, "主手武器·触发效果")
	Check(bool(_ok.get("ok", false)), "图纸：学会后可附魔")
	Check(int(data.GetCurrency("enchantDust")) == _dustBefore - 3, "消耗：附魔尘扣 3")
	Check(str((meta.EquipmentInstance(_equipUid) as Dictionary).get("enchantId", "")) == "主手武器·触发效果",
		"落点：附魔写到装备实例")


func ProbeCraftPanel(meta, data) -> void:
	ResetSave()
	data.AddItem("青锋剑", 1)
	var _uid := FindUid(data, "青锋剑")
	meta.EquipFromStack("剑客", _uid)
	data.LearnRecipe("主手武器·触发效果图纸")
	data.AddCurrency("enchantDust", 10)
	var _ui = Kernel.GetService("ui")
	var _view = _ui.OpenPopup(&"craft")
	Check(_view != null, "面板：制作面板打开")
	if _view == null:
		return
	await get_tree().process_frame
	_view.call("SelectDoor", "enchant")
	await get_tree().process_frame
	var _row = _view.get("enchantRow")
	var _craftButton = _view.get("craftButton")
	Check(_row != null and _row.visible, "面板：附魔页显示目标选择")
	Check(_craftButton != null and not _craftButton.disabled, "面板：可制作状态")
	_craftButton.pressed.emit()
	await get_tree().process_frame
	var _charView = null
	for _entry in (_ui.get("stack") as Array):
		if _entry is Dictionary and str((_entry as Dictionary).get("id", "")) == "character":
			_charView = (_entry as Dictionary).get("view")
			break
	Check(_charView != null, "面板：附魔时带出角色面板")
	if _charView != null:
		_charView.call("OnDollSlotPressed", "weapon")
	await get_tree().create_timer(2.5).timeout
	var _enchanted: Dictionary = meta.EquipmentInstance(str(meta.Equipped("剑客").get("weapon", "")))
	Check(str(_enchanted.get("enchantId", "")) == "主手武器·触发效果", "面板：读条后附魔写入装备")
	_view.Close()
	await get_tree().process_frame


func ProbeBattleTriggers() -> void:
	var _core = GRID_BATTLE_SCRIPT.new()
	var _party := [{
		"uid": "hero:c", "side": "blue", "name": "附魔者", "hp": 50.0, "maxHp": 100.0,
		"atk": 10.0, "def": 0.0, "speed": 10.0, "level": 1, "sizeW": 1, "sizeH": 1,
		"crit": 0.0, "dodge": 0.0, "skills": [], "statuses": {}, "attackCount": 3,
		"triggers": [
			{"type": "onAttackTrueDamage", "value": 12.0},
			{"type": "onThirdAttackTrueDamage", "value": 25.0},
			{"type": "onAttackStatus", "status": "slow", "chance": 1.0, "duration": 2},
			{"type": "onDamageLifesteal", "value": 0.1},
			{"type": "onAttackSkill", "skillId": "2", "chance": 1.0},
		],
	}]
	var _enemies := [{
		"uid": "enemy:t", "side": "red", "name": "木桩", "hp": 200.0, "maxHp": 200.0,
		"atk": 1.0, "def": 0.0, "speed": 1.0, "level": 1, "sizeW": 1, "sizeH": 1,
		"skills": [], "statuses": {},
		"crit": 0.0, "dodge": 0.0,
	}]
	var _content := {
		"skills": {
			"2": {"id": 2, "name": "附魔火球", "category": "magic", "targetSide": "enemy",
				"shape": "point", "gridRange": 9, "power": 0.0,
				"effects": [{"type": "damage", "ratio": 0.0, "flat": 5}]},
		},
		"statuses": {"slow": {"id": "slow", "name": "迟缓"}},
		"combatRules": {"randomRange": 0.0, "minDamage": 1.0,
			"critScale": 0.0, "minCritRate": 0.0, "maxCritRate": 0.0},
	}
	_core.Setup(_party, _enemies, _content, 7)
	_core.set("actionDamage", 100)
	var _events: Array = []
	_core.call("applyEnchantTriggers", _core.ByUid["hero:c"], _core.ByUid["enemy:t"], _events)
	var _target: Dictionary = _core.ByUid["enemy:t"]
	Check(int(_target.get("hp", 200.0)) == 158, "触发：真伤 12+25+技能 5 扣血（%d）" % int(_target.get("hp", 200.0)))
	Check((_target.get("statuses", {}) as Dictionary).has("slow"), "触发：概率状态已附加")
	Check(int(_core.ByUid["hero:c"].get("hp", 0.0)) == 60, "触发：吸血回复 10（%d）" % int(_core.ByUid["hero:c"].get("hp", 0.0)))


func ResetSave() -> void:
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false


func FindUid(data, defId: String) -> String:
	for _raw in data.AllStacks():
		if _raw is Dictionary and str((_raw as Dictionary).get("defId", "")) == defId:
			return str((_raw as Dictionary).get("uid", ""))
	return ""


func HeroUnit(party: Array, heroId: String) -> Dictionary:
	for _raw in party:
		if _raw is Dictionary and str((_raw as Dictionary).get("heroId", "")) == heroId:
			return _raw
	return {}


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("  FAIL  " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	if not firstFail.is_empty():
		print("FIRST FAIL: " + firstFail)
	get_tree().quit(0 if fail == 0 else 1)
