extends SceneTree

## 纯单元：采集 provider 的完成/中断口径（不起世界，秒出结果）。
## ① 中断 → remove_object 不调用、不发奖；② 完成 → remove_object 调一次、发奖一次。

const GATHER_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/GatherProvider.gd")


class FakeService extends RefCounted:
	var removed := 0
	var granted := 0
	var notified: Array = []
	var doneCb: Callable
	var cancelCb: Callable
	var provider = null

	func BeginTimed(_d: float, _t: String, action: Callable, cancelAction: Callable) -> bool:
		doneCb = action
		cancelCb = cancelAction
		return true

	func RemoveObject(_obj: Dictionary) -> bool:
		removed += 1
		return true

	func GrantRewards(_rewards: Array) -> Array:
		granted += 1
		return ["木材 ×2"]

	func Notify(text: String) -> void:
		notified.append(text)

	func Events():
		return null

	func RewardsFor(_obj: Dictionary) -> Array:
		return [{"Type": "item", "Id": "matWood", "Value": 2}]

	func Interactables() -> Dictionary:
		return {}


func _initialize() -> void:
	var _ok := true
	var _svc := FakeService.new()
	var _provider := GATHER_PROVIDER.new()
	var _obj := {"id": "probeTree", "type": "prop", "variant": "treePine", "name": "松树"}
	_provider.Interact(_svc, _obj, Vector2i(5, 5))
	_ok = _ok and _svc.doneCb.is_valid() and _svc.cancelCb.is_valid()
	_svc.cancelCb.call()
	var _cancelOk: bool = _svc.removed == 0 and _svc.granted == 0
	_svc.doneCb.call()
	var _doneOk: bool = _svc.removed == 1 and _svc.granted == 1
	print("[GATHER_KEEP] callbacks_registered=%s cancel_keeps_object=%s complete_removes=%s" % [
		str(_ok), str(_cancelOk), str(_doneOk)])
	print("[GATHER_KEEP] %s" % ("PASS" if _ok and _cancelOk and _doneOk else "FAIL"))
	quit(0 if _ok and _cancelOk and _doneOk else 1)
