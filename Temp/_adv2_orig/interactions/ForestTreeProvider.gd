extends "res://Assets/Scripts/Adventure/interactions/InteractionProvider.gd"

## 森林树采集 provider：森林地表的树是景物层画的，没有物件记录；
## 目标由 interaction_service 按“树格”虚拟成 type=forest_tree，采掉走注入的树格回调。
## 产出与其他树一致（木材），不碰物件仓库/挖掘/对话。

const GATHER_SECONDS := 1.2


func Matches(obj: Dictionary) -> bool:
	return str(obj.get("type", "")) == "forestTree"


func Interact(service, obj: Dictionary, _heroCell: Vector2i) -> bool:
	var _cell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	# 伐木是几率池：整表产出逐条按各自几率判定，树外观只由格哈希决定、不参与掉落。
	var _rewards: Array = service.GatherPool("wood")
	return service.BeginTimed(GATHER_SECONDS, "采集中", func() -> Variant:
		if not service.RemoveForestTree(_cell):
			return {"success": false, "text": "树已经没了"}
		var _lines: Array = service.GrantRewards(_rewards)
		service.notify("采集「%s」：%s" % [str(obj.get("name", "树")), "、".join(_lines)])
		var _events = service._events()
		if _events != null:
			_events.Dispatch(Topics.RESOURCE_GATHERED, {
				"object_id": str(obj.get("id", "")),
				"type": "forestTree",
				"resource": "tree",
				"source": "tree",
				"rewards": _rewards,
				"lines": _lines,
			})
		return {"success": true, "text": "获得 " + "、".join(_lines)},
		func() -> void:
			service.notify("采集被打断。"))
