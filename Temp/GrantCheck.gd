extends Node

func _ready() -> void:
	call_deferred("Run")

func Run() -> void:
	if not await Kernel.Boot():
		print("G9 boot FAIL")
		get_tree().quit(2)
		return
	var _d = DataMgr.Instance
	for _pair in [["透视符", 100], ["羽毛", 1000]]:
		var _r: Dictionary = _d.AddItem(str(_pair[0]), int(_pair[1]))
		print("G9 ", _pair[0], " x", _pair[1], " ok=", _r.get("ok", false),
			" overflow=", _r.get("overflow", false), " err=", _r.get("error", ""))
	print("G9 count 透视符=", _d.CountItem("透视符"), " 羽毛=", _d.CountItem("羽毛"))
	get_tree().quit(0)
