extends RefCounted

## 挖掘账本（世界实例级，只存有货格）：地图生成结果进这里，挖一次记一次；
## 挖够次数才出货并标记挖空，到了刷新天数再恢复。空格不存任何数据。
## 只做数据，不碰 Node / 贴图；天数与发奖由世界侧灌 Callable。

## 每格：cell -> {type, level, hits, hits_done, loot, loot_count, respawn_days, empty_day}
var cells: Dictionary = {}
var day: Callable
## 数据变更回调：挖一下/日切恢复后各触发一次；世界侧据此增量刷新透视光晕。
var changed := Callable()
## 变更版本号：每次挖/刷新 +1，供外部做廉价比对。
var version := 0


func Setup(rows: Array, dayNow: Callable = Callable()) -> void:
	day = dayNow
	cells.Clear()
	for _raw in rows:
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		var _cell := Vector2i(int(_row.get("x", -1)), int(_row.get("y", -1)))
		if _cell.x < 0:
			continue
		cells[_cell] = {
			"type": str(_row.get("type", "")),
			"level": maxi(1, int(_row.get("level", 1))),
			"hits": maxi(1, int(_row.get("hits", 1))),
			"hitsDone": maxi(0, int(_row.get("hitsDone", 0))),
			"loot": str(_row.get("loot", "")),
			"lootCount": maxi(0, int(_row.get("lootCount", 0))),
			"outputMode": str(_row.get("outputMode", "fixed")),
			"outputs": (_row.get("outputs", []) as Array).duplicate(true) if _row.get("outputs", []) is Array else [],
			"quality": clampi(int(_row.get("quality", 1)), 1, 7),
			"respawnDays": maxi(0, int(_row.get("respawnDays", 0))),
			"emptyDay": int(_row.get("emptyDay", -1)),
			"glowColor": str(_row.get("glowColor", "ffffff")),
		}
	NotifyChanged()


func NotifyChanged() -> void:
	version += 1
	if changed.is_valid():
		changed.call()


## 有货格数（不复制数据）。
func GoodsCount() -> int:
	var _total := 0
	for _cell in cells.keys():
		if HasGoods(_cell):
			_total += 1
	return _total


## 当前挖空格数（含没到刷新天的）。
func EmptyCells() -> int:
	var _total := 0
	for _row in cells.values():
		if int((_row as Dictionary).get("emptyDay", -1)) >= 0:
			_total += 1
	return _total


## 这格有没有货：挖空且没到刷新天 = 没货。空格直接返回 false。
func HasGoods(cell: Vector2i) -> bool:
	var _row: Dictionary = cells.get(cell, {})
	if _row.is_empty():
		return false
	if int(_row.get("emptyDay", -1)) < 0:
		return true
	# 到了刷新天就视为已恢复（refresh_due 会正式清掉挖空标记）。
	return RefreshDay(_row) >= 0


## 这格当前是否有货格的类型/等级（透视与提示用）；空格或挖空返回空字典。
func GoodsAt(cell: Vector2i) -> Dictionary:
	if not HasGoods(cell):
		return {}
	return (cells[cell] as Dictionary).duplicate(true)


## 只返回中心半径内的有货格；只遍历半径覆盖的格子，不复制或扫描全图。
func GoodsWithin(center: Vector2i, radius: int) -> Dictionary:
	var _result: Dictionary = {}
	var _rangeCells := maxi(0, radius)
	var _limit := float(_rangeCells * _rangeCells)
	for _dy in range(-_rangeCells, _rangeCells + 1):
		for _dx in range(-_rangeCells, _rangeCells + 1):
			if _dx * _dx + _dy * _dy > _limit:
				continue
			var _cell := center + Vector2i(_dx, _dy)
			if HasGoods(_cell):
				_result[_cell] = (cells[_cell] as Dictionary).duplicate(true)
	return _result


