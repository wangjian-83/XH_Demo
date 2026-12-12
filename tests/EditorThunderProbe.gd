extends Node

## 一次性探针：随机地图面板里"雷击"参数条（是否固定 + 触发几率）。
## 只验数据通路，不验画面：
##   1) 锁住时 _collect_random_params() 必须写出 random_params.thunder.chance，
##      且等于滑条读数的百分之一；没锁时必须不写（进游戏按种子重摇）。
##   2) _apply_random_params() 必须把存档里的 chance 反灌回滑条并按下"固"锁；
##      存档里没有 chance 时锁必须是松的。
##   3) 面板滑条范围是 0..100（百分数），默认 8。

const PANEL := "res://Addons/RandomMapEditor/MapEditorPanel.tscn"

var panel: Control


func _ready() -> void:
	var _packed := load(PANEL) as PackedScene
	if _packed == null:
		print("FAIL panel_scene_missing")
		get_tree().quit(1)
		return
	panel = _packed.instantiate()
	add_child(panel)
	await get_tree().process_frame
	await get_tree().process_frame
	Run()


func Check(ok: bool, label: String, detail: String) -> void:
	if ok:
		print("PASS %s" % label)
	else:
		print("FAIL %s | %s" % [label, detail])
		failed = true


var failed := false


func Run() -> void:
	var _lock := panel.get("rainThunderLock") as CheckBox
	var _slider := panel.get("rainThunderChance") as HSlider
	var _label := panel.get("rainThunderValue") as Label
	if _lock == null or _slider == null or _label == null:
		print("FAIL nodes_missing lock=%s slider=%s label=%s" % [
			str(_lock), str(_slider), str(_label)])
		get_tree().quit(1)
		return
	print("PROBE slider min=%.1f max=%.1f step=%.1f default=%.1f label=%s" % [
		_slider.min_value, _slider.max_value, _slider.step, _slider.value, _label.text])
	Check(_slider.min_value == 0.0 and _slider.max_value == 100.0 and _slider.step == 1.0,
		"sliderRange", "min=%.1f max=%.1f step=%.1f" % [
			_slider.min_value, _slider.max_value, _slider.step])

	# 1) 锁住 → 写盘；读数跟滑条同步。
	_slider.value = 12.0
	panel.call("UpdateThunderLabel")
	_lock.button_pressed = true
	var _locked: Dictionary = panel.call("CollectRandomParams")
	var _lockedEntry: Dictionary = _locked.get("thunder", {})
	print("PROBE locked=%s label=%s" % [str(_lockedEntry), _label.text])
	Check(_lockedEntry.has("chance"), "lockedWritesChance", "thunder=%s" % str(_lockedEntry))
	Check(absf(float(_lockedEntry.get("chance", -1.0)) - 0.12) < 0.0001,
		"lockedChanceValue", "chance=%s expected 0.12" % str(_lockedEntry.get("chance")))
	Check(_label.text == "12%", "labelSyncs", "label=%s expected 12%%" % _label.text)

	# 2) 不锁 → 不写。
	_lock.button_pressed = false
	var _unlocked: Dictionary = panel.call("CollectRandomParams")
	Check((_unlocked.get("thunder", {}) as Dictionary).is_empty(), "unlockedNoChance",
		"thunder=%s expected {}" % str(_unlocked.get("thunder")))

	# 3) 存档反灌：滑条与锁都要跟着回去。
	panel.call("ApplyRandomParams", {"thunder": {"chance": 0.03}, "weather": {}})
	print("PROBE applied slider=%.1f lock=%s label=%s" % [
		_slider.value, str(_lock.button_pressed), _label.text])
	Check(absf(_slider.value - 3.0) < 0.01, "applySetsSlider",
		"slider=%.1f expected 3" % _slider.value)
	Check(_lock.button_pressed, "applyLocks", "lock=false expected true")
	Check(_label.text == "3%", "applyLabel", "label=%s expected 3%%" % _label.text)

	# 4) 存档里没有 chance（旧图）：锁是松的，滑条保持随机摇出来的值不动。
	_slider.value = 17.0
	panel.call("ApplyRandomParams", {"weather": {}})
	print("PROBE legacy slider=%.1f lock=%s" % [_slider.value, str(_lock.button_pressed)])
	Check(not _lock.button_pressed, "legacyUnlocked", "lock=true expected false")
	Check(absf(_slider.value - 17.0) < 0.01, "legacyKeepsSlider",
		"slider=%.1f expected 17" % _slider.value)

	# 5) 随机重摇也落在低概率带（1%~25%），且锁住时不动。
	_lock.button_pressed = true
	_slider.value = 20.0
	var _seedSpin := panel.seedSpin as SpinBox
	_seedSpin.value = 4321
	print("PROBE reroll locked slider=%.1f" % _slider.value)
	Check(absf(_slider.value - 20.0) < 0.01, "rerollRespectsLock",
		"slider=%.1f expected 20 (锁住不许被重摇改)" % _slider.value)
	_lock.button_pressed = false
	_seedSpin.value = 777
	var _rolled := _slider.value
	print("PROBE reroll unlocked slider=%.1f" % _rolled)
	Check(_rolled >= 1.0 and _rolled <= 25.0, "rerollInBand",
		"slider=%.1f expected 1..25" % _rolled)

	if failed:
		print("PROBE RESULT FAIL")
		get_tree().quit(1)
		return
	print("PROBE RESULT PASS")
	get_tree().quit(0)
