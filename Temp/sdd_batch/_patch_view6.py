import io

p = 'Assets/Scripts/Adventure/world_view.gd'
s = io.open(p, encoding='utf-8').read()


def rep(old, new, count=1):
    global s
    if old not in s:
        raise SystemExit('MISSING: ' + old[:140])
    s = s.replace(old, new, count)


# 探针兼容：只读镜像 + 薄入口（S5 所有权在 sim）
rep('''## NPC token 之间按位置校正 z：下沿 Y 大的在前；同高时 X 小的在前（与 _resort_sprites 同口径）。''',
'''# ------------------------------------------------------------------ 探针兼容入口（S5）
# 老探针按名读这几个成员/入口；所有权归 sim，这里只做只读镜像与转发，不持有状态。

var _npc_brain:
	get:
		return _sim.npc_brain() if _sim != null else null
var _monster_brains:
	get:
		return _sim.monster_brains() if _sim != null else {}
var _monster_scheduler:
	get:
		return _sim.monster_scheduler() if _sim != null else null
var _monster_world:
	get:
		return _sim.monster_world() if _sim != null else null


## 怪能不能站这一格（规则在 sim；探针按名调）。
func _monster_cell_free(cell: Vector2i) -> bool:
	return _sim.call("_monster_cell_free", cell) if _sim != null else false


## NPC 逻辑拍入口（逻辑在 sim）。
func _tick_npc_units(delta: float) -> void:
	if _sim != null:
		_sim.tick_npc_ai(delta)


## NPC token 之间按位置校正 z：下沿 Y 大的在前；同高时 X 小的在前（与 _resort_sprites 同口径）。''')

io.open(p, 'w', encoding='utf-8').write(s)
print('OK')
