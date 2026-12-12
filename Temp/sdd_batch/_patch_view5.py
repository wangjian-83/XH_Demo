import io

p = 'Assets/Scripts/Adventure/world_view.gd'
s = io.open(p, encoding='utf-8').read()


def rep(old, new, count=1):
    global s
    if old not in s:
        raise SystemExit('MISSING: ' + old[:140])
    s = s.replace(old, new, count)


rep('''## 上一拍档位。第三档（渲染范围外）不在这里判：怪执行器出活跃窗由
## _sync_monster_brains 收掉（回池，已有）；NPC 无回池，远档已覆盖降智口径。''',
'''## 上一拍档位。第三档（渲染范围外）不在这里判：怪执行器出活跃窗由
## sim._sync_monster_brains 收掉（回池，已有）；NPC 无回池，远档已覆盖降智口径。''')

rep('''	# NPC 的 token 是角色 token，由 _tick_npc_units 自己挪，物件层不再管。''',
'''	# NPC 的 token 是角色 token，由 _tick_npc_visuals 自己挪，物件层不再管。''')

rep('''	# 怪死了/被拆：执行器立刻收掉，别让已经消失的怪再迈下一步。
	if str(obj.get("type", "")) == "monster":
		_drop_monster_brain(str(obj.get("id", "")))''',
'''	# 怪死了/被拆：视图侧插值立刻撤（sim 的活跃窗同步下一拍也会收执行器）。
	if str(obj.get("type", "")) == "monster":
		_monster_slides.erase(str(obj.get("id", "")))
		_monster_tokens.erase(str(obj.get("id", "")))''')

# 事件分发补三类
rep('''		elif kind == SimModel.WEVT_DISASTER_STARTED:
			_trigger_disaster_at(StringName(str(event.get("disaster", ""))),
				event.get("center", Vector2i(-1, -1)), int(event.get("radius", 3)),
				float(event.get("duration_hours", 0.0)))''',
'''		elif kind == SimModel.WEVT_DISASTER_STARTED:
			_trigger_disaster_at(StringName(str(event.get("disaster", ""))),
				event.get("center", Vector2i(-1, -1)), int(event.get("radius", 3)),
				float(event.get("duration_hours", 0.0)))
		elif kind == SimModel.WEVT_MONSTER_STEP:
			_on_monster_step(event)
		elif kind == SimModel.WEVT_MONSTER_STEP_CANCEL:
			_on_monster_step_cancel(event)
		elif kind == SimModel.WEVT_MONSTER_FACING:
			_on_monster_facing(event)
		elif kind == SimModel.WEVT_NPC_STEP:
			_on_npc_step(event)
		elif kind == SimModel.WEVT_NPC_FACING:
			_set_npc_facing(_npc_units.get(str(event.get("id", "")), {}),
				int(event.get("dir", 0)))''')

# NPC 一步事件：token 交给控制器插值后已在视觉拍贴位，这里只校准 z 序标记
rep('''## 视图半：存盘脏标记 + 交互覆盖表 + 流式件 + 鸟威胁表；封格由 sim 在发事件前完成。''',
'''## NPC 落格事件（S5）：逻辑格/仓库已在 sim 落完；视图只刷交互格表与存盘脏标记。
func _on_npc_step(event: Dictionary) -> void:
	_snapshot_dirty = true
	var unit: Dictionary = _npc_units.get(str(event.get("id", "")), {})
	var obj: Dictionary = unit.get("obj", {})
	if _interaction != null and not obj.is_empty():
		_interaction.move_object(obj, event.get("from", Vector2i(-1, -1)),
			event.get("to", Vector2i(-1, -1)))


## 视图半：存盘脏标记 + 交互覆盖表 + 流式件 + 鸟威胁表；封格由 sim 在发事件前完成。''')

io.open(p, 'w', encoding='utf-8').write(s)
print('OK')
