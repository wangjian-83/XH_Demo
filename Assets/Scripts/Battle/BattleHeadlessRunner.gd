extends RefCounted

# 无头战斗跑批: 循环推进 AI 回合直到结束, 用于无界面验证 .

# 行动数保护上限 .
const MAX_ACTIONS := 100000


# 跑完一场战斗并返回结果 .
func Run(runtime, tree: SceneTree) -> Dictionary:
	runtime.Start()
	var _actions := 0
	while not runtime.IsFinished():
		_actions += 1
		if _actions > MAX_ACTIONS:
			return {"error": "headlessActionGuard", "message": "无头战斗行动数超过保护上限"}
		var _unit: Dictionary = runtime.CurrentUnit()
		if _unit.is_empty():
			break
		TakeTurn(runtime, _unit)
		if not runtime.IsFinished():
			runtime.EndTurn()
		await tree.process_frame
	return runtime.GetResult()


# 替一个单位出一手 .
func TakeTurn(runtime, unit: Dictionary) -> void:
	var _plan: Dictionary = runtime.AiPlan(unit)
	match str(_plan.get("action", "wait")):
		"skill":
			runtime.UseSkill(str(_plan.get("skillId", "")),
				str(_plan.get("targetUid", "")), _plan.get("targetCell", Vector2i(-1, -1)))
		"moveThenSkill":
			runtime.MoveCurrent(_plan.get("cell", Vector2i(-1, -1)))
			if not runtime.IsFinished():
				runtime.UseSkill(str(_plan.get("skillId", "")),
					str(_plan.get("targetUid", "")), _plan.get("targetCell", Vector2i(-1, -1)))
		"move":
			runtime.MoveCurrent(_plan.get("cell", Vector2i(-1, -1)))
		"useItem":
			runtime.UseItem(str(_plan.get("itemId", "")), str(_plan.get("targetUid", "")))
