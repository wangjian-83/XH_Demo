extends RefCounted

# 交互提供者接口。交互物件只根据"谁认领了这个目标"去找对应提供者，不关心具体业务。

# 提供器编号 .
var Id := ""


# 这个提供器是否认领物件目标 .
func Matches(_obj: Dictionary) -> bool:
	return false


# 执行物件交互 .
func Interact(_service, _obj: Dictionary, _heroCell: Vector2i) -> bool:
	return false


# 地面交互认领, 目标不是物件时由地面提供器处理 .
func MatchesGround(_cell: Vector2i, _service) -> bool:
	return false


# 执行地面交互 .
func InteractGround(_service, _cell: Vector2i, _heroCell: Vector2i) -> bool:
	return false
