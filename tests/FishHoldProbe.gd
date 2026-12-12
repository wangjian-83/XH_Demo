extends Node

## 鱼窝停跳/静默/咬钩翻腾探针（真世界加载）：
##   A) 世界里能铺出鱼窝；
##   B) hold_spot：这窝 held=true，鱼跳计时冻结（把计时强制拨到点也照样不跳）；
##   C) release_hold：held=false、进入 10 秒静默，静默里强制到点也不跳；
##   D) 静默清零后：强制到点，鱼恢复起跳排程（next 被推到未来）；
##   E) set_bite(true/false)：鱼点标记的翻腾开关。
## 用法：Godot --headless --path . res://tests/FishHoldProbe.tscn

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const LOAD_DEADLINE_MS := 90000
const WATCHDOG_SECONDS := 240.0
const RESUME_CD := 10.0

var passCount := 0
var fail := 0
var firstFail := ""
var finished := false


func _ready() -> void:
	var _timer := get_tree().create_timer(WATCHDOG_SECONDS)
	_timer.timeout.connect(func() -> void:
		if not finished:
			print("PROBE watchdog FAIL")
			fail += 1
			Finish())
	Run.call_deferred()


func Run() -> void:
	Kernel.Saves.SlotId = "fishHoldProbe"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	if not await Kernel.Boot():
		Check(false, "kernelBoot")
		Finish()
		return
	var _packed := load(WORLD_SCENE) as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	var _view: Node = _packed.instantiate()
	_host.add_child(_view)
	var _deadline := Time.get_ticks_msec() + LOAD_DEADLINE_MS
	while not bool(_view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	if not bool(_view.get("loaded")):
		Check(false, "worldLoaded")
		Finish()
		return
	Check(true, "worldLoaded")
	var _inputView: Variant = _view.get("inputView")
	var _fish: Variant = _inputView.get("fishMod") if _inputView != null else null
	Check(_fish != null and is_instance_valid(_fish), "aFishMod")
	if _fish == null:
		Finish()
		return
	var _t0 := Time.get_ticks_msec()
	while (_fish.call("Spots") as Array).is_empty() and Time.get_ticks_msec() - _t0 < 15000:
		await get_tree().process_frame
	var _spots: Array = _fish.call("Spots")
	Check(not _spots.is_empty(), "aSpotExists")
	if _spots.is_empty():
		Finish()
		return
	var _spot: Dictionary = _spots[0]
	var _cell: Vector2i = _spot["cell"]
	var _marker: Variant = _spot.get("marker", null)
	# B hold：这窝冻结
	_fish.call("HoldSpot", _cell)
	Check(bool(_spot.get("held", false)), "bHeld")
	ForceDue(_spot)
	await get_tree().process_frame
	await get_tree().process_frame
	Check(AllDue(_spot), "bFrozenWhileHeld", Nexts(_spot))
	# C release：进入 10 秒静默
	_fish.call("ReleaseHold", _cell)
	Check(not bool(_spot.get("held", true)), "cReleased")
	var _cd := float(_spot.get("holdCd", 0.0))
	Check(_cd > RESUME_CD - 1.5 and _cd <= RESUME_CD, "cCooldownSet", "cd=%f" % _cd)
	ForceDue(_spot)
	await get_tree().process_frame
	await get_tree().process_frame
	Check(AllDue(_spot), "cCdBlocksJump", Nexts(_spot))
	# D 静默清零：恢复起跳排程
	_spot["holdCd"] = 0.0
	ForceDue(_spot)
	await get_tree().process_frame
	await get_tree().process_frame
	Check(not AllDue(_spot), "dResumeJump", Nexts(_spot))
	# E 咬钩翻腾开关
	if _marker != null and is_instance_valid(_marker):
		_fish.call("SetBite", _cell, true)
		Check(bool(_marker.call("IsBiting")), "eBiteOn")
		_fish.call("SetBite", _cell, false)
		Check(not bool(_marker.call("IsBiting")), "eBiteOff")
	else:
		Check(false, "eMarker", "窝没有标记节点")
	Finish()


## 把这窝每条鱼的起跳计时强制拨到“已到点”。
func ForceDue(spot: Dictionary) -> void:
	for _raw in spot["fish"]:
		(_raw as Dictionary)["next"] = -1.0


## 全部计时是否仍停在“已到点”未动（=这窝被冻结、一条都没起跳）。
func AllDue(spot: Dictionary) -> bool:
	for _raw in spot["fish"]:
		if float((_raw as Dictionary)["next"]) > 0.0:
			return false
	return true


func Nexts(spot: Dictionary) -> String:
	var _parts: Array = []
	for _raw in spot["fish"]:
		_parts.append("%.2f" % float((_raw as Dictionary)["next"]))
	return ",".join(_parts)


func Check(condition: bool, label: String, detail: String = "") -> void:
	if condition:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = "%s: %s" % [label, detail]
		print("PROBE %s FAIL%s" % [label, "" if detail.is_empty() else ": " + detail])


func Finish() -> void:
	if finished:
		return
	finished = true
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
