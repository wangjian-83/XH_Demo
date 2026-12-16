extends RefCounted

# 走格动作的纯计算件,负责闲逛挑格/到点歇息时长/走不通的重试间隔 .
# 每格闲逛的采样次数,16 次都落在不可站的格就当这一拍走不通 .
const WANDER_ATTEMPTS := 16
# 走不通后的重试间隔,单位秒 .
const RETRY_SECONDS := 0.6
# 闲逛半径和到点歇息的缺省值,动作没写对应参数时用 .
const WANDER_RADIUS_DEFAULT := 3
# 到点歇息时长的默认区间,单位秒 .
const WANDER_PAUSE_DEFAULT := Vector2(1.2, 3.2)


# 在原点附近随机挑一个可站的闲逛格,找不到时返回负一坐标 .
static func PickWanderCell(rng: RandomNumberGenerator, origin: Vector2i, radius: int,
		isFree: Callable) -> Vector2i:
	# 采样偏移的范围半径 .
	var _span := radius
	# 最多尝试指定次数,每次随机挑一个偏移格 .
	for _attempt in range(WANDER_ATTEMPTS):
		# 随机算一个横纵偏移,并跳过原点自身 .
		var _off := Vector2i(rng.randi_range(-_span, _span), rng.randi_range(-_span, _span))
		if _off == Vector2i.ZERO:
			continue
		# 算出候选格坐标,再到可站判定里检查 .
		var _cell := origin + _off
		if bool(isFree.call(_cell)):
			return _cell
	return Vector2i(-1, -1)


# 从动作配置里算一次歇息秒数,支持固定值和区间随机 .
static func PauseSeconds(rng: RandomNumberGenerator, action: Dictionary,
		fallback: Vector2, minValue := 0.0) -> float:
	# 读取动作配置里的歇息时长,可能为空/数字/区间数组 .
	var _raw: Variant = action.get("pause", null)
	# 最终返回的歇息秒数 .
	var _value := 0.0
	if _raw is int or _raw is float:
		_value = float(_raw)
	elif _raw is Array and (_raw as Array).size() >= 2:
		_value = rng.randf_range(float((_raw as Array)[0]), float((_raw as Array)[1]))
	else:
		_value = rng.randf_range(fallback.x, fallback.y)
	return maxf(_value, minValue)
