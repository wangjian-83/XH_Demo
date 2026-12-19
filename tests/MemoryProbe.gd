extends SceneTree

## 记忆空壳探针（2026-11-14 定案）：MemoryMgr 插座 + apply_emotion_event 情绪缝线。
## 空装（NullMemoryService）时 gift×3 → happy 精确 60（与缝线前逐位一致）；
## 绑上偏置 2.0 后 gift×3 → 20×2×3 = 120 封顶 100，remember 计数 3；
## unbind 拔掉后新 actor gift×3 → 回到 60（拔插往返；旧 actor 已封顶 100，用新 actor 从零验证）。
## 另测 MemoryService 空壳自身契约：setup 校验 / bias 恒 1.0 / remember 内存表 / snapshot。
## 用真实 emotions.json 与小翠Bt 图（res://Assets/Config），假 module/assets 喂 AIService。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/_memory_probe.gd

const AISERVICE_SCRIPT := preload("res://Assets/Scripts/AI/AIService.gd")
const MEMORY_MGR_SCRIPT := preload("res://Assets/Scripts/AI/MemoryMgr.gd")
const MEMORY_SERVICE_SCRIPT := preload("res://Assets/Scripts/AI/MemoryService.gd")
const NULL_MEMORY_SERVICE_SCRIPT := preload("res://Assets/Scripts/AI/NullMemoryService.gd")

var passCount := 0
var fail := 0
var firstFail := ""
var service = null
var module = null


class FakeAssets extends RefCounted:
	var trees: Dictionary = {}
	var data: Dictionary = {}

	func LoadJson(path: String, fallback: Variant = null) -> Variant:
		if path.get_file() == "emotions.json":
			return data.duplicate(true) if not data.is_empty() else fallback
		var _id := path.get_file().get_basename()
		if trees.has(_id):
			return (trees[_id] as Dictionary).duplicate(true)
		return fallback


class FakeModule extends RefCounted:
	var assetsRef = null

	func Assets():
		return assetsRef


## 测试用偏置实现：bias 恒 2.0（挂在 MemoryMgr 上验证缝线真实生效），remember 计数。
class BiasMemoryService extends RefCounted:
	var rememberCount := 0
	var lastSource := ""

	func Bias(_actorKey: String, source: String) -> float:
		lastSource = source
		return 2.0

	func Remember(_actorKey: String, _eventId: String, _source: String, _weight: float = 1.0) -> void:
		rememberCount += 1

	func Snapshot(_actorKey: String) -> Dictionary:
		return {}


func _initialize() -> void:
	Run()


func Run() -> void:
	service = AISERVICE_SCRIPT.new()
	var _assets := FakeAssets.new()
	_assets.data = LoadJson("res://Assets/Config/data/emotions.json")
	for _treeId in ["小翠Bt", "城镇日常Bt"]:
		var _definition = LoadJson("res://Assets/Config/ai/%s.json" % _treeId)
		if _definition is Dictionary:
			_assets.trees[_treeId] = _definition
	module = FakeModule.new()
	module.assetsRef = _assets
	Check(service.Setup(module), "service.setup 成功（情绪数据已载入）")
	TestSocketDefault()
	TestPlugRoundtrip()
	TestMemoryShell()
	Finish()


## 插座初始态：模块没装时 Instance 是空执行块，bias 恒 1.0，snapshot 空。
func TestSocketDefault() -> void:
	Check(not MEMORY_MGR_SCRIPT.IsLive(), "初始未装：is_live false")
	Check(MEMORY_MGR_SCRIPT.Instance.get_script() == NULL_MEMORY_SERVICE_SCRIPT,
		"初始未装：Instance = NullMemoryService")
	var _nullBias: float = MEMORY_MGR_SCRIPT.Instance.Bias("probe:memory:x", "player")
	Check(_nullBias == 1.0, "空执行块 bias 恒 1.0", str(_nullBias))
	Check((MEMORY_MGR_SCRIPT.Instance.Snapshot("probe:memory:x") as Dictionary).is_empty(),
		"空执行块 snapshot 空")


