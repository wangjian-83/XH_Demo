extends Node

var failed := 0


func _ready() -> void:
	Kernel.Saves.SlotId = "nullProbe"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Config.CacheJson("res://Assets/Config/modules.json", {
		"enabled": ["data", "util", "clock", "ui", "ai", "meta"],
		"disabled": ["pool", "battle", "adventure"],
	})
	var _bootOk: bool = await Kernel.Boot()
	print("NULL_BOOT=", _bootOk)
	print("NULL_MODULES=", Kernel.ActiveModules())
	Check("battleNotNull", BattleMgr.Instance != null)
	Check("battleNotLive", not BattleMgr.IsLive())
	var _battleResult: Dictionary = BattleMgr.Instance.StartBattle({})
	Check("battleStart", typeof(_battleResult) == TYPE_DICTIONARY)
	Check("battleUnavailable", str(_battleResult.get("error", "")) == "unavailable")
	Check("poolNotNull", PoolMgr.Instance != null)
	Check("poolNotLive", not PoolMgr.IsLive())
	Check("adventureNotNull", AdventureMgr.Instance != null)
	Check("adventureNotLive", not AdventureMgr.IsLive())
	Check("dataLive", DataMgr.IsLive())
	Check("metaLive", MetaMgr.IsLive())
	Check("dataProfile", typeof(DataMgr.Instance.Profile()) == TYPE_DICTIONARY)
	Check("metaTeam", typeof(MetaMgr.Instance.Team()) == TYPE_ARRAY)
	Check("clockNotNull", ClockMgr.Instance != null)
	Check("uiNotNull", UIMgr.Instance != null)
	var _poolNode = PoolMgr.Instance.Acquire(&"nullProbe", self)
	print("NULL_POOL_NODE=", _poolNode != null)
	AdventureMgr.Instance.OpenWorld()
	var _savePath := "user://saves/nullProbe.json"
	if FileAccess.file_exists(_savePath):
		DirAccess.remove_absolute(_savePath)
	print("NULL_FAILED=", failed)
	get_tree().quit(1 if failed > 0 else 0)


func Check(label: String, ok: bool) -> void:
	print("CHECK ", label, "=", ok)
	if not ok:
		failed += 1
