extends RefCounted

## 一种介质的通行规则. 只回答两件事 -- 这格能不能过, 过一格算多少代价.
## 不移动任何东西, 不认识节点, 不碰时间--速度与姿态在参数档里, 属于数据.
## 子类负责"数据从哪来" -- 地面吃 AStarGrid2D, 水面吃地形号, 空/地下等有了数据再接.

func ModeId() -> String:
	return ""


## false 表示这种介质还没接上数据, 控制器会拒绝进入.
func Ready() -> bool:
	return false


## 子类覆写 -- 判断这一格能否通行, 基类默认全部不可通行.
func AllowsCell(_cell: Vector2i) -> bool:
	return false


## 走一格的代价, 1.0 表示普通一步; 算路时用, 不是秒.
func StepCost(_from: Vector2i, _to: Vector2i) -> float:
	return 1.0