## 拔插往返（核心四查）：空装 60 → bind 偏置 100 → unbind 新 actor 回 60。
func TestPlugRoundtrip() -> void:
	# ① 空装：缝线乘的是空执行块的 1.0，gift×3 = 20×1.0×3 = 60（浮点精确值，用 == 锁逐位一致）。
	var _plain := Actor("plain")
	for _i in range(3):
		service.ApplyEmotionEvent(_plain, "gift")
	var _plainHappy: float = float(service.EmotionValues(_plain).get("happy", -1.0))
	Check(_plainHappy == 60.0, "① 空装 gift×3 → happy 精确 60（缝线前后逐位一致）", str(_plainHappy))
	Check((MEMORY_MGR_SCRIPT.Instance.Snapshot(str(_plain.get("uid", ""))) as Dictionary).is_empty(),
		"① 空执行块 remember 空转（不记任何东西）")
	# ② 绑上偏置 2.0：冲量真实放大，happy 120 封顶 100；remember 每次事件都计数。
	var _impl := BiasMemoryService.new()
	MEMORY_MGR_SCRIPT.Bind(_impl)
	Check(MEMORY_MGR_SCRIPT.IsLive(), "② bind 后 is_live true")
	var _biased := Actor("biased")
	for _i in range(3):
		service.ApplyEmotionEvent(_biased, "gift")
	var _biasedHappy: float = float(service.EmotionValues(_biased).get("happy", -1.0))
	Check(_biasedHappy == 100.0, "② 偏置 2.0 gift×3 → happy 100（20×2×3=120 封顶）", str(_biasedHappy))
	var _biasedMoved: float = float(service.EmotionValues(_biased).get("moved", -1.0))
	Check(_biasedMoved == 60.0, "② 偏置 2.0 gift×3 → moved 60（10×2×3）", str(_biasedMoved))
	Check(_impl.rememberCount == 3, "② remember 被缝线调用 3 次", str(_impl.rememberCount))
	Check(_impl.lastSource == "player", "② 缝线默认 source = player", _impl.lastSource)
	# ③ 拔掉：回空执行块；新 actor（从零起）gift×3 回到 60，事件也不再进记忆层。
	MEMORY_MGR_SCRIPT.Unbind(_impl)
	Check(not MEMORY_MGR_SCRIPT.IsLive(), "③ unbind 后 is_live false")
	Check(MEMORY_MGR_SCRIPT.Instance.get_script() == NULL_MEMORY_SERVICE_SCRIPT,
		"③ unbind 后 Instance 回 NullMemoryService")
	var _freed := Actor("freed")
	for _i in range(3):
		service.ApplyEmotionEvent(_freed, "gift")
	var _freedHappy: float = float(service.EmotionValues(_freed).get("happy", -1.0))
	Check(_freedHappy == 60.0, "③ 拔掉后 gift×3 → happy 精确 60（拔插往返）", str(_freedHappy))
	Check(_impl.rememberCount == 3, "③ 拔掉后事件不再进记忆层（计数仍 3）", str(_impl.rememberCount))


## MemoryService 空壳自身契约：setup 校验 module.assets，bias 恒 1.0，
## remember 只进内存表（权重累加 + 次数），snapshot 深拷贝，不写任何存档。
func TestMemoryShell() -> void:
	var _badNull = MEMORY_SERVICE_SCRIPT.new()
	Check(_badNull.Setup(null) == false, "空壳 setup(null) → false")
	var _badAssets = MEMORY_SERVICE_SCRIPT.new()
	Check(_badAssets.Setup(FakeModule.new()) == false, "空壳 setup（module 无 assets）→ false")
	var _shell = MEMORY_SERVICE_SCRIPT.new()
	Check(_shell.Setup(module), "空壳 setup 成功")
	var _shellBias: float = _shell.Bias("k", "player")
	Check(_shellBias == 1.0, "空壳 bias 恒 1.0", str(_shellBias))
	_shell.Remember("k", "gift", "player")
	_shell.Remember("k", "gift", "player", 0.5)
	var _snap: Dictionary = _shell.Snapshot("k")
	var _entry: Dictionary = (_snap.get("player", {}) as Dictionary).get("gift", {}) as Dictionary
	Check(int(_entry.get("count", 0)) == 2 and float(_entry.get("weight", 0.0)) == 1.5,
		"空壳 remember 累加权重与次数（weight 1.5 / count 2）", str(_snap))
	Check(_shell.Snapshot("nobody").is_empty(), "空壳 snapshot 无记录 → 空字典")
	_shell.Remember("", "gift", "player")
	Check(_shell.Snapshot("nobody").is_empty() and (_shell.Snapshot("") as Dictionary).is_empty(),
		"空 actor_key 的 remember 被忽略")
	var _shellBias2: float = _shell.Bias("k", "player")
	Check(_shellBias2 == 1.0, "记了事件 bias 仍 1.0（空壳不偏置）", str(_shellBias2))


func Actor(key: String) -> Dictionary:
	return {
		"uid": "probe:memory:%s" % key, "name": "npc", "side": "neutral", "ai": "",
		"hp": 1.0, "maxHp": 1.0, "personality": "default",
	}


func LoadJson(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return {}
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func Check(condition: bool, label: String, detail: String = "") -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = "%s: %s" % [label, detail]
		print("  FAIL  %s%s" % [label, "" if detail.is_empty() else "  [" + detail + "]"])


func Finish() -> void:
	print("")
	if not firstFail.is_empty():
		print("first_fail: " + firstFail)
	var _total := passCount + fail
	if fail == 0:
		print("RESULT: ALL PASS (%d/%d)" % [passCount, _total])
		quit(0)
	else:
		print("RESULT: FAIL (%d failed / %d checks)" % [fail, _total])
		quit(1)
