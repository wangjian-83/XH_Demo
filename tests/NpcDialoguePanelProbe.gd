extends Node

## NPC 对话面板入口探针：三份对话里 panel 事件的 PanelId 应能拉起对应面板。
## 运行：godot --headless --path . res://tests/NpcDialoguePanelProbe.tscn

const STORE := preload("res://Addons/EventEditor/EventGraphStore.gd")

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _ok: bool = await Kernel.Boot()
	Check(_ok, "kernelBoot")
	if not _ok:
		Finish()
		return
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false
	await _OpenViaDialogue("npcScholar", "openShop", &"npcShop", "shop")
	await _OpenViaDialogue("npcScholar", "openTeach", &"learnList", "teach")
	await _OpenViaDialogue("npcMedicineMerchant", "openShop", &"npcShop", "shop")
	await _OpenViaDialogue("npcHerbMaster", "openTeach", &"learnList", "teach")
	Finish()


func _OpenViaDialogue(dialogueId: String, triggerId: String, viewId: StringName, field: String) -> void:
	var _ui = Kernel.GetService(ConstDefine.SERVICE_UI)
	var _doc: Dictionary = STORE.new().LoadFile("res://Assets/Config/data/dialogues/%s.json" % dialogueId)
	var _trigger: Dictionary = (_doc.get("EditorTriggers", {}) as Dictionary).get(triggerId, {})
	var _panelId := str(_trigger.get("PanelId", ""))
	Kernel.Events.Dispatch(Topics.NPC_TALK_REQUESTED, {
		"dialogue": dialogueId,
		"directTrigger": triggerId,
	})
	await get_tree().process_frame
	Check(_ui.IsViewOpen(viewId), "%s.%s（PanelId=%s）拉起 %s" % [dialogueId, triggerId, _panelId, viewId])
	var _view = null
	for _entry in (_ui.get("stack") as Array):
		if _entry is Dictionary and str((_entry as Dictionary).get("id", "")) == str(viewId):
			_view = (_entry as Dictionary).get("view")
			break
	if _view != null:
		var _data: Variant = _view.get(field)
		Check(_data is Dictionary and not (_data as Dictionary).is_empty(), "%s.%s 面板读到 %s 数据" % [dialogueId, triggerId, field])
	else:
		Check(false, "%s.%s 拿到 %s 面板实例" % [dialogueId, triggerId, viewId])
	if _ui.IsViewOpen(viewId):
		_ui.CloseView(viewId)
	await get_tree().process_frame


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	if not firstFail.is_empty():
		print("FIRST FAIL: " + firstFail)
	get_tree().quit(0 if fail == 0 else 1)
