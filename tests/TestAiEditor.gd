extends SceneTree

## AI 行为图编辑器冒烟：
##   - 新建 BT：加节点，连线，校验，保存到临时目录，重新打开读回
##   - 新建 FSM：加状态与过渡，校验，保存，读回
##   - 现有 content/ai 四份图只读打开后校验通过
## 只在 user:// 临时目录写盘，不碰真实内容。
## 运行：godot --headless --path <项目> --script res://tests/TestAiEditor.gd

const PAGE_SCRIPT := preload("res://Addons/AiGraph/AiGraphPanel.gd")

const TEMP_DIR := "user://ai_editor_smoke"
const TEMP_BT := TEMP_DIR + "/smokeBt.json"
const REAL_DIR := "res://Assets/Config/ai"
const REAL_FILES := ["enemyMelee", "enemyRanged", "bossAggressive",
	"城镇日常Bt",
	"roleWarrior", "roleTank", "roleHealer",
	# 社交示例：泼皮的目标选择 / 贤妻两种情绪的子图
	"泼皮选目标Bt", "贤妻平静Bt", "贤妻生气Bt",
	# 运行时实际挂载的七张（2026-11-16 全量切 BT）+ 怪物共用战斗子树
	"monsterGuardBt", "monsterCombatBt", "birdFlightBt", "bossControlBt", "小翠Bt",
	"贤妻Bt", "泼皮Bt", "商贩Bt",
	# 大唐双龙传剧情树（寇仲夜行制住宋玉致）
	"寇仲Bt", "宋玉致Bt"]

var passCount := 0
var failCount := 0
var page: Control = null


func _initialize() -> void:
	print("=== AI 行为图编辑器 冒烟 ===")
	RemoveDir(TEMP_DIR)
	if DirAccess.make_dir_recursive_absolute(TEMP_DIR) != OK:
		Check(false, "创建临时目录")
		Finish()
		return
	page = PAGE_SCRIPT.new() as Control
	if page == null:
		Check(false, "页面脚本可实例化")
		Finish()
		return
	page.set("aiDir", TEMP_DIR)
	get_root().add_child(page)
	await process_frame

	TestNewBtDefault()
	TestBtRoundtrip()
	TestBtStructuredControls()
	TestFirstBatchLifestyle()
	TestSecondBatchConditions()
	TestFullVocabulary()
	TestReciteKnowledgeAction()
	TestScoreSelectorNode()
	TestPrioritySelector()
	TestRemovedFsmSurface()
	TestNodeNote()
	TestChineseFieldsAndPathEditor()
	TestVisualParamsAndBlackboard()
	TestDropdownOnlyEditing()
	TestFrameworkCapabilities()
	await TestBtLayout()
	TestCollapseAndSubtreeDrag()
	TestMinimapNodeBorder()
	TestRealContent()
	TestGraphPickerOpensOnSelect()
	await TestSplitLayout()

	Finish()


func TestNewBtDefault() -> void:
	print("-- 新建 BT 默认模型")
	var _state: Dictionary = page.DebugState()
	Check(str(_state.get("kind", "")) == "behaviorTree", "默认是行为树")
	Check(int(_state.get("nodes", 0)) == 1, "默认 1 个根节点")
	Check(page.DebugNodeIds().has("root"), "根节点 id = root")
	Check(page.DebugValidate().is_empty(), "默认模型校验通过")


func TestBtRoundtrip() -> void:
	print("-- BT 加节点 / 连线 / 保存 / 读回")
	page.call("OnNewBt")
	page.set("aiDir", TEMP_DIR)
	var _condId: String = str(page.DebugAddNode("condition"))
	Check(_condId == "condition1", "新条件节点 id = condition_1")
	var _actId: String = str(page.DebugAddNode("action"))
	Check(_actId == "action1", "新动作节点 id = action_1")
	Check(page.DebugConnect("root", _condId), "root -> condition 连线")
	Check(page.DebugConnect(_condId, _actId), "condition -> action 连线")
	Check(page.DebugEdges().size() == 2, "内存里 2 条连线")
	var _errors: Array = page.DebugValidate()
	Check(_errors.is_empty(), "校验通过（%s）" % " / ".join(_errors))
	var _data: Dictionary = page.DebugExport()
	Check(str(_data.get("type", "")) == "behaviorTree", "导出 type=behaviorTree")
	var _root: Dictionary = (_data.get("tree", {}) as Dictionary).get("root", {})
	Check(str(_root.get("type", "")) == "sequence", "导出根是 sequence")
	Check((_root.get("children", []) as Array).size() == 1, "导出根有 1 个子节点")
	page.call("WriteFile", TEMP_BT)
	Check(FileAccess.file_exists(TEMP_BT), "保存到临时目录")
	var _parser := JSON.new()
	var _parseOk := _parser.parse(FileAccess.get_file_as_string(TEMP_BT)) == OK
	Check(_parseOk, "保存的 JSON 可解析")
	var _text := FileAccess.get_file_as_string(TEMP_BT)
	Check(_text.begins_with("{\n"), "输出以 { 换行开始")
	Check(_text.contains("\n  \"version\": 1"), "输出是 2 空格缩进")
	var _saved: Dictionary = _parser.data if _parser.data is Dictionary else {}
	Check(str(_saved.get("id", "")) == "smokeBt", "保存 id 取文件名 smokeBt")
	page.call("OpenPath", TEMP_BT)
	var _state: Dictionary = page.DebugState()
	Check(int(_state.get("nodes", 0)) == 3, "读回 3 个节点")
	Check(int(_state.get("edges", 0)) == 2, "读回 2 条连线")
	Check(page.DebugValidate().is_empty(), "读回后校验通过")


## BT 结构化：条件节点「检查条件 + 数值」，动作节点「动作」下拉，存盘仍是英文值。
func TestBtStructuredControls() -> void:
	print("-- BT 条件 / 动作结构化下拉（参数表生成的控件）")
	page.call("OnNewBt")
	var _condId: String = str(page.DebugAddNode("condition"))
	page.set("selectedId", _condId)
	page.call("LoadNodeIntoSidebar", _condId)
	var _whenPicker := page.get("whenPicker") as OptionButton
	Check(_whenPicker != null and _whenPicker.visible, "选中 BT 条件节点显示「检查条件」下拉")
	# 业务条件「靠近家」现在是一个独立节点类型，不再是条件下拉里的一条。
	Check(page.DebugTypes("behaviorTree").has("homeNear"),
		"业务条件「靠近家」是独立节点类型")
	var _bizId: String = str(page.DebugAddNode("homeNear"))
	page.set("selectedId", _bizId)
	page.call("LoadNodeIntoSidebar", _bizId)
	var _nodes: Dictionary = page.get("nodes")
	var _bizProps: Dictionary = (_nodes[_bizId] as Dictionary).get("props", {})
	Check(str((_nodes[_bizId] as Dictionary).get("type", "")) == "homeNear",
		"业务条件节点存盘类型就是 homeNear")
	Check(int(_bizProps.get("value", -1)) == 1, "homeNear 预填默认数值 1")
	# 参数控件由业务节点自己的字段生成：带单位显示成「格」。
	var _condValue := page.DebugField("fieldValue") as SpinBox
	Check(_condValue != null, "业务条件参数用 SpinBox 呈现")
	Check(_condValue != null and _condValue.suffix == "格", "业务条件数值带单位「格」")
	page.set("selectedId", _condId)
	page.call("LoadNodeIntoSidebar", _condId)
	var _actId: String = str(page.DebugAddNode("action"))
	page.set("selectedId", _actId)
	page.call("LoadNodeIntoSidebar", _actId)
	var _btPicker := page.get("btActionPicker") as OptionButton
	Check(_btPicker != null and _btPicker.visible, "选中 BT 动作节点显示「动作」下拉")
	var _wanderIndex: int = page.DebugActions().find("wander")
	Check(_wanderIndex >= 0, "BT 动作白名单包含 wander")
	page.call("OnBtActionChanged", _wanderIndex)
	_nodes = page.get("nodes")
	var _actProps: Dictionary = (_nodes[_actId] as Dictionary).get("props", {})
	Check(str(_actProps.get("action", "")) == "wander", "BT 动作存盘仍是 wander")
	Check(_actProps.has("radius") and _actProps.has("pause"), "wander 预填默认参数")
	Check(page.DebugField("fieldRadius") is SpinBox
			and page.DebugField("fieldPauseMin") is SpinBox,
		"wander 的半径 / 停留区间用可视控件呈现")
	var _summary := str(page.call("NodeSummary", _actId, _nodes[_actId]))
	Check(_summary.contains("闲逛"), "BT 动作摘要显示「闲逛」")
	# 黑板动作：set 的变量名是黑板变量下拉，变量值按变量类型换控件。
	var _setIndex: int = page.DebugActions().find("set")
	page.call("OnBtActionChanged", _setIndex)
	Check(page.DebugField("fieldValue") == null,
		"没选黑板变量时不给自由输入（先去黑板登记/选择）")
	page.DebugBlackboardAdd({"key": "anger", "name": "怒气", "type": "number", "default": 0})
	page.call("LoadNodeIntoSidebar", _actId)
	var _bbKey := page.DebugField("fieldKey") as OptionButton
	Check(_bbKey != null and _bbKey.visible, "set 动作的变量名是下拉（不用手写键）")
	if _bbKey != null:
		var _keyIndex := -1
		for _i in range(_bbKey.item_count):
			if str(_bbKey.get_item_metadata(_i)) == "anger":
				_keyIndex = _i
				break
		Check(_keyIndex >= 0, "黑板变量下拉列出了刚登记的 anger")
		if _keyIndex >= 0:
			_bbKey.select(_keyIndex)
			_bbKey.item_selected.emit(_keyIndex)
	# 选中变量后按变量类型重建值控件：anger 是数值 → SpinBox。
	var _bbValue := page.DebugField("fieldValue") as SpinBox
	Check(_bbValue != null and _bbValue.visible, "set 动作的变量值是数值控件")
	if _bbValue != null:
		_bbValue.value = 7.0
	_nodes = page.get("nodes")
	_actProps = (_nodes[_actId] as Dictionary).get("props", {})
	Check(str(_actProps.get("key", "")) == "anger", "黑板变量名写进 props")
	Check(int(_actProps.get("value", 0)) == 7, "黑板变量值写进 props")
	# 子树节点：引用图下拉能列出当前目录的图，显示图里的中文名。
	var _subId: String = str(page.DebugAddNode("subtree"))
	page.set("selectedId", _subId)
	page.call("LoadNodeIntoSidebar", _subId)
	var _graphPicker := page.get("graphPicker") as OptionButton
	Check(_graphPicker != null and _graphPicker.visible, "子树节点显示「引用图」下拉")
	Check(_graphPicker != null and _graphPicker.item_count >= 2, "引用图下拉列出了现有图")
	if _graphPicker != null and _graphPicker.item_count >= 2:
		_graphPicker.select(1)
		_graphPicker.item_selected.emit(1)
		_nodes = page.get("nodes")
		var _pickedTree := str((_nodes[_subId] as Dictionary).get("props", {}).get("tree", ""))
		Check(not _pickedTree.is_empty(), "选中引用图后存进子树节点（%s）" % _pickedTree)


