extends "res://Assets/Scripts/Locomotion/LocomotionMedium.gd"

## 空中 -- 接口就位, 高度轴未接, 所以 Ready() 永远是 false, 控制器不会进入这个介质.
## 真接的时候要补三样 -- 飞行高度, 起飞/降落点, 能不能从建筑顶上越过.

func ModeId() -> String:
	return "air"
