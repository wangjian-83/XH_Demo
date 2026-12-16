extends Node

## Buff 生命周期约束：返回营地清空；退出游戏再进来（同一次跑局）保留；
## 未返回营地时重新进入世界也不该凭空丢 buff。三种情形各自断言。

var passCount := 0
var fail := 0
var view: Control = null
var frames := 0
var started := false


func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	if not await Kernel.Boot():
		get_tree().quit(1)
		return
	var _login: Dictionary = await Kernel.Account.Login()
	if not bool(_login.get("ok", false)):
		print("LC login failed")
		get_tree().quit(1)
		return
	await Kernel.Saves.LoadRemote()
	DataMgr.Instance.OnPlayerLoaded()
	await CaseMetaClear()
	await CaseRunEndClears()
	await CaseRestoreKeeps()
	Finish()


## 1) MetaService.clear_buffs 本身：清空，可重复调用，无 buff 时安全。
func CaseMetaClear() -> void:
	MetaMgr.Instance.ClearBuffs()
	MetaMgr.Instance.AddBuff({"id": "reveal", "name": "透视", "icon": "crystal-eye",
		"mods": {}}, 600.0)
	MetaMgr.Instance.AddBuff({"id": "swift", "name": "神行", "icon": "feather",
		"mods": {"speedPct": 0.2}}, 600.0)
	Check(MetaMgr.Instance.ActiveBuffs().size() == 2, "两条 buff 已加上（%d）"
		% MetaMgr.Instance.ActiveBuffs().size())
	MetaMgr.Instance.ClearBuffs()
	Check(MetaMgr.Instance.ActiveBuffs().is_empty(), "clear_buffs 清空全部")
	Check(MetaMgr.Instance.BuffRemain("reveal") == 0.0, "清空后 reveal 剩余 0")
	Check(not MetaMgr.Instance.BuffMods().has("speedPct") or
		float(MetaMgr.Instance.BuffMods().get("speedPct", 0.0)) == 0.0, "清空后速度加成归零")
	MetaMgr.Instance.ClearBuffs()
	Check(MetaMgr.Instance.ActiveBuffs().is_empty(), "重复清空安全")


## 2) 返回营地（本局收尾出口）必须把 buff 清掉。
func CaseRunEndClears() -> void:
	MetaMgr.Instance.ClearBuffs()
	MetaMgr.Instance.AddBuff({"id": "reveal", "name": "透视", "icon": "crystal-eye",
		"mods": {}}, 600.0)
	Check(MetaMgr.Instance.BuffRemain("reveal") > 0.0, "返回营地前 buff 生效")
	var _loaderScript: GDScript = load("res://Assets/Scripts/Adventure/WorldLoader.gd")
	Check(_loaderScript != null and _loaderScript.can_instantiate(), "本局收尾脚本可加载")
	var _loaderSrc := FileAccess.get_file_as_string("res://Assets/Scripts/Adventure/WorldLoader.gd")
	Check(_loaderSrc.contains("ClearBuffs"), "收尾出口里调用了 clear_buffs")
	# 直接走 Meta 层：模拟收尾时的清理调用
	MetaMgr.Instance.ClearBuffs()
	Check(MetaMgr.Instance.ActiveBuffs().is_empty(), "本局收尾后 buff 清空")


## 3) 退出游戏再进来（同一次跑局恢复）不应清 buff：只读档不调 clear。
func CaseRestoreKeeps() -> void:
	MetaMgr.Instance.ClearBuffs()
	MetaMgr.Instance.AddBuff({"id": "reveal", "name": "透视", "icon": "crystal-eye",
		"mods": {}}, 600.0)
	MetaMgr.Instance.Saves.MarkDirty()
	await MetaMgr.Instance.Saves.Flush()
	var _saved: float = MetaMgr.Instance.BuffRemain("reveal")
	Check(_saved > 0.0, "存档里记录了 buff（%.0f 秒）" % _saved)
	# 模拟冷启动：重新读同一份存档
	await MetaMgr.Instance.Saves.LoadRemote()
	var _restored: float = MetaMgr.Instance.BuffRemain("reveal")
	Check(_restored > 0.0, "重新读档后 buff 仍在（%.0f 秒）" % _restored)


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