## 第一批生活动作/条件（AI节点总表 §二）：
##   - goto/follow 进 BT 动作白名单与 FSM 状态动作下拉，中文标签 + 规范参数写进 props；
##   - pointNear/isDay/isNight/hour_gt/hour_lt 进条件词表，中文标签 + 默认数值口径；
##   - isDay/isNight 不带数值，条件数值框自动置灰。
func TestFirstBatchLifestyle() -> void:
	print("-- 第一批生活动作 / 条件")
	# BT 动作下拉：goto/follow 在白名单里，规范参数写入 props
	page.call("OnNewBt")
	var _actId: String = str(page.DebugAddNode("action"))
	page.set("selectedId", _actId)
	page.call("LoadNodeIntoSidebar", _actId)
	var _btPicker := page.get("btActionPicker") as OptionButton
	var _gotoIndex: int = page.DebugActions().find("goto")
	var _followIndex: int = page.DebugActions().find("follow")
	Check(_gotoIndex >= 0 and _followIndex >= 0, "BT 动作白名单包含 goto/follow")
	if _gotoIndex >= 0 and _btPicker != null:
		Check(_btPicker.get_item_text(_gotoIndex) == "走到指定点", "BT 动作 goto 显示「走到指定点」")
	page.call("OnBtActionChanged", _gotoIndex)
	var _nodes: Dictionary = page.get("nodes")
	var _actProps: Dictionary = (_nodes[_actId] as Dictionary).get("props", {})
	Check(str(_actProps.get("action", "")) == "goto", "BT 动作存盘 goto")
	Check(int(_actProps.get("x", -1)) == 0 and int(_actProps.get("y", -1)) == 0
			and int(_actProps.get("arrive", -1)) == 1 and int(_actProps.get("speed", -1)) == 110,
			"goto 规范参数写入 props（x/y=0 arrive=1 speed=110）")
	page.call("OnBtActionChanged", _followIndex)
	_nodes = page.get("nodes")
	_actProps = (_nodes[_actId] as Dictionary).get("props", {})
	Check(str(_actProps.get("action", "")) == "follow", "BT 动作存盘 follow")
	Check(float(_actProps.get("stop", 0.0)) == 2.0
			and float(_actProps.get("repath", 0.0)) == 0.5
			and int(_actProps.get("speed", -1)) == 130,
			"follow 规范参数写入 props（stop=2.0 repath=0.5 speed=130）")
	var _followSummary := str(page.call("NodeSummary", _actId, _nodes[_actId]))
	Check(_followSummary.contains("跟随"), "follow 摘要显示「跟随」")
	# 条件下拉：pointNear/isDay 等在词表里，中文标签 + 默认数值口径
	var _whenPicker := page.get("whenPicker") as OptionButton
	var _gtIndex: int = page.DebugChecks().find("gt")
	var _ltIndex: int = page.DebugChecks().find("lt")
	var _typesVocab: Array = page.DebugTypes("behaviorTree")
	Check(_typesVocab.has("pointNear") and _typesVocab.has("isDay") and _typesVocab.has("isNight"),
			"业务条件「靠近点位/白天/夜晚」是独立节点类型")
	Check(_gtIndex >= 0 and _ltIndex >= 0, "条件词表包含算子 大于/小于")
	var _pointId: String = str(page.DebugAddNode("pointNear"))
	page.set("selectedId", _pointId)
	page.call("LoadNodeIntoSidebar", _pointId)
	_nodes = page.get("nodes")
	var _pointProps: Dictionary = (_nodes[_pointId] as Dictionary).get("props", {})
	Check(int(_pointProps.get("value", -1)) == 1, "pointNear 预填默认数值 1")
	var _condId: String = str(page.DebugAddNode("condition"))
	var _condProps: Dictionary = {}
	page.set("selectedId", _condId)
	page.call("LoadNodeIntoSidebar", _condId)
	page.call("OnWhenChanged", _gtIndex)
	_nodes = page.get("nodes")
	_condProps = (_nodes[_condId] as Dictionary).get("props", {})
	Check(str(_condProps.get("check", "")) == "gt", "BT 条件存盘是算子 gt（不是 hour_gt）")
	page.call("OnLeftValueChanged", _condId, "condition", "hour")
	_nodes = page.get("nodes")
	_condProps = (_nodes[_condId] as Dictionary).get("props", {})
	Check(str(_condProps.get("left", "")) == "hour", "左值可切到「当前小时」")
	Check(page.DebugField("fieldValue") != null, "gt + 小时 有比较值控件")
	var _dayId: String = str(page.DebugAddNode("isDay"))
	page.set("selectedId", _dayId)
	page.call("LoadNodeIntoSidebar", _dayId)
	Check(page.DebugField("fieldValue") == null, "isDay 没有参数，不生成数值控件")

## 第二批条件（AI节点总表 §二对话 + §三战斗条件，面板先行）：
##   - dialogueActive/mp_below/status_count_gt/enemyTypeBoss 进条件词表，中文标签；
##   - mp_below 预填 30，status_count_gt 预填 0；
##   - dialogueActive/enemyTypeBoss 不带数值，条件数值框自动置灰。
func TestSecondBatchConditions() -> void:
	print("-- 第二批条件")
	# 棋战条件在 battle 图里测；NPC 对话条件单独切回 npc 测。
	page.DebugSetUnit("battle")
	page.call("OnNewBt")
	Check(str(page.call("TypeLabel", "dialogueActive")) == "对话中", "dialogueActive 标签「对话中」")
	Check(page.DebugCheckLabel("lt") == "小于", "算子 lt 标签「小于」")
	Check(page.DebugCheckLabel("gt") == "大于", "算子 gt 标签「大于」")
	Check(str(page.call("TypeLabel", "enemyTypeBoss")) == "敌方有首领", "enemyTypeBoss 标签「敌方有首领」")
	var _condId: String = str(page.DebugAddNode("condition"))
	page.set("selectedId", _condId)
	page.call("LoadNodeIntoSidebar", _condId)
	var _whenPicker := page.get("whenPicker") as OptionButton
	var _mpIndex: int = page.DebugChecks().find("lt")
	var _statusIndex: int = page.DebugChecks().find("gt")
	Check(_mpIndex >= 0 and _statusIndex >= 0,
		"棋战条件词表包含算子 小于/大于")
	Check(page.DebugTypes("behaviorTree").has("enemyTypeBoss"),
		"敌方有首领是独立节点类型")
	if _whenPicker != null:
		Check(_whenPicker.get_item_text(_mpIndex) == "小于", "算子 lt 显示「小于」")
		Check(_whenPicker.get_item_text(_statusIndex) == "大于", "算子 gt 显示「大于」")
	page.call("OnWhenChanged", _mpIndex)
	var _nodes: Dictionary = page.get("nodes")
	var _condProps: Dictionary = (_nodes[_condId] as Dictionary).get("props", {})
	Check(str(_condProps.get("check", "")) == "lt", "BT 条件存盘是算子 lt")
	page.call("OnLeftValueChanged", _condId, "condition", "mpRatio")
	_nodes = page.get("nodes")
	_condProps = (_nodes[_condId] as Dictionary).get("props", {})
	Check(str(_condProps.get("left", "")) == "mpRatio", "左值可切到「自己法力比例」")
	var _mpValue := page.DebugField("fieldValue") as SpinBox
	Check(_mpValue != null and _mpValue.editable, "算子比较值框可编辑")
	page.call("OnWhenChanged", _statusIndex)
	page.call("OnLeftValueChanged", _condId, "condition", "statusCount")
	_nodes = page.get("nodes")
	_condProps = (_nodes[_condId] as Dictionary).get("props", {})
	Check(str(_condProps.get("check", "")) == "gt" and str(_condProps.get("left", "")) == "statusCount",
		"BT 条件存盘是 大于 + 自己状态条数")
	var _bossId: String = str(page.DebugAddNode("enemyTypeBoss"))
	page.set("selectedId", _bossId)
	page.call("LoadNodeIntoSidebar", _bossId)
	_nodes = page.get("nodes")
	Check(str((_nodes[_bossId] as Dictionary).get("type", "")) == "enemyTypeBoss",
		"敌方有首领存盘为独立节点类型")
	Check(page.DebugField("fieldValue") == null, "enemyTypeBoss 没有参数，不生成数值控件")
	# NPC 对话条件
	page.DebugSetUnit("daily")
	var _dialogueId: String = str(page.DebugAddNode("dialogueActive"))
	page.set("selectedId", _dialogueId)
	page.call("LoadNodeIntoSidebar", _dialogueId)
	_nodes = page.get("nodes")
	Check(str((_nodes[_dialogueId] as Dictionary).get("type", "")) == "dialogueActive",
		"对话中存盘为独立节点类型")
	Check(page.DebugField("fieldValue") == null, "dialogueActive 没有参数，不生成数值控件")


