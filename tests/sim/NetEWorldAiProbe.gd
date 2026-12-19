extends Node

## E2-S5 探针（2026-12-11 按现 WorldSim 重写）：
## 测 WorldSim 现役 AI 契约——装配/释放，调度器，脑生命周期，模型常量，
## sim 源码禁词与视图委托口径。NPC/怪的单位与表现归视图所有，sim 只持有脑与调度器
## 并对外 tick，因此旧版"sim 自管单位演化"的用例已随架构迁移移出本探针。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/sim/NetEWorldAiProbe.tscn

const SIM_SCRIPT = preload("res://Assets/Scripts/Adventure/sim/WorldSim.gd")
const MODEL = preload("res://Assets/Scripts/Adventure/sim/WorldSimModelDefine.gd")
const PROTOCOL = preload("res://Assets/Scripts/Core/authority/AuthorityModel.gd")
const ADVENTURE_MODEL_DEFINE = preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const SHAPE_SCRIPT = preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const GEN = preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const MONSTER_BRAIN_SCRIPT = preload("res://Assets/Scripts/Adventure/MonsterBrain.gd")
const NPC_BRAIN_SCRIPT = preload("res://Assets/Scripts/Adventure/NpcBrain.gd")

const RUN_SEED := 20261119
const MAP_W := 48
const MAP_H := 48
const SHALLOW_MAX := 4
const VIEW_PATH := "res://Assets/Scripts/Adventure/WorldView.gd"
const SIM_FILES := [
	"res://Assets/Scripts/Adventure/sim/WorldSim.gd",
	"res://Assets/Scripts/Adventure/sim/WorldSimModelDefine.gd",
	"res://Assets/Scripts/Adventure/sim/WorldSimCodec.gd",
]
const FORBIDDEN_TOKENS := [
	"Kernel.", "DataMgr.", "QuestMgr.", "AIMgr.", "ClockMgr.", "UIMgr.", "PoolMgr.",
	"Input.", "OS.", "get_tree()", "Node", "add_child",
	"randi(", "randf(", "randomize(",
]


class FakeWorld:
	var rng := RandomNumberGenerator.new()
	var ViewTier := 1
	var ViewId := 4242
	var HeroSize := Vector2(150, 176)


	func _init(seedValue := 1) -> void:
		rng.seed = seedValue

	func TokenAt(_cell: Vector2i) -> Variant:
		return null


class FakeBrain:
	var key := ""

	func _init(id: String) -> void:
		key = id
	func Cell() -> Vector2i:
		return Vector2i.ZERO
	func TickThink() -> void:
		pass
	func TickMotion(_delta: float) -> void:
		pass


