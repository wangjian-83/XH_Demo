extends Node

## 主管装配探针：tt 自动加载单例必须真的实例化。
## 官方 ttsdk 的 plugin.gd 用小写 res://addons 注册，与全局类缓存的 res://Addons 撞成两份路径，
## 会让 class_name TT 解析失败、autoload 静默不实例化（真机上登录/广告全走 mock）。

var passCount := 0
var fail := 0


func _ready() -> void:
	var _tt: Node = get_node_or_null("/root/tt")
	Check(_tt != null, "/root/tt 存在")
	if _tt != null:
		Check(_tt.has_method("Login"), "tt.login 可调")
		Check(_tt.has_method("check_session"), "tt.check_session 可调")
		Check(_tt.has_method("create_rewarded_video_ad"), "tt.create_rewarded_video_ad 可调")
		Check(_tt.has_method("create_banner_ad"), "tt.create_banner_ad 可调")
		Check(_tt.has_method("create_interstitial_ad"), "tt.create_interstitial_ad 可调")
		Check(_tt.has_signal("on_hide"), "tt.on_hide 信号存在")
	Check(not OS.has_feature("tt"), "桌面环境无 tt feature（走 mock）")
	print("NETZ_TT_PASS=%d FAIL=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func Check(cond: bool, label: String) -> void:
	if cond:
		passCount += 1
	else:
		fail += 1
	print("CHECK %s=%s" % [label, str(cond)])