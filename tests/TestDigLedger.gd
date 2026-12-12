extends SceneTree

## 挖掘账本自测：多次挖掘、挖空、刷新、空格、快照往返。
## 运行：godot --headless --path <项目> --script res://tests/TestDigLedger.gd

const LEDGER := preload("res://Assets/Scripts/Adventure/WorldDigLedger.gd")

var passCount := 0
var fail := 0
var day := 10


func _initialize() -> void:
	print("=== 挖掘账本自测 ===")
	var _ledger := LEDGER.new()
	_ledger.Setup([
		{"x": 5, "y": 5, "type": "oreIron", "level": 2, "hits": 3, "loot": "battleCommon",
			"lootCount": 1, "respawnDays": 2},
		{"x": 6, "y": 5, "type": "gemVein", "level": 4, "hits": 1, "loot": "battleCommon",
			"lootCount": 1, "respawnDays": 0},
	], func() -> int: return day)

	var _deep := Vector2i(5, 5)
	var _shallow := Vector2i(6, 5)
	var _empty := Vector2i(7, 7)
	Check(_ledger.HasGoods(_deep), "深坑初始有货")
	Check(not _ledger.HasGoods(_empty), "空格没有货")
	Check(_ledger.GoodsAt(_empty).is_empty(), "空格不带类型")
	Check(_ledger.has_method("GoodsWithin"), "账本支持按范围查询有货格")
	if _ledger.has_method("GoodsWithin"):
		var _near: Dictionary = _ledger.GoodsWithin(_deep, 1)
		Check(_near.size() == 2 and _near.has(_deep) and _near.has(_shallow), "范围查询只返回附近有货格")
		var _centerOnly: Dictionary = _ledger.GoodsWithin(_deep, 0)
		Check(_centerOnly.size() == 1 and _centerOnly.has(_deep), "半径 0 只返回中心格")
		Check(_ledger.GoodsWithin(Vector2i(20, 20), 1).is_empty(), "远处空格不返回数据")

	var _first: Dictionary = _ledger.dig(_deep)
	Check(bool(_first.get("ok", false)) and not bool(_first.get("done", false)), "深坑第一下不出货")
	Check(bool(_ledger.HasGoods(_deep)), "挖一下后仍有货")
	var _second: Dictionary = _ledger.dig(_deep)
	Check(not bool(_second.get("done", false)), "深坑第二下仍不出货")
	var _third: Dictionary = _ledger.dig(_deep)
	Check(bool(_third.get("done", false)), "深坑第三下出货")
	Check(str(_third.get("loot", "")) == "battleCommon" and int(_third.get("lootCount", 0)) == 1, "出货带掉落池与数量")
	Check(not _ledger.HasGoods(_deep), "出货后挖空")
	Check(_ledger.dig(_deep).get("done", false) == false, "挖空后再挖不出货")

	var _shallowResult: Dictionary = _ledger.dig(_shallow)
	Check(bool(_shallowResult.get("done", false)), "浅坑一次出货")
	Check(_ledger.dig(_empty).get("done", false) == false, "空格照常挖但没有产出")

	# 空格不占快照、不占行
	Check(_ledger.ExportState().size() == 1, "快照只保留刷新中的深坑（实测 %d）" % _ledger.ExportState().size())

	# 刷新：深坑 respawn 2 天，空格 respawn 0 已删
	Check(_ledger.RefreshDue(11) == 0, "第 11 天还没到刷新")
	Check(not _ledger.HasGoods(_deep), "未到期仍空")
	Check(_ledger.RefreshDue(12) == 1, "第 12 天恢复 1 格")
	Check(_ledger.HasGoods(_deep), "刷新后又有货")
	Check(_ledger.GoodsAt(_deep).get("level", 0) == 2, "刷新后保留原等级")

	# 再挖满一轮后导出，重建账本应还原挖空状态
	_ledger.dig(_deep)
	_ledger.dig(_deep)
	_ledger.dig(_deep)
	var _exported: Array = _ledger.ExportState()
	var _restored := LEDGER.new()
	_restored.Setup(_exported, func() -> int: return day)
	Check(not _restored.HasGoods(_deep), "快照恢复后仍保持挖空")
	Check(_restored.ExportState().size() == 1, "快照往返不丢行")

	var _clean := LEDGER.new()
	_clean.Setup([], func() -> int: return day)
	Check(not _clean.HasGoods(_deep), "空账本不认任何格")

	print("\nRESULT: %d passed, %d failed" % [passCount, fail])
	quit(0 if fail == 0 else 1)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)
