extends SceneTree

## 空执行块编译探针：两个 null service 必须能独立加载且方法面齐全。
func _initialize() -> void:
	var _ds = load("res://Assets/Scripts/Data/NullDataService.gd").new()
	var _qs = load("res://Assets/Scripts/Quest/NullQuestService.gd").new()
	var _ok := true
	_ok = _ok and _ds.has_method("CountItem") and _ds.has_method("TakeItem")
	_ok = _ok and int(_ds.CountItem("matWood")) == 0 and not bool(_ds.TakeItem("matWood", 1))
	_ok = _ok and _qs.has_method("AdvanceCollect") and _qs.has_method("ClaimRewards") \
		and _qs.has_method("QuestComplete") and _qs.has_method("QuestName") \
		and _qs.has_method("CollectRequirements")
	_ok = _ok and int(_qs.AdvanceCollect("1", "matWood", 3)) == 0 \
		and (_qs.ClaimRewards("1") as Array).is_empty() \
		and not bool(_qs.QuestComplete("1")) \
		and str(_qs.QuestName("1")).is_empty() \
		and (_qs.CollectRequirements("1") as Array).is_empty()
	print("[NULL_SERVICES] %s" % ("PASS" if _ok else "FAIL"))
	quit(0 if _ok else 1)
