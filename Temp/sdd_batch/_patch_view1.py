import io

p = 'Assets/Scripts/Adventure/world_view.gd'
s = io.open(p, encoding='utf-8').read()


def rep(old, new, count=1):
    global s
    if old not in s:
        raise SystemExit('MISSING: ' + old[:120])
    s = s.replace(old, new, count)


# ---------------- 1) 成员区：删执行器/门面/调度所有权，只留视觉侧 ---
rep('''## NPC 角色单位：id -> {obj, token, control, cell, home, sprite, timer, xray_*}
var _npc_units: Dictionary = {}
var _npc_ground = null
var _npc_rng := RandomNumberGenerator.new()
## NPC 日常执行器（拆件定案）：逻辑在 npc_brain.gd，这里只留薄转发与装配；全体 NPC 共用一个。
var _npc_brain = null
## 人物 AI 的运行参数（ai_settings）：走路倍率、对话暂停/恢复缓冲；装载时读一次。
var _npc_walk_scale := NPC_WALK_SPEED_SCALE
var _npc_pause_on_dialogue := true
var _npc_resume_buffer := NPC_AI_RESUME_BUFFER
var _npc_occlusion_timer := 0.0
## 怪物世界执行器：id -> monster_brain.gd。只挂活跃窗里的怪，出窗/死亡即收。
var _monster_brains: Dictionary = {}
## 统一怪列表 + 分帧调度（移动每帧全跑，思考按时间预算轮转）。
var _monster_scheduler = MonsterScheduler.new()
var _monster_ai_timer := 0.0
## AI LOD/情绪调制参数（世界侧唯一加载点）：_ai_settings() 读 ai_settings.json 缓存一份，
## 灌给两个执行器（apply_settings）；滞回格数给 _ai_view_tier 用。换图不重读（会话内不变）。
var _ai_lod: Dictionary = {}
var _ai_lod_hysteresis := AI_LOD_HYSTERESIS_DEFAULT
## 执行器共用的世界门面（monster_world.gd）。
var _monster_world = null
## 行为树进度按 uid 记账；uid 前缀带世界实例号，换图/重载不串上一张图的怪。
var _monster_uid_prefix := ""''',
'''## NPC 角色单位：id -> {obj, token, sprite, xray_*, ...}；逻辑字段与 cell 归 sim（同一份字典）。
var _npc_units: Dictionary = {}
## AI 运行参数（ai_settings）：装载时读一次，灌给 sim（attach_ai tunables）。
var _npc_walk_scale := NPC_WALK_SPEED_SCALE
var _npc_pause_on_dialogue := true
var _npc_resume_buffer := NPC_AI_RESUME_BUFFER
var _npc_occlusion_timer := 0.0
## AI LOD/情绪调制参数（世界侧唯一加载点）：_ai_settings() 读 ai_settings.json 缓存一份，
## 灌给 sim（attach_ai）；滞回格数给 _ai_view_tier 用。换图不重读（会话内不变）。
var _ai_lod: Dictionary = {}
var _ai_lod_hysteresis := AI_LOD_HYSTERESIS_DEFAULT
## 怪迈步的 token 插值表（S5：只画，不推格）：id -> {token, from, to, dur, t}。
## sim 发 monster_step/monster_step_cancel 建/撤这条，_process 里推像素。
var _monster_slides: Dictionary = {}
## 怪物 token 的查找缓存（id -> token）：流式挂/摘时维护，插值每帧不逐格扫格表。
var _monster_tokens: Dictionary = {}''')

# ---------------- 2) _ready 中的 _setup_npc_brain 去掉（改装载期装配） ---
rep('''func _ready() -> void:
	# NPC 执行器装配（拆件定案）：进树先建好，早于任何 _process 拍（生活条件快照每秒就要用）；
	# 闭包只捕获 self、成员现读现用，地图尺寸/时钟/仓库换图后自动跟上。
	_setup_npc_brain()
	_install_ui_scenes()''',
'''func _ready() -> void:
	_install_ui_scenes()''')

# ---------------- 3) 装载期装配改为 sim.attach_ai ---
rep('''	print("ENCOUNTER_RULE bump-1114 build=1114b")
	_setup_npc_brain()
	_setup_npc_units()
	_setup_monster_ai()
	_setup_world_markers()''',
'''	print("ENCOUNTER_RULE bump-1114 build=1114b")
	_setup_ai()
	_setup_world_markers()''')

# ---------------- 4) _process：NPC/怪 AI 改委托 sim ---
rep('''		_pw("NPC感知")
		# 感知 fear 事件源：英雄接近的边缘检测按世界 1Hz 拍走（逐件判定在 npc_brain）。
		_tick_npc_perception()''',
'''		_pw("NPC感知")
		# 感知 fear 事件源：英雄接近的边缘检测按世界 1Hz 拍走（逐件判定在 npc_brain）。
		if _sim != null:
			_sim.tick_npc_perception()''')

rep('''	_tick_member_ai(delta)
	_tick_npc_units(delta)
	_tick_monster_ai(delta)''',
'''	_tick_member_ai(delta)
	_tick_npc_visuals(delta)
	_tick_monster_ai(delta)''')

# ---------------- 5) 战斗开/关：告 sim ---
rep('''	_battle_active = true
	# 战斗停表（S3）：时钟状态归 sim，暂停翻牌进 sim；时钟服务自己订阅同一消息也照旧（兼容）。
	if _sim != null:
		_sim.set_battle_paused(true)
	_set_battle_mode(true)
	# 目睹开战（2026-11-14 定案）：开战位置（英雄格）在感知半径内的 NPC 记一次 attacked。
	_npc_witness_battle()''',
'''	_battle_active = true
	# 战斗停表（S3）：时钟状态归 sim，暂停翻牌进 sim；时钟服务自己订阅同一消息也照旧（兼容）。
	if _sim != null:
		_sim.set_battle_paused(true)
		_sim.set_ai_battle_active(true)
	_set_battle_mode(true)
	# 目睹开战（2026-11-14 定案）：开战位置（英雄格）在感知半径内的 NPC 记一次 attacked。
	if _sim != null:
		_sim.npc_witness_battle()''')

rep('''	_battle_active = false
	if _sim != null:
		_sim.set_battle_paused(false)
	_set_battle_mode(false)''',
'''	_battle_active = false
	if _sim != null:
		_sim.set_battle_paused(false)
		_sim.set_ai_battle_active(false)
	_set_battle_mode(false)''')

# ---------------- 6) _exit_tree：执行器清理改 sim ---
rep('''	# NPC 执行器随世界实例走：出图清引用（无节点句柄，仅防悬空；重进图由装配重建）。
	_npc_brain = null
	if _npc_speech != null:
		_npc_speech.clear()
		_npc_speech = null
	# 怪执行器先收：清掉迈到一半的脚，再断账本（账本没了下次同步就建不了新执行器）。
	for raw_id in _monster_brains.keys():
		var brain = _monster_brains[raw_id]
		if brain != null:
			brain.dispose()
	_monster_brains.clear()
	_monster_scheduler.clear()
	_monster_world = null''',
'''	# NPC 执行器随世界实例走（S5 归 sim：teardown 里收）；这里只清视觉侧。
	if _npc_speech != null:
		_npc_speech.clear()
		_npc_speech = null
	_monster_slides.clear()
	_monster_tokens.clear()''')

io.open(p, 'w', encoding='utf-8').write(s)
print('OK')
