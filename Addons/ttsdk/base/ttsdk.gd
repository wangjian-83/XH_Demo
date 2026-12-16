@abstract
extends TTNode
class_name TTSDK

# 当前是否运行在 tt 环境中
var _is_run_in_tt: bool = false

# 初始化并连接 tt 或回退到模拟对象
func _init() -> void:
	_is_run_in_tt = TTUtils.is_run_in_tt()
	if _is_run_in_tt:
		super._init(JavaScriptBridge.get_interface("tt"))
	else:
		super._init(TTUtils.create_fake_javascript_object())

# 返回当前是否运行在 tt 环境
func is_run_in_tt() -> bool:
	return _is_run_in_tt
# 能力检测接口预留位置 ...

func mount_ttpkg_file(path: String) -> void:
	TTUtils.helper.mountFile(path)
