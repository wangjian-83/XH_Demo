extends Node

## 数据权威插座探针（节 1）：
## 1. feature_flags 有 economyAuthority 且默认 local；
## 2. DataService 当前走本地块，货币/物品行为与拆分前逐字一致；
## 3. 远端块形状存在（remote 模式、未实现返回），随时可填。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/DataAuthorityProbe.tscn

const REMOTE_AUTHORITY_SCRIPT := preload("res://Assets/Scripts/Core/authority/RemoteDataAuthority.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _bootOk: bool = await Kernel.Boot()
	Check("bootOk", _bootOk)
	if not _bootOk:
		Finish()
		return
	Check("MODELOCAL", DataMgr.Instance.AuthorityMode() == "local")
	var _flags: Variant = Kernel.Assets.LoadJson("data/featureFlags.json", {})
	var _flagOk: bool = _flags is Dictionary \
		and str((_flags as Dictionary).get("economyAuthority", "")) == "local"
	Check("flagKey", _flagOk)
	# 货币：加 / 扣 / 不足
	DataMgr.Instance.AddCurrency("feather", 10)
	Check("grant10", DataMgr.Instance.GetCurrency("feather") == 10)
	Check("spend3", DataMgr.Instance.SpendCurrency("feather", 3))
	Check("balance7", DataMgr.Instance.GetCurrency("feather") == 7)
	Check("spendOverFalse", not DataMgr.Instance.SpendCurrency("feather", 100))
	Check("balanceKept", DataMgr.Instance.GetCurrency("feather") == 7)
	# 物品：加 / 扣 / 超量拒绝
	var _added: Dictionary = DataMgr.Instance.AddItem("17", 2)
	Check("itemAdded", bool(_added.get("ok", false)))
	var _uid := ""
	for _raw in Kernel.Saves.Data.get("board", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("defId", "")) == "17":
			_uid = str((_raw as Dictionary).get("uid", ""))
	Check("itemUid", not _uid.is_empty())
	Check("itemRemove", DataMgr.Instance.RemoveUid(_uid, 1))
	Check("itemRemoveOverFalse", not DataMgr.Instance.RemoveUid(_uid, 5))
	# 远端块：形状在、未实现
	var _remote: Variant = REMOTE_AUTHORITY_SCRIPT.new()
	Check("remoteMode", str(_remote.call("AuthorityMode")) == "remote")
	Check("remoteSpendFalse", not bool(_remote.call("SpendCurrency", DataMgr.Instance, "feather", 1)))
	var _stub: Dictionary = _remote.call("GrantItem", DataMgr.Instance, "17", 1, -1)
	Check("remoteGrantStub", str(_stub.get("error", "")) == "notImplemented")
	# 变更通知插座：标脏回调、清空后不再回调
	var _sinkHits := [0]
	Kernel.Saves.ChangeSink = func() -> void:
		_sinkHits[0] += 1
	Kernel.Saves.SetValue("flags/sinkProbe", 1)
	Check("changeSinkFired", int(_sinkHits[0]) >= 1)
	Kernel.Saves.ChangeSink = Callable()
	Kernel.Saves.SetValue("flags/sinkProbe", 2)
	Check("changeSinkCleared", int(_sinkHits[0]) == 1)
	Finish()


func Finish() -> void:
	print("[DATA_AUTHORITY] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func Check(label: String, ok: bool) -> void:
	print("CHECK ", label, "=", ok)
	if ok:
		passCount += 1
	else:
		fail += 1
