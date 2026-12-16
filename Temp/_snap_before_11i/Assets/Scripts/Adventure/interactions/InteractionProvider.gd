extends RefCounted

# 交互提供者契约,交互件只按"谁认领这个目标"找 provider，不认具体业务 .

# 编号 .
var Id := ""


# 这个 provider 是否认领目标（物件或地面） .
func Matches(_obj: Dictionary) -> bool:
	return false


# 执行交互 .
func Interact(_service, _obj: Dictionary, _heroCell: Vector2i) -> bool:
	return false


# 地面交互（挖掘）,目标不是物件时由地面 provider 认领 .
func MatchesGround(_cell: Vector2i, _service) -> bool:
	return false


# interact地面 .
func InteractGround(_service, _cell: Vector2i, _heroCell: Vector2i) -> bool:
	return false