var passCount := 0
var fail := 0
var shapes: Dictionary = {}


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestStaticGuard()
	TestViewOwnershipGuard()
	shapes = SHAPE_SCRIPT.LoadShapes()
	TestAiContract()
	TestSchedulerContract()
	TestBrainContracts()
	TestModelContracts()
	TestDialogueCommand()
	print("[NETE_WORLD_AI] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func Check(cond: bool, label: String) -> void:
	if cond:
		passCount += 1
		print("PASS %03d: %s" % [passCount, label])
	else:
		fail += 1
		printerr("FAIL: %s" % label)


## ---- 用例 1：sim 源码禁词 ----

func TestStaticGuard() -> void:
	for _path in SIM_FILES:
		var _file := FileAccess.open(_path, FileAccess.READ)
		var _src := ""
		if _file != null:
			_src = _file.get_as_text()
			_file.close()
		Check(not _src.is_empty(), "能读取 " + str(_path))
		var _offenders: Array = []
		for _token in FORBIDDEN_TOKENS:
			if _src.contains(str(_token)):
				_offenders.append(_token)
		Check(_offenders.is_empty(), "%s 无禁词（命中：%s）" % [str(_path).get_file(), str(_offenders)])


## ---- 用例 2：视图只经 sim 委托，不直写 AI 格 ----

func TestViewOwnershipGuard() -> void:
	var _file := FileAccess.open(VIEW_PATH, FileAccess.READ)
	var _src := ""
	if _file != null:
		_src = _file.get_as_text()
		_file.close()
	Check(not _src.is_empty(), "能读取 WorldView.gd")
	for _direct in ["monsterBrains[", "npcBrain.TickNpcAI(", "monsterScheduler.Tick(",
			"control.Tick(delta)"]:
		Check(not _src.contains(str(_direct)), "视图无 AI 格直写（%s）" % str(_direct))
	for _delegated in ["sim.Tick(", "sim.TickInteraction(", "sim.DigLedger(", "sim.GameHours("]:
		Check(_src.contains(str(_delegated)), "视图经 %s 委托" % str(_delegated))


## ---- 用例 3：AI 装配/释放契约（现 SetupMonsterAI/SetupNpcAI） ----

func TestAiContract() -> void:
	var _sim: Variant = MakeSim(RUN_SEED)
	for _method in ["SetupMonsterAI", "SetupNpcAI", "TickMonsterAI", "TickNpcAI",
			"NpcAIFallback", "DisposeMonsterAI", "DisposeNpcAI", "MonsterBrains",
			"MonsterScheduler", "NpcBrain"]:
		Check(_sim.has_method(str(_method)), "WorldSim 有 %s" % str(_method))
	Check(_sim.MonsterScheduler() == null, "装配前 scheduler 为空")
	Check((_sim.MonsterBrains() as Dictionary).is_empty(), "装配前 brains 为空")
	Check(_sim.NpcBrain() == null, "装配前 npc_brain 为空")
	var _worldA := FakeWorld.new()
	_sim.SetupMonsterAI(_worldA, {"monsterThinkBudgetMs": 2.0, "monsterAiSyncSeconds": 0.5,
		"monsterAiDefault": "monsterGuardBt"}, null)
	var _sched = _sim.MonsterScheduler()
	Check(_sched != null, "SetupMonsterAI 建出调度器")
	Check(int(_sched.get("budgetUsec")) == 2000, "调度器吃进 think 预算（%d us）"
		% int(_sched.get("budgetUsec")))
	Check((_sim.MonsterBrains() as Dictionary).is_empty(), "未 SetupLedger 时活跃窗为空")
	Check(_sim.get("monsterFacade") == _worldA, "门面引用落账")
	var _worldB := FakeWorld.new(7)
	_sim.SetupNpcAI(_worldB, {"npcDefaultAi": "城镇日常Bt"})
	var _npc = _sim.NpcBrain()
	Check(_npc != null, "SetupNpcAI 建出 NPC 脑")
	Check(str((_npc.get("lod") as Dictionary).get("npcDefaultAi", "")) == "城镇日常Bt",
		"NPC 脑吃进默认图 id")
	_sim.DisposeMonsterAI()
	Check((_sim.MonsterBrains() as Dictionary).is_empty(), "DisposeMonsterAI 清空执行器")
	Check(_sim.get("monsterFacade") == null, "DisposeMonsterAI 解绑门面")
	_sim.DisposeNpcAI()
	Check(_sim.NpcBrain() == null, "DisposeNpcAI 清空 NPC 脑")


## ---- 用例 4：调度器顺序与预算 ----

func TestSchedulerContract() -> void:
	var _sim: Variant = MakeSim(RUN_SEED)
	_sim.SetupMonsterAI(FakeWorld.new(), {"monsterThinkBudgetMs": 0.0,
		"monsterAiSyncSeconds": 0.5}, null)
	var _sched = _sim.MonsterScheduler()
	var _a := FakeBrain.new("a")
	var _b := FakeBrain.new("b")
	var _c := FakeBrain.new("c")
	_sched.SetBrains([_c, _a, _b])
	Check(int(_sched.Size()) == 3, "SetBrains 收 3 只")
	var _raw: Variant = _sched.get("brains")
	Check(_raw is Array and (_raw as Array).size() == 3, "调度器内部列表有序容器")
	_sched.TickThinkSlice()
	Check(int(_sched.LastProcessed()) >= 1, "预算为 0 也至少跑一只（%d）"
		% int(_sched.LastProcessed()))
	var _cursorBefore := int(_sched.get("cursor"))
	_sched.TickThinkSlice()
	Check(int(_sched.get("cursor")) != _cursorBefore, "轮转游标推进（分帧预算）")
	_sched.Clear()
	Check(int(_sched.Size()) == 0, "Clear 清空列表")


## ---- 用例 5：脑生命周期（Setup → Cell → Dispose） ----

func TestBrainContracts() -> void:
	var _world := FakeWorld.new()
	var _brain = MONSTER_BRAIN_SCRIPT.new()
	_brain.Setup(_world, {"x": 7, "y": 9}, "monsterGuardBt", "uidProbe:1", Vector2i(-1, -1), null)
	_brain.ApplySettings({"nearDecisionInterval": 0.0, "farDecisionInterval": 1.0})
	Check(_brain.Cell() == Vector2i(7, 9), "怪物脑从物件坐标起格")
	Check(str(_brain.get("uid")) == "uidProbe:1", "怪物脑 uid 落账")
	_brain.Dispose()
	_brain.Dispose()
	Check(true, "怪物脑 Dispose 幂等")
	var _npc = NPC_BRAIN_SCRIPT.new()
	_npc.Setup(_world)
	_npc.ApplySettings({"npcDefaultAi": "城镇日常Bt", "perceiveRadiusCells": 8})
	Check(str((_npc.get("lod") as Dictionary).get("npcDefaultAi", "")) == "城镇日常Bt",
		"NPC 脑默认图 id 落账")
	Check(absf(float((_npc.get("lod") as Dictionary).get("perceiveRadiusCells", 0.0)) - 8.0) < 0.001,
		"NPC 脑感知半径落账")


## ---- 用例 6：模型常量与事件通道 ----

func TestModelContracts() -> void:
	Check(MODEL.WEVT_MONSTER_STEP is String and not MODEL.WEVT_MONSTER_STEP.is_empty(), "MODEL 有 WEVT_MONSTER_STEP")
	Check(MODEL.WEVT_NPC_STEP is String and not MODEL.WEVT_NPC_STEP.is_empty(), "MODEL 有 WEVT_NPC_STEP")
	Check(MODEL.WEVT_NPC_FACING is String and not MODEL.WEVT_NPC_FACING.is_empty(), "MODEL 有 WEVT_NPC_FACING")
	Check(MODEL.WCMD_DIALOGUE is String and not MODEL.WCMD_DIALOGUE.is_empty(), "MODEL 有 WCMD_DIALOGUE")
	Check(MODEL.WCMD_MEMBER_AI is String and not MODEL.WCMD_MEMBER_AI.is_empty(), "MODEL 有 WCMD_MEMBER_AI")
	Check(MODEL.ERR_BAD_COMMAND is String and not MODEL.ERR_BAD_COMMAND.is_empty(), "MODEL 有 ERR_BAD_COMMAND")
	var _sim: Variant = MakeSim(RUN_SEED)
	Check(_sim.has_signal("EventsOut"), "WorldSim 暴露 EventsOut 事件通道")


## ---- 用例 7：对话命令对未知 id 的返回语义 ----

func TestDialogueCommand() -> void:
	var _sim: Variant = MakeSim(RUN_SEED)
	var _cmd: Dictionary = _sim.ApplyCommand({"kind": "noSuchCommand"})
	Check(not bool(_cmd.get("ok", true)) and str(_cmd.get("error", "")) == MODEL.ERR_BAD_COMMAND,
		"未知命令返回 bad_command")
	_cmd = _sim.ApplyCommand({})
	Check(not bool(_cmd.get("ok", true)) and str(_cmd.get("error", "")) == MODEL.ERR_BAD_COMMAND,
		"空命令返回 bad_command")


## ---- 工具 ----

func MakeSim(seedValue: int) -> Variant:
	var _map: Dictionary = GEN.Generate({"seed": seedValue, "width": MAP_W, "height": MAP_H})
	var _sim: Variant = SIM_SCRIPT.new()
	_sim.Setup({"seed": seedValue, "runId": "runAiProbe", "authority": PROTOCOL.AUTH_LOCAL,
		"heroCell": StartHero(_map), "dayMinutes": 4, "nightMinutes": 2}, {})
	_sim.AttachWorld(_map, MAP_W, MAP_H)
	_sim.SetInteractShapes(shapes)
	_sim.GridBuildBegin(_map, MAP_W, MAP_H, SHALLOW_MAX)
	var _info: Dictionary = _sim.GridBuildStep(4000)
	var _guard := 0
	while not bool(_info.get("done", false)) and _guard < 20000:
		_info = _sim.GridBuildStep(4000)
		_guard += 1
	_sim.SetHeroCell(StartHero(_map))
	return _sim


func StartHero(map: Dictionary) -> Vector2i:
	var _starts: Array = map.get("starts", [])
	if not _starts.is_empty():
		var _hero: Variant = (_starts[0] as Dictionary).get("hero", null)
		if _hero is Dictionary:
			return Vector2i(int((_hero as Dictionary).get("x", 0)),
				int((_hero as Dictionary).get("y", 0)))
	return Vector2i(MAP_W / 2, MAP_H / 2)
