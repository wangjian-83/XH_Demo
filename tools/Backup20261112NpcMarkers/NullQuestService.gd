class_name NullQuestService
extends RefCounted

## 任务模块没装载时的空执行块：没有任务面板，挂锚点什么也不做，按键一律不消费。
## 故意不 extends QuestService：模块目录整个删掉时这里照样能编译。


## 承诺面：世界 HUD 就位（空块不 load 面板）
func AttachHud(_trackerAnchor: Control, _detailAnchor: Control) -> void:
	pass


## 承诺面：世界退树（空块无面板可摘）
func DetachHud() -> void:
	pass


## 承诺面：L 开关详情（空块一律不消费按键）
func ToggleDetail() -> bool:
	return false


## 承诺面：Esc 关详情（空块一律 false，让位给后续面板）
func CloseDetailIfOpen() -> bool:
	return false


## 承诺面：详情是否开着（空块永远没开）
func IsDetailOpen() -> bool:
	return false