## 只返回矩形范围内的有货格（透视按屏幕视野取格）；只遍历已有货行，不扫全图空格。
func GoodsInRect(rect: Rect2i) -> Dictionary:
	var _result: Dictionary = {}
	for _rawCell in cells.keys():
		var _cell: Vector2i = _rawCell
		if not rect.has_point(_cell):
			continue
		if HasGoods(_cell):
			_result[_cell] = (cells[_cell] as Dictionary).duplicate(true)
	return _result


## 挖一下：返回 {ok, done, text, loot, loot_count}。
## 空格照常返回 ok=true 但 done=false、无产出；挖够次数才出货并进入刷新计时。
func Dig(cell: Vector2i) -> Dictionary:
	if not cells.has(cell):
		return {"ok": true, "done": false, "text": "什么也没有", "loot": "", "lootCount": 0}
	var _row: Dictionary = cells[cell]
	if not HasGoods(cell):
		return {"ok": true, "done": false, "text": "这里已经挖空了", "loot": "", "lootCount": 0}
	_row["hitsDone"] = int(_row.get("hitsDone", 0)) + 1
	NotifyChanged()
	var _need := maxi(1, int(_row.get("hits", 1)))
	if int(_row["hitsDone"]) < _need:
		return {"ok": true, "done": false, "text": "还在挖（%d/%d）" % [int(_row["hitsDone"]), _need],
			"loot": "", "lootCount": 0}
	_row["hitsDone"] = 0
	_row["emptyDay"] = DayNow()
	if int(_row.get("respawnDays", 0)) <= 0:
		# respawn 0 = 不刷新：直接删掉这行，避免长期占着“有货格”的记录。
		cells.erase(cell)
	return {"ok": true, "done": true, "text": "挖到了",
		"loot": str(_row.get("loot", "")), "lootCount": int(_row.get("lootCount", 0)),
		"outputMode": str(_row.get("outputMode", "fixed")),
		"outputs": (_row.get("outputs", []) as Array).duplicate(true) if _row.get("outputs", []) is Array else [],
		"quality": int(_row.get("quality", 1))}


## 日切：把到期的挖空格恢复；返回恢复了几格。
func RefreshDue(day: int) -> int:
	var _refreshed := 0
	for _rawCell in cells.keys():
		var _cell: Vector2i = _rawCell
		var _row: Dictionary = cells[_cell]
		if int(_row.get("emptyDay", -1)) < 0:
			continue
		if RefreshDay(_row, day) >= 0:
			_row["emptyDay"] = -1
			_row["hitsDone"] = 0
			_refreshed += 1
	if _refreshed > 0:
		NotifyChanged()
	return _refreshed


## 挖空那天 + 刷新天数；还没到返回 -1（与 has_goods 共用一套算法）。
func RefreshDay(row: Dictionary, now: int = -1) -> int:
	var _current := now if now >= 0 else DayNow()
	var _emptyDay := int(row.get("emptyDay", -1))
	if _emptyDay < 0 or int(row.get("respawnDays", 0)) <= 0:
		return -1
	var _due := _emptyDay + int(row.get("respawnDays", 0))
	return _due if _current >= _due else -1


func DayNow() -> int:
	if day.is_valid():
		return maxi(0, int(day.call()))
	return 0


## 当前所有有货格（只读快照）：给透视/调试用；空格不出现。
func GoodsCells() -> Dictionary:
	var _result: Dictionary = {}
	for _cell in cells.keys():
		if HasGoods(_cell):
			_result[_cell] = (cells[_cell] as Dictionary).duplicate(true)
	return _result


## 跑局快照：只导出有货格的全部状态（含挖空天、已挖次数）。
func ExportState() -> Array:
	var _rows: Array = []
	for _cell in cells.keys():
		var _row: Dictionary = (cells[_cell] as Dictionary).duplicate(true)
		_row["x"] = (_cell as Vector2i).x
		_row["y"] = (_cell as Vector2i).y
		_rows.append(_row)
	return _rows


func Clear() -> void:
	cells.Clear()