func TestFullVocabulary() -> void:
	print("-- 全量词表 / 结构节点")
	var _allActions: Array = page.DebugAllActions()
	for _kind in ["patrolRoute", "guardPoint", "face", "sit", "sleep", "work", "eat",
			"useObject", "talk", "defend", "retreat", "useItem",
			"provoke", "soothe", "perform", "vandalize", "hide"]:
		Check(_allActions.has(_kind), "动作词表包含 " + _kind)
	Check(page.DebugKindLabel("patrolRoute") == "多点巡逻",
		"patrolRoute 标签「多点巡逻」")
	Check(page.DebugKindLabel("provoke") == "挑衅", "provoke 标签「挑衅」")
	Check(page.DebugKindLabel("perform") == "表演", "perform 标签「表演」")
	Check(page.DebugKindLabel("hide") == "躲藏", "hide 标签「躲藏」")
	# 表演动作：type 枚举 + 按类型显隐字段（targetFilter 只在安抚时出现）。
	page.DebugSetUnit("daily")
	page.call("OnNewBt")
	var _performId: String = str(page.DebugAddNode("action"))
	page.set("selectedId", _performId)
	page.call("LoadNodeIntoSidebar", _performId)
	page.call("OnBtActionChanged", page.DebugActions().find("perform"))
	Check(page.DebugField("fieldType") is OptionButton, "perform 有类型枚举下拉")
	Check(page.DebugField("fieldTargetFilter") == null,
		"type=provoke 时不显示 targetFilter")
	var _typePicker := page.DebugField("fieldType") as OptionButton
	if _typePicker != null:
		for _i in range(_typePicker.item_count):
			if str(_typePicker.get_item_metadata(_i)) == "soothe":
				_typePicker.select(_i)
				_typePicker.item_selected.emit(_i)
				break
	Check(page.DebugField("fieldTargetFilter") is OptionButton,
		"type=soothe 时显示 targetFilter")
	Check(page.DebugField("fieldSelfEvent") == null,
		"type=soothe 时不显示 selfEvent")
	var _allChecks: Array = page.DebugAllChecks()
	# 2026-11-17 定案：比较类条件收成算子（大于/小于/等于/存在），不再有 bb_gt，has_status 这类名字。
	for _check in ["gt", "lt", "eq", "exists", "always"]:
		Check(_allChecks.has(_check), "框架条件词表包含 " + _check)
	var _allTypes: Array = page.DebugTypes("behaviorTree")
	for _biz in ["randomChance", "enemyTypeRanged", "enemyTypeHealer",
			"npcNear", "npcAngryNear", "propNear"]:
		Check(_allTypes.has(_biz), "业务条件节点包含 " + _biz)
	Check(not _allChecks.has("hasStatus") and not _allChecks.has("bbGt"),
		"旧的条件名（has_status/bb_gt）已从词表移除")
	Check(str(page.call("TypeLabel", "npcAngryNear")) == "附近有发怒的 NPC",
		"npcAngryNear 标签「附近有发怒的 NPC」")
	var _btTypeVocab: Array = page.DebugTypes("behaviorTree")
	for _nodeType in ["sequence", "selector", "prioritySelector", "scoreSelector", "parallel", "randomSelector",
			"cooldown", "forceSuccess", "forceFail"]:
		Check(_btTypeVocab.has(_nodeType), "结构类型包含 " + _nodeType)
	# NPC 图：randomChance / has_item 是人物可用条件，标签走真实下拉。
	page.DebugSetUnit("daily")
	page.call("OnNewBt")
	var _condId: String = str(page.DebugAddNode("condition"))
	page.set("selectedId", _condId)
	page.call("LoadNodeIntoSidebar", _condId)
	var _whenPicker := page.get("whenPicker") as OptionButton
	Check(page.DebugTypes("behaviorTree").has("randomChance"),
		"随机概率是独立节点类型")
	var _randomId: String = str(page.DebugAddNode("randomChance"))
	page.set("selectedId", _randomId)
	page.call("LoadNodeIntoSidebar", _randomId)
	Check(str((page.get("nodes")[_randomId] as Dictionary).get("type", "")) == "randomChance",
		"随机概率存盘为独立节点类型")
	page.set("selectedId", _condId)
	page.call("LoadNodeIntoSidebar", _condId)
	# 物品数量：算子「大于」+ 左值「物品数量」→ 出现道具下拉
	page.call("OnWhenChanged", page.DebugChecks().find("gt"))
	page.call("OnLeftValueChanged", _condId, "condition", "item")
	var _leftItemPicker := page.DebugField("fieldKey") as OptionButton
	Check(_leftItemPicker != null and _leftItemPicker.visible, "左值=物品数量 时出现道具下拉")
	# 棋战图：自身有状态 → 算子「存在」+ 左值「自身有状态」
	page.DebugSetUnit("battle")
	page.call("LoadNodeIntoSidebar", _condId)
	page.call("OnWhenChanged", page.DebugChecks().find("exists"))
	page.call("OnLeftValueChanged", _condId, "condition", "status")
	var _statusPicker := page.DebugField("fieldKey") as OptionButton
	Check(_statusPicker != null and _statusPicker.visible, "左值=自身有状态 时出现状态下拉（中文名）")
	if _statusPicker != null:
		var _poisonIndex := -1
		for _i in range(_statusPicker.item_count):
			if str(_statusPicker.get_item_metadata(_i)) == "中毒":
				_poisonIndex = _i
				break
		Check(_poisonIndex >= 0, "状态下拉列出「中毒」")
		if _poisonIndex >= 0:
			Check(_statusPicker.get_item_text(_poisonIndex) == "中毒", "状态下拉显示中文名「中毒」")
			_statusPicker.select(_poisonIndex)
			_statusPicker.item_selected.emit(_poisonIndex)
	var _nodes: Dictionary = page.get("nodes")
	var _condProps: Dictionary = (_nodes[_condId] as Dictionary).get("props", {})
	Check(str(_condProps.get("key", "")) == "中毒", "左值=自身有状态 时状态名写进 key")
	var _actionId: String = str(page.DebugAddNode("action"))
	page.set("selectedId", _actionId)
	page.call("LoadNodeIntoSidebar", _actionId)
	page.call("OnBtActionChanged", page.DebugActions().find("useItem"))
	_nodes = page.get("nodes")
	var _actionProps: Dictionary = (_nodes[_actionId] as Dictionary).get("props", {})
	Check(str(_actionProps.get("action", "")) == "useItem", "动作下拉可选 useItem")
	var _itemPicker := page.DebugField("fieldItem") as OptionButton
	Check(_itemPicker != null and _itemPicker.visible, "useItem 显示道具下拉（中文名）")
	if _itemPicker != null:
		var _potionIndex := -1
		for _i in range(_itemPicker.item_count):
			if str(_itemPicker.get_item_metadata(_i)) == "85":
				_potionIndex = _i
				break
		Check(_potionIndex >= 0, "道具下拉列出「小血瓶」（85）")
		if _potionIndex >= 0:
			Check(_itemPicker.get_item_text(_potionIndex) == "小血瓶", "道具下拉显示中文名「小血瓶」")
			_itemPicker.select(_potionIndex)
			_itemPicker.item_selected.emit(_potionIndex)
	_nodes = page.get("nodes")
	_actionProps = (_nodes[_actionId] as Dictionary).get("props", {})
	Check(str(_actionProps.get("item", "")) == "85", "useItem 的 ID 写进 item")
	for _nodeType in ["sequence", "selector", "prioritySelector", "scoreSelector", "parallel", "randomSelector",
			"cooldown", "forceSuccess", "forceFail"]:
		var _newId: String = str(page.DebugAddNode(_nodeType))
		Check(not _newId.is_empty(), "可添加结构节点 " + _nodeType)
		if _nodeType == "cooldown":
			_nodes = page.get("nodes")
			var _cdProps: Dictionary = (_nodes[_newId] as Dictionary).get("props", {})
			Check(_cdProps.has("key") and _cdProps.has("seconds"),
				"cooldown 默认带 key/seconds")


## 优先级选择：抽象逻辑节点 + 子节点优先级字段 + 导出保留优先级。
func TestReciteKnowledgeAction() -> void:
	print("-- 念知识动作（3.2）")
	page.DebugSetUnit("daily")
	page.call("OnNewBt")
	Check(page.DebugActions().has("recite"), "动作下拉词表包含 recite")
	var _actionId: String = str(page.DebugAddNode("action"))
	page.set("selectedId", _actionId)
	page.call("LoadNodeIntoSidebar", _actionId)
	page.call("OnBtActionChanged", page.DebugActions().find("recite"))
	var _nodes: Dictionary = page.get("nodes")
	var _props: Dictionary = (_nodes[_actionId] as Dictionary).get("props", {})
	Check(str(_props.get("action", "")) == "recite", "动作下拉可选 recite")
	var _cat := page.DebugField("fieldCategory") as OptionButton
	Check(_cat != null and _cat.visible, "recite 有知识类型下拉")
	if _cat != null:
		var _kt: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://Assets/Config/data/knowledge.json"))
		var _ktCount := (_kt.get("types", []) as Array).size() if _kt is Dictionary else 0
		Check(_cat.item_count == _ktCount + 1, "知识类型下拉来自 knowledge.json types（%d 项）" % _cat.item_count)
		var _hit := -1
		for _i in range(_cat.item_count):
			if int(_cat.get_item_metadata(_i)) == 1 and str(_cat.get_item_text(_i)) == "本地传闻":
				_hit = _i
				break
		Check(_hit >= 0, "下拉含类别 1「本地传闻」且值为 int id")
		if _hit >= 0:
			_cat.select(_hit)
			_cat.item_selected.emit(_hit)
			_nodes = page.get("nodes")
			_props = (_nodes[_actionId] as Dictionary).get("props", {})
			Check(int(_props.get("category", 0)) == 1, "知识类型写回 int 类别 id（%s）" % str(_props.get("category", null)))
	Check(page.DebugField("fieldTarget") is OptionButton, "recite 有目标下拉")
	Check(page.DebugField("fieldHold") is SpinBox, "recite 有念完停留数值框")


func TestScoreSelectorNode() -> void:
	print("-- 按分选择节点与权重（3.3）")
	page.DebugSetUnit("daily")
	page.call("OnNewBt")
	Check(page.DebugTypes("behaviorTree").has("scoreSelector"), "结构节点词表包含 scoreSelector")
	var _scoreId: String = str(page.DebugAddNode("scoreSelector"))
	Check(not _scoreId.is_empty(), "可添加按分选择节点")
	Check(page.DebugConnect("root", _scoreId), "root -> 按分选择")
	var _childId: String = str(page.DebugAddNode("action"))
	Check(page.DebugConnect(_scoreId, _childId), "按分选择 -> 候选分支")
	page.set("selectedId", _scoreId)
	page.call("LoadNodeIntoSidebar", _scoreId)
	var _modePicker := page.DebugField("fieldMode") as OptionButton
	Check(_modePicker != null, "按分选择有选择方式下拉")
	if _modePicker != null:
		Check(_modePicker.item_count == 2, "选择方式有 取分最高 / 按分加权随机 两项")
		for _i in range(_modePicker.item_count):
			if str(_modePicker.get_item_metadata(_i)) == "weighted":
				_modePicker.select(_i)
				_modePicker.item_selected.emit(_i)
				break
		var _nodesW: Dictionary = page.get("nodes")
		var _propsW: Dictionary = (_nodesW[_scoreId] as Dictionary).get("props", {})
		Check(str(_propsW.get("mode", "")) == "weighted", "选择方式写回节点（weighted）")
	# 子节点获得基础分与权重字段；权重行来自性格库 + 情绪表
	page.set("selectedId", _childId)
	page.call("LoadNodeIntoSidebar", _childId)
	Check(page.DebugField("fieldBaseScore") is SpinBox, "按分选择的子节点有基础分数值框")
	var _pSpin := page.DebugField("fieldScoreWeights_personality_1") as SpinBox
	var _eSpin := page.DebugField("fieldScoreWeights_emotion_angry") as SpinBox
	Check(_pSpin != null and _eSpin != null, "权重行含性格维度（personality.1）与情绪（emotion.angry）")
	if _pSpin != null:
		_pSpin.value = 0.5
		_pSpin.value_changed.emit(0.5)
		_page_wait()
		var _nodes2: Dictionary = page.get("nodes")
		var _props2: Dictionary = (_nodes2[_childId] as Dictionary).get("props", {})
		var _weights: Dictionary = _props2.get("scoreWeights", {})
		Check(is_equal_approx(float(_weights.get("personality.1", 0.0)), 0.5),
			"权重写回 personality.1=0.5（%s）" % str(_weights))
	# 系统键下拉含性格分键
	var _sysKeys: Array = page.call("SystemKeyOptions")
	var _hasP1 := false
	var _refHasP1 := false
	for _opt in _sysKeys:
		if _opt is Dictionary and str((_opt as Dictionary).get("value", "")) == "personality.1":
			_hasP1 = true
			Check(str((_opt as Dictionary).get("label", "")).contains("文雅"), "系统键 personality.1 显示性格名")
	for _opt in page.call("ScoreRefOptions"):
		if _opt is Dictionary and str((_opt as Dictionary).get("value", "")) == "personality.1":
			_refHasP1 = true
	Check(_hasP1, "SystemKeyOptions 含 personality.1")
	Check(_refHasP1, "ScoreRefOptions 含 personality.1")


func _page_wait() -> void:
	# 测试内写回不需要异步等待，保留占位函数避免控件刷新时序依赖
	pass


