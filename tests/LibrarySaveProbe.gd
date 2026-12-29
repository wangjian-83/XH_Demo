extends SceneTree

## 各库运行时数值的存读档（F/G 收尾）：
##   1) 关系：ExportState 只存值不存规则，ImportState 能原样灌回；
##   2) 知识：运行期不改，导出为空（读档只重新读规则表）；
##   3) AIService.ExportLibrariesState / ImportLibrariesState 统一出口，含情绪板；
##   4) 无存档（空字典）时导入 → 回到规则初始值，等于新开一局；
##   5) 门面拔掉时空实现也能安全导入导出（不炸）。
## 真实规则表（res://Assets/Config/data），假 assets 喂服务，不依赖 Kernel。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/LibrarySaveProbe.gd

const AISERVICE_SCRIPT := preload("res://Assets/Scripts/AI/AIService.gd")
const RELATION_SERVICE := preload("res://Assets/Scripts/AI/libraries/relation/RelationService.gd")
const RELATION_MGR := preload("res://Assets/Scripts/AI/libraries/relation/RelationMgr.gd")
const KNOWLEDGE_SERVICE := preload("res://Assets/Scripts/AI/libraries/knowledge/KnowledgeService.gd")
const KNOWLEDGE_MGR := preload("res://Assets/Scripts/AI/libraries/knowledge/KnowledgeMgr.gd")

var passCount := 0
var fail := 0
var firstFail := ""


class RealAssets extends RefCounted:
	func LoadJson(path: String, fallback: Variant = null) -> Variant:
		var _full := "res://Assets/Config/" + path
		if not FileAccess.file_exists(_full):
			return fallback
		var _raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(_full))
		return _raw if _raw != null else fallback


class FakeModule extends RefCounted:
	var assetsRef = null

	func Assets():
		return assetsRef


func _initialize() -> void:
	Run()


func Run() -> void:
	TestRelationRoundtrip()
	TestStaticLibraries()
	TestUnifiedState()
	Finish()


func TestRelationRoundtrip() -> void:
	var _svc = RELATION_SERVICE.new()
	_svc.Setup(RealAssets.new())
	_svc.ApplyEvent("npcA", "npcB", "gift")
	_svc.ApplyEvent("npcA", "npcC", "insult")
	var _before: float = _svc.Value("npcA", "npcB", "affection")
	var _state: Dictionary = _svc.ExportState()
	Check(_state.has("values"), "关系导出带 values 段")
	Check(not _state.has("rules") and not _state.has("axes"), "关系导出不含规则")
	# 新服务导入 → 值一致
	var _svc2 = RELATION_SERVICE.new()
	_svc2.Setup(RealAssets.new())
	_svc2.ImportState(_state)
	Check(is_equal_approx(_svc2.Value("npcA", "npcB", "affection"), _before),
		"关系导入后值一致（%s）" % str(_svc2.Value("npcA", "npcB", "affection")))
	Check(_svc2.Value("npcA", "npcC", "grudge") == 8.0, "关系导入后另一个目标也在")
	# 空存档导入 → 回初始值
	var _svc3 = RELATION_SERVICE.new()
	_svc3.Setup(RealAssets.new())
	_svc3.ImportState({})
	Check(_svc3.Value("npcA", "npcB", "affection") == 0.0, "空存档导入回到初始值 0")


func TestStaticLibraries() -> void:
	var _know = KNOWLEDGE_SERVICE.new()
	_know.Setup(RealAssets.new())
	Check((_know.ExportState() as Dictionary).is_empty(), "知识导出为空（运行期不改）")
	_know.ImportState({"x": 1})
	Check(_know.TextOfType(1, 1) != "", "知识导入不影响掌握表")


func TestUnifiedState() -> void:
	# 挂上关系库, 造点运行时数值
	var _rel = RELATION_SERVICE.new()
	_rel.Setup(RealAssets.new())
	RELATION_MGR.Bind(_rel)
	var _ai = AISERVICE_SCRIPT.new()
	var _mod := FakeModule.new()
	_mod.assetsRef = RealAssets.new()
	Check(_ai.Setup(_mod), "AIService.Setup 成功")
	# 造数值: 关系与情绪
	var _actor := {"uid": "probe:save:1", "name": "王二", "side": "neutral", "ai": "",
		"npcId": "6", "hp": 1.0, "maxHp": 1.0, "personality": "kind"}
	_ai.ApplyEmotionEvent(_actor, "gift", "probeRoleSave")
	var _state: Dictionary = _ai.ExportLibrariesState()
	Check(_state.has("emotion") and _state.has("relation") and _state.has("knowledge"),
		"统一导出含情绪/关系/知识（%s）" % str(_state.keys()))
	# 记下当前值
	var _happyBefore: float = float(_ai.EmotionValues(_actor).get("happy", 0.0))
	var _affectionBefore: float = _rel.Value("6", "probeRoleSave", "affection")
	Check(_happyBefore > 0.0 and is_equal_approx(_affectionBefore, 8.0),
		"导出前确有运行时数值（happy %s / affection %s）"
			% [str(_happyBefore), str(_affectionBefore)])
	# 清空后导入 → 值回来
	_ai.ImportLibrariesState({})
	Check(float(_ai.EmotionValues(_actor).get("happy", -1.0)) == 0.0, "空导入后情绪回 0")
	Check(is_equal_approx(_rel.Value("6", "probeRoleSave", "affection"), 0.0),
		"空导入后关系回初始值 0")
	_ai.ImportLibrariesState(_state)
	Check(is_equal_approx(float(_ai.EmotionValues(_actor).get("happy", 0.0)), _happyBefore),
		"导入存档后情绪恢复（%s）" % str(_ai.EmotionValues(_actor).get("happy")))
	Check(is_equal_approx(_rel.Value("6", "probeRoleSave", "affection"), _affectionBefore),
		"导入存档后关系恢复（%s）" % str(_rel.Value("6", "probeRoleSave", "affection")))
	# 拔库后导入导出不炸
	RELATION_MGR.Unbind(_rel)
	_ai.ImportLibrariesState(_state)
	var _emptyState: Dictionary = _ai.ExportLibrariesState()
	Check(_emptyState.get("relation", {}).is_empty() if _emptyState.get("relation", null) is Dictionary else false,
		"拔库后导出关系为空, 不炸")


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
