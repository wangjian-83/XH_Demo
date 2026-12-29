extends Node

const TACTICS_SCENE := preload("res://Assets/Resources/UI/Battle/TacticsView.tscn")
const DEFEAT_SCENE := preload("res://Assets/Resources/UI/Battle/BattleDefeat.tscn")
const WORLD_LOADER := preload("res://Assets/Scripts/Adventure/WorldLoader.gd")
const BATTLE_SERVICE := preload("res://Assets/Scripts/Battle/BattleService.gd")

var passCount := 0
var fail := 0


class FakeData extends DataService:
	var feathers := 10
	var takeCalls := 0

	func CountItem(_defId: String) -> int:
		return feathers

	func TakeItem(_defId: String, qty: int = 1) -> bool:
		takeCalls += 1
		if feathers < qty:
			return false
		feathers -= qty
		return true

	func IsFeatherRemote() -> bool:
		return false

	func SpendFeatherAsync(_action: String, _requestId: String = "", _goodsId: String = "", fallbackCost: int = 1) -> Dictionary:
		await DataAuthority.YieldAsync()
		if not TakeItem("羽毛", fallbackCost):
			return {"ok": false, "error": "insufficientFunds", "balance": feathers}
		return {"ok": true, "spent": fallbackCost, "balance": feathers}


class StubModule extends Node:
	func Events() -> Variant:
		return Kernel.Events
	func Assets() -> Variant:
		return Kernel.Assets
	func Svc(_key: StringName) -> Variant:
		return null


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _bootOk: bool = await Kernel.Boot()
	Check(_bootOk, "kernelBoot")
	if not _bootOk:
		Finish()
		return
	Kernel.Saves.Backend = null
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	var _data := FakeData.new()
	Kernel.Services.Unregister(ConstDefine.SERVICE_DATA)
	Kernel.Services.Register(ConstDefine.SERVICE_DATA, _data)
	var _meta = Kernel.GetService("meta")
	_meta.Meta()["revive"] = {"cost": 1, "lastReviveTs": 0, "pendingSince": 0}

	TestOverlayBusy()
	await TestBattleEscape(_data)
	await TestBattleDoubleRevive(_data)
	await TestPendingDoubleRevive(_data)
	Finish()


func TestOverlayBusy() -> void:
	var _node := DEFEAT_SCENE.instantiate()
	add_child(_node)
	var _hasMethod: bool = _node.has_method("SetBusy")
	if _hasMethod:
		_node.SetBusy(true)
	Check(_hasMethod and _node.reviveButton.disabled and _node.backButton.disabled,
		"战败面板忙碌态禁用复活与返回")
	if _hasMethod:
		_node.SetBusy(false)
	Check(_hasMethod and not _node.reviveButton.disabled and not _node.backButton.disabled,
		"战败面板释放忙碌态恢复按钮")
	_node.queue_free()


func TestBattleEscape(_data: FakeData) -> void:
	var _tactics := TACTICS_SCENE.instantiate()
	add_child(_tactics)
	var _overlay := DEFEAT_SCENE.instantiate()
	_tactics.add_child(_overlay)
	_tactics.defeatOverlay = _overlay
	_tactics.finished = true
	var _service := BATTLE_SERVICE.new()
	_service.set("ModuleRef", StubModule.new())
	_service.prepared = true
	_tactics.service = _service
	_tactics.OnBack()
	Check(not _tactics.is_queued_for_deletion(), "战败面板存在时 Esc 不关闭战斗视图")
	_tactics.queue_free()
	_overlay.queue_free()


func TestBattleDoubleRevive(data: FakeData) -> void:
	data.takeCalls = 0
	var _tactics := TACTICS_SCENE.instantiate()
	add_child(_tactics)
	var _overlay := DEFEAT_SCENE.instantiate()
	_tactics.add_child(_overlay)
	_tactics.defeatOverlay = _overlay
	_tactics.finished = true
	var _service := BATTLE_SERVICE.new()
	_service.set("ModuleRef", StubModule.new())
	_service.prepared = true
	_tactics.service = _service
	_tactics.OnDefeatRevive()
	_tactics.OnDefeatRevive()
	await get_tree().process_frame
	await get_tree().process_frame
	Check(data.takeCalls == 1, "战斗复活同帧连点只扣一次（实际 %d）" % data.takeCalls)


func TestPendingDoubleRevive(data: FakeData) -> void:
	data.takeCalls = 0
	var _loader := WORLD_LOADER.new()
	add_child(_loader)
	_loader.Setup({
		"getRoomMode": func() -> Variant: return true,
		"setRoomMode": func(_value: Variant) -> void: pass,
		"fnSetWorldFrozen": func(_value: Variant) -> void: pass,
	})
	var _overlay := DEFEAT_SCENE.instantiate()
	add_child(_overlay)
	_loader.pendingDefeatOverlay = _overlay
	_loader.PendingDefeatRevive(_overlay)
	_loader.PendingDefeatRevive(_overlay)
	await get_tree().process_frame
	await get_tree().process_frame
	Check(data.takeCalls == 1, "待处理战败复活同帧连点只扣一次（实际 %d）" % data.takeCalls)


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("[DEFEAT_UI_LOCK] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