func TestPrioritySelector() -> void:
	print("-- 优先级选择（Priority Selector）")
	page.call("OnNewBt")
	Check(page.DebugTypes("behaviorTree").has("prioritySelector"),
		"结构类型包含 prioritySelector")
	Check(str(page.call("TypeLabel", "prioritySelector")) == "优先级选择",
		"prioritySelector 显示「优先级选择」")
	var _addPicker := page.get("addTypePicker") as OptionButton
	var _hasBaseGroup := false
	var _hasPrioItem := false
	var _baseIndex := -1
	var _decoratorIndex := -1
	for _i in range(_addPicker.item_count):
		if _addPicker.get_item_text(_i) == "── 基础逻辑 ──" and _addPicker.is_item_disabled(_i):
			_hasBaseGroup = true
			_baseIndex = _i
		if _addPicker.get_item_text(_i) == "── 装饰器 ──" and _addPicker.is_item_disabled(_i):
			_decoratorIndex = _i
		if str(_addPicker.get_item_metadata(_i)) == "prioritySelector":
			_hasPrioItem = true
	Check(_hasBaseGroup, "添加节点下拉有「基础逻辑」分组")
	Check(_decoratorIndex > _baseIndex and _baseIndex >= 0,
		"分组顺序：基础逻辑在装饰器前")
	Check(_hasPrioItem, "添加节点下拉有「优先级选择」")
	var _prioId: String = str(page.DebugAddNode("prioritySelector"))
	Check(not _prioId.is_empty(), "可添加优先级选择节点")
	Check(page.DebugConnect("root", _prioId), "root -> 优先级选择")
	var _lowId: String = str(page.DebugAddNode("action"))
	var _highId: String = str(page.DebugAddNode("action"))
	Check(page.DebugConnect(_prioId, _lowId), "优先级选择 -> 低优先级动作")
	Check(page.DebugConnect(_prioId, _highId), "优先级选择 -> 高优先级动作")
	# 优先级选择自己不是它的子节点，不应该出现优先级字段。
	page.set("selectedId", _prioId)
	page.call("LoadNodeIntoSidebar", _prioId)
	Check(page.DebugField("fieldPriority") == null, "优先级选择节点自身没有优先级字段")
	page.set("selectedId", _lowId)
	page.call("LoadNodeIntoSidebar", _lowId)
	var _lowSpin := page.DebugField("fieldPriority") as SpinBox
	Check(_lowSpin != null, "优先级选择的子节点出现「优先级」数字")
	if _lowSpin != null:
		_lowSpin.value = 3
		_lowSpin.value_changed.emit(3)
	page.set("selectedId", _highId)
	page.call("LoadNodeIntoSidebar", _highId)
	var _highSpin := page.DebugField("fieldPriority") as SpinBox
	Check(_highSpin != null, "第二个子节点也有「优先级」数字")
	if _highSpin != null:
		_highSpin.value = 9
		_highSpin.value_changed.emit(9)
	var _nodes: Dictionary = page.get("nodes")
	var _lowProps: Dictionary = (_nodes[_lowId] as Dictionary).get("props", {})
	var _highProps: Dictionary = (_nodes[_highId] as Dictionary).get("props", {})
	Check(int(_lowProps.get("priority", -1)) == 3, "低优先级写回节点")
	Check(int(_highProps.get("priority", -1)) == 9, "高优先级写回节点")
	var _data: Dictionary = page.DebugExport()
	var _tree := _data.get("tree", {}) as Dictionary
	var _root := _tree.get("root", {}) as Dictionary
	var _rootChildren := _root.get("children", []) as Array
	Check(_rootChildren.size() == 1
			and str((_rootChildren[0] as Dictionary).get("type", "")) == "prioritySelector",
		"导出根下是优先级选择")
	if _rootChildren.size() == 1:
		var _exportedPrio := _rootChildren[0] as Dictionary
		var _exportedChildren := _exportedPrio.get("children", []) as Array
		Check(_exportedChildren.size() == 2, "导出优先级选择有 2 个子节点")
		if _exportedChildren.size() == 2:
			var _exportedHigh := _exportedChildren[1] as Dictionary
			Check(int((_exportedHigh.get("props", {}) as Dictionary).get("priority", -1)) == 9,
				"导出保留子节点优先级 9")


func TestRemovedFsmSurface() -> void:
	print("-- 状态机已整套移除（2026-11-17 定案：运行时与编辑器都只做行为树）")
	page.set("aiDir", REAL_DIR)
	Check(not page.has_method("onNewFsm"), "不再有「新建状态机」入口")
	Check(not page.has_method("onToggleMode"), "不再有「切换为状态机」入口")
	# 节点类型下拉没有状态/过渡
	var _types: Array = page.DebugTypes("behaviorTree")
	Check(not _types.has("state") and not _types.has("transition"), "节点类型不含状态/过渡")
	Check(_types.has("action") and _types.has("condition") and _types.has("subtree"),
		"节点类型仍含动作/条件/子树")


## 每个节点都能写「说明」：侧栏可编辑，画布卡片上直接显示。
func TestNodeNote() -> void:
	print("-- 节点说明（侧栏可改 + 画布显示）")
	page.set("aiDir", TEMP_DIR)
	page.call("OnNewBt")
	var _actId: String = str(page.DebugAddNode("action"))
	page.set("selectedId", _actId)
	page.call("LoadNodeIntoSidebar", _actId)
	# 新建节点自带一句自动说明（来自参数表）
	var _nodes: Dictionary = page.get("nodes")
	var _autoNote := str((_nodes[_actId] as Dictionary).get("props", {}).get("note", ""))
	Check(not _autoNote.is_empty(), "新节点自动带一句说明（%s）" % _autoNote.left(18))
	# 侧栏有可编辑的说明框
	var _noteEdit := page.find_child("fieldNote", true, false) as TextEdit
	Check(_noteEdit != null, "侧栏有「说明」多行输入框")
	if _noteEdit != null:
		_noteEdit.text = "我自己写的一句说明"
		page.call("SetNodeNote", _actId, "我自己写的一句说明")
	_nodes = page.get("nodes")
	Check(str((_nodes[_actId] as Dictionary).get("props", {}).get("note", "")) == "我自己写的一句说明",
		"说明写回节点属性")
	# 画布卡片上能看到这段说明
	var _shown := false
	var _graph := page.get("graph") as GraphEdit
	for _child in _graph.get_children():
		if _child is GraphNode and str(_child.get_meta("aiId", "")) == _actId:
			for _sub in (_child as GraphNode).get_children():
				if _sub is Label and str((_sub as Label).text).contains("我自己写的一句说明"):
					_shown = true
	Check(_shown, "画布卡片上显示节点说明")
	# 说明区自己的折叠三角：只收说明文字，不动节点 / 子节点
	var _actGraph := FindGraphNode(_actId)
	Check(_actGraph != null, "找到动作节点的 GraphNode")
	if _actGraph != null:
		var _noteToggle := _actGraph.find_child("noteToggle", true, false) as Button
		Check(_noteToggle != null, "说明区有折叠三角")
		if _noteToggle != null:
			_noteToggle.pressed.emit()
		_actGraph = FindGraphNode(_actId)
		var _noteVisible := false
		if _actGraph != null:
			for _sub in _actGraph.get_children():
				if _sub is Label and str((_sub as Label).text).contains("我自己写的一句说明"):
					_noteVisible = true
		Check(not _noteVisible, "点三角后说明文字隐藏")
		_nodes = page.get("nodes")
		Check(bool((_nodes[_actId] as Dictionary).get("noteFolded", false)), "说明折叠状态写进模型")
		var _exported: Dictionary = page.DebugExport()
		var _editorMeta: Dictionary = _exported.get("editor", {}) as Dictionary
		Check((_editorMeta.get("collapsedNotes", []) as Array).has(_actId),
			"说明折叠随 editor.collapsedNotes 保存")
		var _toggleAgain: Button = null
		if _actGraph != null:
			_toggleAgain = _actGraph.find_child("noteToggle", true, false) as Button
		if _toggleAgain != null:
			_toggleAgain.pressed.emit()
		_actGraph = FindGraphNode(_actId)
		var _noteBack := false
		if _actGraph != null:
			for _sub in _actGraph.get_children():
				if _sub is Label and str((_sub as Label).text).contains("我自己写的一句说明"):
					_noteBack = true
		Check(_noteBack, "再点一次说明恢复显示")
	# 清空说明 → 键被删掉，画布不再显示
	page.call("SetNodeNote", _actId, "")
	_nodes = page.get("nodes")
	Check(not (_nodes[_actId] as Dictionary).get("props", {}).has("note"), "清空说明后不残留空键")


## 中文化下拉 + 轨迹编辑面板（2026-11-16 起轨迹挂在行为树动作叶子上）：
##   - 下拉显示中文，存盘仍是英文值（运行时口径）；
##   - 图上摘要用中文；
##   - 动作选成「轨迹」后轨迹编辑窗口自动打开，选中切走自动收起，路线写回不丢。
func TestChineseFieldsAndPathEditor() -> void:
	print("-- 中文字段 / 轨迹编辑面板")
	page.set("aiDir", TEMP_DIR)
	page.DebugSetUnit("daily")
	page.call("OnNewBt")
	var _kinds: Array = page.DebugActions()
	var _checks: Array = page.DebugChecks()
	var _actId: String = str(page.DebugAddNode("action"))
	page.set("selectedId", _actId)
	page.call("LoadNodeIntoSidebar", _actId)
	var _picker := page.get("btActionPicker") as OptionButton
	Check(_picker != null and _picker.item_count == _kinds.size(), "动作下拉项数一致")
	var _landIndex: int = _kinds.find("land")
	var _pathIndex: int = _kinds.find("path")
	Check(_landIndex >= 0 and _picker != null and _picker.get_item_text(_landIndex) == "降落",
		"land 下拉显示「降落」")
	Check(_pathIndex >= 0, "动作词表含「轨迹」path")
	# 条件：换 enemyNear 后存盘仍是英文值并预填默认数值
	var _condId: String = str(page.DebugAddNode("condition"))
	page.set("selectedId", _condId)
	page.call("LoadNodeIntoSidebar", _condId)
	var _whenPicker := page.get("whenPicker") as OptionButton
	Check(_whenPicker != null and _whenPicker.item_count == _checks.size(), "条件下拉项数一致")
	# 「靠近敌人」是业务节点：直接加节点，参数由它自己的字段生成。
	var _nearId: String = str(page.DebugAddNode("enemyNear"))
	page.set("selectedId", _nearId)
	page.call("LoadNodeIntoSidebar", _nearId)
	var _nodes: Dictionary = page.get("nodes")
	var _nearProps: Dictionary = (_nodes[_nearId] as Dictionary).get("props", {})
	Check(str((_nodes[_nearId] as Dictionary).get("type", "")) == "enemyNear", "存盘类型是 enemyNear")
	Check(int(_nearProps.get("value", -1)) == 14, "enemyNear 预填默认数值 14")
	# 动作选「降落」→ 存盘 land；再选「轨迹」→ 轨迹编辑窗口自动打开
	page.set("selectedId", _actId)
	page.call("LoadNodeIntoSidebar", _actId)
	page.call("OnBtActionChanged", _landIndex)
	_nodes = page.get("nodes")
	Check(str((_nodes[_actId] as Dictionary).get("props", {}).get("action", "")) == "land",
		"选「降落」存盘仍是 land")
	page.call("OnBtActionChanged", _pathIndex)
	var _pathWindow := page.get("pathWindow") as Window
	Check(_pathWindow != null and _pathWindow.visible, "动作选成「轨迹」后轨迹编辑窗口自动打开")
	# 窗口写回一条路线 → 选中切走收起窗口 → 按钮重开，路线从节点属性读回
	var _route := {"anchor": "view", "smooth": 0.0, "points": [[0.0, 0.0], [3.0, 2.0]], "bends": [0.0]}
	page.call("OnPathPresetApplied", {
		"records": [{
			"name": "记录 1", "view": [1920.0, 1080.0], "zoom": 0.5, "margin": 2.0,
			"pick": "random", "routes": [_route],
		}],
		"active": 0,
	})
	_nodes = page.get("nodes")
	var _pathProps: Dictionary = (_nodes[_actId] as Dictionary).get("props", {})
	var _pathRoutes: Array = _pathProps.get("routes", [])
	Check(_pathRoutes.size() == 1, "窗口路线写回动作节点属性")
	Check(str(_pathProps.get("action", "")) == "path", "写回后动作仍是 path")
	page.set("selectedId", _condId)
	page.call("LoadNodeIntoSidebar", _condId)
	Check(_pathWindow != null and not _pathWindow.visible, "选中切走后轨迹编辑窗口自动收起")
	page.set("selectedId", _actId)
	page.call("LoadNodeIntoSidebar", _actId)
	page.call("OnOpenPathPreset")
	Check(_pathWindow != null and _pathWindow.visible, "侧栏按钮可重新打开轨迹编辑面板")
	var _windowRoutes: Array = _pathWindow.get("routes") if _pathWindow != null else []
	Check(_windowRoutes.size() == 1, "重开窗口读回已画路线（%d 条）" % _windowRoutes.size())


