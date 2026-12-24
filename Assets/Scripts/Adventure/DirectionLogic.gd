extends RefCounted

# 方位纯计算层：把「从 A 格到 B 格」的偏移量换算成中文方位词。
# 只做数学与文案，不碰节点；地图随机生成，方位必须按当前布局实时算，
# 台词里靠 {knowledge:...} 或 {dir:地点种类} 占位符填进去。

# 方位词表：按八方向给中文。
const DIR_EAST := "东边"
const DIR_WEST := "西边"
const DIR_SOUTH := "南边"
const DIR_NORTH := "北边"
const DIR_SOUTH_EAST := "东南边"
const DIR_SOUTH_WEST := "西南边"
const DIR_NORTH_EAST := "东北边"
const DIR_NORTH_WEST := "西北边"
# 距离很近时不说方位。
const NEAR_CELLS := 3.0


# 从 from 到 to 的方位词；距离在 NEAR_CELLS 内返回「附近」，同格返回「这儿」。
# 屏幕坐标里 y 向下为南，x 向右为东。
static func DirectionOf(from: Vector2i, to: Vector2i) -> String:
	if from.x < 0 or to.x < 0:
		return ""
	# 偏移量：正 x 向东, 正 y 向南
	var _dx := to.x - from.x
	var _dy := to.y - from.y
	# 直线距离
	var _dist := sqrt(float(_dx * _dx + _dy * _dy))
	if _dist <= 0.5:
		return "这儿"
	if _dist <= NEAR_CELLS:
		return "附近"
	# 用 22.5 度分界判八方向
	var _angle := rad_to_deg(atan2(float(_dy), float(_dx)))
	if _angle < 0.0:
		_angle += 360.0
	if _angle < 22.5 or _angle >= 337.5:
		return DIR_EAST
	if _angle < 67.5:
		return DIR_SOUTH_EAST
	if _angle < 112.5:
		return DIR_SOUTH
	if _angle < 157.5:
		return DIR_SOUTH_WEST
	if _angle < 202.5:
		return DIR_WEST
	if _angle < 247.5:
		return DIR_NORTH_WEST
	if _angle < 292.5:
		return DIR_NORTH
	return DIR_NORTH_EAST


# 方位词前面要不要加「在」，方便拼句子：附近/这儿 不加。
static func InPhrase(direction: String) -> String:
	if direction.is_empty():
		return ""
	if direction == "这儿" or direction == "附近":
		return direction
	return "在" + direction


# 把方位和距离拼成一句话用的片段，例如「在东南边，大概 20 步远」。
static func Describe(from: Vector2i, to: Vector2i) -> String:
	if from.x < 0 or to.x < 0:
		return ""
	# 直线距离
	var _dist := Vector2(from - to).length()
	var _dir := DirectionOf(from, to)
	if _dir.is_empty():
		return ""
	if _dir == "这儿":
		return "就在这儿"
	if _dir == "附近":
		return "就在附近"
	# 距离按 5 步一档粗算，避免说得太精确
	var _steps := int(round(_dist / 5.0)) * 5
	return "%s，大概 %d 步远" % [InPhrase(_dir), _steps]
