extends Node
func _ready() -> void:
	call_deferred("Run")
func Run() -> void:
	if not await Kernel.Boot():
		print("SPD boot FAIL"); get_tree().quit(2); return
	var MODEL := load("res://Assets/Scripts/Locomotion/LocomotionModel.gd")
	var _rows: Array = DataMgr.Instance.Table("heroes") as Array
	var _def: Dictionary = _rows[0]
	var _model: Dictionary = MODEL.FromUnit(_def)
	var _tier: Dictionary = MODEL.Tier(_model, "ground")
	print("SPD tier keys=", _tier.keys(), " Speed=", _tier.get("Speed"), " speed=", _tier.get("speed"))
	# 模拟游戏侧写入速度（WorldInputView 写的是小写 speed）
	var _walk: Dictionary = _model["byMode"]["ground"]["tiers"]["walk"]
	_walk["speed"] = 500.0
	print("SPD after write speed=500 -> read Speed=", MODEL.Tier(_model, "ground").get("Speed"), " speed=", MODEL.Tier(_model, "ground").get("speed"))
	get_tree().quit(0)