## 可视化改版验收：
##   · 图名 / AI 图 / 引用图 / NPC / 状态 / 道具全走中文显示，存盘仍是英文 id；
##   · 参数由参数表生成控件，面板上不再有「属性 JSON」输入框；
##   · 黑板页签：图中用到的键能列出来，能一键登记，变量表随图存盘读回。
func TestVisualParamsAndBlackboard() -> void:
	print("-- 可视化参数 / 中文显示 / 黑板页签")
	page.set("aiDir", REAL_DIR)
	page.call("RefreshTreePicker")
	# 2026-11-16 起实际挂载的是行为树版；图名称显示能力在它身上验收。
	page.call("OpenPath", REAL_DIR + "/贤妻Bt.json")
	# 2026-11-17：AI 图按 NPC 名命名（NPC 名 + _bt），显示名就是 NPC 名。
	Check(str(page.DebugState().get("displayName", "")) == "贤妻",
		"图名称按 JSON 的 name 显示中文")
	var _nameEdit := page.get("displayNameEdit") as LineEdit
	Check(_nameEdit != null and _nameEdit.text == "贤妻",
		"侧栏有「图名称（中文）」并可编辑")
	# 图上节点标题带中文名（行为树节点）。
	var _graph := page.get("graph") as GraphEdit
	var _rootTitle := ""
	for _child in _graph.get_children():
		if _child is GraphNode and str(_child.get_meta("aiId", "")) == "root":
			_rootTitle = (_child as GraphNode).title
	Check(_rootTitle.contains("选择") or _rootTitle.contains("顺序"), "画布节点标题带中文类型名（%s）" % _rootTitle)
	# 组合条件（all / any / not）：不拆成单一条件，原样保留。
	var _btNodes: Dictionary = page.get("nodes")
	var _comboCondId := ""
	for _nodeId in _btNodes.keys():
		if str((_btNodes[_nodeId] as Dictionary).get("type", "")) == "condition":
			_comboCondId = str(_nodeId)
			break
	if not _comboCondId.is_empty():
		var _condPropsRef: Dictionary = (_btNodes[_comboCondId] as Dictionary).get("props", {})
		var _backup := _condPropsRef.duplicate(true)
		(_btNodes[_comboCondId] as Dictionary)["props"] = {
			"all": [{"check": "isDay"}, {"check": "gt", "left": "bb", "key": "emotion.angry", "value": 10}],
		}
		page.set("selectedId", _comboCondId)
		page.call("LoadNodeIntoSidebar", _comboCondId)
		Check(page.get("whenPicker") == null, "组合条件不生成单一条件下拉（原样保留）")
		var _complexSummary := str(page.call("NodeSummary", _comboCondId, _btNodes[_comboCondId]))
		Check(_complexSummary.contains("组合条件"), "组合条件摘要显示中文说明（%s）" % _complexSummary)
		(_btNodes[_comboCondId] as Dictionary)["props"] = _backup
	# 社交图：npcNear 的「指定对象」用统一身份名（角色名 浣衣娘子·柳氏），下拉显示中文名+种类。
	page.call("OpenPath", REAL_DIR + "/泼皮选目标Bt.json")
	page.set("selectedId", "condWifeNear")
	page.call("LoadNodeIntoSidebar", "condWifeNear")
	var _npcPicker := page.DebugField("fieldKey") as OptionButton
	Check(_npcPicker != null and _npcPicker.visible, "npcNear 的「指定 NPC」是下拉")
	var _pickedNpcText := ""
	if _npcPicker != null:
		for _i in range(_npcPicker.item_count):
			if str(_npcPicker.get_item_metadata(_i)) == "5":
				_pickedNpcText = _npcPicker.get_item_text(_i)
	Check(_pickedNpcText.begins_with("浣衣娘子·柳氏"), "NPC 下拉显示中文名（%s）" % _pickedNpcText)
	var _summary := str(page.call("NodeSummary", "condWifeNear", (page.get("nodes") as Dictionary)["condWifeNear"]))
	Check(_summary.contains("附近有 NPC") and _summary.contains("浣衣娘子"),
		"条件摘要中文：条件名 + 目标 NPC（%s）" % _summary)
	# 面板上不能再出现「属性 JSON」输入框。
	var _jsonLabel := false
	for _node in page.find_children("*", "Label", true, false):
		if str((_node as Label).text).contains("属性 JSON"):
			_jsonLabel = true
	Check(not _jsonLabel, "面板不再有「属性 JSON」输入框")
	var _jsonBox := false
	for _node in page.find_children("*", "TextEdit", true, false):
		if str((_node as TextEdit).name) == "nodePropsEdit":
			_jsonBox = true
	Check(not _jsonBox, "面板不再保留属性 JSON 文本框")
	# 黑板：老图没声明；target.npc 属于系统键，只展示不自动登记。
	Check(page.DebugBlackboard().is_empty(), "老图默认没有黑板变量声明")
	page.call("CollectBbKeys")
	Check(page.DebugBlackboard().is_empty(), "「从图中收集」不把系统键登记成用户变量")
	var _bbList := page.get("bbList") as VBoxContainer
	Check(_bbList != null and _bbList.get_child_count() > 0, "黑板页签列出了系统键/使用处")
	# 用户变量随图存盘，读回。
	page.DebugBlackboardAdd({"key": "hunger", "name": "饥饿", "type": "number", "default": 5})
	page.set("aiDir", TEMP_DIR)
	var _bbPath := TEMP_DIR + "/bb_graph.json"
	page.call("WriteFile", _bbPath)
	Check(FileAccess.file_exists(_bbPath), "带黑板的图能保存")
	if FileAccess.file_exists(_bbPath):
		var _parser := JSON.new()
		var _parseOk := _parser.parse(FileAccess.get_file_as_string(_bbPath)) == OK
		var _saved: Dictionary = _parser.data if _parseOk and _parser.data is Dictionary else {}
		var _savedVars: Array = (_saved.get("blackboard", {}) as Dictionary).get("vars", [])
		var _savedHunger: Dictionary = {}
		for _entry in _savedVars:
			if _entry is Dictionary and str((_entry as Dictionary).get("key", "")) == "hunger":
				_savedHunger = _entry
		Check(not _savedHunger.is_empty(), "黑板变量写进图 JSON（blackboard.vars）")
		Check(int(_savedHunger.get("default", -1)) == 5, "黑板初值写进图 JSON")
		page.call("OpenPath", _bbPath)
		var _reloaded: Array = page.DebugBlackboard()
		Check(_reloaded.size() == 1, "读回黑板变量 %d 个" % _reloaded.size())
	page.set("aiDir", REAL_DIR)


