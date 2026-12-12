extends Control

## 商城入口探针：世界 HUD 右侧按钮组的商城按钮——存在、在挖掘左侧同一行、点击打开 shop 视图。

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("PROBE PASS " + label)
	else:
		fail += 1
		print("PROBE FAIL " + label)


func Run() -> void:
	get_tree().create_timer(300.0).timeout.connect(func() -> void:
		print("PROBE shop watchdog timeout")
		get_tree().quit(1))
	var _savePath := "user://saves/shopProbe.json"
	if FileAccess.file_exists(_savePath):
		DirAccess.remove_absolute(_savePath)
	Kernel.Saves.SlotId = "shopProbe"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	var _ok: bool = await Kernel.Boot()
	if not _ok:
		print("PROBE shop boot failed")
		get_tree().quit(1)
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	AdventureMgr.Instance.SetPendingMapPath("")
	var _world: Node = (load(ConstDefine.SCENE_WORLD) as PackedScene).instantiate()
	add_child(_world)
	var _waited := 0.0
	while _waited < 180.0:
		await get_tree().process_frame
		_waited += get_process_delta_time()
		if _world == null or not is_instance_valid(_world):
			break
		if bool(_world.get("loaded")):
			break
	Check(_world != null and is_instance_valid(_world) and bool(_world.get("loaded")), "世界加载")
	if _world == null or not is_instance_valid(_world) or not bool(_world.get("loaded")):
		Finish()
		return
	await get_tree().create_timer(0.3).timeout
	var _hud: Control = _world.get_node_or_null("UIViewCenter/WorldHud")
	Check(_hud != null, "HUD 就位")
	var _shop: Button = (_hud.find_child("ShopButton", true, false) as Button) if _hud != null else null
	var _chat: Button = (_hud.find_child("ChatToggle", true, false) as Button) if _hud != null else null
	Check(_shop != null and _shop.visible, "商城按钮存在且可见")
	Check(_chat != null, "聊天按钮存在")
	if _shop != null and _chat != null:
		Check(_shop.text == "商城" and _chat.text == "聊天", "文案：商城/聊天")
		var _dig: Button = _hud.find_child("DigButton", true, false) as Button
		Check(_dig != null, "挖掘按钮存在")
		if _dig != null:
			Check(_shop.get_global_rect().end.x <= _dig.get_global_rect().position.x + 1.0
					and absf(_shop.get_global_rect().get_center().y - _dig.get_global_rect().get_center().y) <= 2.0,
				"商城在挖掘左侧同一行（%.0f <= %.0f）" % [
					_shop.get_global_rect().end.x, _dig.get_global_rect().position.x])
	if _shop == null:
		Finish()
		return
	_shop.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	Check(UIMgr.IsLive() and UIMgr.Instance.IsViewOpen(&"shop"), "点击打开 shop 视图")
	Finish()


func Finish() -> void:
	print("PROBE shop done pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
