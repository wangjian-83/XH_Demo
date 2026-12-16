extends "res://Assets/Scripts/Locomotion/LocomotionMedium.gd"

## 地下 -- 接口就位, 地下层数据未接, 所以 Ready() 永远是 false, 控制器不会进入这个介质.
## 真接的时候要补两样 -- 地下层的地形数据, 地表与地下层的出入口.

func ModeId() -> String:
	return "underground"
