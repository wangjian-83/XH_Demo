extends "res://Assets/Scripts/Adventure/interactions/InteractionProvider.gd"

# 森林树采集提供器, 森林地表的树是景物层画的, 没有物件记录 .

# 采集读条时长, 单位秒 .
const GATHER_SECONDS := 1.2


# 认领森林树物件 .
func Matches(obj: Dictionary) -> bool:
	return str(obj.get("type", "")) == "forestTree"


# 执行伐木, 先读条再发奖励 .
func Interact(service, obj: Dictionary, _heroCell: Vector2i) -> bool:
	# 从物件坐标取出要移除的树格 .
	var _cell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	# 伐木是几率池, 整表产出逐条按各自几率判定, 树外观只由格哈希决定, 不参与掉落 .
	var _rewards: Array = service.GatherPool("wood")
	return service.BeginTimed(GATHER_SECONDS, "采集中", func() -> Variant:
		if not service.RemoveForestTree(_cell):
			return {"success": false, "text": "树已经没了"}
		# 发放奖励并拿到展示文本 .
		var _lines: Array = service.GrantRewards(_rewards)
		service.Notify("采集「%s」：%s" % [str(obj.get("name", "树")), " / ".join(_lines)])
		# 取事件通道, 用来广播采集事件 .
		var _events = service.Events()
		if _events != null:
			# 广播采集完成事件, 带上奖励和展示文本 .
			_events.Dispatch(Topics.RESOURCE_GATHERED, {
				"objectId": str(obj.get("id", "")),
				"type": "forestTree",
				"resource": "tree",
				"source": "tree",
				"rewards": _rewards,
				"lines": _lines,
			})
		# 返回成功结果和获得文本 .
		return {"success": true, "text": "获得 " + " / ".join(_lines)},
		func() -> void:
			service.Notify("采集被打断。"))
