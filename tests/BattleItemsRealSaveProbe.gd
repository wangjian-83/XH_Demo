extends Node

## 用真实云存档复现战斗道具池为空的问题：只读真实数据，不改产品代码。

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	Kernel.Saves.SlotId = "battleItemsRealSaveProbe"
	Kernel.Saves.Backend = null
	Kernel.Saves.offline = true
	Kernel.Saves.hydrated = true
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false
	Check(await Kernel.Boot(), "Kernel.boot")
	var _path := "res://Temp/real_save_dev.json"
	var _text := FileAccess.get_file_as_string(_path)
	Check(not _text.is_empty(), "读到真实存档快照")
	var _parsed: Variant = JSON.parse_string(_text)
	Check(_parsed is Dictionary, "真实存档可解析")
	if _parsed is Dictionary:
		Kernel.Saves.Data = _parsed
	var _data = Kernel.GetService("data")
	print("  board 条数 = ", _data.BoardCount())
	for _id in ["小血瓶", "四君子汤", "治疗药水", "青锋剑", "火攻灵符", "透视符"]:
		var _def: Dictionary = _data.Item(_id)
		print("  item(%s) 命中=%s battle_item_type=%s battle_use=%s count=%d" % [
			_id, not _def.is_empty(), str(_def.get("battleItemType", "")),
			str(_def.get("battleUse", {})), _data.CountItem(_id)])
	var _battle: BattleService = Kernel.GetService("battle")
	var _built: Dictionary = _battle.call("CreateBattleRuntime", {
		"party": [{"uid": "b1", "name": "蓝方", "side": "blue", "level": 1,
			"atk": 40.0, "maxHp": 400.0, "hp": 400.0, "def": 0.0,
			"speed": 30.0, "crit": 0.0, "critDamage": 1.5, "dodge": 0.0,
			"move": 9, "skills": [], "statuses": {}, "cooldowns": {}}],
		"enemies": ["白泽"],
		"level": 1,
		"seed": 7,
	}, false)
	Check(bool(_built.get("ok", false)), "真实战斗服务建池成功")
	if bool(_built.get("ok", false)):
		var _runtime: GridBattle = _built.get("runtime")
		var _pool: Dictionary = _runtime.BattleItemsOf("blue")
		print("  蓝方道具池 = ", _pool)
		var _defsKeys: Array = (_runtime.get("itemDefs") as Dictionary).keys()
		print("  _item_defs 键数 = ", _defsKeys.size(), " 含小血瓶=", _defsKeys.has("小血瓶"),
			" 含四君子汤=", _defsKeys.has("四君子汤"), " 含治疗药水=", _defsKeys.has("治疗药水"))
		for _id in _pool.keys():
			var _def: Dictionary = _runtime.ItemDef(_id)
			print("  池内 %s -> def 命中=%s type=%s" % [_id, not _def.is_empty(),
				"" if _def.is_empty() else str(_def.get("battleItemType", ""))])
		Check(_pool.size() > 0, "真实存档下蓝方道具池非空")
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
