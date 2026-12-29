extends Node

const homeScene := preload("res://Assets/Resources/UI/Views/CharacterSelectView.tscn")
const campScene := preload("res://Assets/Resources/UI/Views/CampView.tscn")
const runSnapshot := preload("res://Assets/Scripts/Adventure/RunSnapshot.gd")

var failures := 0


func checkResult(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _ready() -> void:
	runProbe.call_deferred()


func runProbe() -> void:
	if not await Kernel.Boot():
		get_tree().quit(1)
		return
	var uid := -int(Time.get_ticks_usec()) - 1000
	Kernel.Account.uid = uid
	Kernel.Account.token = "probe"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.hydrated = true
	Kernel.Saves.offline = true
	var first: Dictionary = Kernel.Roster.Create("剑客", "剑客")
	var second: Dictionary = Kernel.Roster.Create("蚌精", "蚌精")
	var firstId := str(first["id"])
	var secondId := str(second["id"])
	Kernel.Roster.Select(firstId)
	Kernel.Roster.startFreshCharacter(firstId)
	var record = runSnapshot.new(uid, firstId, true)
	var data := {
		"v": 1, "uid": uid, "accountId": str(uid), "characterId": firstId,
		"returnHome": true, "characterState": Kernel.Roster.captureCharacterState(firstId),
		"map": {"width": 2, "height": 2, "tiles": [[1, 1], [1, 1]]}, "hero": [1, 1],
	}
	checkResult(record.Save(data), "save first character record")
	var home = homeScene.instantiate()
	add_child(home)
	checkResult(home.homePage.visible and not home.heroPage.visible, "home opens character selection")
	checkResult(home.get_node_or_null("%SceneCellBox") == null, "home has no map selection")
	var firstCell: Button = null
	var secondCell: Button = null
	for cell in home.saveByCell:
		var id := str((home.saveByCell[cell] as Dictionary).get("id", ""))
		if id == firstId:
			firstCell = cell
		if id == secondId:
			secondCell = cell
	checkResult(firstCell != null and secondCell != null, "both characters appear at home")
	secondCell.button_pressed = true
	checkResult(secondCell.get_node("SelectionFrame").visible and secondCell.get_node("SelectionBadge").visible, "selected character has visible highlight")
	checkResult(not firstCell.get_node("SelectionFrame").visible, "previous character highlight clears")
	home.onSavePressed(secondCell)
	checkResult(home.selectedSaveId == secondId and Kernel.Roster.CurrentId() == firstId, "home selection leaves running data untouched")
	home.showHeroPage()
	checkResult(home.heroPage.visible and not home.homePage.visible, "creation stays on home")
	if home.heroBox.get_child_count() > 1:
		var heroCell := home.heroBox.get_child(1) as Button
		heroCell.button_pressed = true
		checkResult(heroCell.get_node("SelectionFrame").visible, "selected profession has visible highlight")
	home.showHome()
	Kernel.Scene.NextPayload = {"characterId": secondId}
	var secondCamp = campScene.instantiate()
	add_child(secondCamp)
	checkResult(secondCamp.selectedSaveId == secondId and secondCamp.resumeGameButton.disabled, "other character cannot resume first record")
	checkResult(secondCamp.sceneCellBox.get_child_count() > 0, "camp offers new scenes")
	if secondCamp.sceneCellBox.get_child_count() > 1:
		var sceneCell := secondCamp.sceneCellBox.get_child(1) as Button
		sceneCell.button_pressed = true
		checkResult(sceneCell.get_node("SelectionFrame").visible and sceneCell.get_node("SelectionBadge").visible, "selected scene has visible highlight")
	checkResult(secondCamp.get_node_or_null("%SaveCellBox") == null and secondCamp.get_node_or_null("%CreateHeroBtn") == null, "camp has no character selection or creation")
	Kernel.Scene.NextPayload = {"characterId": firstId}
	var firstCamp = campScene.instantiate()
	add_child(firstCamp)
	checkResult(firstCamp.selectedSaveId == firstId and not firstCamp.resumeGameButton.disabled, "owner can resume in camp")
	checkResult(not firstCamp.enterSceneButton.disabled, "owner can start a new scene")
	await get_tree().process_frame
	var sceneRow: Control = firstCamp.get_node("%SceneRow")
	var scenePanel: Control = firstCamp.get_node("CampPage/SceneRowPanel")
	checkResult(absf(scenePanel.position.x + scenePanel.size.x - firstCamp.size.x + 32.0) < 1.0, "scene panel follows viewport width")
	checkResult(sceneRow.position.x > scenePanel.position.x and sceneRow.size.x < scenePanel.size.x, "scroll area stays inside panel")
	secondCamp.shopButton.pressed.emit()
	checkResult(UIMgr.IsLive() and UIMgr.Instance.IsViewOpen(&"shop"), "camp opens shop")
	var shopView = (UIMgr.Instance.stack.back() as Dictionary).get("view")
	DataMgr.Instance.AddCurrency("feather", 100)
	var inventoryBefore: int = DataMgr.Instance.CountItem("玄铁甲粗胚")
	await shopView.OnGoodsPressed(shopView.grid.get_node("ShopGoods1"))
	checkResult(DataMgr.Instance.CountItem("玄铁甲粗胚") == inventoryBefore + 1, "shop purchase updates selected inventory")
	checkResult(not Kernel.Roster.characterState(secondId).is_empty(), "purchase persists selected character")
	var secondState: Dictionary = secondCamp.beginShopChange()
	DataMgr.Instance.AddCurrency("shard", 777)
	checkResult(secondCamp.commitShopChange(secondState), "new character shop changes saved")
	checkResult(Kernel.Roster.characterState(secondId)["profile"]["currencies"]["shard"] == 807, "new character keeps shop changes")
	checkResult(AdventureMgr.Instance.runForCharacter(secondId).is_empty(), "shop does not create a resumable game")
	if UIMgr.IsLive():
		UIMgr.Instance.CloseView(&"shop")
	firstCamp.shopButton.pressed.emit()
	var firstState: Dictionary = firstCamp.beginShopChange()
	DataMgr.Instance.AddCurrency("shard", 333)
	checkResult(firstCamp.commitShopChange(firstState), "existing character shop changes saved")
	var updatedRecord: Dictionary = AdventureMgr.Instance.runForCharacter(firstId)
	checkResult(updatedRecord["characterState"]["profile"]["currencies"]["shard"] == 363, "existing character record updated")
	if UIMgr.IsLive():
		UIMgr.Instance.CloseView(&"shop")
	Kernel.Roster.Select(secondId)
	Kernel.Roster.startFreshCharacter(secondId)
	checkResult(DataMgr.Instance.GetCurrency("shard") == 807, "new game retains that character's shop changes")
	record.Clear()
	home.queue_free()
	firstCamp.queue_free()
	secondCamp.queue_free()
	print("homeCampProbe failures: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)
