extends Node



const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const SLOTS := preload("res://Assets/Scripts/Meta/MetaModelDefine.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	await Kernel.Boot()
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	var _data = Kernel.GetService("data")
	var _meta = Kernel.GetService("meta")
	var _table: Dictionary = SCHEMA.GetTable("affixes")
	var _keys: Array = []
	for _group in _table.get("groups", []):
		for _field in (_group as Dictionary).get("fields", []):
			_keys.append(str((_field as Dictionary).get("key", "")))
	Check(_keys.has("slot") and not _keys.has("slots"), "附魔编辑器使用单一装备部位字段")
	Check(_keys.has("mods") and _keys.has("skills") and not _keys.has("type"),
		"附魔可同时配置属性与附加技能（无类型互斥）")

	var _legacySlots := false
	var _badRows := 0
	for _raw in _data.Table("affixes"):
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		if _row.has("slots"):
			_legacySlots = true
		var _slot := str(_row.get("slot", ""))
		if _slot.is_empty():
			continue
		var _skills: Variant = _row.get("skills", [])
		var _mods: Variant = _row.get("mods", {})
		if not SLOTS.EQUIP_SLOTS.has(_slot) or not (_skills is Array) or not (_mods is Dictionary):
			_badRows += 1
		elif (_skills as Array).is_empty() and (_mods as Dictionary).is_empty():
			_badRows += 1
	Check(not _legacySlots, "旧的多部位数组已迁移为单部位")
	Check(_badRows == 0, "附魔行部位有效且至少有属性或附加技能（坏行 %d）" % _badRows)

	var _npcSlots: Array = []
	for _raw in _data.Table("npcTeach"):
		if not (_raw is Dictionary):
			continue
		var _teachKey := str((_raw as Dictionary).get("tag", "")).strip_edges()
		if _teachKey.is_empty():
			_teachKey = str((_raw as Dictionary).get("name", "")).strip_edges()
		if _teachKey != "百草堂 · 传授":
			continue
		for _offer in (_raw as Dictionary).get("offers", []):
			if not (_offer is Dictionary):
				continue
			var _recipeTag := str((_offer as Dictionary).get("recipe", ""))
			if _data.EnchantRecipe(_recipeTag).is_empty():
				continue
			var _recipe: Dictionary = _data.EnchantRecipe(_recipeTag)
			var _enchant: Dictionary = _data.Affix(str(_recipe.get("output", "")))
			var _slot := str(_enchant.get("slot", ""))
			if not _slot.is_empty() and not _npcSlots.has(_slot):
				_npcSlots.append(_slot)
	Check(_npcSlots.size() == 8, "NPC 八个测试附魔覆盖八个不同部位（实际 %d）" % _npcSlots.size())
	Check(not _npcSlots.has("weapon") or _npcSlots.size() > 1, "NPC 测试附魔不再全是武器")

	_data.AddItem("皮手套·左", 1)
	var _gloveUid := FindUid(_data, "皮手套·左")
	var _gloveWorn: Dictionary = await _meta.EquipFromStack("剑客", _gloveUid)
	var _gloveInstance := str(_gloveWorn.get("uid", ""))
	var _agility: Dictionary = _data.Affix("左手套·属性附魔")
	var _agilitySkills: Array = _agility.get("skills", [])
	Check(str(_agility.get("slot", "")) == "gloveL"
		and not (_agility.get("mods", {}) as Dictionary).is_empty() and _agilitySkills.is_empty(),
		"敏捷测试附魔绑定左手套属性")
	var _gloveOk: Dictionary = _meta.ApplyEnchant(_gloveInstance, "左手套·属性附魔")
	Check(bool(_gloveOk.get("ok", false)), "左手套可以附敏捷属性")

	_data.AddItem("玄铁甲", 1)
	var _armorUid := FindUid(_data, "玄铁甲")
	var _armorWorn: Dictionary = await _meta.EquipFromStack("剑客", _armorUid)
	var _armorInstance := str(_armorWorn.get("uid", ""))
	var _wrong: Dictionary = _meta.ApplyEnchant(_armorInstance, "左手套·属性附魔")
	Check(str(_wrong.get("error", "")) == "slotMismatch", "左手套附魔不能附到胸甲")
	var _triggerEnchant: Dictionary = _data.Affix("胸甲·触发效果")
	var _triggerSkills: Array = _triggerEnchant.get("skills", [])
	Check(str(_triggerEnchant.get("slot", "")) == "armor" and not _triggerSkills.is_empty(),
		"触发测试附魔绑定胸甲触发效果")
	var _armorOk: Dictionary = _meta.ApplyEnchant(_armorInstance, "胸甲·触发效果")
	Check(bool(_armorOk.get("ok", false)), "胸甲可以附触发效果")
	Finish()


func FindUid(data, defId: String) -> String:
	for _raw in data.AllStacks():
		if _raw is Dictionary and str((_raw as Dictionary).get("defId", "")) == defId:
			return str((_raw as Dictionary).get("uid", ""))
	return ""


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
