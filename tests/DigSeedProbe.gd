extends Node

## 透视符追加种子探针（真实账号路径）：登录 → boot → 断言 v2 标记已落、背包里有透视符。
## 注意：这是测试数据通道（debug.craft_test_seed=true），发放本身是产品期望行为。

var passCount := 0
var fail := 0


func _ready() -> void:
	if not await Kernel.Boot():
		print("SEED boot failed")
		get_tree().quit(1)
		return
	var _login: Dictionary = await Kernel.Account.Login()
	if not bool(_login.get("ok", false)):
		print("SEED login failed: %s" % str(_login.get("error", "")))
		get_tree().quit(1)
		return
	var _remote: Dictionary = await Kernel.Saves.LoadRemote()
	print("SEED load_remote ok=%s err=%s" % [str(_remote.get("ok", false)), str(_remote.get("error", ""))])
	# 真实流程里 player_loaded 会触发补发；探针手动跑一次同样的入口。
	DataMgr.Instance.OnPlayerLoaded()
	await get_tree().process_frame
	var _count: int = int(DataMgr.Instance.CountItem("透视符"))
	var _flags: Dictionary = DataMgr.Instance.Saves.Data.get("flags", {})
	print("SEED uid=%d count=%d v1=%s v2=%s" % [Kernel.Account.AuthUid(), _count,
		str(_flags.get("digRevealSeedV1", false)), str(_flags.get("digRevealSeedV2", false))])
	# 只校验"补发通道可用"：v2 只在首次补 99 张，之后用掉多少都算正常，按绝对张数断言会误报。
	Check(int(_count) >= 1, "背包里还有透视符可用（实际 %d）" % int(_count))
	Check(bool(_flags.get("digRevealSeedV2", false)), "dig_reveal_seed_v2 已落盘")
	Finish()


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