## 下拉式编辑验收（2026-11-15 用户定案）：
##   · 界面不再出现图 ID / 节点 ID / 英文属性 —— 节点按中文名选择；
##   · 选节点 = 按钮弹出固定高度列表（可筛可滚）；父子关系只认画布连线；
##   · 黑板变量只填中文名/类型/初值，内部键自动生成或沿用节点里的键。
func TestDropdownOnlyEditing() -> void:
	print("-- 下拉式编辑 / 界面不再出现英文 ID")
	page.call("OnNewBt")
	# 界面标签里不能出现「图 ID / 节点 ID / 英文」这些手填 ID 的入口。
	var _idLabels: Array = []
	for _node in page.find_children("*", "Label", true, false):
		var _text := str((_node as Label).text)
		if _text.contains("图 ID") or _text.contains("节点 ID") or _text.contains("英文"):
			_idLabels.append(_text)
	Check(_idLabels.is_empty(), "界面不再有手填图 ID / 节点 ID 的标签（%s）" % str(_idLabels))
	# 类型标签全中文（不再出现 Sequence / State 这类英文括号）。
	var _typeLabels: Dictionary = page.get("typeLabels")
	var _englishTypes: Array = []
	for _label in _typeLabels.values():
		var _text := str(_label)
		# NPC 是这个项目自己的用词（附近有 NPC 等），不算内部 ID；其余标签不许出现英文。
		var _probe := _text.replace("NPC", "")
		for _ch in _probe:
			if (_ch >= "A" and _ch <= "Z") or (_ch >= "a" and _ch <= "z"):
				_englishTypes.append(_text)
				break
	Check(_englishTypes.is_empty(), "节点类型标签全中文（%s）" % str(_englishTypes))
	# 节点下拉按中文显示名列出（不出现节点 ID）。
	var _nodeList0 := page.get("nodeList") as ItemList
	var _pickerTexts0: Array = []
	if _nodeList0 != null:
		for _i in range(_nodeList0.item_count):
			_pickerTexts0.append(_nodeList0.get_item_text(_i))
	var _hasRawId := false
	for _text in _pickerTexts0:
		if str(_text).begins_with("node_") or str(_text) == "root":
			_hasRawId = true
	Check(not _hasRawId, "节点下拉按中文显示名列出（%s）" % str(_pickerTexts0))

	# 节点多了下拉顶满整屏：改成固定高度列表 + 滚动 + 筛选（2026-11-17 用户要求）。
	# 先造 20 个节点，凑出「长列表」这个前提。
	for _i in range(20):
		page.call("DebugAddNode", "condition")
	var _nodeList := page.get("nodeList") as ItemList
	Check(_nodeList != null and _nodeList.item_count == (page.get("nodes") as Dictionary).size(),
		"节点列表项数 = 当前图节点数（%d）" % (_nodeList.item_count if _nodeList != null else -1))
	var _listBar := _nodeList.get_v_scroll_bar() if _nodeList != null else null
	Check(_listBar != null and _listBar.max_value > _listBar.page,
		"列表内容超出可视高度时能上下滚动（%.0f > %.0f）" % [
			_listBar.max_value if _listBar != null else -1.0,
			_listBar.page if _listBar != null else -1.0])
	page.call("OpenNodePicker")
	var _nodePanel := page.get("nodePanel") as PopupPanel
	Check(_nodePanel != null and _nodePanel.size.y <= 460,
		"节点列表弹窗高度受限（%d）" % (_nodePanel.size.y if _nodePanel != null else -1))
	var _nodeFilter := page.get("nodeFilter") as LineEdit
	if _nodeFilter != null and _nodeList != null:
		var _fullCount := _nodeList.item_count
		_nodeFilter.text = "不存在的节点"
		page.call("FillNodePickerList")
		Check(_nodeList.item_count == 0, "筛选毫不匹配时列表为空（%d）" % _nodeList.item_count)
		_nodeFilter.text = "条件"
		page.call("FillNodePickerList")
		Check(_nodeList.item_count > 0 and _nodeList.item_count < _fullCount,
			"输入筛选字后列表收窄到 %d / %d 项" % [_nodeList.item_count, _fullCount])
		_nodeFilter.text = ""
		page.call("FillNodePickerList")
		Check(_nodeList.item_count == _fullCount, "清空筛选恢复全部 %d 项" % _fullCount)
	if _nodePanel != null:
		_nodePanel.hide()

	# 父子关系只由画布连线决定（2026-11-17 用户定案：侧栏不再有「父节点」下拉）。
	page.call("OnNewBt")
	var _condId: String = str(page.DebugAddNode("condition"))
	Check(page.DebugField("fieldParent") == null, "侧栏没有「父节点」下拉（父子关系只认画布连线）")
	Check(page.DebugConnect("root", _condId), "画布连线把节点接到父节点下")
	Check(str(page.call("ParentOf", _condId)) == "root", "侧栏读到的父节点来自那条连线")
	var _btList := page.get("nodeList") as ItemList
	var _btTexts: Array = []
	if _btList != null:
		for _i in range(_btList.item_count):
			_btTexts.append(_btList.get_item_text(_i))
	var _condLabelOk := false
	for _text in _btTexts:
		if str(_text).contains("条件："):
			_condLabelOk = true
	Check(_condLabelOk and not _btTexts.has(_condId), "行为树节点下拉显示中文条件名（%s）" % str(_btTexts))
	# 黑板对话框：只填中文名/类型/初值，内部键自动或沿用节点里的键。
	Check(page.get("bbKeyEdit") == null, "黑板对话框不再有英文键输入框")
	page.call("OpenBbDialog", -1, "anger")
	var _bbName := page.get("bbNameEdit") as LineEdit
	Check(_bbName != null and _bbName.visible, "黑板对话框有中文名输入框")
	if _bbName != null:
		_bbName.text = "怒气"
	page.call("OnBbDialogConfirmed")
	var _vars: Array = page.DebugBlackboard()
	Check(_vars.size() == 1, "新增黑板变量成功（%d 个）" % _vars.size())
	if _vars.size() == 1:
		Check(str((_vars[0] as Dictionary).get("name", "")) == "怒气", "变量显示中文名")
		Check(str((_vars[0] as Dictionary).get("key", "")) == "anger", "内部键沿用节点里的键（不要求用户填）")
	page.call("RefreshBlackboardPage")
	var _bbList := page.get("bbList") as VBoxContainer
	var _bbText := ""
	if _bbList != null:
		for _node in _bbList.find_children("*", "Label", true, false):
			_bbText += str((_node as Label).text) + " "
	Check(_bbText.contains("怒气"), "黑板页签显示中文变量名")
	Check(not _bbText.contains("anger"), "黑板页签不显示英文内部键")
	# 情绪事件选项来自数据表 emotions.json（数据编辑器加事件，这里自动出现）。
	var _actId: String = str(page.DebugAddNode("action"))
	page.call("OnBtActionChanged", page.DebugActions().find("vandalize"))
	var _eventPicker := page.DebugField("fieldEvent") as OptionButton
	Check(_eventPicker != null and _eventPicker.visible, "vandalize 有「目击者情绪事件」下拉")
	var _eventCount := 0
	var _attackedLabel := ""
	var _emotionsParser := JSON.new()
	if _emotionsParser.parse(FileAccess.get_file_as_string("res://Assets/Config/data/emotions.json")) == OK \
			and _emotionsParser.data is Dictionary:
		_eventCount = ((_emotionsParser.data as Dictionary).get("events", {}) as Dictionary).size()
	if _eventPicker != null:
		for _i in range(_eventPicker.item_count):
			if str(_eventPicker.get_item_metadata(_i)) == "attacked":
				_attackedLabel = _eventPicker.get_item_text(_i)
		Check(_eventPicker.item_count == _eventCount,
			"情绪事件下拉项数 = 数据表中的事件数（%d / %d）" % [_eventPicker.item_count, _eventCount])
	Check(_attackedLabel == "目击打砸", "情绪事件显示中文名「目击打砸」（%s）" % _attackedLabel)
	# 技能标签选项来自数据表 skills.json（技能表加标签，这里自动出现）。
	page.DebugSetUnit("battle")
	page.call("LoadNodeIntoSidebar", _actId)
	page.call("OnBtActionChanged", page.DebugActions().find("cast"))
	var _tagPicker := page.DebugField("fieldTag") as OptionButton
	Check(_tagPicker != null and _tagPicker.visible, "施法有「按技能标签挑」下拉")
	var _tagCount := 1
	var _healLabel := ""
	var _skillsParser := JSON.new()
	if _skillsParser.parse(FileAccess.get_file_as_string("res://Assets/Config/data/skills.json")) == OK \
			and _skillsParser.data is Array:
		var _tags := {}
		for _row in _skillsParser.data:
			if _row is Dictionary:
				for _rawTag in (_row as Dictionary).get("tags", []):
					_tags[str(_rawTag)] = true
		_tagCount = _tags.size() + 1
	if _tagPicker != null:
		for _i in range(_tagPicker.item_count):
			if str(_tagPicker.get_item_metadata(_i)) == "heal":
				_healLabel = _tagPicker.get_item_text(_i)
		Check(_tagPicker.item_count == _tagCount,
			"技能标签下拉项数 = 数据表中的标签数 + 不按标签（%d / %d）" % [_tagPicker.item_count, _tagCount])
	Check(_healLabel == "治疗", "技能标签显示中文名「治疗」（%s）" % _healLabel)


## 框架补全验收：消费端过滤，状态多动作，条件组，任意来源，优先级，引用过滤，内容键。
func TestFrameworkCapabilities() -> void:
	print("-- 框架消费端 / 条件组 / 引用")
	page.set("aiDir", REAL_DIR)
	page.DebugSetUnit("daily")
	var _npcActions: Array = page.DebugActions()
	Check(_npcActions.has("wander") and _npcActions.has("follow"), "日常词表含 wander/follow")
	# 2026-11-17 定案：用途只分日常/战斗，日常 = 原人物+怪+飞鸟的词表并集。
	Check(_npcActions.has("cruise") and _npcActions.has("chase"), "日常词表同时含飞鸟/怪的动作（cruise/chase）")
	Check(not _npcActions.has("cast") and not _npcActions.has("useItem"), "日常词表不含棋战动作")
	var _npcChecks: Array = page.DebugChecks()
	var _npcTypes: Array = page.DebugTypes("behaviorTree")
	Check(_npcTypes.has("npcNear") and _npcTypes.has("dialogueActive"), "日常节点含 npcNear/dialogueActive")
	var _dailyAdd: Array = page.get("addTypeValues")
	Check(not _dailyAdd.has("enemyTypeBoss"), "日常图的添加菜单不列棋战专用业务节点")
	var _npcLefts: Array = page.call("LeftValueEntries")
	var _npcLeftIds: Array = []
	for _entry in _npcLefts:
		_npcLeftIds.append(str((_entry as Dictionary).get("id", "")))
	Check(not _npcLeftIds.has("mpRatio") and not _npcLeftIds.has("allyMinHp"),
		"日常左值不含棋战数值（%s）" % str(_npcLeftIds))
	page.DebugSetUnit("battle")
	Check(page.DebugActions().has("cast") and page.DebugActions().has("useItem"),
		"棋战词表含 cast/useItem")
	Check(page.DebugChecks().has("lt") and not (page.get("addTypeValues") as Array).has("inRain"),
		"棋战图条件含算子，添加菜单不含日常业务节点")
	page.DebugSetUnit("daily")
	# 轨迹已从"状态机状态专属"改成普通动作叶子（见 14.2），走 DebugActions 就够。
	Check(page.DebugActions().has("cruise") and page.DebugActions().has("path"),
		"飞鸟词表含 cruise/path")
	Check(page.DebugTypes("behaviorTree").has("inRain") and page.DebugTypes("behaviorTree").has("perched"),
		"飞鸟节点含 inRain/perched")
	page.DebugSetUnit("daily")
	Check(page.DebugActions().has("chase") and page.DebugActions().has("flee"),
		"怪物词表含 chase/flee")
	Check(page.DebugTypes("behaviorTree").has("actorNear") and page.DebugTypes("behaviorTree").has("homeNear"),
		"怪物节点含 actorNear/homeNear")
	# 带棋战动作的图切回日常用途 → 校验报不支持
	page.DebugSetUnit("battle")
	page.call("OnNewBt")
	var _badAction: String = str(page.DebugAddNode("action"))
	page.call("LoadNodeIntoSidebar", _badAction)
	page.call("OnBtActionChanged", page.DebugActions().find("cast"))
	page.DebugSetUnit("daily")
	var _badErrors: Array = page.DebugValidate()
	var _unsupported := false
	for _error in _badErrors:
		if str(_error).contains("不支持当前用途"):
			_unsupported = true
	Check(_unsupported, "切回日常用途后，棋战动作在校验里报不支持")
	# 引用图只列同用途行为树
	page.call("OnNewBt")
	var _subId: String = str(page.DebugAddNode("subtree"))
	var _refPicker := page.get("graphPicker") as OptionButton
	var _refIds: Array = []
	if _refPicker != null:
		for _i in range(_refPicker.item_count):
			var _meta := str(_refPicker.get_item_metadata(_i))
			if not _meta.is_empty():
				_refIds.append(_meta)
	Check(_refIds.has("城镇日常Bt"), "引用图下拉列出同用途行为树 城镇日常Bt")
	Check(not _refIds.has("enemyMelee"), "引用图下拉不列棋战图")
	# 条件组：单一 -> 全部满足 -> 加子条件 -> 改叶子
	page.DebugSetUnit("daily")
	page.call("OnNewBt")
	var _nodes: Dictionary = page.get("nodes")
	var _condId: String = str(page.DebugAddNode("condition"))
	page.DebugConnect("root", _condId)
	page.call("LoadNodeIntoSidebar", _condId)
	page.call("ChangeCondMode", _condId, "condition", [], "all")
	_nodes = page.get("nodes")
	var _groupProps: Dictionary = (_nodes[_condId] as Dictionary).get("props", {})
	Check(_groupProps.get("all") is Array, "条件模式可转成全部满足（all）")
	page.call("AddCondChild", _condId, "condition", [], false)
	_nodes = page.get("nodes")
	_groupProps = (_nodes[_condId] as Dictionary).get("props", {})
	Check((_groupProps.get("all", []) as Array).size() == 2, "条件组可加子条件")
	page.call("ChangeCondLeafCheck", _condId, "condition", ["all", 0], page.DebugChecks().find("gt"))
	_nodes = page.get("nodes")
	_groupProps = (_nodes[_condId] as Dictionary).get("props", {})
	Check(str(((_groupProps.get("all", []) as Array)[0] as Dictionary).get("check", "")) == "gt",
		"条件组叶子可改检查（算子）")
	Check(page.DebugValidate().is_empty(), "条件组校验通过")
	# 组合条件（all）在行为树里仍可用：条件节点可转 all 并保留
	page.DebugSetUnit("daily")
	page.call("OnNewBt")
	var _comboId: String = str(page.DebugAddNode("condition"))
	page.DebugConnect("root", _comboId)
	page.call("LoadNodeIntoSidebar", _comboId)
	page.call("ChangeCondMode", _comboId, "condition", [], "all")
	var _comboNodes2: Dictionary = page.get("nodes")
	Check((_comboNodes2[_comboId] as Dictionary).get("props", {}).get("all") is Array,
		"条件可转成组合（all）")

	# 使用此图的人物 / 对白键（2026-11-16：全部 AI 已切 BT，挂载关系落在 _bt 图上）
	page.call("OpenPath", REAL_DIR + "/小翠Bt.json")
	var _usage := page.get("usageLabel") as Label
	Check(_usage != null and _usage.text.contains("小翠"), "面板显示使用此图的人物（%s）"
		% (_usage.text if _usage != null else "null"))
	page.set("selectedId", "bodyCalm")
	page.call("LoadNodeIntoSidebar", "bodyCalm")
	Check(page.find_child("speechKeyEdit", true, false) == null,
		"状态属性不显示只读英文对白键（对白交给内容数据）")
	page.DebugSetUnit("daily")


