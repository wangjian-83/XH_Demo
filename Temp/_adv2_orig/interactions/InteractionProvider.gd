extends RefCounted

## 交互提供者契约：交互件只按"谁认领这个目标"找 provider，不认具体业务。
## 业务提供者各自一个文件，实现 matches() / interact()；改采集只动采集的 provider。
## service 由交互件传入，提供 store/events/data/通知/发奖/删物件这些底座服务。

var id := ""


## 这个 provider 是否认领目标（物件或地面）。默认不认领。
func Matches(_obj: Dictionary) -> bool:
	return false


## 执行交互；返回是否消费了这次操作。默认不处理。
func Interact(_service, _obj: Dictionary, _heroCell: Vector2i) -> bool:
	return false


## 地面交互（挖掘）：目标不是物件时由地面 provider 认领；默认不认领。
func MatchesGround(_cell: Vector2i, _service) -> bool:
	return false


func InteractGround(_service, _cell: Vector2i, _heroCell: Vector2i) -> bool:
	return false
