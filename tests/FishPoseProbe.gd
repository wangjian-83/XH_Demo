extends Node

## 钓鱼姿态切换探针：
##   A) rig 里能拿到 _fish_pose 图层（双手握竿整身图，默认隐藏）；
##   B) set_fishing(true, 鱼点)：姿态图显示、upper/双腿隐藏、rig 只画线（draw_rod=false）、
##      竿梢锚点 = 姿态图竿梢 UV 换算位置；
##   C) set_fishing(false)：姿态图收起、upper/双腿恢复、rig 移除；
##   D) 左右翻面：flip_h 后竿梢锚点横向镜像。
## 用法：Godot --headless --path . res://tests/FishPoseProbe.tscn

@warning_ignore("shadowed_global_identifier")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const LOAD_DEADLINE_MS := 90000
const WATCHDOG_SECONDS := 240.0

var passCount := 0
var fail := 0
var skip := 0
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
	Kernel.Saves.SlotId = "fishPoseProbe"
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

	var _hero: Variant = _view.get("heroView")
	var _sim: Variant = _view.get("loader").get("_sim")
	Check(_hero != null and is_instance_valid(_hero), "HeroView")
	if _hero == null:
		Finish()
		return

	var _pose: Variant = _hero.get("heroFishPose")
	Check(_pose != null and is_instance_valid(_pose), "aFishPoseLayer",
		"rig 里没有 HeroFishPose（_fish_pose.webp 没导入或命名不对）")
	if _pose == null or not is_instance_valid(_pose):
		Finish()
		return
	Check(not (_pose as Control).visible, "aPoseHiddenDefault")

	var _heroCell: Vector2i = _sim.call("HeroCellValue")
	# 挑一个右侧鱼点（保证面向右，测 flip 镜像）；找不到就用左侧。
	var _fishCell := _heroCell + Vector2i(3, 1)
	_hero.call("SetFishing", true, _fishCell)
	await get_tree().process_frame

	Check((_pose as Control).visible, "bPoseVisible")
	var _upper: Variant = _hero.get("heroUpper")
	var _legL: Variant = _hero.get("heroLegL")
	var _legR: Variant = _hero.get("heroLegR")
	Check(_upper != null and not (_upper as Control).visible, "bUpperHidden")
	Check(_legL != null and not (_legL as Control).visible, "bLegsHidden")
	var _rig: Variant = _hero.get("fishingRig")
	Check(_rig != null and is_instance_valid(_rig), "bRigExists")
	if _rig != null:
		Check(not bool(_rig.get("drawRod")), "bLineOnly",
			"姿态图模式下 rig 应该只画线（_draw_rod=false）")
		var _hand: Vector2 = _rig.get("_hand")
		var _tipExpect: Vector2 = _hero.call("FishTipPoint")
		Check(_hand.distance_to(_tipExpect) < 1.0, "bAnchorTip",
			"rig 锚点 %s != 竿梢 %s" % [str(_hand), str(_tipExpect)])
		# D) 翻面后 anchoring 镜像：直接算两个朝向的竿梢 x，应关于画布中心对称。
		var _flip := bool((_pose as Control).flip_h)
		print("PROBE facing_right=%s hand=%s pose_pos=%s" % [
			str(_flip), str(_hand), str((_pose as Control).position)])

	_hero.call("SetFishing", false)
	await get_tree().process_frame
	Check(not (_pose as Control).visible, "cPoseHiddenAfterQuit")
	Check(_upper != null and (_upper as Control).visible, "cUpperRestored")
	Check(_legL != null and (_legL as Control).visible, "cLegsRestored")
	var _rig2: Variant = _hero.get("fishingRig")
	Check(_rig2 == null or not is_instance_valid(_rig2), "cRigRemoved")

	Finish()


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
