extends Node

## NPC 提供功能探针：panel 事件用 craft + door 打开对应制作门类；百草堂有炼丹入口。
## 运行：godot --headless --path . res://tests/NpcCraftFeatureProbe.tscn

const STORE := preload("res://Addons/EventEditor/EventGraphStore.gd")
const DIALOGUE := "res://Assets/Config/data/dialogues/npcHerbMaster.json"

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
	var _ui = Kernel.GetService("ui")
	Kernel.Events.Dispatch(Topics.PANEL_OPEN_REQUESTED, {
		"panel": "craft",
		"args": {"door": "alchemy"},
	})
	await get_tree().process_frame
	Check(_ui.IsViewOpen(&"craft"), "panel 事件打开制作面板")
	var _view = null
	for _entry in (_ui.get("stack") as Array):
		if _entry is Dictionary and str((_entry as Dictionary).get("id", "")) == "craft":
			_view = (_entry as Dictionary).get("view")
			break
	Check(_view != null, "拿到制作面板实例")
	if _view != null:
		Check(str(_view.get("door")) == "alchemy", "制作面板打开指定门类（实测 %s）" % str(_view.get("door")))
	var _graph: Dictionary = STORE.new().LoadFile(DIALOGUE)
	var _triggers: Dictionary = _graph.get("EditorTriggers", {})
	var _hasCraft := false
	for _raw in _triggers.values():
		if _raw is Dictionary:
			var _trigger: Dictionary = _raw
			if str(_trigger.get("Type", "")) == "panel" and str(_trigger.get("PanelId", "")) == "craft":
				_hasCraft = true
				Check(str((_trigger.get("PanelArgs", {}) as Dictionary).get("door", "")) == "alchemy",
					"百草堂炼丹入口指定 alchemy")
	Check(_hasCraft, "百草堂对话有制作面板入口")
	_ui.CloseView(&"craft")
	Finish()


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
