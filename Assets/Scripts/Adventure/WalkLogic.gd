extends RefCounted

# 走格动作的纯计算件（2026-11-16 wander 试点）,闲逛挑格,到点歇息时长,走不通的重试间隔 .
# 每格闲逛的采样次数,16 次都落在不可站的格就当这一拍走不通 .
const WANDER_ATTEMPTS := 16
# 走不通后的重试间隔（秒） .
const RETRY_SECONDS := 0.6
# 闲逛半径 / 到点歇息的缺省值（动作没写对应参数时用） .
const WANDER_RADIUS_DEFAULT := 3
# 常量: wanderpausedefault .
const WANDER_PAUSE_DEFAULT := Vector2(1.2, 3.2)


# pickwander格 .
static func PickWanderCell(rng: RandomNumberGenerator, origin: Vector2i, radius: int,
		isFree: Callable) -> Vector2i:
	var _span := radius
	for _attempt in range(WANDER_ATTEMPTS):
		var _off := Vector2i(rng.randi_range(-_span, _span), rng.randi_range(-_span, _span))
		if _off == Vector2i.ZERO:
			continue
		var _cell := origin + _off
		if bool(isFree.call(_cell)):
			return _cell
	return Vector2i(-1, -1)


# pauseseconds .
static func PauseSeconds(rng: RandomNumberGenerator, action: Dictionary,
		fallback: Vector2, minValue := 0.0) -> float:
	var _raw: Variant = action.get("pause", null)
	var _value := 0.0
	if _raw is int or _raw is float:
		_value = float(_raw)
	elif _raw is Array and (_raw as Array).size() >= 2:
		_value = rng.randf_range(float((_raw as Array)[0]), float((_raw as Array)[1]))
	else:
		_value = rng.randf_range(fallback.x, fallback.y)
	return maxf(_value, minValue)
