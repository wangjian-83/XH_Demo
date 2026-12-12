extends Node

## 挖宝透视视图件（world_view 模块化收口，2026-11-30）：透视开关状态与光晕差量刷新都归这里。
## 账本（WorldSim.dig_ledger）、英雄格、地图格参数从窄 host 读；光晕节点是场景里的 %DigGlow，由组合根注入。
## 只在透视开关、屏幕视野矩形、范围半径或账本版本变化时刷新；光晕层按格做差量。

## sim 没给 reveal_radius 时的缺省透视半径（Editor tuning 会写进 sim，正常走 sim 的值）。
const DIG_REVEAL_RADIUS_DEFAULT := 6

## 窄 host：只认组合根递进来的读状态与动作，不拿整个 world_view。
var host: Dictionary = {}

var digRevealOn := false
var digGlowReady := false
var digGlowSig := ""


func Setup(host: Dictionary) -> void:
	self.host = host


func Call(name: String) -> Variant:
	var _cb: Variant = host.get(name)
	if _cb is Callable and (_cb as Callable).is_valid():
		return (_cb as Callable).call()
	return null


## 每帧一拍：状态没变一句返回；开了透视才懒建光晕层并灌当前可见范围内的有货格。
func Tick(refreshForce: bool = false) -> void:
	var _glow = Call("DigGlow")
	var _sim = Call("sim")
	if _glow == null or _sim == null:
		return
	var _ledger = _sim.DigLedger()
	if _ledger == null:
		return
	var _on: bool = bool(Call("hasRevealBuff"))
	var _hero: Vector2i = Call("HeroCell")
	var _radius := RevealRadius(_sim)
	var _rect := VisibleRect()
	var _inView: bool = _rect.size.x > 0 and _rect.size.y > 0 and _ledger.has_method("GoodsInRect")
	var _sig := ""
	if _inView:
		_sig = "%d:%d:%d:%d:%d" % [_ledger.version, _rect.position.x, _rect.position.y,
			_rect.size.x, _rect.size.y]
	else:
		_sig = "%d:%d:%d:%d" % [_ledger.version, _hero.x, _hero.y, _radius]
	if not refreshForce and _on == digRevealOn and _sig == digGlowSig:
		return
	digRevealOn = _on
	digGlowSig = _sig
	if _on:
		if not digGlowReady:
			_glow.call("setup", Call("tile"), int(Call("MapH")))
			digGlowReady = true
		if _inView:
			_glow.call("SetGoods", GoodsInRect(_ledger, _rect))
		else:
			_glow.call("SetGoods", GoodsInRange(_ledger, _hero, _radius))
	_glow.call("SetReveal", _on)


## 屏幕视野矩形：host 给不了（如探针）返回空矩形，走半径兜底。
func VisibleRect() -> Rect2i:
	var _raw: Variant = Call("VisibleRect")
	if _raw is Rect2i:
		return _raw
	return Rect2i()


func RevealRadius(sim) -> int:
	if sim.has_method("RevealRadius"):
		return maxi(1, int(sim.RevealRadius()))
	return DIG_REVEAL_RADIUS_DEFAULT


## 光晕数据：取视野矩形内的有货格，颜色来自等级行。
func GoodsInRect(ledger, rect: Rect2i) -> Dictionary:
	var _result: Dictionary = {}
	for _rawCell in ledger.GoodsInRect(rect).keys():
		var _cell: Vector2i = _rawCell
		var _info: Dictionary = ledger.GoodsAt(_cell)
		if _info.is_empty():
			continue
		_result[_cell] = {
			"type": str(_info.get("type", "")),
			"level": int(_info.get("level", 1)),
			"glowColor": str(_info.get("glowColor", "ffffff")),
		}
	return _result


## 光晕数据（兜底）：只取英雄当前范围内的有货格，颜色来自等级行。
func GoodsInRange(ledger, center: Vector2i, radius: int) -> Dictionary:
	var _result: Dictionary = {}
	for _rawCell in ledger.GoodsWithin(center, radius).keys():
		var _cell: Vector2i = _rawCell
		var _info: Dictionary = ledger.GoodsAt(_cell)
		if _info.is_empty():
			continue
		_result[_cell] = {
			"type": str(_info.get("type", "")),
			"level": int(_info.get("level", 1)),
			"glowColor": str(_info.get("glowColor", "ffffff")),
		}
	return _result
