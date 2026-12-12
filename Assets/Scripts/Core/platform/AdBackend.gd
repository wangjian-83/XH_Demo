# 广告后端接口 , 广告服务只认这几个方法与信号 .
class_name AdBackend
extends RefCounted

# 广告展示回执 .
signal Shown(result: Dictionary)
# 广告加载状态回执 .
signal LoadState(result: Dictionary)

# 后端配置 .
var Config: Dictionary = {}


# 装配广告配置 .
func Setup(adConfig: Dictionary) -> void:
	Config = adConfig


# 当前环境能否走这个平台的原生广告 .
func IsAvailable() -> bool:
	return false


# 是否真的是原生广告后端 .
func IsNative() -> bool:
	return false


# 展示激励视频 .
func ShowRewarded(_unit: String) -> void:
	Shown.emit({"ok": false, "error": "adBackendNotImplemented"})


# 预加载激励视频 .
func PreloadRewarded(_unit: String) -> void:
	LoadState.emit({"ok": true, "loaded": true})


# 展示插屏广告 .
func ShowInterstitial(_unit: String) -> void:
	Shown.emit({"ok": false, "error": "adBackendNotImplemented"})


# 预加载插屏广告 .
func PreloadInterstitial(_unit: String) -> void:
	LoadState.emit({"ok": true, "loaded": true})


# 展示横幅广告 .
func ShowBanner(_unit: String) -> Dictionary:
	return {"ok": false, "error": "adBackendNotImplemented"}


# 隐藏横幅广告 .
func HideBanner() -> void:
	pass
