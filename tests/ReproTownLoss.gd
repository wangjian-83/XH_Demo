extends Node

## 复现：快照地图 seed 2048524636 / 1024² 重新生成后，starts 引用的 town_0 是否还在 objects 里。
## 逐拍监视 town_0 出现在哪一拍、何时消失。

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const MAP_DOCUMENT := preload("res://Assets/Scripts/Adventure/MapDocument.gd")
const MAP_INDEX := "res://Assets/Resources/MapData/world.json"

func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _document = MAP_DOCUMENT.new()
	if not _document.Open():
		print("REPRO open map failed")
		get_tree().quit(1)
		return
	var _options: Dictionary = _document.Options()
	_options["contentMode"] = _document.ContentMode
	_options["fixedMonsters"] = _document.FixedMonsters
	_options["monsterDensity"] = _document.MonsterDensity
	_options["monsterRoster"] = _document.MonsterRoster
	_options["monsterRespawnDays"] = _document.MonsterRespawnDays
	_options["monsterBase"] = _document.MonsterBase
	_options["monsterBattleRounds"] = _document.MonsterBattleRounds
	_options["minePerZone"] = _document.MinePerZone
	_options["mineSpacing"] = _document.MineSpacing
	_options["dig"] = _document.Dig
	_options["width"] = 1024
	_options["height"] = 1024
	_options["seed"] = 2048524636
	var _job: Variant = GEN.CreateJob(_options)
	var _lastSeen := false
	var _vanishedAt := ""
	var _seenAtAll := false
	while not bool(_job.Done):
		var _phaseBefore := str(_job.phase) if "phase" in _job else ""
		var _statusBefore := str(_job.Status)
		_job.Step()
		var _objects: Array = _job.objects
		var _hasTown0 := false
		var _townIds: Array = []
		for _raw in _objects:
			if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "town":
				var _id := str((_raw as Dictionary).get("id", ""))
				_townIds.append(_id)
				if _id == "town0":
					_hasTown0 = true
		if _hasTown0 and not _lastSeen:
			_seenAtAll = true
			print("REPRO town_0 appears at phase=%s status=%s objects=%d" % [_phaseBefore, _statusBefore, _objects.size()])
		if _lastSeen and not _hasTown0:
			print("REPRO town_0 VANISHED after phase=%s status=%s objects=%d towns=%s" % [_phaseBefore, _statusBefore, _objects.size(), str(_townIds)])
			_vanishedAt = _statusBefore
		_lastSeen = _hasTown0
	var _map: Dictionary = _job.Map
	print("REPRO done objects=%d starts=%s" % [(_map.get("objects", []) as Array).size(), str(_map.get("starts", []))])
	var _finalIds: Array = []
	for _raw in _map.get("objects", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "town":
			_finalIds.append("%s@(%d,%d) owner=%s" % [str((_raw as Dictionary).get("id", "")),
				int((_raw as Dictionary).get("x", 0)), int((_raw as Dictionary).get("y", 0)),
				str((_raw as Dictionary).get("owner", ""))])
	print("REPRO final towns=%s vanished_at=%s" % [str(_finalIds), _vanishedAt if not _vanishedAt.is_empty() else "-"])
	var _startsTownOk := false
	var _starts: Array = _map.get("starts", [])
	if not _starts.is_empty() and _starts[0] is Dictionary:
		var _townId := str((_starts[0] as Dictionary).get("town", ""))
		for _raw in _map.get("objects", []):
			if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == _townId:
				_startsTownOk = true
				break
	var _ok := _seenAtAll and _vanishedAt.is_empty() and _startsTownOk
	print("REPRO seen=%s never_vanished=%s starts_town_ok=%s" % [str(_seenAtAll),
		str(_vanishedAt.is_empty()), str(_startsTownOk)])
	print("RESULT: %d passed, %d failed" % [1 if _ok else 0, 0 if _ok else 1])
	get_tree().quit(0 if _ok else 1)
