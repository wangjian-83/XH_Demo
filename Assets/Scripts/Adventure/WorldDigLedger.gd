extends RefCounted

# 挖掘账本 , 世界实例级 , 只存有货格 . 地图生成结果进入这里 , 每次挖掘都会记录 .

# 每格的挖掘状态 , 键为格子坐标 , 值包含类型 , 等级 , 需要次数 , 已挖次数 , 掉落 , 刷新天数和挖空日期等字段 .
var cells: Dictionary = {}
# 获取当前天数的回调 .
var day: Callable
# 数据变更回调 , 挖掘或日切恢复后各触发一次 .
var Changed := Callable()
# 变更版本号 , 每次挖掘或刷新后加 1 , 供外部判断数据是否变化 .
var Version := 0


# 用地图生成结果初始化挖掘账本 .
func Setup(rows: Array, dayNow: Callable = Callable()) -> void:
	day = dayNow
	cells.clear()
	# 逐条读取地图生成给出的资源格 .
	for _raw in rows:
		if not (_raw is Dictionary):
			continue
		# 当前资源格数据 .
		var _row: Dictionary = _raw
		# 当前格子坐标 .
		var _cell := Vector2i(int(_row.get("x", -1)), int(_row.get("y", -1)))
		if _cell.x < 0:
			continue
		# 整理成挖掘账本需要的记录格式 .
		cells[_cell] = {
			"type": str(_row.get("type", "")),
			"level": maxi(1, int(_row.get("level", 1))),
			"hits": maxi(1, int(_row.get("hits", 1))),
			# 读取需要次数和已挖次数 .
			"hitsDone": maxi(0, int(_row.get("hitsDone", 0))),
			"loot": str(_row.get("loot", "")),
			"lootCount": maxi(0, int(_row.get("lootCount", 0))),
			"outputMode": str(_row.get("outputMode", "fixed")),
			# 读取产出模式和产出列表 .
			"outputs": (_row.get("outputs", []) as Array).duplicate(true) if _row.get("outputs", []) is Array else [],
			"quality": clampi(int(_row.get("quality", 1)), 1, 7),
			"respawnDays": maxi(0, int(_row.get("respawnDays", 0))),
			# 读取刷新天数和挖空日期 .
			"emptyDay": int(_row.get("emptyDay", -1)),
			"glowColor": str(_row.get("glowColor", "ffffff")),
		}
	NotifyChanged()


# 通知数据已经变化 .
func NotifyChanged() -> void:
	Version += 1
	if Changed.is_valid():
		Changed.call()


# 统计当前有货格数量 , 不复制数据 .
func GoodsCount() -> int:
	# 有货格数量 .
	var _total := 0
	# 遍历全部记录的格子 .
	for _cell in cells.keys():
		if HasGoods(_cell):
			_total += 1
	return _total


# 统计当前挖空但仍保留记录的格子数 .
func EmptyCells() -> int:
	# 已挖空格数量 .
	var _total := 0
	# 遍历全部格子记录 .
	for _row in cells.values():
		if int((_row as Dictionary).get("emptyDay", -1)) >= 0:
			_total += 1
	return _total


# 判断某格当前是否有货 , 已挖空且还没到刷新天时视为没货 .
func HasGoods(cell: Vector2i) -> bool:
	# 当前格子的挖掘记录 .
	var _row: Dictionary = cells.get(cell, {})
	if _row.is_empty():
		return false
	if int(_row.get("emptyDay", -1)) < 0:
		return true
	# 到了刷新天就视为已经恢复 , 刷新时会正式清掉挖空标记 .
	return RefreshDay(_row) >= 0


# 取某格当前的有货信息 , 供透视和提示使用 .
func GoodsAt(cell: Vector2i) -> Dictionary:
	if not HasGoods(cell):
		return {}
	return (cells[cell] as Dictionary).duplicate(true)


# 只返回中心半径内的有货格 .
func GoodsWithin(center: Vector2i, radius: int) -> Dictionary:
	# 范围内的有货格字典 .
	var _result: Dictionary = {}
	# 修正后的搜索半径 .
	var _rangeCells := maxi(0, radius)
	# 圆形范围的平方半径上限 .
	var _limit := float(_rangeCells * _rangeCells)
	# 遍历纵向偏移 .
	for _dy in range(-_rangeCells, _rangeCells + 1):
		# 遍历横向偏移 .
		for _dx in range(-_rangeCells, _rangeCells + 1):
			if _dx * _dx + _dy * _dy > _limit:
				continue
			# 当前候选格子坐标 .
			var _cell := center + Vector2i(_dx, _dy)
			if HasGoods(_cell):
				_result[_cell] = (cells[_cell] as Dictionary).duplicate(true)
	return _result


