extends Node

## 任务进度"每角色一套"探针：
## 1. 当前角色只认已存在的角色 id；
## 2. 进度写进角色自己的条目（meta/characters[i].quests），两个角色互不影响；
## 3. 进度随 meta 一起上传（upload_body 里带得走）；
## 4. 没有当前角色时读空，写被拒绝。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/QuestPerCharacterProbe.tscn

var passCount := 0
var fail := 0


class FakeBackend extends RefCounted:
	var cloud: Dictionary = {}

	func Available() -> bool:
		return true

	func LoadRemote() -> Dictionary:
		await (Engine.get_main_loop() as SceneTree).process_frame
		return {"ok": true, "saveRev": 3, "data": cloud.duplicate(true)}

	func Upload(_rev: int, _body: Dictionary, _requestId: String = "") -> Dictionary:
		return {"ok": true, "saveRev": 4}


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _bootOk: bool = await Kernel.Boot()
	Check("bootOk", _bootOk)
	# 服务器档：两个角色，没有当前角色，没有任务进度
	var _fake := FakeBackend.new()
	_fake.cloud = {
		"version": 3,
		"meta": {"characters": [
			{"id": "剑客_1", "hero": "sword", "order": 1},
			{"id": "弓手_1", "hero": "archer", "order": 2},
		]},
	}
	Kernel.Saves.Backend = _fake
	var _pulled: Dictionary = await Kernel.Saves.LoadRemote()
	Check("loadOk", bool(_pulled.get("ok", false)))
	Check("noCurrentBefore", Kernel.Roster.CurrentId() == "")
	Check("noQuestsBefore", Kernel.Roster.CharacterQuests().is_empty())
	Check("persistWithoutCurrentFalse", not Kernel.Roster.SetCharacterQuests({"q": 1}))
	# 当前角色只认已存在的 id
	Check("selectUnknownFalse", not Kernel.Roster.Select("不存在"))
	Check("stillNoCurrent", Kernel.Roster.CurrentId() == "")
	Check("selectSwordOk", Kernel.Roster.Select("剑客_1"))
	Check("currentSword", Kernel.Roster.CurrentId() == "剑客_1")
	# 剑客的进度
	Check("persistSwordOk", Kernel.Roster.SetCharacterQuests({"qA": 1}))
	Check("readSword", int(Kernel.Roster.CharacterQuests().get("qA", 0)) == 1)
	# 换弓手：各看各的
	Check("selectArcherOk", Kernel.Roster.Select("弓手_1"))
	Check("archerQuestsEmpty", Kernel.Roster.CharacterQuests().is_empty())
	Check("persistArcherOk", Kernel.Roster.SetCharacterQuests({"qB": 2}))
	# 换回剑客：进度还在，且没混进弓手的
	Kernel.Roster.Select("剑客_1")
	Check("swordKept", int(Kernel.Roster.CharacterQuests().get("qA", 0)) == 1)
	Check("swordNotArcher", not Kernel.Roster.CharacterQuests().has("qB"))
	# 进度随 meta 上传
	var _uploadMeta: Variant = Kernel.Saves.UploadBody().get("meta", {})
	var _rows: Array = _uploadMeta.get("characters", []) if _uploadMeta is Dictionary else []
	var _uploaded := false
	for _row in _rows:
		if str((_row as Dictionary).get("id", "")) == "剑客_1":
			var _quests: Variant = (_row as Dictionary).get("quests", {})
			_uploaded = _quests is Dictionary and int((_quests as Dictionary).get("qA", 0)) == 1
	Check("questsUploadedWithMeta", _uploaded)
	Check("dirtyAfterPersist", Kernel.Saves.Dirty)
	var _savedCurrent: Variant = Kernel.Saves.Data.get("meta", {}).get("currentCharacter", "")
	Check("currentSaved", str(_savedCurrent) == "剑客_1")
	Finish()


func Finish() -> void:
	print("[QUEST_PER_CHAR] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func Check(label: String, ok: bool) -> void:
	print("CHECK ", label, "=", ok)
	if ok:
		passCount += 1
	else:
		fail += 1