func TestBtLayout() -> void:
	print("-- 行为树树形布局")
	page.set("aiDir", REAL_DIR)
	page.call("OpenPath", REAL_DIR + "/城镇日常Bt.json")
	# 自动布局先按基准排一版，下一帧量到卡片真实高度后再排一次（说明文字会换行）。
	await process_frame
	await process_frame
	await process_frame
	var _nodes: Dictionary = page.get("nodes")
	var _edges: Array = page.get("edges")
	var _sizes: Dictionary = page.get("btCardSizes")
	var _rootPos: Vector2 = (_nodes["root"] as Dictionary).get("pos", Vector2.ZERO)
	var _rootCard: Vector2 = _sizes.get("root", Vector2(200, 130))
	var _direct: Array = []
	for _edge in _edges:
		if str((_edge as Dictionary).get("from", "")) == "root":
			_direct.append(str((_edge as Dictionary).get("to", "")))
	# 2026-11-16：城镇日常Bt 根下加了招呼/兜底两条对话支线 → 5 个直接子节点。
	Check(_direct.size() == 5, "根节点五个直接子节点（%d）" % _direct.size())
	var _childX: Array = []
	for _id in _direct:
		_childX.append(float(((_nodes[_id] as Dictionary).get("pos", Vector2.ZERO) as Vector2).x))
	var _ordered := _childX.size() >= 2
	for _i in range(_childX.size() - 1):
		if float(_childX[_i]) >= float(_childX[_i + 1]):
			_ordered = false
	Check(_ordered, "直接子节点从左到右排开（%s）" % str(_childX))
	if _direct.size() >= 3:
		var _firstSize: Vector2 = _sizes.get(_direct[0], Vector2(200, 130))
		var _lastSize: Vector2 = _sizes.get(_direct[_direct.size() - 1], Vector2(200, 130))
		var _firstCenter := float(((_nodes[_direct[0]] as Dictionary).get("pos", Vector2.ZERO) as Vector2).x) + _firstSize.x * 0.5
		var _lastCenter := float(((_nodes[_direct[_direct.size() - 1]] as Dictionary).get("pos", Vector2.ZERO) as Vector2).x) + _lastSize.x * 0.5
		var _mid := (_firstCenter + _lastCenter) * 0.5
		Check(absf(_rootPos.x + _rootCard.x * 0.5 - _mid) <= 1.0,
			"根节点居中于首尾子节点（根 %.0f / 中点 %.0f）" % [_rootPos.x + _rootCard.x * 0.5, _mid])
		for _id in _direct:
			var _p: Vector2 = (_nodes[_id] as Dictionary).get("pos", Vector2.ZERO)
			Check(is_equal_approx(_p.y, _rootPos.y + _rootCard.y + 30.0),
				"子节点层距 = 根卡片高度 + 30（%s %.0f / 期望 %.0f）" % [_id, _p.y, _rootPos.y + _rootCard.y + 30.0])
	# 用实测卡片尺寸逐对检查：上下层，同层都不允许压在一起。
	var _rects: Dictionary = {}
	for _id in _nodes.keys():
		var _p: Vector2 = (_nodes[_id] as Dictionary).get("pos", Vector2.ZERO)
		var _card: Vector2 = _sizes.get(str(_id), Vector2(200, 130))
		_rects[str(_id)] = Rect2(_p, _card)
	var _ids: Array = _rects.keys()
	var _overlapping: Array = []
	for _i in range(_ids.size()):
		for _j in range(_i + 1, _ids.size()):
			if (_rects[_ids[_i]] as Rect2).intersects(_rects[_ids[_j]] as Rect2):
				_overlapping.append("%s×%s" % [_ids[_i], _ids[_j]])
	Check(_overlapping.is_empty(), "卡片按真实高度排开，互不重叠（%s）"
		% (" / ".join(_overlapping) if not _overlapping.is_empty() else "无"))
	# 手动拖动后保留位置；点整理布局恢复树形
	var _graph := page.get("graph") as GraphEdit
	var _rootGraph: GraphNode = null
	if _graph != null:
		for _child in _graph.get_children():
			if _child is GraphNode and str((_child as GraphNode).get_meta("aiId", "")) == "root":
				_rootGraph = _child
	Check(_rootGraph != null, "找到根节点的 GraphNode")
	if _rootGraph != null:
		_rootGraph.position_offset = Vector2(123, 456)
		page.call("OnGraphEndMove")
		page.call("RebuildGraph")
		_nodes = page.get("nodes")
		Check((_nodes["root"] as Dictionary).get("pos", Vector2.ZERO) == Vector2(123, 456),
			"手动拖动位置不被自动布局覆盖")
	page.call("OnTidyLayout")
	_nodes = page.get("nodes")
	var _tidyRoot: Vector2 = (_nodes["root"] as Dictionary).get("pos", Vector2.ZERO)
	Check(_tidyRoot != Vector2(123, 456), "整理布局重新排位（%s）" % str(_tidyRoot))
	Check(not bool(page.get("btManualLayout")), "整理布局恢复自动模式")
	var _treeGraph := page.get("graph") as GraphEdit
	# 自带的左右曲线是内部 _connection_layer 里的一组 Line2D：厚度设 0 仍有 4px，
	# 必须整层隐藏，否则画布上会叠一层黑色乱线。
	var _builtInLayer: CanvasItem = null
	if _treeGraph != null:
		_builtInLayer = _treeGraph.get_node_or_null("_connection_layer") as CanvasItem
	Check(_builtInLayer != null and not _builtInLayer.visible,
		"自带左右曲线层已隐藏（改画直角树线）")
	Check(_treeGraph != null and _treeGraph.get_connection_list().size() == (page.get("edges") as Array).size(),
		"行为树连接数据完整（%d 条）" % (page.get("edges") as Array).size())


## 折叠子树（画布隐藏，数据保留，随 editor.collapsed 存盘）+ 拖动父节点时子孙跟随。
func TestCollapseAndSubtreeDrag() -> void:
	print("-- 折叠子树 / 拖动时子孙跟随")
	page.call("OnNewBt")
	var _condId: String = str(page.DebugAddNode("condition"))
	var _actId: String = str(page.DebugAddNode("action"))
	page.DebugConnect("root", _condId)
	page.DebugConnect(_condId, _actId)
	page.call("RebuildGraph")
	var _graph := page.get("graph") as GraphEdit
	Check(_graph != null, "画布存在")
	if _graph == null:
		return
	var _idToName: Dictionary = page.get("idToName")
	var _rootNode := _graph.get_node_or_null(NodePath(str(_idToName.get("root", "")))) as GraphNode
	var _condNode := _graph.get_node_or_null(NodePath(str(_idToName.get(_condId, "")))) as GraphNode
	var _actNode := _graph.get_node_or_null(NodePath(str(_idToName.get(_actId, "")))) as GraphNode
	Check(_rootNode != null and _condNode != null and _actNode != null, "根 / 子 / 孙节点都已生成")
	if _rootNode == null or _condNode == null or _actNode == null:
		return
	# 卡片标题只写节点类型；具体内容放到正文第一行「名称：…」。
	Check(_rootNode.title == "顺序" and _condNode.title == "条件" and _actNode.title == "动作",
		"卡片标题只显示节点类型（%s / %s / %s）" % [_rootNode.title, _condNode.title, _actNode.title])
	var _condNameText := ""
	for _child in _condNode.find_children("*", "Label", true, false):
		var _text := (_child as Label).text
		if _text.begins_with("名称："):
			_condNameText = _text
			break
	Check(_condNameText.begins_with("名称："), "条件正文以「名称：」显示具体条件（%s）" % _condNameText)
	# 卡片摘要要说明“做什么”，不能只写「子节点：N」（容易被读成编号/层数）。
	page.call("LoadNodeIntoSidebar", "root")
	var _summaryText := ""
	for _child in _rootNode.find_children("*", "Label", true, false):
		var _labelText := (_child as Label).text
		if _labelText.begins_with("按顺序执行") or _labelText.begins_with("子节点"):
			_summaryText = _labelText
			break
	Check(_summaryText.contains("按顺序执行下面 1 步"),
		"顺序节点摘要写明「按顺序执行下面 1 步」（%s）" % _summaryText)
	var _typeDesc := page.get("typeDescLabel") as Label
	Check(_typeDesc != null and _typeDesc.text.contains("从左到右逐个执行"),
		"侧栏显示节点类型说明（顺序：从左到右逐个执行…）")
	var _fold := _rootNode.find_child("foldButton", true, false) as Button
	Check(_fold != null and _fold.text == "-", "有子节点的节点带整支折叠按钮（-）")
	Check(_actNode.find_child("foldButton", true, false) == null
			and _actNode.find_child("cardFoldButton", true, false) != null,
		"叶子节点没有整支折叠，但有卡片折叠（▾）")
	var _rootSummaryLabel: Label = null
	for _child in _rootNode.find_children("*", "Label", true, false):
		if (_child as Label).text.begins_with("按顺序执行"):
			_rootSummaryLabel = _child
			break
	if _fold != null:
		_fold.pressed.emit()
	Check(not _condNode.visible and not _actNode.visible, "折叠后子，孙节点隐藏")
	Check(_rootSummaryLabel != null and _rootSummaryLabel.visible,
		"整支折叠只隐藏子孙，卡片正文仍在")
	Check(bool((page.get("nodes") as Dictionary)["root"].get("collapsed", false)),
		"折叠状态写进模型")
	var _exported: Dictionary = page.DebugExport()
	var _editorMeta: Dictionary = _exported.get("editor", {}) as Dictionary
	var _collapsedIds: Array = _editorMeta.get("collapsed", [])
	Check(_collapsedIds.has("root"), "折叠状态随 editor.collapsed 保存")
	var _treeRoot: Dictionary = (_exported.get("tree", {}) as Dictionary).get("root", {})
	Check(not _treeRoot.has("collapsed"), "运行时树数据不带折叠字段")
	if _fold != null:
		_fold.pressed.emit()
	Check(_condNode.visible and _actNode.visible, "展开后子孙恢复显示")
	Check(not (page.get("nodes") as Dictionary)["root"].has("collapsed"), "展开后模型移除折叠标记")
	# 拖动父节点：子孙同位移；拖动结束写回模型并保留手动布局。
	page.call("OnGraphBeginMove")
	var _baseRoot := _rootNode.position_offset
	var _baseCond := _condNode.position_offset
	var _baseAct := _actNode.position_offset
	var _delta := Vector2(60, 40)
	_rootNode.position_offset = _baseRoot + _delta
	Check(_condNode.position_offset.distance_to(_baseCond + _delta) < 0.5,
		"拖动父节点：子节点同位移")
	Check(_actNode.position_offset.distance_to(_baseAct + _delta) < 0.5,
		"拖动父节点：孙节点同位移")
	page.call("OnGraphEndMove")
	Check(bool(page.get("btManualLayout")), "拖动后保留手动布局")
	var _nodesData: Dictionary = page.get("nodes")
	var _savedRootPos: Variant = _nodesData["root"].get("pos", Vector2.ZERO)
	Check(_savedRootPos is Vector2 and (_savedRootPos as Vector2).distance_to(_baseRoot + _delta) < 0.5,
		"拖动结束把新位置写回模型")
	# 折叠状态下拖动：隐藏的子孙也要一起走，再展开时位置正确。
	page.call("OnToggleCollapse", "root")
	var _beforeCond := _condNode.position_offset
	var _beforeAct := _actNode.position_offset
	var _delta2 := Vector2(-30, 20)
	page.call("OnGraphBeginMove")
	_rootNode.position_offset = _rootNode.position_offset + _delta2
	page.call("OnGraphEndMove")
	Check(_condNode.position_offset.distance_to(_beforeCond + _delta2) < 0.5
			and _actNode.position_offset.distance_to(_beforeAct + _delta2) < 0.5,
		"折叠后拖动：隐藏的子孙仍同步位移")
	page.call("OnToggleCollapse", "root")
	Check(_condNode.visible and _actNode.visible, "再展开：子孙在移动后的位置恢复显示")
	# 卡片折叠：只收起这张卡片（标题保留），子节点仍然显示；与整支折叠分开存。
	page.call("OnToggleCardCollapse", "root")
	var _idsCard: Dictionary = page.get("idToName")
	var _graphCard := page.get("graph") as GraphEdit
	var _rootCard := _graphCard.get_node_or_null(NodePath(str(_idsCard.get("root", "")))) as GraphNode
	var _condCard := _graphCard.get_node_or_null(NodePath(str(_idsCard.get(_condId, "")))) as GraphNode
	var _actCard := _graphCard.get_node_or_null(NodePath(str(_idsCard.get(_actId, "")))) as GraphNode
	var _bodyHidden := false
	if _rootCard != null:
		for _child in _rootCard.find_children("*", "Label", true, false):
			if (_child as Label).text.begins_with("按顺序执行"):
				_bodyHidden = not (_child as Label).visible
	Check(_rootCard != null and _rootCard.title == "顺序" and _bodyHidden,
		"卡片折叠只留标题，正文隐藏")
	Check(_condCard != null and _condCard.visible and _actCard != null and _actCard.visible,
		"卡片折叠不影响子节点显示")
	var _exportedCard: Dictionary = page.DebugExport()
	var _editorCard: Dictionary = _exportedCard.get("editor", {}) as Dictionary
	Check(bool((page.get("nodes") as Dictionary)["root"].get("cardCollapsed", false))
			and (_editorCard.get("cardCollapsed", []) as Array).has("root"),
		"卡片折叠随 editor.cardCollapsed 保存")
	page.call("OnToggleCardCollapse", "root")
	var _idsRestore: Dictionary = page.get("idToName")
	var _graphRestore := page.get("graph") as GraphEdit
	var _rootRestore := _graphRestore.get_node_or_null(NodePath(str(_idsRestore.get("root", "")))) as GraphNode
	var _bodyVisible := false
	if _rootRestore != null:
		for _child in _rootRestore.find_children("*", "Label", true, false):
			if (_child as Label).text.begins_with("按顺序执行"):
				_bodyVisible = (_child as Label).visible
	Check(not bool((page.get("nodes") as Dictionary)["root"].get("cardCollapsed", false))
			and _bodyVisible, "再点 ▸ 展开卡片正文")