# 只返回矩形范围内的有货格 , 透视时按屏幕视野取格 .
func GoodsInRect(rect: Rect2i) -> Dictionary:
	# 矩形范围内的有货格字典 .
	var _result: Dictionary = {}
	# 遍历全部记录的格子 .
	for _rawCell in cells.keys():
		# 当前格子坐标 .
		var _cell: Vector2i = _rawCell
		if not rect.has_point(_cell):
			continue
		if HasGoods(_cell):
			_result[_cell] = (cells[_cell] as Dictionary).duplicate(true)
	return _result


# 挖一下 , 返回是否成功 , 是否挖完 , 提示文字 , 掉落物和掉落数量 .
func Dig(cell: Vector2i) -> Dictionary:
	if not cells.has(cell):
		return {"ok": true, "done": false, "text": "什么也没有", "loot": "", "lootCount": 0}
	# 当前格子的挖掘记录 .
	var _row: Dictionary = cells[cell]
	if not HasGoods(cell):
		return {"ok": true, "done": false, "text": "这里已经挖空了", "loot": "", "lootCount": 0}
	_row["hitsDone"] = int(_row.get("hitsDone", 0)) + 1
	NotifyChanged()
	# 挖开这格需要的总次数 .
	var _need := maxi(1, int(_row.get("hits", 1)))
	if int(_row["hitsDone"]) < _need:
		return {"ok": true, "done": false, "text": "还在挖（%d/%d）" % [int(_row["hitsDone"]), _need],
			"loot": "", "lootCount": 0}
	_row["hitsDone"] = 0
	_row["emptyDay"] = DayNow()
	if int(_row.get("respawnDays", 0)) <= 0:
		# 刷新天数为 0 表示永不刷新 , 直接删掉这条记录 , 避免长期占着有货格的名单 .
		cells.erase(cell)
	return {"ok": true, "done": true, "text": "挖到了",
		"loot": str(_row.get("loot", "")), "lootCount": int(_row.get("lootCount", 0)),
		"outputMode": str(_row.get("outputMode", "fixed")),
		"outputs": (_row.get("outputs", []) as Array).duplicate(true) if _row.get("outputs", []) is Array else [],
		"quality": int(_row.get("quality", 1))}


# 日切时把到达刷新时间的挖空格恢复 .
func RefreshDue(day: int) -> int:
	# 本次恢复的格子数 .
	var _refreshed := 0
	# 遍历全部记录的格子 .
	for _rawCell in cells.keys():
		# 当前格子坐标 .
		var _cell: Vector2i = _rawCell
		# 当前格子的挖掘记录 .
		var _row: Dictionary = cells[_cell]
		if int(_row.get("emptyDay", -1)) < 0:
			continue
		# 到达刷新天时清掉挖空标记和已挖次数 .
		if RefreshDay(_row, day) >= 0:
			_row["emptyDay"] = -1
			_row["hitsDone"] = 0
			_refreshed += 1
	# 有恢复时通知数据变化 .
	if _refreshed > 0:
		NotifyChanged()
	return _refreshed


# 计算挖空日期加上刷新天数后的到期日 .
func RefreshDay(row: Dictionary, now: int = -1) -> int:
	# 判断使用的当前天数 .
	var _current := now if now >= 0 else DayNow()
	# 挖空当天日期 .
	var _emptyDay := int(row.get("emptyDay", -1))
	if _emptyDay < 0 or int(row.get("respawnDays", 0)) <= 0:
		return -1
	# 下次可刷新的日期 .
	var _due := _emptyDay + int(row.get("respawnDays", 0))
	return _due if _current >= _due else -1


# 读取当前天数 , 回调无效时返回 0 .
func DayNow() -> int:
	if day.is_valid():
		return maxi(0, int(day.call()))
	return 0


# 取当前全部有货格的只读副本 , 供透视和调试使用 .
func GoodsCells() -> Dictionary:
	# 有货格快照字典 .
	var _result: Dictionary = {}
	# 遍历全部记录的格子 .
	for _cell in cells.keys():
		if HasGoods(_cell):
			_result[_cell] = (cells[_cell] as Dictionary).duplicate(true)
	return _result


# 导出跑局快照 , 包含全部格子的状态 , 包括挖空日期和已挖次数 .
func ExportState() -> Array:
	# 导出的行列表 .
	var _rows: Array = []
	# 遍历全部记录的格子 .
	for _cell in cells.keys():
		# 当前格子的导出副本 .
		var _row: Dictionary = (cells[_cell] as Dictionary).duplicate(true)
		_row["x"] = (_cell as Vector2i).x
		_row["y"] = (_cell as Vector2i).y
		_rows.append(_row)
	return _rows


# 清空全部挖掘记录 .
func Clear() -> void:
	cells.clear()
