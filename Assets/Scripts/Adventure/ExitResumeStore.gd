extends RefCounted

const runSnapshot := preload("res://Assets/Scripts/Adventure/RunSnapshot.gd")


static func pointerPath(uid: int) -> String:
	return "user://exitResume_%s.cfg" % str(uid).sha256_text()


static func save(uid: int, id: String, data: Dictionary) -> bool:
	if not runSnapshot.isExitRecord(data, uid, id):
		return false
	var record = runSnapshot.new(uid, id, false)
	if not record.Save(data):
		return false
	var pointer := ConfigFile.new()
	pointer.set_value("resume", "accountId", str(uid))
	pointer.set_value("resume", "characterId", id)
	return pointer.save(pointerPath(uid)) == OK


static func loadRecord(uid: int) -> Dictionary:
	if uid == 0:
		return {}
	var pointer := ConfigFile.new()
	if pointer.load(pointerPath(uid)) != OK:
		return {}
	if str(pointer.get_value("resume", "accountId", "")) != str(uid):
		return {}
	var id := str(pointer.get_value("resume", "characterId", ""))
	if not Kernel.Roster.isUniqueId(id):
		return {}
	var record = runSnapshot.new(uid, id, false)
	var data: Dictionary = record.Load()
	return data if runSnapshot.isExitRecord(data, uid, id) else {}


static func prepare(uid: int) -> Dictionary:
	var data := loadRecord(uid)
	if data.is_empty():
		return {}
	var id := str(data["characterId"])
	if not Kernel.Roster.Select(id):
		return {}
	if not Kernel.Roster.restoreCharacterState(id, data["characterState"]):
		return {}
	return data


static func clear(uid: int, id: String) -> void:
	if uid == 0 or id.is_empty():
		return
	var pointer := ConfigFile.new()
	if pointer.load(pointerPath(uid)) != OK:
		return
	if str(pointer.get_value("resume", "accountId", "")) != str(uid) or str(pointer.get_value("resume", "characterId", "")) != id:
		return
	DirAccess.remove_absolute(pointerPath(uid))
	var record = runSnapshot.new(uid, id, false)
	record.Clear()