## 小地图：深色底 + 深色节点几乎看不见，节点要带白色描边。
func TestMinimapNodeBorder() -> void:
	print("-- 小地图节点白边")
	var _graph := page.get("graph") as GraphEdit
	if _graph == null:
		Check(false, "画布存在")
		return
	var _box := _graph.call("DebugMinimapNodeStyle") as StyleBoxFlat
	Check(_box != null, "找到内部小地图的节点样式（GraphEditMinimap）")
	if _box == null:
		return
	Check(_box.border_width_top >= 1 and _box.border_width_left >= 1, "小地图节点有描边")
	Check(_box.border_color.r > 0.85 and _box.border_color.g > 0.85 and _box.border_color.b > 0.85,
		"描边是白色（%s）" % str(_box.border_color))


func TestRealContent() -> void:
	print("-- 现有 content/ai 只读打开")
	page.set("aiDir", REAL_DIR)
	for _treeId in REAL_FILES:
		var _path := REAL_DIR + "/" + str(_treeId) + ".json"
		if not FileAccess.file_exists(_path):
			Check(false, "文件存在 " + _path)
			continue
		page.call("OpenPath", _path)
		var _errors: Array = page.DebugValidate()
		Check(_errors.is_empty(), "%s 校验通过（%s）" % [str(_treeId), " / ".join(_errors)])
		Check(not page.DebugNodeIds().is_empty(), "%s 读出了节点" % str(_treeId))
		Check(page.DebugIssues().is_empty(), "%s 导入无问题" % str(_treeId))
		if str(_treeId) == "monsterGuardBt":
			# 地面怪词表：图上摘要直接写中文动作，不显示数字条数。
			var _nodes: Dictionary = page.get("nodes")
			var _summary := str(page.call("NodeSummary", "bodyPatrolAct", _nodes.get("bodyPatrolAct", {})))
			Check(_summary.contains("闲逛"), "monsterGuardBt 闲逛摘要显示「闲逛」")
		if str(_treeId) == "monsterCombatBt":
			# 追踪动作在共用战斗子树里，摘要也直接写中文。
			var _combatNodes: Dictionary = page.get("nodes")
			var _chaseSummary := str(page.call("NodeSummary", "bodyChaseAct", _combatNodes.get("bodyChaseAct", {})))
			Check(_chaseSummary.contains("追踪"), "monsterCombatBt 追踪摘要显示「追踪」")


## 顶栏一个图列表：选中即打开。（2026-11-16 起只列行为树）
func TestGraphPickerOpensOnSelect() -> void:
	print("-- 图列表选中即打开（不用“打开”按钮）")
	page.call("OnNewBt")
	page.set("aiDir", TEMP_DIR)
	page.call("RefreshTreePicker")
	var _picker := page.get("treePicker") as OptionButton
	var _btIndex := -1
	if _picker != null:
		for _i in range(_picker.item_count):
			if str(_picker.get_item_metadata(_i)) == "smokeBt":
				_btIndex = _i
	Check(_btIndex >= 0, "行为树图列表列出 smokeBt")
	if _btIndex >= 0:
		_picker.select(_btIndex)
		_picker.item_selected.emit(_btIndex)
		Check(str(page.DebugState().get("kind", "")) == "behaviorTree",
			"选中图列表项即打开，且类型是行为树")
		Check(str(page.DebugState().get("treeId", "")) == "smokeBt",
			"打开的是选中的 smoke_bt")
	# 主列表只列能挂载的 AI：子流程（贤妻平静/生气，泼皮选目标）不并列。
	page.set("aiDir", REAL_DIR)
	page.call("RefreshTreePicker")
	_picker = page.get("treePicker") as OptionButton
	var _mainIds: Array = []
	if _picker != null:
		for _i in range(_picker.item_count):
			var _mid := str(_picker.get_item_metadata(_i))
			if not _mid.is_empty():
				_mainIds.append(_mid)
	Check(not _mainIds.has("贤妻平静Bt") and not _mainIds.has("贤妻生气Bt")
			and not _mainIds.has("泼皮选目标Bt"),
		"图列表不列子流程（贤妻平静/生气，泼皮选目标）：%s" % str(_mainIds))
	Check(_mainIds.has("贤妻Bt") and _mainIds.has("泼皮Bt") and _mainIds.has("小翠Bt"),
		"图列表仍列出主 AI（贤妻/泼皮/小翠）")
	# 引用图下拉要能选到子流程（阶段体就是靠它挂的）。
	var _refOptions: Array = page.call("TreeOptions", false, "daily", "behaviorTree", true, true)
	var _refIds: Array = []
	for _entry in _refOptions:
		if _entry is Dictionary:
			_refIds.append(str((_entry as Dictionary).get("value", "")))
	Check(_refIds.has("贤妻平静Bt") and _refIds.has("贤妻生气Bt"),
		"引用图下拉能选到子流程")
	var _refLabels: Array = []
	for _entry in _refOptions:
		if _entry is Dictionary:
			_refLabels.append(str((_entry as Dictionary).get("label", "")))
	var _subLabelOk := false
	for _label in _refLabels:
		if _label.contains("子流程"):
			_subLabelOk = true
	Check(_subLabelOk, "引用图下拉把子流程标出来（不冒充独立 AI）")


func TestSplitLayout() -> void:
	print("-- 画布 / 属性栏可自由分配宽度")
	page.size = Vector2(760, 540)
	await process_frame
	var _split := page.get("split") as HSplitContainer
	var _graph := page.get("graph") as Control
	if _split == null or _graph == null or _split.get_child_count() < 2:
		Check(false, "分割容器与两侧子节点都存在")
		return
	var _side := _split.get_child(1) as Control
	var _startGraph := _graph.size.x
	Check(_startGraph > _side.size.x, "默认画布宽于属性栏（%.0f / %.0f）" % [_startGraph, _side.size.x])
	_split.split_offset += 200
	await process_frame
	Check(_graph.size.x > _startGraph, "分割线可往右拖（%.0f）" % _graph.size.x)
	_split.split_offset -= 400
	await process_frame
	Check(_graph.size.x < _startGraph, "分割线可往左拖（%.0f）" % _graph.size.x)


func RemoveDir(path: String) -> void:
	var _dir := DirAccess.open(path)
	if _dir == null:
		return
	for _child in _dir.get_directories():
		RemoveDir(path.path_join(_child))
	for _fileName in _dir.get_files():
		DirAccess.remove_absolute(path.path_join(_fileName))
	DirAccess.remove_absolute(path)


func Finish() -> void:
	RemoveDir(TEMP_DIR)
	print("")
	var _total := passCount + failCount
	if failCount == 0:
		print("RESULT: ALL PASS (%d/%d)" % [passCount, _total])
		quit(0)
	else:
		print("RESULT: FAIL (%d failed / %d checks)" % [failCount, _total])
		quit(1)


func FindGraphNode(aiId: String) -> GraphNode:
	var _graph := page.get("graph") as GraphEdit
	if _graph == null:
		return null
	for _child in _graph.get_children():
		if _child is GraphNode and str(_child.get_meta("aiId", "")) == aiId:
			return _child as GraphNode
	return null


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		failCount += 1
		print("  FAIL  " + label)