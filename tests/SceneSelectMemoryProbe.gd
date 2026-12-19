extends Node



const SELECT_SCENE := "res://Assets/Resources/UI/Views/CampView.tscn"

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	if not await Kernel.Boot():
		get_tree().quit(1)
		return
	Kernel.Account.uid = -int(Time.get_ticks_usec()) - 1000
	Kernel.Account.token = "probe"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.hydrated = true
	Kernel.Saves.offline = true
	var character: Dictionary = Kernel.Roster.Create("剑客", "剑客")
	Kernel.Roster.Select(str(character["id"]))
	Kernel.Saves.SetValue("settings/sceneSize", 1024)

	var _first = await OpenSelect()
	if _first == null:
		Finish()
		return
	var _size1 := int(_first.get("selectedSceneSize"))
	Check(_size1 == 1024, "首次进入即回选上次的 1024（实际 %d）" % _size1)
	
	_first.queue_free()
	await get_tree().process_frame
	var _second = await OpenSelect()
	if _second == null:
		Finish()
		return
	var _size2 := int(_second.get("selectedSceneSize"))
	Check(_size2 == 1024, "重建页面后仍选 1024（实际 %d）" % _size2)
	
	_second.call("onScenePressed", CellOf(_second, 256))
	await get_tree().process_frame
	_second.queue_free()
	await get_tree().process_frame
	var _third = await OpenSelect()
	if _third == null:
		Finish()
		return
	var _size3 := int(_third.get("selectedSceneSize"))
	Check(_size3 == 256, "改选 256 后重建仍是 256（实际 %d）" % _size3)
	Check(int(Kernel.Saves.GetValue("settings/sceneSize", 0)) == 256, "改选已落存档 settings/sceneSize=256")
	
	Kernel.Saves.SetValue("settings/sceneSize", 9999)
	_third.queue_free()
	await get_tree().process_frame
	var _fourth = await OpenSelect()
	if _fourth == null:
		Finish()
		return
	var _size4 := int(_fourth.get("selectedSceneSize"))
	Check(_size4 == 64, "无效记忆值回落第一个 64（实际 %d）" % _size4)
	Kernel.Saves.SetValue("settings/sceneSize", 1024)
	Finish()


func OpenSelect():
	var _packed := load(SELECT_SCENE) as PackedScene
	if _packed == null:
		print("SM missing scene %s" % SELECT_SCENE)
		return null
	var _router = Kernel.Scene
	_router.NextPayload = {"characterId": Kernel.Roster.CurrentId()}
	var _view = _packed.instantiate()
	add_child(_view)
	await get_tree().process_frame
	await get_tree().process_frame
	return _view


func CellOf(view, size: int) -> Button:
	for _cell in (view.get("sceneByCell") as Dictionary).keys():
		if int((view.get("sceneByCell")[_cell] as Dictionary).get("size", 0)) == size:
			return _cell
	return null


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
