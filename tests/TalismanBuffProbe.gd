extends Node

## 日常符探针：双击使用 -> 增益状态+剩余时长 -> 属性生效 -> 到期自动消失。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/TalismanBuffProbe.tscn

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
	ResetSave()
	_data.AddItem("神行符", 1)
	_data.AddItem("透视符", 1)
	var _swiftUid := FindUid(_data, "神行符")
	var _revealUid := FindUid(_data, "透视符")
	var _beforeSpeed := float(_meta.HeroSummary("剑客").get("speed", 0.0))
	var _swift: Dictionary = await _meta.UseFinalItem(_swiftUid)
	Check(bool(_swift.get("ok", false)), "神行符：使用成功")
	Check(_meta.HasBuff("swift"), "神行符：增益状态存在")
	Check(is_equal_approx(float(_meta.BuffMods().get("speedPct", 0.0)), 0.2), "神行符：速度词条 20%")
	var _afterSpeed := float(_meta.HeroSummary("剑客").get("speed", 0.0))
	Check(_afterSpeed > _beforeSpeed, "神行符：英雄速度变快（%.1f → %.1f）" % [_beforeSpeed, _afterSpeed])
	Check(FindUid(_data, "神行符").is_empty(), "神行符：使用后消耗")
	var _reveal: Dictionary = await _meta.UseFinalItem(_revealUid)
	Check(bool(_reveal.get("ok", false)), "透视符：使用成功")
	Check(_meta.HasBuff("reveal"), "透视符：透视状态存在")
	var _buffs: Array = _meta.ActiveBuffs()
	Check(_buffs.size() == 2, "增益：两条同时存在")
	Check(float(_meta.BuffRemain("swift")) > 0.0, "增益：剩余时长可用")
	var _remainBefore := float(_meta.BuffRemain("swift"))
	# 推表才掉时长，且是累减（战斗/营地照走，只有不出帧才停）。
	_meta.TickBuffs(3.0)
	Check(is_equal_approx(float(_meta.BuffRemain("swift")), _remainBefore - 3.0), "推表：按秒累减")
	Check(_meta.HasBuff("swift"), "没到期：一直有效")
	var _remainKeep := float(_meta.BuffRemain("swift"))
	await CheckBuffDrivenByModule(_meta)
	# 把剩余时长推光，验证自动消失与属性回收。
	_meta.TickBuffs(100000.0)
	Check(not _meta.HasBuff("swift"), "到期：神行自动消失")
	Check(not _meta.BuffMods().has("speedPct"), "到期：速度词条撤销")
	var _reverted := float(_meta.HeroSummary("剑客").get("speed", 0.0))
	Check(_reverted <= _beforeSpeed + 0.01, "到期：英雄速度恢复")
	CheckLiveSpeed()
	Finish()


## 走表归模块节点：不进世界，不进战斗也照走（只有不出帧才停）。
func CheckBuffDrivenByModule(meta) -> void:
	var _world = get_tree().get_first_node_in_group("WorldView")
	Check(_world == null, "本探针不在世界场景里（验证场景无关）")
	var _mod: Node = null
	for _child in Kernel.get_children():
		if str(_child.name) == "Mod_meta":
			_mod = _child
			break
	Check(_mod != null, "meta 模块节点挂在 Kernel 下")
	if _mod == null:
		return
	Check(_mod.is_processing(), "模块每帧在推")
	var _before := float(meta.BuffRemain("swift"))
	await get_tree().create_timer(0.4).timeout
	var _after := float(meta.BuffRemain("swift"))
	Check(_after < _before - 0.05, "非世界场景：时长确实在掉（%.2f → %.2f）" % [_before, _after])
	_mod.set_process(false)
	var _parked := float(meta.BuffRemain("swift"))
	await get_tree().create_timer(0.3).timeout
	# 离线等价：没有帧推进，时长一秒都不掉。
	Check(is_equal_approx(float(meta.BuffRemain("swift")), _parked), "停表：剩余时长原样保留")
	_mod.set_process(true)


## 世界侧：增益到期只改速度，不能重建控制器把正在走的路打断。
func CheckLiveSpeed() -> void:
	var _ctrl = load("res://Assets/Scripts/Locomotion/HeroController.gd").new()
	var _model: Dictionary = load("res://Assets/Scripts/Locomotion/LocomotionModel.gd").FromUnit({})
	var _ground = load("res://Assets/Scripts/Locomotion/MediumGround.gd").new()
	_ground.BindSource(func(_cell: Vector2i) -> bool: return true)
	_ctrl.Setup(_model, {"ground": _ground}, Vector2i.ZERO,
		func(cell: Vector2i) -> Vector2: return Vector2(cell) * 32.0)
	_ctrl.SetTierSpeed(360.0)
	Check(is_equal_approx(_ctrl.Speed(), 360.0), "世界侧：改速立即写入（%.1f）" % _ctrl.Speed())
	var _started: bool = _ctrl.RequestMove([Vector2i.ZERO, Vector2i(20, 0)], Vector2.ZERO)
	Check(_started and _ctrl.IsMoving(), "世界侧：起步在走")
	_ctrl.Tick(0.1)
	Check(is_equal_approx(_ctrl.Position().x, 36.0), "世界侧：加速当真在走（%.1fpx）" % _ctrl.Position().x)
	_ctrl.SetTierSpeed(300.0)
	Check(_ctrl.IsMoving(), "世界侧：到期改速不打断行走")
	Check(is_equal_approx(_ctrl.Speed(), 300.0), "世界侧：到期速度回落（%.1f）" % _ctrl.Speed())
	var _mid: float = _ctrl.Position().x
	_ctrl.Tick(0.1)
	Check(is_equal_approx(_ctrl.Position().x - _mid, 30.0),
		"世界侧：回落后的这一段按新速度走（%.1fpx）" % (_ctrl.Position().x - _mid))
	_ctrl.Teardown()


func ResetSave() -> void:
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false


func FindUid(data, defId: String) -> String:
	for _raw in data.AllStacks():
		if _raw is Dictionary and str((_raw as Dictionary).get("defId", "")) == defId \
				and int((_raw as Dictionary).get("qty", 0)) > 0:
			return str((_raw as Dictionary).get("uid", ""))
	return ""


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
