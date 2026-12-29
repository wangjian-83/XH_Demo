extends RefCounted

const runSnapshot := preload("res://Assets/Scripts/Adventure/RunSnapshot.gd")


static func pointerPath(uid: int) -> String:
	return "user://exitResume_%s.cfg" % str(uid).sha256_text()


static func Save(uid: int, id: String, data: Dictionary, saveRev: int = -1) -> bool:
	if not runSnapshot.isExitRecord(data, uid, id):
		return false
	var record = runSnapshot.new(uid, id, false)
	if not record.Save(data):
		return false
	var pointer := ConfigFile.new()
	pointer.set_value("resume", "accountId", str(uid))
	pointer.set_value("resume", "characterId", id)
	if saveRev >= 0:
		pointer.set_value("resume", "saveRev", saveRev)
	return pointer.save(pointerPath(uid)) == OK


# 退出推档成功后刷新本机退出指针的 saveRev，防止本机正常重登被误判为跨设备旧快照 .
static func StampSaveRev(uid: int, saveRev: int) -> bool:
	if uid == 0 or saveRev < 0:
		return false
	var _path := pointerPath(uid)
	var _pointer := ConfigFile.new()
	if _pointer.load(_path) != OK:
		return false
	if str(_pointer.get_value("resume", "accountId", "")) != str(uid):
		return false
	_pointer.set_value("resume", "saveRev", saveRev)
	return _pointer.save(_path) == OK


static func LoadRecord(uid: int, cloudRev: int = -1) -> Dictionary:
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
	# 云端存档版本已推进（玩家在另一台设备游玩过）时作废旧本地退出快照，防止倒盖云端新档 .
	if cloudRev >= 0:
		var savedRev := int(pointer.get_value("resume", "saveRev", -1))
		if (savedRev < 0 and cloudRev > 0) or (savedRev >= 0 and cloudRev > savedRev):
			clear(uid, id)
			return {}
	var record = runSnapshot.new(uid, id, false)
	var data: Dictionary = record.Load()
	return data if runSnapshot.isExitRecord(data, uid, id) else {}


static func Prepare(uid: int, cloudRev: int = -1) -> Dictionary:
	var data := LoadRecord(uid, cloudRev)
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
