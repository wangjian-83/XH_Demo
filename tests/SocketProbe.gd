extends Node

const UTIL_MGR_SCRIPT := preload("res://Assets/Scripts/Util/UtilMgr.gd")

var failed := 0
var skipped := 0


func _ready() -> void:
	Kernel.Saves.SlotId = "socketProbe"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	var _bootOk: bool = await Kernel.Boot()
	Check("boot", _bootOk)
	var _modules: Array = Kernel.ActiveModules()
	for _id in ["data", "pool", "util", "clock", "ui", "ai", "meta", "battle", "adventure"]:
		Check("module_" + _id, _modules.has(_id))
	Check("data", DataMgr.Instance != null and DataMgr.Instance == Kernel.GetService("data"))
	Check("pool", PoolMgr.Instance != null and PoolMgr.Instance == Kernel.GetService("pool"))
	Check("clock", ClockMgr.Instance != null and ClockMgr.Instance == Kernel.GetService("clock"))
	Check("ui", UIMgr.Instance != null and UIMgr.Instance == Kernel.GetService("ui"))
	Check("ai", AIMgr.Instance != null and AIMgr.Instance == Kernel.GetService("ai"))
	Check("meta", MetaMgr.Instance != null and MetaMgr.Instance == Kernel.GetService("meta"))
	Check("battle", BattleMgr.Instance != null and BattleMgr.Instance == Kernel.GetService("battle"))
	Check("adventure", AdventureMgr.Instance != null and AdventureMgr.Instance == Kernel.GetService("adventure"))
	## util 不 live 时三条 UtilMgr 断言记 SKIP，live 时照常全查
	if UTIL_MGR_SCRIPT.IsLive():
		Check("util", UTIL_MGR_SCRIPT.Instance != null and UTIL_MGR_SCRIPT.Instance == Kernel.GetService("util"))
		Check("upper", UTIL_MGR_SCRIPT.Instance.ToChineseUpper(3) == "叁")
		Check("parse", UTIL_MGR_SCRIPT.Instance.FromChineseUpper("叁") == 3)
	else:
		Skip("util")
		Skip("upper")
		Skip("parse")
	Check("adventureMethods", AdventureMgr.Instance != null and AdventureMgr.Instance.has_method("BindWorldSim"))
	var _savePath := "user://saves/socket_probe.json"
	if FileAccess.file_exists(_savePath):
		DirAccess.remove_absolute(_savePath)
	print("SOCKET_FAILED=", failed, " SOCKET_SKIPPED=", skipped)
	get_tree().quit(1 if failed > 0 else 0)


func Check(label: String, ok: bool) -> void:
	print("CHECK ", label, "=", ok)
	if not ok:
		failed += 1


## 记一条跳过：不计失败，只计入跳过数
func Skip(label: String) -> void:
	print("SKIP ", label)
	skipped += 1
