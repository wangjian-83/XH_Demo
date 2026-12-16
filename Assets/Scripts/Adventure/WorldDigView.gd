extends Node

# 挖宝透视视图组件 , 负责管理透视开关状态和光晕差量刷新 .

# 模拟对象没有提供透视半径时使用的默认值 , 正常情况走模拟对象里的配置值 .
const DIG_REVEAL_RADIUS_DEFAULT := 6

# 宿主回调表 , 只接收组合根传入的读状态与动作 , 不直接依赖整个 WorldView .
var host: Dictionary = {}

# 当前透视揭示开关状态 .
var digRevealOn := false
# 光晕层是否已经完成初始化 .
var digGlowReady := false
# 上一次刷新的光晕状态签名 .
var digGlowSig := ""


# 注入宿主回调表 .
func Setup(host: Dictionary) -> void:
	self.host = host


# 调用宿主提供的无参回调 , 不存在或无效时返回空 .
func Call(name: String) -> Variant:
	# 宿主提供的回调 .
	var _cb: Variant = host.get(name)
	if _cb is Callable and (_cb as Callable).is_valid():
		return (_cb as Callable).call()
	return null


# 每帧检查一次 , 状态没有变化时直接返回 .
func Tick(refreshForce: bool = false) -> void:
	# 光晕层节点 .
	var _glow = Call("digGlow")
	# 世界模拟对象 .
	var _sim = Call("sim")
	if _glow == null or _sim == null:
		return
	# 挖掘账本 .
	var _ledger = _sim.DigLedger()
	if _ledger == null:
		return
	# 当前是否开启透视增益 .
	var _on: bool = bool(Call("hasRevealBuff"))
	# 英雄所在格子 .
	var _hero: Vector2i = Call("heroCell")
	# 当前透视半径 .
	var _radius := RevealRadius(_sim)
	# 当前屏幕视野对应的格子矩形 .
	var _rect := VisibleRect()
	# 是否可以用视野矩形筛选 .
	var _inView: bool = _rect.size.x > 0 and _rect.size.y > 0 and _ledger.has_method("GoodsInRect")
	# 本次状态签名 .
	var _sig := ""
	# 用账本版本号和视野或英雄位置组成状态签名 .
	if _inView:
		_sig = "%d:%d:%d:%d:%d" % [_ledger.Version, _rect.position.x, _rect.position.y,
			_rect.size.x, _rect.size.y]
	else:
		_sig = "%d:%d:%d:%d" % [_ledger.Version, _hero.x, _hero.y, _radius]
	# 状态没有变化且不强制刷新时直接返回 .
	if not refreshForce and _on == digRevealOn and _sig == digGlowSig:
		return
	# 记录本次状态 , 需要显示时刷新光晕内容 .
	digRevealOn = _on
	digGlowSig = _sig
	if _on:
		if not digGlowReady:
			_glow.call("Setup", Call("tile"), int(Call("mapH")))
			digGlowReady = true
		# 视野可见时按矩形筛选 , 否则按英雄周围半径筛选 .
		if _inView:
			_glow.call("SetGoods", GoodsInRect(_ledger, _rect))
		else:
			_glow.call("SetGoods", GoodsInRange(_ledger, _hero, _radius))
	_glow.call("SetReveal", _on)


# 取屏幕视野矩形 , 宿主无法提供时返回空矩形 , 改用英雄周围半径兜底 .
func VisibleRect() -> Rect2i:
	# 宿主返回的视野矩形原始值 .
	var _raw: Variant = Call("visibleRect")
	if _raw is Rect2i:
		return _raw
	return Rect2i()


# 取当前透视半径 .
func RevealRadius(sim) -> int:
	if sim.has_method("RevealRadius"):
		return maxi(1, int(sim.RevealRadius()))
	return DIG_REVEAL_RADIUS_DEFAULT


# 取视野矩形内的光晕数据 , 颜色来自资源格配置 .
func GoodsInRect(ledger, rect: Rect2i) -> Dictionary:
	# 光晕数据字典 .
	var _result: Dictionary = {}
	# 遍历视野矩形内的有货格 .
	for _rawCell in ledger.GoodsInRect(rect).keys():
		# 当前格子坐标 .
		var _cell: Vector2i = _rawCell
		# 当前格子的有货信息 .
		var _info: Dictionary = ledger.GoodsAt(_cell)
		if _info.is_empty():
			continue
		_result[_cell] = {
			"type": str(_info.get("type", "")),
			"level": int(_info.get("level", 1)),
			"glowColor": str(_info.get("glowColor", "ffffff")),
		}
	return _result


# 兜底获取英雄周围半径内的光晕数据 , 颜色来自资源格配置 .
func GoodsInRange(ledger, center: Vector2i, radius: int) -> Dictionary:
	# 光晕数据字典 .
	var _result: Dictionary = {}
	# 遍历半径内的有货格 .
	for _rawCell in ledger.GoodsWithin(center, radius).keys():
		# 当前格子坐标 .
		var _cell: Vector2i = _rawCell
		# 当前格子的有货信息 .
		var _info: Dictionary = ledger.GoodsAt(_cell)
		if _info.is_empty():
			continue
		_result[_cell] = {
			"type": str(_info.get("type", "")),
			"level": int(_info.get("level", 1)),
			"glowColor": str(_info.get("glowColor", "ffffff")),
		}
	return _result
