@tool
extends VBoxContainer

## AI 行为图编辑器面板, 脚本内构建 UI, 不依赖 tscn.
## 支持新建 / 打开 / 保存 / 另存为新图 / 校验行为树, 导出到 Assets/Config/ai/ 目录.
## 界面不出现文件 ID / 节点 ID / 英文类型, 打开走顶栏一个图列表, 另存为新图在内存复制再保存.
## 插件只在编辑器内工作, 游戏运行时不会加载这里.
##
## 2026.11.15 可视化改版 (用户定案),
##   * 参数不再让用户手写 JSON, 每个条件 / 动作的参数由 paramSchema.json 生成中文控件;
##   * 黑板成为一页签, 变量可增删改 (变量名 / 中文名 / 类型 / 初值), 图中用到的键自动列出来;
##   * 顶栏图列表, "引用图", "指定 NPC / 技能 / 状态 / 物品 / 任务" 都按数据表显示中文名;
##   * 面板脚本不写死字段, 字段名 / 中文标签 / 默认值 / 取值来源都在参数表里.

const AI_DIR := "res://Assets/Config/ai"
## 参数表, 编辑器的唯一词表与字段来源; 运行时仍按英文键.
const BUSINESS_PATH := "res://Addons/AiGraph/businessConditions.json"
# 参数表文件路径
const SCHEMA_PATH := "res://Addons/AiGraph/paramSchema.json"
## 数据表目录, 下拉只读这些表, 显示中文名, 写回英文 id.
const DATA_DIR := "res://Assets/Config/data"
## 轨迹预设窗口, 只服务 "动作 -- 轨迹" 叶子. 打开一张以视野为参照的画布, 产出的路线写回节点.
const PATH_WINDOW := preload("res://Addons/AiGraph/PathPresetWindow.gd")
## 树形画布, 隐藏左右端口曲线, 改画底部到总线再到顶部的直角连线.
const TREE_GRAPH := preload("res://Addons/AiGraph/TreeGraph.gd")
## 角色范围名单（受控角色 / NPC / 怪 / 精英）与目标类别：从数据表汇总, 面板下拉的唯一来源.
const ROLE_SCOPE := preload("res://Assets/Scripts/AI/RoleScope.gd")
## 页签二与页签三的子面板脚本 (用户定案 2026.11.15, 两面板并入本面板页签, 不再注册独立 dock).
## 子面板保持独立脚本文件, 可被单独 new 供探针测试; 嵌入只加容器层, 不改其对外接口.
const EMOTION_PANEL_SCRIPT := preload("res://Addons/AiGraph/EmotionTuningPanel.gd")
# AI 运行参数子面板脚本
const SETTINGS_PANEL_SCRIPT := preload("res://Addons/AiGraph/AiSettingsPanel.gd")
## 行为树树形布局, 固定节点宽, 叶子间隔与层高, 父节点居中于子节点.
const BT_NODE_W := 200.0
# 兄弟子树之间的水平间距
const BT_H_GAP := 40.0
# 兜底节点的纵向行距
const BT_V_STEP := 160.0
## 卡片高度与层间空隙, 顺序类节点把子节点竖着排, 选择类节点把分支横着排.
const BT_NODE_H := 130.0
# 父节点与子节点行之间的竖直间距
const BT_V_GAP := 30.0

# 树形画布实例
var graph: GraphEdit = null
## 顶栏只有一个图列表, 选中即打开.
var treePicker: OptionButton = null
# 顶栏图列表前的文字标签
var treeLabel: Label = null
## 图列表当前填的是哪种模式; 模式变了才重扫目录, 普通选中不扫盘.
var pickerKind := ""
# 添加节点下拉, 列出可加的类型与条件
var addTypePicker: OptionButton = null
# 选中节点的类型下拉
var nodeTypePicker: OptionButton = null
## 节点类型的一句话说明 (来自参数表 nodeTypes[].desc, 只读).
var typeDescLabel: Label = null
## 当前节点, 按钮加固定高度列表 (可筛选, 可滚动), 不用记节点 ID.
var nodePicker: Button = null
# 定位节点弹窗
var nodePanel: PopupPanel = null
# 定位节点弹窗的筛选输入框
var nodeFilter: LineEdit = null
# 定位节点弹窗的节点列表
var nodeList: ItemList = null
## 类型区, 节点是什么类型, 以及一句类型说明 (常驻显示).
var structureBox: VBoxContainer = null
# 图名称输入框
var displayNameEdit: LineEdit = null
# 底部状态栏文字
var status: Label = null
# 通用消息弹窗
var message: AcceptDialog = null

# 当前图种类, 现在只有行为树
var kind := "behaviorTree"
## 这张图给谁用, npc / monster / bird / battle; 决定面板只列哪些动作与条件.
var unit := "daily"
## 有没有未保存的改动, 新建或打开另一张图前只在真的有未保存改动时才弹确认.
var dirty := false
# 当前图 id, 界面不显示
var treeId := "newBehaviorTree"
## 新图的 ID 是自动生成的 (界面不显示); 第一次保存时跟文件名对齐.
var treeIdAuto := false
# 图的中文显示名
var displayName := ""
# 当前图对应文件路径, 空表示未保存
var filePath := ""
# 节点表, 节点 id 到节点数据
var nodes: Dictionary = {}
# 连线表, 元素为 from 与 to 字典
var edges: Array = []
# 当前选中的节点 id
var selectedId := ""
## 当前选中的是回环引用节点时, 记录它指向的原状态; 删除时不许误删原状态.
var selectedRef := ""
## 轨迹预设窗口 (懒创建, 关掉不销毁, 下次打开沿用).
var pathWindow: Window = null
## 轨迹编辑窗口当前在编辑哪个节点, 选中切走就收起窗口, 避免 "保存到节点" 写错人.
var pathWindowNodeId := ""
## 侧栏的 "轨迹预设..." 按钮, 只属于 "动作 -- 轨迹" 叶子, 选中其他节点时隐藏.
var pathButton: Button = null
# 整理布局按钮
var tidyButton: Button = null
## 行为树布局, 自动树形整理; 用户手动拖过节点后改为保留手动位置, 点 "整理布局" 恢复自动.
var btManualLayout := false
# 程序性布局进行中, 位移不触发手动布局
var applyingBtLayout := false
## 卡片实测尺寸 (宽 x 高), 说明与摘要会换行, 固定 130 高会让上下两层叠在一起.
## 先按基准排一版, 下一帧量到真实尺寸后再排一次 (只对自动布局的图生效).
var btCardSizes: Dictionary = {}
# 实测重排的序号, 用于丢弃过期回调
var measureSeq := 0
## 拖动父节点时整棵子树跟随, 只有拖动开始到拖动结束之间才带动子树,
## 布局与重建这类程序性位移不会把子树一起搬走.
var dragActive := false
# 正在同步子树位移, 防止递归触发
var dragSyncing := false
# 上次记录的图节点坐标, 拖动时求差值
var lastOffsets: Dictionary = {}
## 拖动开始时被选中的节点 (GraphEdit 多选拖动会自己搬它们; 子树别重复搬).
var dragMulti: Dictionary = {}
## 参数表 (paramSchema.json), 只读一次, 整块 UI 都由它生成.
var schema: Dictionary = {}
# 参数表里的框架条件定义
var checkEntries: Array = []
## 业务条件节点 (在雨中 / 靠近主角 ...), 独立节点类型, 不走框架 checks 表.
var businessEntries: Array = []
# 业务条件 id 集合
var businessIds: Dictionary = {}
# 全部框架条件 id
var checkIds: Array = []
# 条件 id 到中文名
var checkLabels: Dictionary = {}
# 参数表里的动作定义
var actionEntries: Array = []
# 全部动作 id
var actionIds: Array = []
# 动作 id 到中文名
var kindLabels: Dictionary = {}
# 各类节点类型定义表
var nodeTypeEntries: Dictionary = {}
# 节点类型 id 到中文名
var typeLabels: Dictionary = {}
# 节点类型或动作的字段定义表
var nodeFields: Dictionary = {}
# 情绪事件 id 到中文名
var emotionEvents: Dictionary = {}
# 情绪 id 到中文名
var emotionNames: Dictionary = {}
## 技能标签的中文名 (参数表里 cast.tag 的 options 作为显示标签表, 选项本身来自 skills.json).
var skillTagLabels: Dictionary = {}
# 黑板变量的取值来源表, 如 target.npc 对应 npc
var bbValueSources: Dictionary = {}
# 黑板变量类型定义
var bbTypes: Array = []
# 系统键只读约定列表
var systemKeys: Array = []
# 已知变量键到中文名
var knownKeyNames: Dictionary = {}
## 数据表缓存 (npcs / skills / statuses / items / quests), 只读, 按文件名缓存.
var dataCache: Dictionary = {}
## 图列表的显示名缓存, id 到 name.
var treeMeta: Dictionary = {}
# 已缓存的图元信息对应的目录
var treeMetaDir := ""
## 本图的黑板变量表, [{key, name, type, default}]; 随图存进 JSON 的 blackboard.vars.
var blackboard: Array = []
## 侧栏动态参数区, 每次选中节点按参数表重建.
var paramsBox: VBoxContainer = null
## 兼容旧探针的指针, 当前生成的下拉与数值框 (不存在时为 null).
var btActionPicker: OptionButton = null
# 兼容旧探针的条件下拉指针
var whenPicker: OptionButton = null
# 兼容旧探针的引用图下拉指针
var graphPicker: OptionButton = null
## 程序化回填下拉与数值框时置真, 避免信号处理把自己刚写入的值又写一遍.
var structuredSyncing := false
## 顶栏的 "新建行为树" 按钮, 和打开另一张图时的确认框.
var newButton: Button = null
# 打开另一张图前的确认对话框
var confirmOpenGraph: ConfirmationDialog = null
# 图节点名到业务 id 的映射
var nameToId: Dictionary = {}
# 业务 id 到图节点名的映射
var idToName: Dictionary = {}
# 节点类型下拉的 id 列表
var typeValues: Array = []
# 添加节点下拉的 id 列表, 分组标题为空串
var addTypeValues: Array = []
# 导入图数据时产生的问题列表
var importIssues: Array = []
# 导入时计算临时摆位的行号
var layoutRow := 0
# 程序化设置图列表选中项时屏蔽信号
var suppressPicker := false
# AI 图目录, 测试可替换
var aiDir := AI_DIR
# 画布与侧栏的左右分栏
var split: HSplitContainer = null
# 左右分栏的宽度比例
var splitRatio := 0.66
## 用途下拉 (日常 / 战斗), 只决定编辑期能选哪些动作与条件, 运行时不读.
var unitPicker: OptionButton = null
# 显示本图被哪些单位使用的说明标签
var usageLabel: Label = null
# 用途定义列表
var unitTypes: Array = []
# 用途 id 到中文名
var unitLabels: Dictionary = {}
## 各用途共用的动作字段 (目前只有 NPC 的 hold).
var commonActionFields: Dictionary = {}
## 当前表单的下拉值表, 索引与下拉项一一对应 (按用途过滤后的列表).
var formActionIds: Array = []
# 当前表单可用的条件 id 列表
var formCheckIds: Array = []
## 状态动作列表, 当前正在编辑第几条, 属于哪个节点 (切节点归零).
## 状态条目编辑窗口, 侧栏太窄, 动作与条件下拉和参数放进独立窗口, 避免被挤出可视区.
## 当前参数表单正在写回第几条状态动作 (0 表示第一条; 非状态节点忽略).
## 条件组编辑上下文, 当前根条件, 正在编辑的叶子路径, 写回回调.
var condActive := false
# 正在编辑条件组的节点 id
var condOwner := ""
# 正在编辑条件组的节点类型
var condNodeType := ""
# 条件组根条件
var condRoot: Dictionary = {}
# 当前选中的叶子路径
var condPath: Array = []
# 把条件根写回节点的回调
var condWriter: Callable = Callable()
# 当前条件表单对应的条目下标
var condEntryIndex := -1
## 页签容器, 行为图 / 黑板 / 情绪调参 / AI 运行参数 (TabContainer, 页签标题取子节点名).
var tabs: TabContainer = null
## 页签一 "行为图" 的内容容器, 本面板原有全部 UI 都装在这里 (head / 工具栏 / 画布 / 侧栏 / 状态栏).
var graphPage: VBoxContainer = null
## 页签二 "黑板", 本图的变量表与图中已用键的清单.
var bbPage: VBoxContainer = null
# 黑板页签的变量列表容器
var bbList: VBoxContainer = null
## 黑板变量新增或编辑对话框.
var bbDialog: ConfirmationDialog = null
## 变量内部键 (界面不显示), 编辑时沿用原键, 新增时自动生成或沿用节点里的键.
var bbPendingKey := ""
# 对话框里的变量中文名输入框
var bbNameEdit: LineEdit = null
# 对话框里的变量类型下拉
var bbTypePicker: OptionButton = null
# 对话框里的初值控件容器
var bbDefaultBox: HBoxContainer = null
# 正在编辑的变量下标, 新增时为负值
var bbEditIndex := -1
## 嵌入的情绪调参页实例 (EmotionTuningPanel).
var emotionPanel: Control = null
## 嵌入的 AI 运行参数页实例 (aiSettingsPanel).
var settingsPanel: Control = null


# 面板就绪, 初始化尺寸并加载参数表与界面
func _ready() -> void:
	custom_minimum_size = Vector2(420, 360)
	EnsureSchema()
	BuildUi()
	RefreshTreePicker()
	OnNewBt()


## 画布快捷键, 按住 Ctrl 再按 0 适应窗口 (和常见编辑器一致).
## 只在鼠标悬停在面板上时吃键, 不抢编辑器全局快捷键.
func _shortcut_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not (event as InputEventKey).pressed:
		return
	# 类型收窄为按键事件
	var _keyEvent: InputEventKey = event
	if not _keyEvent.ctrl_pressed or _keyEvent.keycode != KEY_0:
		return
	if graph == null or not graph.is_visible_in_tree():
		return
	if not get_global_rect().has_point(get_global_mouse_position()):
		return
	FitGraphView()
	get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ 参数表 / 数据表

## 参数表只读一次, 失败时面板仍能开, 但下拉和字段为空 (状态栏会提示).
func EnsureSchema() -> void:
	if not schema.is_empty():
		return
	if not FileAccess.file_exists(SCHEMA_PATH):
		push_error("AI 参数表不存在：" + SCHEMA_PATH)
		return
	# JSON 解析器
	var _parser := JSON.new()
	if _parser.parse(FileAccess.get_file_as_string(SCHEMA_PATH)) != OK or not (_parser.data is Dictionary):
		push_error("AI 参数表解析失败：" + SCHEMA_PATH)
		return
	schema = _parser.data
	# 把参数表各部分拆到对应成员, 供后续表单与下拉使用
	checkEntries = AsArray(schema.get("checks", []))
	unitTypes = AsArray(schema.get("unitTypes", []))
	commonActionFields = AsDict(schema.get("commonActionFields", {}))
	actionEntries = AsArray(schema.get("actions", []))
	nodeTypeEntries = AsDict(schema.get("nodeTypes", {}))
	nodeFields = AsDict(schema.get("nodeFields", {}))
	# 读取情绪名与行为键等辅助表
	emotionEvents = AsDict(schema.get("emotionEvents", {}))
	emotionNames = AsDict(schema.get("emotionNames", {}))
	bbValueSources = AsDict(schema.get("bbValueSources", {}))
	bbTypes = AsArray(schema.get("bbTypes", []))
	systemKeys = AsArray(schema.get("systemKeys", []))
	knownKeyNames = AsDict(schema.get("knownKeyNames", {}))
	# 记录用途 id 与中文名
	for _entry in unitTypes:
		if _entry is Dictionary:
			unitLabels[str(_entry.get("id", ""))] = str(_entry.get("label", _entry.get("id", "")))
	# 记录条件 id 与中文名
	for _entry in checkEntries:
		if not (_entry is Dictionary):
			continue
		# 当前条件定义
		var _check: Dictionary = _entry
		# 条件 id
		var _id := str(_check.get("id", ""))
		if _id.is_empty():
			continue
		checkIds.append(_id)
		checkLabels[_id] = str(_check.get("label", _id))
	# 记录动作 id 与中文名
	for _entry in actionEntries:
		if not (_entry is Dictionary):
			continue
		# 当前动作定义
		var _action: Dictionary = _entry
		# 动作 id
		var _id := str(_action.get("id", ""))
		if _id.is_empty():
			continue
		# 2026.11.16, 编辑器只做行为树, 动作下拉就是全部可用动作 (含轨迹 path).
		actionIds.append(_id)
		kindLabels[_id] = str(_action.get("label", _id))
	# 取施法动作定义来读标签选项
	var _castEntry := SchemaAction("cast")
	# 找施法动作的标签字段
	for _field in AsArray(_castEntry.get("fields", [])):
		if _field is Dictionary and str((_field as Dictionary).get("key", "")) == "tag":
			# 记录标签值与中文名
			for _option in AsArray((_field as Dictionary).get("options", [])):
				if _option is Dictionary:
					skillTagLabels[str((_option as Dictionary).get("value", ""))] = str((_option as Dictionary).get("label", ""))
	# 记录各类节点的类型 id 与中文名
	for _typeKey in nodeTypeEntries.keys():
		# 该类的类型定义列表
		var _entries: Array = AsArray(nodeTypeEntries[_typeKey])
		# 逐个类型记录显示名
		for _entry in _entries:
			if _entry is Dictionary:
				# 类型 id
				var _typeId := str(_entry.get("id", ""))
				typeLabels[_typeId] = str(_entry.get("label", _typeId))
	LoadBusinessConditions()


## 业务条件, 属于这个游戏自己的判断, 登记成独立节点类型 (不是框架 checks 里的一条).
## 参数表不动; 以后加一个业务条件就是 businessConditions.json 加一条再加一个实现文件.
func LoadBusinessConditions() -> void:
	businessEntries = []
	businessIds = {}
	if not FileAccess.file_exists(BUSINESS_PATH):
		return
	# JSON 解析器
	var _parser := JSON.new()
	if _parser.parse(FileAccess.get_file_as_string(BUSINESS_PATH)) != OK or not (_parser.data is Dictionary):
		push_error("业务条件表解析失败：" + BUSINESS_PATH)
		return
	# 逐个读入业务条件节点
	for _entry in AsArray((_parser.data as Dictionary).get("nodes", [])):
		if not (_entry is Dictionary):
			continue
		# 业务条件定义
		var _node: Dictionary = _entry
		# 节点 id
		var _id := str(_node.get("id", ""))
		if _id.is_empty():
			continue
		businessEntries.append(_node)
		businessIds[_id] = true
		typeLabels[_id] = str(_node.get("label", _id))
		checkLabels[_id] = str(_node.get("label", _id))
		nodeFields[_id] = AsArray(_node.get("fields", []))
		# 行为树类型定义列表
		var _typeEntries: Array = nodeTypeEntries.get("behaviorTree", [])
		_typeEntries.append({
			"id": _id,
			"label": str(_node.get("label", _id)),
			"group": "业务条件",
			"desc": str(_node.get("desc", "")),
			"units": _node.get("units", []),
		})
		nodeTypeEntries["behaviorTree"] = _typeEntries


# 按 id 查条件定义, 包括业务条件
func SchemaCheck(checkId: String) -> Dictionary:
	# 先在框架条件表里找
	for _entry in checkEntries:
		if _entry is Dictionary and str(_entry.get("id", "")) == checkId:
			return _entry
	# 业务条件的叶子 (组合条件里) 也按 id 找得到, 字段与标签走它自己的登记.
	for _entry in businessEntries:
		if _entry is Dictionary and str((_entry as Dictionary).get("id", "")) == checkId:
			return _entry
	return {}


# 按 id 查动作定义
func SchemaAction(actionId: String) -> Dictionary:
	# 在动作表里找匹配项
	for _entry in actionEntries:
		if _entry is Dictionary and str(_entry.get("id", "")) == actionId:
			return _entry
	return {}


# 取某类节点的类型定义列表
func SchemaTypes(kind: String) -> Array:
	return AsArray(nodeTypeEntries.get(kind, []))


# 按类型名取中文显示名
func TypeLabel(typeName: String) -> String:
	return str(typeLabels.get(typeName, "未知类型"))


## 参数表里这个节点类型的说明 (没有就返回空串).
func TypeDesc(typeName: String) -> String:
	# 在当前类型表里按 id 找说明
	for _entry in SchemaTypes(kind):
		if _entry is Dictionary and str((_entry as Dictionary).get("id", "")) == typeName:
			return str((_entry as Dictionary).get("desc", ""))
	return ""


# 按动作 id 取中文名
func KindLabel(kind: String) -> String:
	return str(kindLabels.get(kind, "未知动作"))


# 按条件 id 取中文名
func CheckLabel(check: String) -> String:
	return str(checkLabels.get(check, "未知条件"))


# 按用途 id 取中文名
func UnitLabel(unitId: String) -> String:
	return str(unitLabels.get(unitId, unitId))


## 词条支持的用途; 空表示所有用途 (结构与黑板等通用词条).
func EntrySupports(entry: Dictionary, unitId: String) -> bool:
	# 词条限定支持的用途列表
	var _units := AsArray(entry.get("units", []))
	return _units.is_empty() or _units.has(unitId)


# 当前用途可用的条件定义, 含业务条件
func UnitCheckEntries() -> Array:
	# 过滤后的条件列表
	var _out: Array = []
	# 过滤框架条件表
	for _entry in checkEntries:
		if _entry is Dictionary and EntrySupports(_entry, unit):
			_out.append(_entry)
	# 业务条件 (businessConditions.json) 同样进 "检查条件" 下拉, 它们是条件叶子, 不是独立节点类型.
	for _entry in businessEntries:
		if _entry is Dictionary and EntrySupports(_entry, unit):
			_out.append(_entry)
	return _out


# 当前用途可用条件 id 列表
func UnitCheckIds() -> Array:
	# 条件 id 列表
	var _out: Array = []
	# 逐个取条件 id
	for _entry in UnitCheckEntries():
		_out.append(str((_entry as Dictionary).get("id", "")))
	return _out


# 当前用途可用的动作定义
func UnitActionEntries() -> Array:
	# 过滤后的动作列表
	var _out: Array = []
	# 过滤框架动作表
	for _entry in actionEntries:
		if not (_entry is Dictionary):
			continue
		if not EntrySupports(_entry, unit):
			continue
		_out.append(_entry)
	return _out


# 当前用途可用动作 id 列表
func UnitActionIds() -> Array:
	# 动作 id 列表
	var _out: Array = []
	# 逐个取动作 id
	for _entry in UnitActionEntries():
		_out.append(str((_entry as Dictionary).get("id", "")))
	return _out


## 当前用途的默认动作, 取用途词表里的第一个 (新建动作不必再猜某个动作所有用途都有).
func DefaultActionKind() -> String:
	# 当前用途可用动作 id
	var _ids := UnitActionIds()
	if _ids.is_empty():
		return str(actionIds[0]) if not actionIds.is_empty() else ""
	return str(_ids[0])


## 当前值不在过滤后的列表里时, 补到末尾 (保留原值, 校验会报 "不支持当前用途").
func IdsWithCurrent(ids: Array, current: String) -> Array:
	# 复制出的 id 列表
	var _out := ids.duplicate()
	if not current.is_empty() and not _out.has(current):
		_out.append(current)
	return _out


## 条件条目里第一个 value 字段 (条件值); 没有就是不带数值的条件.
func ValueFieldOf(check: Dictionary) -> Dictionary:
	# 在字段定义里找 value 字段
	for _field in AsArray(check.get("fields", [])):
		if _field is Dictionary and str((_field as Dictionary).get("key", "")) == "value":
			return _field
	return {}


# 取字段默认值, 数组给深拷贝
func FieldDefault(field: Dictionary) -> Variant:
	# 字段默认值原始值
	var _value: Variant = field.get("default", null)
	if _value is Array:
		return (_value as Array).duplicate(true)
	return _value


## 读数据表 (数组). 缓存按文件名, 不含界面状态.
func DataRows(fileName: String) -> Array:
	if dataCache.has(fileName):
		return dataCache[fileName]
	# 数据表文件路径
	var _path := DATA_DIR + "/" + fileName
	# 读入的行列表
	var _rows: Array = []
	if FileAccess.file_exists(_path):
		# JSON 解析器
		var _parser := JSON.new()
		if _parser.parse(FileAccess.get_file_as_string(_path)) == OK and _parser.data is Array:
			_rows = _parser.data
	dataCache[fileName] = _rows
	return _rows


# 人物下拉选项, 首项为留空
func NpcOptions() -> Array:
	# 人物选项结果
	var _out: Array = [{"value": "", "label": "（留空 = 最近任意）"}]
	# 遍历人物表生成选项
	for _row in DataRows("npcs.json"):
		if _row is Dictionary:
			var _key := ConstDefine.IdText((_row as Dictionary).get("id", ""))
			if _key.is_empty():
				continue
			_out.append({"value": _key, "label": str((_row as Dictionary).get("name", _key))})
	return _out


# 技能下拉选项, 首项为不指定
func SkillOptions() -> Array:
	# 技能选项结果
	var _out: Array = [{"value": "", "label": "（不指定）"}]
	# 遍历技能表生成选项
	for _row in DataRows("skills.json"):
		if _row is Dictionary and not IdText(_row.get("id", "")).is_empty():
			_out.append({"value": IdText(_row.get("id", "")), "label": str(_row.get("name", IdText(_row.get("id", ""))))})
	return _out


# 状态下拉选项, 首项为未选择
func StatusOptions() -> Array:
	# 状态选项结果
	var _out: Array = [{"value": "", "label": "（未选择）"}]
	# 遍历状态表生成选项
	for _row in DataRows("statuses.json"):
		if _row is Dictionary:
			# 状态身份键和运行时索引一致：tag 优先，其次名称，最后退回 id。
			var _key := str(_row.get("tag", "")).strip_edges()
			if _key.is_empty():
				_key = str(_row.get("name", "")).strip_edges()
			if _key.is_empty():
				_key = IdText(_row.get("id", ""))
			if _key.is_empty():
				continue
			_out.append({"value": _key, "label": str(_row.get("name", _key))})
	return _out


# 物品下拉选项, 首项为未选择
func ItemOptions() -> Array:
	# 物品选项结果
	var _out: Array = [{"value": "", "label": "（未选择）"}]
	# 遍历物品表生成选项
	for _row in DataRows("items.json"):
		if _row is Dictionary and not IdText(_row.get("id", "")).is_empty():
			_out.append({"value": IdText(_row.get("id", "")), "label": str(_row.get("name", IdText(_row.get("id", ""))))})
	return _out


# 任务下拉选项, 首项为未选择
func QuestOptions() -> Array:
	# 任务选项结果
	var _out: Array = [{"value": "", "label": "（未选择）"}]
	# 遍历任务表生成选项
	for _row in DataRows("quests.json"):
		if _row is Dictionary and not IdText(_row.get("id", "")).is_empty():
			_out.append({"value": IdText(_row.get("id", "")), "label": str(_row.get("name", IdText(_row.get("id", ""))))})
	return _out


## 情绪事件下拉, 选项来自数据表 emotions.json (数据编辑器加事件, 这里自动出现);
## 中文名来自参数表的 emotionEvents (缺名的显示 "未命名事件").
func EventOptions() -> Array:
	# 事件选项结果
	var _out: Array = []
	# 情绪表里的事件字典
	var _events := AsDict(DataDict("emotions.json").get("events", {}))
	# 未命名事件计数
	var _unnamed := 0
	# 每个事件生成一个选项
	for _eventId in _events.keys():
		# 事件 id
		var _id := str(_eventId)
		# 事件中文名
		var _label := str(emotionEvents.get(_id, "")).strip_edges()
		if _label.is_empty():
			_unnamed += 1
			_label = "未命名事件 %d" % _unnamed
		_out.append({"value": _id, "label": _label})
	if _out.is_empty():
		# 数据表缺失时的兜底, 仍然只给中文名, 不回到手填.
		for _key in emotionEvents.keys():
			_out.append({"value": str(_key), "label": str(emotionEvents[_key])})
	return _out


## 读数据表 (对象). 缓存按文件名, 不含界面状态.
func DataDict(fileName: String) -> Dictionary:
	# 字典缓存的键, 加前缀避免与数组缓存冲突
	var _cacheKey := "dict:" + fileName
	if dataCache.has(_cacheKey):
		return dataCache[_cacheKey]
	# 数据表文件路径
	var _path := DATA_DIR + "/" + fileName
	# 读入的字典
	var _out: Dictionary = {}
	if FileAccess.file_exists(_path):
		# JSON 解析器
		var _parser := JSON.new()
		if _parser.parse(FileAccess.get_file_as_string(_path)) == OK and _parser.data is Dictionary:
			_out = _parser.data
	dataCache[_cacheKey] = _out
	return _out


## 台词行下拉, 显示中文首句, 存稳定 ID; 数据来自 npcSpeech.json 顶层 lines.
func SpeechLineOptions() -> Array:
	# 台词选项结果
	var _out: Array = [{"value": "", "label": "（未选择台词）"}]
	# 对白表的 lines 字典
	var _lines := AsDict(DataDict("npcSpeech.json").get("lines", {}))
	# 每句台词生成一个选项
	for _rawId in _lines.keys():
		# 台词 id
		var _lineId := str(_rawId)
		# 台词记录
		var _row: Dictionary = AsDict(_lines[_rawId])
		# 台词首句预览
		var _preview := SpeechLinePreview(_row)
		_out.append({"value": _lineId, "label": _lineId + "：" + _preview})
	return _out


# 取台词第一句并截断为预览
func SpeechLinePreview(row: Dictionary) -> String:
	# 台词文本原始值, 可能是数组
	var _rawText: Variant = row.get("text", "")
	# 第一句文本
	var _first := ""
	if _rawText is Array and (_rawText as Array).size() > 0:
		_first = str((_rawText as Array)[0])
	else:
		_first = str(_rawText)
	_first = _first.strip_edges()
	if _first.length() > 18:
		_first = _first.substr(0, 18) + "…"
	return _first if not _first.is_empty() else "（无文本）"


## 知识类别下拉，选项来自 knowledge.json 的 types（id int + 中文名）。
func KnowledgeTypeOptions() -> Array:
	var _out: Array = [{"value": 0, "label": "（未选择知识类型）"}]
	for _raw in AsArray(DataDict("knowledge.json").get("types", [])):
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		var _typeId := int(_row.get("id", 0))
		if _typeId <= 0:
			continue
		_out.append({"value": _typeId, "label": str(_row.get("name", _typeId))})
	return _out


## 地点种类下拉, 选项来自地点库表 data/places.json 的 kinds; 留空表示按坐标点.
func PlaceOptions() -> Array:
	# 地点选项结果
	var _out: Array = [{"value": "", "label": "（留空 = 按坐标点）"}]
	# 逐个读地点库表的 kinds
	for _raw in AsArray(DataDict("places.json").get("kinds", [])):
		if _raw is Dictionary:
			# 当前地点种类 id
			var _kind := str((_raw as Dictionary).get("kind", "")).strip_edges()
			if not _kind.is_empty():
				_out.append({"value": _kind, "label": str((_raw as Dictionary).get("name", _kind))})
	return _out


# 关系轴下拉选项，来自关系规则表 valueAxes.json 的 axes
func RelationAxisOptions() -> Array:
	var _out: Array = [{"value": "", "label": "（未选择）"}]
	for _axisRaw in AxisIdsOf("valueAxes.json"):
		var _axisId := str(_axisRaw)
		_out.append({"value": _axisId, "label": AxisLabelOf("valueAxes.json", _axisId)})
	return _out


# 黑板变量下拉选项, 首项为未选择
func BbOptions() -> Array:
	# 变量选项结果
	var _out: Array = [{"value": "", "label": "（未选择）"}]
	# 遍历已登记变量生成选项
	for _varData in blackboard:
		if _varData is Dictionary:
			# 变量键
			var _key := str(_varData.get("key", ""))
			if _key.is_empty():
				continue
			_out.append({"value": _key, "label": BbDisplay(_varData)})
	return _out


# 黑板变量的显示名, 没有中文名给未命名变量
func BbDisplay(varData: Dictionary) -> String:
	# 变量中文名
	var _name := str(varData.get("name", "")).strip_edges()
	return _name if not _name.is_empty() else "未命名变量"


## 系统键的中文显示, emotion.angry 对应 愤怒 (情绪); target.npc 对应 社交目标.
func SystemKeyLabel(key: String) -> String:
	if key.begins_with("emotion."):
		# 去掉前缀后的情绪名
		var _emotion := key.trim_prefix("emotion.")
		return "%s（情绪）" % str(emotionNames.get(_emotion, _emotion))
	if key == "target.npc":
		return "社交目标"
	if key.begins_with("cd."):
		return "冷却键"
	# 关系值的中文名来自规则数据表
	if key.begins_with("relation."):
		var _relationAxis := key.trim_prefix("relation.")
		return "%s（对目标的关系）" % str(AxisLabelOf("valueAxes.json", _relationAxis))
	# 性格分的中文名来自性格库数据表
	if key.begins_with("personality."):
		var _axisId := int(str(key).trim_prefix("personality.").to_int())
		return "%s（性格）" % PersonalityAxisName(_axisId)
	return ""


## 黑板键的显示名, 已登记用中文名, 系统键用约定的中文, 其余回退英文键.
func BbKeyDisplay(key: String) -> String:
	# 按变量键查登记信息
	var _varData := BbVarOf(key)
	if not _varData.is_empty():
		return BbDisplay(_varData)
	# 系统键的约定中文名
	var _sysLabel := SystemKeyLabel(key)
	return _sysLabel if not _sysLabel.is_empty() else "未登记变量"


# 系统键候选项, 含全部情绪键与社交目标
func SystemKeyOptions() -> Array:
	# 候选项结果
	var _out: Array = []
	# 未命名情绪的计数
	var _unnamed := 0
	# 每个情绪生成一个系统键选项
	for _emotion in EmotionList():
		# 情绪 id 文本
		var _name := str(_emotion)
		# 情绪中文名, 空则编号占位
		var _label := str(emotionNames.get(_name, "")).strip_edges()
		if _label.is_empty():
			_unnamed += 1
			_label = "未命名情绪 %d" % _unnamed
		_out.append({"value": "emotion." + _name, "label": "%s（情绪）" % _label})
	_out.append({"value": "target.npc", "label": "社交目标"})
	# 关系库的轴来自规则数据表, 数据里加一条轴这里自动出现
	for _relationAxis in AxisIdsOf("valueAxes.json"):
		_out.append({"value": "relation." + str(_relationAxis),
			"label": "%s（对目标的关系）" % str(AxisLabelOf("valueAxes.json", str(_relationAxis)))})
	# 性格维度来自 personality.json
	for _rawAxis in PersonalityAxes():
		if not (_rawAxis is Dictionary):
			continue
		var _axisId := int((_rawAxis as Dictionary).get("id", 0))
		if _axisId <= 0:
			continue
		_out.append({"value": "personality." + str(_axisId),
			"label": "%s（性格）" % PersonalityAxisName(_axisId)})
	return _out


## 规则表(valueAxes.json)里的轴 id 列表, 按数据表顺序.
func AxisIdsOf(fileName: String) -> Array:
	# 规则表里的轴定义段
	var _axes: Variant = DataDict(fileName).get("axes", null)
	if not (_axes is Dictionary):
		return []
	return (_axes as Dictionary).keys()


## 规则表里某条轴的中文名, 没配回退轴 id.
func AxisLabelOf(fileName: String, axis: String) -> String:
	# 规则表里的轴定义段
	var _axes: Variant = DataDict(fileName).get("axes", null)
	if not (_axes is Dictionary) or not (_axes as Dictionary).has(axis):
		return axis
	# 该轴的定义
	var _def: Variant = (_axes as Dictionary)[axis]
	if _def is Dictionary:
		return str((_def as Dictionary).get("label", axis))
	return axis


## 情绪名单来自数据表 emotions.json (数据编辑器加情绪, 这里自动出现).
func EmotionList() -> Array:
	# 数据表里的情绪名单
	var _names := AsArray(DataDict("emotions.json").get("emotions", []))
	if _names.is_empty():
		return emotionNames.keys()
	return _names


## 性格库维度列表：来自 personality.json 的 axes（id int + name）.
func PersonalityAxes() -> Array:
	return AsArray(DataDict("personality.json").get("axes", []))


## 性格维度中文名，查不到回退 id 文本 .
func PersonalityAxisName(axisId: int) -> String:
	for _raw in PersonalityAxes():
		if _raw is Dictionary and int((_raw as Dictionary).get("id", 0)) == axisId:
			return str((_raw as Dictionary).get("name", str(axisId)))
	return str(axisId)


## 数值参数的分值引用下拉：只列当前可读镜像的分值键（情绪分 / 性格分），留空 = 用固定值 .
func ScoreRefOptions() -> Array:
	var _out: Array = [{"value": "", "label": "（不引用，用固定值）"}]
	for _raw in SystemKeyOptions():
		var _opt: Dictionary = _raw
		var _value := str(_opt.get("value", ""))
		if _value.begins_with("emotion.") or _value.begins_with("personality."):
			_out.append(_opt)
	return _out


## 技能标签下拉, 选项来自 skills.json 的 tags, 中文名来自参数表 (缺名显示未命名).
func SkillTagOptions() -> Array:
	# 选项结果, 首项为不按标签
	var _out: Array = [{"value": "", "label": "不按标签"}]
	# 已收集的标签集合
	var _seen := {"": true}
	# 未命名标签的计数
	var _unnamed := 0
	# 遍历技能表收集标签
	for _row in DataRows("skills.json"):
		if not (_row is Dictionary):
			continue
		# 遍历技能上的每个标签
		for _rawTag in AsArray((_row as Dictionary).get("tags", [])):
			# 标签值
			var _tag := str(_rawTag).strip_edges()
			if _tag.is_empty() or bool(_seen.get(_tag, false)):
				continue
			_seen[_tag] = true
			# 标签中文名
			var _label := str(skillTagLabels.get(_tag, "")).strip_edges()
			if _label.is_empty():
				_unnamed += 1
				_label = "未命名标签 %d" % _unnamed
			_out.append({"value": _tag, "label": _label})
	if _out.size() <= 1:
		# 数据表缺失时用参数表里的标签表兜底.
		for _tag in skillTagLabels.keys():
			if str(_tag).is_empty():
				continue
			_out.append({"value": str(_tag), "label": str(skillTagLabels[_tag])})
	return _out


# 按标签值取中文名, 找不到给未命名标签
func SkillTagLabel(tag: String) -> String:
	# 在标签选项里按值匹配
	for _option in SkillTagOptions():
		if _option is Dictionary and str((_option as Dictionary).get("value", "")) == tag:
			return str((_option as Dictionary).get("label", "未命名标签"))
	return "未命名标签"


## 可写的系统键, 情绪只能由情绪层写, 行为图里只有 "社交目标" 可以由 set 与 add 写.
func WritableSystemKeyOptions() -> Array:
	return [{"value": "target.npc", "label": "社交目标"}]


# 按变量键查登记记录, 没有返回空字典
func BbVarOf(key: String) -> Dictionary:
	# 遍历黑板变量表匹配键
	for _varData in blackboard:
		if _varData is Dictionary and str((_varData as Dictionary).get("key", "")) == key:
			return _varData
	return {}


# 按类型 id 取中文名, 找不到回退原 id
func BbTypeLabel(typeId: String) -> String:
	# 在类型定义里按 id 匹配
	for _entry in bbTypes:
		if _entry is Dictionary and str(_entry.get("id", "")) == typeId:
			return str(_entry.get("label", typeId))
	return typeId


## 顶栏图列表与 "引用图" 下拉, 显示图里的中文 name (缺名才回退 id).
## 图列表, 不展示子流程时只列能单独挂载的主 AI (子流程是别的图的阶段体, 不并列).
func TreeOptions(includeMeta := false, filterUnit := "", filterType := "",
		showType := true, includeSub := false) -> Array:
	EnsureTreeMeta(false)
	# 图选项结果
	var _out: Array = []
	# 显示名出现次数, 用于去重编号
	var _counts: Dictionary = {}
	# 遍历 AI 目录里的每张图
	for _treeId in ScanTrees():
		# 图 id 文本
		var _id := str(_treeId)
		# 图的元信息
		var _meta := AsDict(treeMeta.get(_id, {}))
		# 图的用途
		var _treeUnit := str(_meta.get("unit", ""))
		if not filterType.is_empty() and str(_meta.get("type", "behaviorTree")) != filterType:
			continue
		if not includeSub and bool(_meta.get("sub", false)):
			continue
		if not filterUnit.is_empty() and not _treeUnit.is_empty() and _treeUnit != filterUnit:
			continue
		# 图的显示名
		var _name := str(_meta.get("name", "")).strip_edges()
		if _name.is_empty():
			_name = "未命名图"
		# 是否子流程
		var _isSub := bool(_meta.get("sub", false))
		if _isSub and includeSub:
			# 子流程只出现在 "引用图" 这类列表里, 标出来, 免得被当成能单独挂载的 AI.
			_name = "%s（子流程）" % _name
		elif includeMeta:
			# 用途中文名
			var _unitText := UnitLabel(_treeUnit) if not _treeUnit.is_empty() else "未设置用途"
			# 名字本身就叫用途时 ("飞鸟" 加飞鸟) 不再叠一层括号, 免得出现 "飞鸟 (飞鸟)".
			if _name == _unitText:
				pass
			elif showType:
				_name = "行为树 · %s（%s）" % [_name, _unitText]
			else:
				_name = "%s（%s）" % [_name, _unitText]
		# 显示名去重, 重名时追加出现次数
		_counts[_name] = int(_counts.get(_name, 0)) + 1
		if int(_counts[_name]) > 1:
			_name = "%s %d" % [_name, int(_counts[_name])]
		_out.append({"value": _id, "label": _name})
	return _out


# 按图 id 取显示名, 没有给未命名图
func TreeDisplay(treeId: String) -> String:
	EnsureTreeMeta(false)
	# 图的元信息
	var _meta := AsDict(treeMeta.get(treeId, {}))
	# 图的显示名
	var _name := str(_meta.get("name", "")).strip_edges()
	return _name if not _name.is_empty() else "未命名图"


# 扫描 AI 目录并缓存每张图的元信息, 可按需强制重扫
func EnsureTreeMeta(force: bool) -> void:
	if treeMetaDir != aiDir:
		force = true
	if not force and not treeMeta.is_empty():
		return
	treeMeta.clear()
	treeMetaDir = aiDir
	# 遍历 AI 目录里的每张图
	for _treeId in ScanTrees():
		# 图 id 文本
		var _id := str(_treeId)
		# 图文件路径
		var _path := aiDir + "/" + _id + ".json"
		if not FileAccess.file_exists(_path):
			continue
		# JSON 解析器
		var _parser := JSON.new()
		if _parser.parse(FileAccess.get_file_as_string(_path)) == OK and _parser.data is Dictionary:
			# 解析出的图数据
			var _raw: Dictionary = _parser.data
			treeMeta[_id] = {
				"name": str(_raw.get("name", "")).strip_edges(),
				"desc": str(_raw.get("desc", "")).strip_edges(),
				"type": str(_raw.get("type", "behaviorTree")).strip_edges(),
				"unit": str(_raw.get("unit", "")).to_lower().strip_edges(),
				# 子流程, 只被别的图当阶段体引用, 不能单独挂给单位, 列表里不跟主 AI 并列.
				"sub": bool(_raw.get("sub", false)),
			}


# ------------------------------------------------------------------ UI

func BuildUi() -> void:
	# 四页签结构, 行为图 / 黑板 / 情绪调参 / AI 运行参数.
	tabs = TabContainer.new()
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.tab_changed.connect(OnTabChanged)
	add_child(tabs)
	graphPage = VBoxContainer.new()
	# 页签标题取子节点名; 非当前页签的内容隐藏但子面板照常存活.
	graphPage.name = "行为图"
	graphPage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	graphPage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_child(graphPage)
	BuildBlackboardPage()
	# 页签三嵌入情绪调参面板
	emotionPanel = EMOTION_PANEL_SCRIPT.new() as Control
	emotionPanel.name = "情绪调参"
	emotionPanel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	emotionPanel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_child(emotionPanel)
	# 页签四嵌入 AI 运行参数面板
	settingsPanel = SETTINGS_PANEL_SCRIPT.new() as Control
	settingsPanel.name = "AI 运行参数"
	settingsPanel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settingsPanel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_child(settingsPanel)

	# 面板大标题
	var _head := Label.new()
	# 标题带版本标记, 还显示旧标题就说明停靠面板还在跑旧脚本, 需要重载一次.
	# 2026.11.17 布局 v2, 并列横排与先后竖排 (旧脚本会把并列分支竖着排).
	_head.text = "AI 行为图编辑器（行为图 · 黑板 · 情绪调参 · AI 运行参数 四页签 · 布局v3 同级并排）"
	_head.add_theme_font_size_override("font_size", 18)
	graphPage.add_child(_head)

	# 顶部工具栏容器
	var _toolbar := HFlowContainer.new()
	_toolbar.add_theme_constant_override("h_separation", 6)
	_toolbar.add_theme_constant_override("v_separation", 4)
	graphPage.add_child(_toolbar)
	newButton = AddButton(_toolbar, "新建行为树", OnNewBt)
	AddButton(_toolbar, "保存", OnSave)
	AddButton(_toolbar, "另存为新图", OnSaveAs)
	AddButton(_toolbar, "校验", OnValidate)
	# 只保留一个图列表, 选中即打开.
	treeLabel = Label.new()
	treeLabel.text = "  行为树："
	_toolbar.add_child(treeLabel)
	treePicker = MakeGraphPicker("（选择行为树）")
	treePicker.item_selected.connect(func(index: int) -> void:
		OnGraphPickerSelected(treePicker, index))
	_toolbar.add_child(treePicker)
	AddButton(_toolbar, "刷新列表", RefreshTreePicker)

	# 节点操作工具栏容器
	var _nodeBar := HFlowContainer.new()
	_nodeBar.add_theme_constant_override("h_separation", 6)
	_nodeBar.add_theme_constant_override("v_separation", 4)
	graphPage.add_child(_nodeBar)
	# 添加节点下拉与节点操作按钮
	addTypePicker = OptionButton.new()
	addTypePicker.custom_minimum_size = Vector2(170, 0)
	_nodeBar.add_child(addTypePicker)
	AddButton(_nodeBar, "添加节点", OnAddNode)
	AddButton(_nodeBar, "删除选中", OnDeleteSelected)
	tidyButton = AddButton(_nodeBar, "整理布局", OnTidyLayout)
	tidyButton.tooltip_text = "按树形重新排列（会覆盖手动拖动）"
	# 适应窗口, 把整张图缩放到刚好装满可视区. 大树 (60 个以上节点) 不用再手动滚来滚去.
	var _fitButton := AddButton(_nodeBar, "适应窗口", OnFitView)
	_fitButton.tooltip_text = "缩放到能看见整张图（快捷键：Ctrl+0）"
	# 定位节点, 图很宽 (7 到 9 比 1), 卡片可能在屏幕外; 按名字找比平移快.
	nodePicker = AddButton(_nodeBar, "定位节点…", OpenNodePicker)
	nodePicker.tooltip_text = "按名字找到并选中一个节点（可筛选，可滚动）"

	# 画布与侧栏的左右分栏
	var _split := HSplitContainer.new()
	_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split.dragged.connect(OnSplitDragged)
	_split.resized.connect(ApplySplitRatio)
	split = _split
	graphPage.add_child(_split)

	graph = TREE_GRAPH.new() as GraphEdit
	graph.custom_minimum_size = Vector2(160, 200)
	graph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	graph.show_grid = true
	graph.snapping_enabled = true
	graph.snapping_distance = 20
	graph.connection_lines_curvature = 0.0
	graph.connection_lines_thickness = 0.0
	# 小地图, 图一宽 (monsterGuardBt 55 个节点横成一排) 就看不全, 右下角给一张全图缩略,
	# 点或拖缩略图能快速跳转, 缩到最小也不用瞎找.
	graph.minimap_enabled = true
	graph.minimap_size = Vector2(200, 140)
	graph.minimap_opacity = 0.85
	# 缩放范围放宽, 默认最小 0.25 对大图还是看不清全貌, 放到 0.1 能一屏看完再放大看细节.
	graph.zoom_min = 0.05
	graph.zoom_max = 2.5
	graph.end_node_move.connect(OnGraphEndMove)
	graph.begin_node_move.connect(OnGraphBeginMove)
	# 把画布的连线与选中信号接到面板处理函数
	graph.add_valid_connection_type(0, 0)
	graph.connection_request.connect(OnConnectionRequest)
	graph.disconnection_request.connect(OnDisconnectionRequest)
	graph.delete_nodes_request.connect(OnDeleteNodesRequest)
	graph.node_selected.connect(OnNodeSelected)
	graph.node_deselected.connect(OnNodeDeselected)
	_split.add_child(graph)

	# 侧栏滚动容器
	var _sideScroll := ScrollContainer.new()
	_sideScroll.custom_minimum_size = Vector2(230, 0)
	_sideScroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sideScroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split.add_child(_sideScroll)
	# 侧栏内容容器
	var _side := VBoxContainer.new()
	_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sideScroll.add_child(_side)

	_side.add_child(MakeLabel("图名称"))
	displayNameEdit = LineEdit.new()
	displayNameEdit.text_changed.connect(OnDisplayNameChanged)
	_side.add_child(displayNameEdit)
	_side.add_child(MakeLabel("用途（决定可用动作/条件）"))
	unitPicker = OptionButton.new()
	unitPicker.fit_to_longest_item = false
	unitPicker.clip_text = true
	# 每个用途生成下拉项
	for _entry in unitTypes:
		if _entry is Dictionary:
			unitPicker.add_item(str(_entry.get("label", _entry.get("id", ""))))
			unitPicker.set_item_metadata(unitPicker.item_count - 1, str(_entry.get("id", "")))
	unitPicker.item_selected.connect(OnUnitChanged)
	_side.add_child(unitPicker)
	# 用途使用情况标签
	usageLabel = Label.new()
	usageLabel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	usageLabel.modulate = Color(0.72, 0.82, 0.95)
	_side.add_child(usageLabel)

	# 分隔线
	var _divider := HSeparator.new()
	_side.add_child(_divider)
	# 节点属性标题
	var _nodeTitle := Label.new()
	_nodeTitle.text = "节点属性"
	_side.add_child(_nodeTitle)
	# 类型直接摆在节点属性最上面, 先看清这是什么节点, 再看它在做什么.
	structureBox = VBoxContainer.new()
	structureBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side.add_child(structureBox)
	structureBox.add_child(MakeLabel("类型"))
	nodeTypePicker = OptionButton.new()
	nodeTypePicker.fit_to_longest_item = false
	nodeTypePicker.clip_text = true
	# 类型下拉即时生效, 选中即转换节点, 属性按新类型重置, 画布与按钮一起跟上.
	nodeTypePicker.item_selected.connect(OnNodeTypeChanged)
	structureBox.add_child(nodeTypePicker)
	# 类型说明, 选中节点就把 "顺序 / 选择 / 条件..." 这类节点类型是干什么的写在下面,
	# 和下面那个 "说明" 框 (这个节点自己的话) 分开, 避免只看到一个类型名猜用途.
	typeDescLabel = Label.new()
	typeDescLabel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	typeDescLabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	typeDescLabel.add_theme_font_size_override("font_size", 11)
	typeDescLabel.modulate = Color(0.72, 0.76, 0.82)
	structureBox.add_child(typeDescLabel)
	# 节点清单不是节点属性, 放到画布工具栏的 "定位节点" 里, 侧栏只留这个节点自己的设置.
	nodePanel = PopupPanel.new()
	# 弹窗背景给个实心底, 主题里没有 PopupPanel 的 panel 样式, 不铺就是透明的.
	var _popStyle := StyleBoxFlat.new()
	_popStyle.bg_color = Color(0.10, 0.12, 0.15)
	_popStyle.border_color = Color(0.42, 0.47, 0.55)
	_popStyle.set_border_width_all(1)
	_popStyle.set_corner_radius_all(4)
	_popStyle.set_content_margin_all(8)
	nodePanel.add_theme_stylebox_override("panel", _popStyle)
	add_child(nodePanel)
	# 弹窗内容容器
	var _nodeBox := VBoxContainer.new()
	_nodeBox.custom_minimum_size = Vector2(360, 420)
	nodePanel.add_child(_nodeBox)
	nodeFilter = LineEdit.new()
	nodeFilter.placeholder_text = "筛选：输入节点名里的字"
	nodeFilter.text_changed.connect(func(_text: String) -> void: FillNodePickerList())
	_nodeBox.add_child(nodeFilter)
	# 节点清单列表, 双击选中节点
	nodeList = ItemList.new()
	nodeList.custom_minimum_size = Vector2(360, 340)
	nodeList.max_columns = 1
	nodeList.item_activated.connect(OnNodeListActivated)
	_nodeBox.add_child(nodeList)

	paramsBox = VBoxContainer.new()
	paramsBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side.add_child(paramsBox)
	# 轨迹编辑面板是 "动作 -- 轨迹" 叶子的专属功能, 默认隐藏, 选中它才出现.
	pathButton = AddButton(_side, "轨迹编辑面板…", OnOpenPathPreset)
	pathButton.visible = false


	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.modulate = Color(0.75, 0.85, 0.95)
	graphPage.add_child(status)

	message = AcceptDialog.new()
	message.title = "AI 行为图"
	graphPage.add_child(message)


	confirmOpenGraph = ConfirmationDialog.new()
	confirmOpenGraph.title = "打开另一张图"
	confirmOpenGraph.ok_button_text = "放弃改动并打开"
	confirmOpenGraph.cancel_button_text = "取消"
	confirmOpenGraph.confirmed.connect(OnOpenGraphConfirmed)
	confirmOpenGraph.canceled.connect(SyncTreePicker)
	confirmOpenGraph.close_requested.connect(SyncTreePicker)
	graphPage.add_child(confirmOpenGraph)

	RefreshVisibility()
	RefreshTypeOptions()
	RefreshAddTypes()
	BuildBbDialog()
	# 底部留白占位
	var _tail := Control.new()
	_tail.custom_minimum_size = Vector2(0, 14)
	_tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	graphPage.add_child(_tail)


# 创建按钮并挂到父节点, 绑定回调
func AddButton(parent: Node, text: String, callback: Callable) -> Button:
	# 新建按钮
	var _button := Button.new()
	_button.text = text
	_button.pressed.connect(callback)
	parent.add_child(_button)
	return _button


# 创建自动换行的标签
func MakeLabel(text: String) -> Label:
	# 新建标签
	var _label := Label.new()
	_label.text = text
	# 侧栏窄, 长中文标签自动换行, 别把控件挤出可视区.
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return _label


## 顶栏图列表, 第一项是占位, 选中真实项即打开.
func MakeGraphPicker(placeholder: String) -> OptionButton:
	# 新建图选择下拉
	var _picker := OptionButton.new()
	_picker.custom_minimum_size = Vector2(180, 0)
	_picker.clip_text = true
	_picker.tooltip_text = "选中即打开"
	_picker.add_item(placeholder)
	_picker.set_item_metadata(0, "")
	_picker.select(0)
	return _picker


# 切到黑板页时刷新变量表
func OnTabChanged(tab: int) -> void:
	if bbPage != null and tab == bbPage.get_index():
		RefreshBlackboardPage()


# ------------------------------------------------------------------ 黑板页签

func BuildBlackboardPage() -> void:
	bbPage = VBoxContainer.new()
	bbPage.name = "黑板"
	bbPage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bbPage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_child(bbPage)

	# 黑板页标题
	var _head := Label.new()
	_head.text = "本图的黑板变量"
	_head.add_theme_font_size_override("font_size", 16)
	bbPage.add_child(_head)
	# 黑板页说明文字
	var _desc := Label.new()
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.modulate = Color(0.75, 0.85, 0.95)
	_desc.text = "每个单位第一次跑这张图时，按这里的初值把变量补进它的黑板；之后由「写变量 / 累加变量」动作与执行器改写。"
	_desc.text += "\n情绪值由情绪层写入，行为图只读；「社交目标」是挑衅 / 安抚的默认目标。"
	bbPage.add_child(_desc)

	# 黑板页按钮行容器
	var _buttons := HFlowContainer.new()
	_buttons.add_theme_constant_override("h_separation", 6)
	bbPage.add_child(_buttons)
	AddButton(_buttons, "＋ 新增变量", func() -> void: OpenBbDialog(-1, ""))
	AddButton(_buttons, "从图中收集未登记变量", CollectBbKeys)
	AddButton(_buttons, "刷新", RefreshBlackboardPage)

	# 变量表滚动容器
	var _scroll := ScrollContainer.new()
	# 变量表列多, 停靠面板窄时允许横向滚动, 别把 "编辑 / 删除" 挤出屏幕.
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bbPage.add_child(_scroll)
	bbList = VBoxContainer.new()
	bbList.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bbList.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.add_child(bbList)

	BuildBbDialog()


# 构建黑板变量编辑对话框, 只建一次
func BuildBbDialog() -> void:
	if bbDialog != null:
		return
	bbDialog = ConfirmationDialog.new()
	bbDialog.title = "黑板变量"
	bbDialog.ok_button_text = "保存"
	bbDialog.cancel_button_text = "取消"
	bbDialog.confirmed.connect(OnBbDialogConfirmed)
	add_child(bbDialog)
	# 对话框内容容器
	var _box := VBoxContainer.new()
	_box.custom_minimum_size = Vector2(360, 0)
	bbDialog.add_child(_box)
	_box.add_child(MakeLabel("变量名（中文）"))
	bbNameEdit = LineEdit.new()
	_box.add_child(bbNameEdit)
	_box.add_child(MakeLabel("类型"))
	bbTypePicker = OptionButton.new()
	# 每种变量类型生成下拉项
	for _entry in bbTypes:
		if _entry is Dictionary:
			bbTypePicker.add_item(str(_entry.get("label", _entry.get("id", ""))))
			bbTypePicker.set_item_metadata(bbTypePicker.item_count - 1, str(_entry.get("id", "")))
	bbTypePicker.item_selected.connect(OnBbTypeChanged)
	_box.add_child(bbTypePicker)
	_box.add_child(MakeLabel("初值（单位第一次跑这张图时补进黑板）"))
	bbDefaultBox = HBoxContainer.new()
	_box.add_child(bbDefaultBox)


# 取黑板变量对话框当前选中的类型 id
func BbTypeId() -> String:
	if bbTypePicker == null or bbTypePicker.selected < 0:
		return "number"
	return str(bbTypePicker.get_item_metadata(bbTypePicker.selected))


# 打开黑板变量对话框, 编辑已有项或按预填键新增
func OpenBbDialog(index: int, prefillKey: String) -> void:
	if bbDialog == null:
		return
	bbEditIndex = index
	# 正在编辑的变量记录, 新增时为空
	var _varData: Dictionary = {}
	if index >= 0 and index < blackboard.size() and blackboard[index] is Dictionary:
		_varData = blackboard[index]
	bbPendingKey = str(_varData.get("key", ""))
	if bbPendingKey.is_empty():
		# 从节点参数里点新增按钮, 沿用节点当前的键, 登记后原来的引用直接生效.
		bbPendingKey = prefillKey.strip_edges()
	if bbPendingKey.is_empty():
		bbPendingKey = NewBbKey()
	# 预填的中文名
	var _prefillName := str(_varData.get("name", "")).strip_edges()
	if _prefillName.is_empty():
		_prefillName = str(knownKeyNames.get(prefillKey, "")).strip_edges()
	if _prefillName.is_empty():
		_prefillName = UniqueBbName("变量")
	bbNameEdit.text = _prefillName
	# 变量类型 id
	var _typeId := str(_varData.get("type", "number"))
	# 类型下拉里匹配到的下标
	var _typeIndex := 0
	# 在类型下拉里找当前类型
	for _i in range(bbTypePicker.item_count):
		if str(bbTypePicker.get_item_metadata(_i)) == _typeId:
			_typeIndex = _i
			break
	bbTypePicker.select(_typeIndex)
	RebuildBbDefault(_varData.get("default", BbTypeDefault(_typeId)))
	bbDialog.popup_centered(Vector2i(420, 300))


# 生成未占用的变量键, var1 var2 依次尝试
func NewBbKey() -> String:
	# 尝试的序号
	var _counter := 1
	while true:
		# 候选键名
		var _candidate := "var%d" % _counter
		# 候选键是否已被占用
		var _used := false
		# 遍历已登记变量查重
		for _varData in blackboard:
			if _varData is Dictionary and str((_varData as Dictionary).get("key", "")) == _candidate:
				_used = true
				break
		if not _used:
			return _candidate
		_counter += 1
	return "var1"


# 生成不重名的变量中文名, 冲突时追加序号
func UniqueBbName(base: String) -> String:
	# 候选中文名
	var _name := base
	# 冲突时追加的序号
	var _counter := 2
	while true:
		# 候选名是否已被占用
		var _used := false
		# 遍历已登记变量查重
		for _varData in blackboard:
			if _varData is Dictionary and str((_varData as Dictionary).get("name", "")) == _name:
				_used = true
				break
		if not _used:
			return _name
		_name = "%s %d" % [base, _counter]
		_counter += 1
	return _name


# 按类型 id 给默认值, 文本空串布尔假其余 0
func BbTypeDefault(typeId: String) -> Variant:
	match typeId:
		"string":
			return ""
		"bool":
			return false
		_:
			return 0


# 变量类型切换时重建初值控件
func OnBbTypeChanged(_index: int) -> void:
	RebuildBbDefault(BbTypeDefault(BbTypeId()))


## 初值控件跟着类型走, 数值 SpinBox / 文本 LineEdit / 开关 CheckButton.
func RebuildBbDefault(value: Variant) -> void:
	# 清空旧的初值控件
	for _child in bbDefaultBox.get_children():
		bbDefaultBox.remove_child(_child)
		_child.queue_free()
	match BbTypeId():
		"string":
			# 文本型初值输入框
			var _edit := LineEdit.new()
			_edit.text = str(value)
			bbDefaultBox.add_child(_edit)
		"bool":
			# 布尔型初值开关
			var _check := CheckButton.new()
			_check.button_pressed = bool(value)
			bbDefaultBox.add_child(_check)
		_:
			# 数值型初值步进框
			var _spin := SpinBox.new()
			_spin.min_value = -1000000
			_spin.max_value = 1000000
			_spin.step = 1
			_spin.value = float(value) if (value is int or value is float) else 0
			bbDefaultBox.add_child(_spin)


# 从默认值控件读取当前值, 控件异常时回退类型零值
func BbDefaultValue() -> Variant:
	if bbDefaultBox == null or bbDefaultBox.get_child_count() == 0:
		return BbTypeDefault(BbTypeId())
	# 默认值区第一个控件
	var _control := bbDefaultBox.get_child(0)
	if _control is SpinBox:
		return int(round((_control as SpinBox).value))
	if _control is CheckButton:
		return bool((_control as CheckButton).button_pressed)
	if _control is LineEdit:
		return str((_control as LineEdit).text)
	return BbTypeDefault(BbTypeId())


# 黑板变量对话框确认, 校验后新增或覆盖变量
func OnBbDialogConfirmed() -> void:
	# 变量内部键, 空则自动生成
	var _key := bbPendingKey.strip_edges()
	if _key.is_empty():
		_key = NewBbKey()
	if _key.begins_with("emotion.") or _key.begins_with("cd."):
		SetStatus("情绪值由情绪层写，冷却标记由冷却节点写，不能登记成用户变量。")
		return
	# 变量中文名, 空则生成不重名默认名
	var _name := bbNameEdit.text.strip_edges()
	if _name.is_empty():
		_name = UniqueBbName("变量")
	# 查重已有变量的中文名
	for _i in range(blackboard.size()):
		if _i == bbEditIndex:
			continue
		if str((blackboard[_i] as Dictionary).get("name", "")) == _name:
			SetStatus("这个中文名已经用过，换一个。")
			return
	# 组装新的变量记录
	var _varData := {
		"key": _key,
		"name": _name,
		"type": BbTypeId(),
		"default": BbDefaultValue(),
	}
	# 覆盖正在编辑的旧变量或追加新变量
	if bbEditIndex >= 0 and bbEditIndex < blackboard.size():
		blackboard[bbEditIndex] = _varData
	else:
		blackboard.append(_varData)
	MarkDirty()
	RefreshBlackboardPage()
	if not selectedId.is_empty() and nodes.has(selectedId):
		LoadNodeIntoSidebar(selectedId)
	SetStatus("黑板变量已保存：" + BbDisplay(_varData))


# 重建黑板页签的已登记变量表与未登记键列表
func RefreshBlackboardPage() -> void:
	if bbList == null:
		return
	# 清空旧的列表项
	for _child in bbList.get_children():
		bbList.remove_child(_child)
		_child.queue_free()
	# 图里已使用的黑板键
	var _used := UsedBbKeys()
	if blackboard.is_empty() and _used.is_empty():
		# 空状态提示标签
		var _empty := Label.new()
		_empty.text = "图中还没有用到黑板变量。点「＋ 新增变量」先定变量，再在节点参数里选它。"
		_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bbList.add_child(_empty)
	# 表头行
	var _header := HBoxContainer.new()
	bbList.add_child(_header)
	_header.add_child(BbCell("变量名", 160))
	_header.add_child(BbCell("类型", 70))
	_header.add_child(BbCell("初值", 110))
	_header.add_child(BbCell("使用处", 0))
	# 每个已登记变量生成一行
	for _i in range(blackboard.size()):
		# 当前变量记录
		var _varData: Dictionary = blackboard[_i]
		# 当前变量行容器
		var _row := HBoxContainer.new()
		bbList.add_child(_row)
		# 变量键
		var _key := str(_varData.get("key", ""))
		_row.add_child(BbCell(BbDisplay(_varData), 160))
		_row.add_child(BbCell(BbTypeLabel(str(_varData.get("type", "number"))), 70))
		_row.add_child(BbCell(FormatBbDefault(_varData.get("default", "")), 110))
		_row.add_child(BbCell(UsageText(_used.get(_key, [])), 0))
		# 编辑按钮
		var _editButton := Button.new()
		_editButton.text = "编辑"
		# 闭包捕获的变量下标
		var _index := _i
		_editButton.pressed.connect(func() -> void: OpenBbDialog(_index, ""))
		_row.add_child(_editButton)
		# 删除按钮
		var _delButton := Button.new()
		_delButton.text = "删除"
		# 闭包捕获的变量键
		var _delKey := _key
		_delButton.pressed.connect(func() -> void: DeleteBbVar(_delKey))
		_row.add_child(_delButton)
	# 图中已用但没登记的键, 亮出来; 系统键只展示, 普通键可一键登记.
	var _undeclaredIndex := 0
	# 列出图中用到但未登记的键
	for _key in _used.keys():
		if not BbVarOf(str(_key)).is_empty():
			continue
		# 键名文本
		var _keyText := str(_key)
		# 系统键显示名
		var _sysLabel := SystemKeyLabel(_keyText)
		# 行首显示名
		var _displayName := _sysLabel
		if _displayName.is_empty():
			_undeclaredIndex += 1
			_displayName = "未登记变量 %d" % _undeclaredIndex
		# 未登记键行容器
		var _row := HBoxContainer.new()
		bbList.add_child(_row)
		# 行首名称标签
		var _nameCell := BbCell(_displayName, 160)
		_nameCell.modulate = Color(0.72, 0.82, 0.95) if not _sysLabel.is_empty() else Color(1.0, 0.75, 0.45)
		_row.add_child(_nameCell)
		_row.add_child(BbCell("系统键" if not _sysLabel.is_empty() else "—", 70))
		_row.add_child(BbCell("—", 110))
		_row.add_child(BbCell(UsageText(_used[_key]), 0))
		if _sysLabel.is_empty():
			# 一键登记按钮
			var _addButton := Button.new()
			_addButton.text = "登记"
			_addButton.pressed.connect(func() -> void: OpenBbDialog(-1, _keyText))
			_row.add_child(_addButton)
	# 分隔线
	var _sep := HSeparator.new()
	bbList.add_child(_sep)
	# 系统键标题
	var _sysTitle := Label.new()
	_sysTitle.text = "系统键（只读约定）"
	bbList.add_child(_sysTitle)
	# 逐条列出系统键约定
	for _entry in systemKeys:
		if _entry is Dictionary:
			# 单条系统键说明标签
			var _line := Label.new()
			_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_line.text = "· " + str(_entry.get("label", ""))
			_line.modulate = Color(0.72, 0.78, 0.88)
			bbList.add_child(_line)
	# 情绪对白提示标签
	var _emotionHint := Label.new()
	_emotionHint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# 情绪中文名列表
	var _emotionParts: Array = []
	# 收集所有情绪中文名
	for _emotion in emotionNames.keys():
		_emotionParts.append(str(emotionNames[_emotion]))
	_emotionHint.text = "对白可按情绪区分：" + " / ".join(_emotionParts) + "（在内容数据中配置）"
	_emotionHint.modulate = Color(0.72, 0.78, 0.88)
	bbList.add_child(_emotionHint)


# 表格单元标签, 过宽省略显示
func BbCell(text: String, minWidth: int) -> Label:
	# 新建单元标签
	var _label := Label.new()
	_label.text = text
	_label.clip_text = true
	_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if minWidth > 0:
		_label.custom_minimum_size = Vector2(minWidth, 0)
	else:
		_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return _label


# 黑板初值的显示文本, 布尔转开或关
func FormatBbDefault(value: Variant) -> String:
	if value is bool:
		return "开" if bool(value) else "关"
	return str(value)


# 把使用处节点列表压成简短文本, 超过三个用省略号
func UsageText(nodeIds: Variant) -> String:
	if not (nodeIds is Array) or (nodeIds as Array).is_empty():
		return "未使用"
	# 使用处节点 id 列表
	var _ids: Array = nodeIds
	# 节点显示名表
	var _labels := NodeLabels()
	# 使用处显示名列表
	var _names: Array = []
	# 把每个使用处换成中文显示名
	for _nodeId in _ids:
		_names.append(str(_labels.get(str(_nodeId), NodeDisplay(str(_nodeId)))))
	if _names.size() <= 3:
		return "%d 处（%s）" % [_names.size(), " / ".join(_names)]
	return "%d 处（%s…）" % [_names.size(), " / ".join(_names.slice(0, 3))]


## 扫描图里所有读写黑板的地方, 返回 key 到节点 id 列表的映射.
func UsedBbKeys() -> Dictionary:
	# 已使用键到节点列表的映射
	var _used: Dictionary = {}
	# 遍历节点收集黑板读写键
	for _nodeId in nodes.keys():
		# 节点数据
		var _nodeData: Dictionary = nodes[_nodeId]
		# 节点类型
		var _nodeType := str(_nodeData.get("type", ""))
		# 节点属性
		var _props := AsDict(_nodeData.get("props", {}))
		# 本节点用到的黑板键
		var _key := ""
		if _nodeType == "condition":
			CollectBbCondKeys(_props, _used, str(_nodeId))
		# 动作类节点收集写变量与社交目标
		elif _nodeType == "action":
			if IsBlackboardWrite(_props):
				_key = str(_props.get("key", ""))
			elif IsSocialAction(_props) and str(_props.get("target", "")).is_empty():
				_key = "target.npc"
		TrackBbUse(_used, _key, str(_nodeId))
	return _used


## 组合条件里也把 bb 键找出来 (all / any / not 递归), 黑板页签才看得到全貌.
func CollectBbCondKeys(cond: Variant, used: Dictionary, nodeId: String) -> void:
	if cond is Array:
		# 数组条件逐项递归收集
		for _entry in cond:
			CollectBbCondKeys(_entry, used, nodeId)
		return
	if not (cond is Dictionary):
		return
	# 条件字典引用
	var _d: Dictionary = cond
	# 检查 all 与 any 包装里的子条件
	for _wrapper in ["all", "any"]:
		if _d.get(_wrapper) is Array:
			# 递归收集包装下的子项
			for _entry in _d[_wrapper]:
				CollectBbCondKeys(_entry, used, nodeId)
	if _d.has("not"):
		CollectBbCondKeys(_d.get("not"), used, nodeId)
	if str(_d.get("left", "")) == "bb":
		TrackBbUse(used, str(_d.get("key", "")), nodeId)


# 把某个黑板键的使用记录追加到节点列表
func TrackBbUse(used: Dictionary, key: String, nodeId: String) -> void:
	if key.is_empty():
		return
	if not used.has(key):
		used[key] = []
	if not (used[key] as Array).has(nodeId):
		(used[key] as Array).append(nodeId)


# 判断动作属性是否写黑板
func IsBlackboardWrite(props: Dictionary) -> bool:
	# 动作类型
	var _kind := str(props.get("action", ""))
	return _kind == "set" or _kind == "add"


# 判断动作属性是否社交类动作
func IsSocialAction(props: Dictionary) -> bool:
	# 动作类型
	var _kind := str(props.get("action", ""))
	return _kind == "provoke" or _kind == "soothe"


## 从图里收集未登记的键, 类型按 set 写入值推断 (文本或数值), 默认值给类型零值.
func CollectBbKeys() -> void:
	# 图里已使用的黑板键
	var _used := UsedBbKeys()
	# 本次新登记的变量数量
	var _added := 0
	# 逐个处理未登记的普通键
	for _key in _used.keys():
		# 键名文本
		var _keyText := str(_key)
		if not BbVarOf(_keyText).is_empty():
			continue
		# 系统键 (情绪镜像 / 社交目标 / 冷却时间戳) 不登记成用户变量.
		if _keyText.begins_with("emotion.") or _keyText.begins_with("cd.") or _keyText == "target.npc":
			continue
		# 推断出的变量类型
		var _typeId := InferBbType(_keyText)
		# 变量中文名初值
		var _displayName := str(knownKeyNames.get(_keyText, "")).strip_edges()
		if _displayName.is_empty():
			_displayName = UniqueBbName("变量")
		# 追加未登记变量, 默认值按推断类型取零值
		blackboard.append({
			"key": _keyText,
			"name": _displayName,
			"type": _typeId,
			"default": BbTypeDefault(_typeId),
		})
		_added += 1
	# 按变量键排序后刷新黑板页与状态栏
	blackboard.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("key", "")) < str(b.get("key", "")))
	if _added > 0:
		MarkDirty()
	RefreshBlackboardPage()
	SetStatus("已登记 %d 个黑板变量。" % _added)


# 按写值动作的 value 类型推断黑板变量类型
func InferBbType(key: String) -> String:
	# 是否已判定为文本类型
	var _isText := key == "target.npc"
	# 遍历节点找写这个键的动作
	for _nodeId in nodes.keys():
		# 节点数据
		var _nodeData: Dictionary = nodes[_nodeId]
		# 节点属性
		var _props := AsDict(_nodeData.get("props", {}))
		# 待检查的属性列表
		var _entries: Array = [_props]
		# 检查属性里的写值类型
		for _entry in _entries:
			if not (_entry is Dictionary):
				continue
			if IsBlackboardWrite(_entry) and str((_entry as Dictionary).get("key", "")) == key:
				# 写值动作的 value 值
				var _value: Variant = (_entry as Dictionary).get("value", 0)
				if _value is String:
					_isText = true
				elif _value is bool:
					return "bool"
	return "string" if _isText else "number"


# 删除指定黑板变量并刷新黑板页与侧栏
func DeleteBbVar(key: String) -> void:
	# 变量登记信息
	var _varData := BbVarOf(key)
	# 用于状态提示的变量显示名
	var _label := BbDisplay(_varData) if not _varData.is_empty() else "未登记变量"
	# 倒序删除匹配的变量记录
	for _i in range(blackboard.size() - 1, -1, -1):
		if str((blackboard[_i] as Dictionary).get("key", "")) == key:
			blackboard.remove_at(_i)
	MarkDirty()
	RefreshBlackboardPage()
	if not selectedId.is_empty() and nodes.has(selectedId):
		LoadNodeIntoSidebar(selectedId)
	SetStatus("已删除黑板变量：" + _label)


# ------------------------------------------------------------------ 布局 / 模式

func OnSplitDragged(offset: int) -> void:
	if split == null or split.size.x <= 1.0:
		return
	splitRatio = clampf(float(offset) / split.size.x, 0.15, 0.85)


# 把分隔比例应用到左右分栏
func ApplySplitRatio() -> void:
	if split == null:
		return
	# 分栏总宽度
	var _total := split.size.x
	if _total <= 1.0:
		return
	split.split_offset = int(round(_total * splitRatio))


# 刷新工具按钮可见性
func RefreshVisibility() -> void:
	if tidyButton != null:
		tidyButton.visible = true


# 按当前模式重填节点类型下拉
func RefreshTypeOptions() -> void:
	typeValues = []
	nodeTypePicker.clear()
	# 遍历当前模式的节点类型定义
	for _entry in SchemaTypes(kind):
		if not (_entry is Dictionary):
			continue
		# 类型 id
		var _typeId := str(_entry.get("id", ""))
		typeValues.append(_typeId)
		nodeTypePicker.add_item(str(_entry.get("label", _typeId)))
		nodeTypePicker.set_item_metadata(nodeTypePicker.item_count - 1, _typeId)


# 重填添加节点下拉, 按分组顺序排列并单列条件清单
func RefreshAddTypes() -> void:
	addTypeValues = []
	addTypePicker.clear()
	# 当前模式的节点类型定义
	var _entries := SchemaTypes(kind)
	# 参数表里的 group 字段决定下拉分组, nodeGroupOrder 决定先显示哪组.
	# 分组标题是禁用项, 不占真实类型 (addTypeValues 里用空串占位).
	var _groups: Array = []
	# 按参数表指定的分组顺序挑选存在项
	for _groupValue in AsArray(schema.get("nodeGroupOrder", [])):
		# 想优先出现的分组名
		var _wanted := str(_groupValue)
		if _wanted.is_empty() or _groups.has(_wanted):
			continue
		# 看该分组是否有对应类型
		for _entry in _entries:
			if _entry is Dictionary and str((_entry as Dictionary).get("group", "")) == _wanted:
				_groups.append(_wanted)
				break
	# 补充参数表顺序里没列到的分组
	for _entry in _entries:
		if not (_entry is Dictionary):
			continue
		# 节点类型所属分组
		var _group := str((_entry as Dictionary).get("group", ""))
		if not _group.is_empty() and not _groups.has(_group):
			_groups.append(_group)
	# 已加入下拉的类型集合
	var _added: Dictionary = {}
	# 按分组生成标题与类型项
	for _group in _groups:
		addTypePicker.add_item("── %s ──" % _group)
		addTypePicker.set_item_disabled(addTypePicker.item_count - 1, true)
		addTypeValues.append("")
		# 生成该组下的类型项
		for _entry in _entries:
			if not (_entry is Dictionary):
				continue
			if str((_entry as Dictionary).get("group", "")) != _group:
				continue
			# 类型 id
			var _typeId := str((_entry as Dictionary).get("id", ""))
			# 通用 "条件" 由下面那张条件清单替代, 添加时直接选具体条件, 不再先加空壳.
			if _typeId == "condition":
				_added[_typeId] = true
				continue
			# 业务条件按用途过滤, 日常图不列棋战专用的那几个.
			if businessIds.has(_typeId) and not EntrySupports(_entry, unit):
				_added[_typeId] = true
				continue
			addTypeValues.append(_typeId)
			addTypePicker.add_item(str((_entry as Dictionary).get("label", _typeId)))
			addTypePicker.set_item_metadata(addTypePicker.item_count - 1, _typeId)
			_added[_typeId] = true
	# 兜底补上未归组且未加入的类型
	for _entry in _entries:
		if not (_entry is Dictionary):
			continue
		# 类型 id
		var _typeId := str((_entry as Dictionary).get("id", ""))
		if _added.has(_typeId) or _typeId == "condition":
			continue
		addTypeValues.append(_typeId)
		addTypePicker.add_item(str((_entry as Dictionary).get("label", _typeId)))
		addTypePicker.set_item_metadata(addTypePicker.item_count - 1, _typeId)
	# 条件单独列成一组, 在雨中 / 靠近主角 / 大于 / 小于... 想用哪个直接加哪个,
	# 加出来就是图里一个条件节点, 再和别的节点连线.
	addTypePicker.add_item("── 条件 ──")
	addTypePicker.set_item_disabled(addTypePicker.item_count - 1, true)
	addTypeValues.append("")
	# 在条件下拉组里列出可用检查条件
	for _checkEntry in AsArray(schema.get("checks", [])):
		if not (_checkEntry is Dictionary):
			continue
		# 条件 id
		var _checkId := str((_checkEntry as Dictionary).get("id", ""))
		if not EntrySupports(_checkEntry, unit):
			continue
		addTypeValues.append("cond:" + _checkId)
		addTypePicker.add_item(str((_checkEntry as Dictionary).get("label", _checkId)))
		addTypePicker.set_item_metadata(addTypePicker.item_count - 1, "cond:" + _checkId)
	# 默认选中第一个真实类型, 避免默认停在分组标题上点 "添加节点" 没反应.
	for _i in range(addTypeValues.size()):
		if not str(addTypeValues[_i]).is_empty():
			addTypePicker.select(_i)
			break


## 新建行为树后标脏, 交给保存流程.
func MarkDirty() -> void:
	dirty = true


# 新建行为树, 建默认根节点并刷新界面
func OnNewBt() -> void:
	ResetModel()
	kind = "behaviorTree"
	# 内部 ID 自动生成 (界面不显示); 第一次保存时跟文件名对齐.
	treeId = NewAutoTreeId()
	treeIdAuto = true
	displayName = "新建行为树"
	filePath = ""
	# 建默认顺序根节点
	nodes["root"] = {
		"type": "sequence",
		"props": {},
		"pos": Vector2(80, 80),
	}
	# 选中根节点并刷新编辑区与画布
	selectedId = "root"
	SyncEditors()
	RebuildGraph()
	CenterGraphView.call_deferred()
	LoadNodeIntoSidebar("root")
	SetStatus("已新建行为树：添加节点后在画布上从父节点拖一条线接到它，就是父子关系。")


# 清空模型与界面状态, 准备载入或新建图
func ResetModel() -> void:
	nodes.clear()
	edges.clear()
	nameToId.clear()
	idToName.clear()
	selectedId = ""
	selectedRef = ""
	importIssues.clear()
	# 清空图标识与编辑标记
	treeId = ""
	displayName = ""
	filePath = ""
	layoutRow = 0
	dirty = false
	blackboard.clear()
	btManualLayout = false
	btCardSizes.clear()
	# 重置布局与拖动状态, 让挂起的实测重排作废
	measureSeq += 1
	dragActive = false
	dragSyncing = false
	dragMulti.clear()
	lastOffsets.clear()
	# 收起轨迹按钮与动态参数区并刷新黑板页
	if pathButton != null:
		pathButton.visible = false
	ClearParams()
	if bbList != null:
		RefreshBlackboardPage()


# 把模型值同步回各编辑控件
func SyncEditors() -> void:
	structuredSyncing = true
	displayNameEdit.text = displayName
	if unitPicker != null:
		# 找到当前用途对应项并选中
		for _i in range(unitPicker.item_count):
			if str(unitPicker.get_item_metadata(_i)) == unit:
				unitPicker.select(_i)
				break
	structuredSyncing = false
	# 同步图列表, 使用说明与类型下拉
	SyncTreePicker()
	RefreshUsageLabel()
	RefreshVisibility()
	RefreshTypeOptions()
	RefreshAddTypes()


## 这张图被哪些人物使用, 以及对白表覆盖 (读 npcs.json / npcSpeech.json, 只读).
func RefreshUsageLabel() -> void:
	if usageLabel == null:
		return
	if unit == "battle":
		# 棋战图挂在数据上, 敌人和英雄都按各自表的 ai 字段直接匹配图 id.
		var _enemyNames: Array = []
		# 找 ai 字段指向本图的敌人
		for _row in DataRows("enemies.json"):
			if _row is Dictionary and str((_row as Dictionary).get("ai", "")) == treeId:
				_enemyNames.append(str((_row as Dictionary).get("name", (_row as Dictionary).get("id", ""))))
		# 使用本图的英雄名列表
		var _heroNames: Array = []
		# 找 ai 字段指向本图的英雄
		for _row in DataRows("heroes.json"):
			if _row is Dictionary and str((_row as Dictionary).get("ai", "")) == treeId:
				_heroNames.append(str((_row as Dictionary).get("name", (_row as Dictionary).get("id", ""))))
		# 使用单位分段文案
		var _parts: Array = []
		if not _enemyNames.is_empty():
			_parts.append("敌人：" + " / ".join(_enemyNames))
		if not _heroNames.is_empty():
			_parts.append("英雄：" + " / ".join(_heroNames))
		usageLabel.text = "使用此图的单位：战斗 · " + ("；".join(_parts) if not _parts.is_empty()
			else "暂无（在角色表的「战斗 AI」字段挂载）")
		return
	# 日常图, 人物按 npcs.json 的 ai 字段挂; 怪物和英雄按角色表 dailyAi 字段挂.
	var _npcs := DataRows("npcs.json")
	# 挂载本图的人物名列表
	var _names: Array = []
	# 对白覆盖说明列表
	var _speakers: Array = []
	# 对白表数据
	var _speech := DataDict("npcSpeech.json")
	# 状态 id 列表, 行为树图保持为空
	var _stateIds: Array = []
	# 行为树图没有 "状态" 概念; 对白覆盖只按情绪或动作名看, 这里保持空表即不显示覆盖率.
	for _row in _npcs:
		if not (_row is Dictionary):
			continue
		if str((_row as Dictionary).get("ai", "")) != treeId:
			continue
		# 人物显示名
		var _npcName := str((_row as Dictionary).get("name", (_row as Dictionary).get("id", "")))
		_names.append(_npcName)
		# 人物 id（数值编号归一成字符串, 对白表按它分块）
		var _npcId := ConstDefine.IdText((_row as Dictionary).get("id", ""))
		# 该人物的对白行
		var _speechRow := AsDict(_speech.get(_npcId, {}))
		if _speechRow.is_empty():
			_speakers.append("%s（无对白表）" % _npcName)
		elif not _stateIds.is_empty():
			# 对白行里的状态键表
			var _stateKeys := AsDict(_speechRow.get("states", {}))
			# 已覆盖的状态数量
			var _covered := 0
			# 统计已配置对白的状态数
			for _stateId in _stateIds:
				if _stateKeys.has(str(_stateId)):
					_covered += 1
			_speakers.append("%s（状态 %d/%d）" % [_npcName, _covered, _stateIds.size()])
		else:
			_speakers.append(_npcName)
	# 角色表 dailyAi 字段挂到本图的角色名
	var _characterNames: Array = []
	for _row in DataRows("heroes.json"):
		if _row is Dictionary and str((_row as Dictionary).get("dailyAi", "")) == treeId:
			_characterNames.append(str((_row as Dictionary).get("name", (_row as Dictionary).get("id", ""))))
	# 日常图挂载人物与角色; 没有任何挂载时如实说清楚.
	var _parts: Array = []
	if not _names.is_empty():
		_parts.append("人物：" + " / ".join(_names))
	if not _characterNames.is_empty():
		_parts.append("角色：" + " / ".join(_characterNames))
	var _text := "使用此图的单位：日常 · " + ("；".join(_parts) if not _parts.is_empty()
		else "暂无（人物在 npcs.json 的 ai 字段挂；角色在角色表 dailyAi 字段挂）")
	if not _speakers.is_empty():
		_text += "
对白覆盖：" + " / ".join(_speakers)
	usageLabel.text = _text


## 图选择下拉的选中项同步 (模式变了就按新模式重填列表).
func SyncTreePicker() -> void:
	if treePicker == null:
		return
	# 模式变了 (打开或新建了另一类图) 就按新模式重填列表; 同一模式只挪选中项.
	if pickerKind != kind:
		RefreshTreePicker()
		return
	suppressPicker = true
	# 匹配到的下拉项下标
	var _found := 0
	# 在下拉项里按图 id 找当前图
	for _i in range(treePicker.item_count):
		if not treeId.is_empty() and str(treePicker.get_item_metadata(_i)) == treeId:
			_found = _i
			break
	treePicker.select(_found)
	suppressPicker = false


# 读取指定 JSON 文件并载入模型, 带路径与格式校验
func OpenPath(filePath: String) -> void:
	# 统一成正斜杠的路径
	var _normalized := filePath.replace("\\", "/")
	if not _normalized.begins_with(aiDir + "/"):
		ShowMessage("只能打开 AI 图目录下的文件。")
		return
	if not FileAccess.file_exists(_normalized):
		ShowMessage("文件不存在。")
		return
	# 文件文本
	var _text := FileAccess.get_file_as_string(_normalized)
	# JSON 解析器
	var _parser := JSON.new()
	if _parser.parse(_text) != OK:
		ShowMessage("文件格式有误（第 %d 行）。" % _parser.get_error_line())
		return
	if not (_parser.data is Dictionary):
		ShowMessage("AI 图格式不正确。")
		return
	LoadFromData(_parser.data, _normalized)
	SetStatus("已打开《%s》。" % displayName)


## 旧图没有 unit 时按词表推断, 出现棋战动作或条件就是战斗图, 其余一律日常.
func InferUnit(raw: Dictionary) -> String:
	# 收集到的动作类型集合
	var _actions := {}
	# 收集到的条件类型集合
	var _checks := {}
	CollectVocab(raw, _actions, _checks)
	# 出现棋战动作就判为战斗图
	for _kind in ["cast", "defend", "retreat", "useItem"]:
		if _actions.has(_kind):
			return "battle"
	return "daily"


# 递归收集 JSON 里的 action 与 check 取值
func CollectVocab(value: Variant, actions: Dictionary, checks: Dictionary) -> void:
	if value is Dictionary:
		# 检查字典每个键值
		for _key in (value as Dictionary).keys():
			# 当前键名
			var _keyText := str(_key)
			if _keyText == "action" and value[_key] is String:
				actions[str(value[_key])] = true
			elif _keyText == "check" and value[_key] is String:
				checks[str(value[_key])] = true
			CollectVocab(value[_key], actions, checks)
	elif value is Array:
		# 数组逐项递归收集
		for _entry in value:
			CollectVocab(_entry, actions, checks)


# 用解析好的 JSON 数据填充模型并刷新界面
func LoadFromData(raw: Dictionary, sourcePath: String) -> void:
	ResetModel()
	filePath = sourcePath
	kind = "behaviorTree"
	# 文件里写的用途
	var _rawUnit := str(raw.get("unit", "")).to_lower().strip_edges()
	unit = _rawUnit if unitLabels.has(_rawUnit) else InferUnit(raw)
	# 图 id, 空时取文件名
	var _rawName := str(raw.get("id", "")).strip_edges()
	if _rawName.is_empty():
		_rawName = sourcePath.get_file().get_basename()
	treeId = _rawName
	treeIdAuto = false
	displayName = str(raw.get("name", "")).strip_edges()
	if displayName.is_empty():
		displayName = "未命名图"
	blackboard = []
	# 读入黑板变量表
	for _entry in AsArray(AsDict(raw.get("blackboard", {})).get("vars", [])):
		if _entry is Dictionary and not str((_entry as Dictionary).get("key", "")).strip_edges().is_empty():
			blackboard.append({
				"key": str((_entry as Dictionary).get("key", "")).strip_edges(),
				"name": str((_entry as Dictionary).get("name", "")),
				"type": str((_entry as Dictionary).get("type", "number")),
				"default": (_entry as Dictionary).get("default", 0),
			})
	# 从文件里取编辑器视图状态
	var _editorMeta := {}
	if raw.get("editor") is Dictionary:
		_editorMeta = raw.get("editor")
	ImportBt(raw)
	ApplyPositions(_editorMeta)
	selectedId = FirstNodeId()
	# 同步界面控件并重建画布与侧栏
	SyncEditors()
	RebuildGraph()
	if not btManualLayout:
		CenterGraphView.call_deferred()
	if not selectedId.is_empty():
		LoadNodeIntoSidebar(selectedId)
	RefreshBlackboardPage()
	dirty = false


# 把导出的行为树数据导入成节点与连线
func ImportBt(raw: Dictionary) -> void:
	# tree 段原始值
	var _tree: Variant = raw.get("tree", null)
	# 解析出的根节点
	var _root: Variant = null
	if _tree is Dictionary:
		# tree 字典引用
		var _treeDict: Dictionary = _tree
		_root = _treeDict.get("root", null)
		if _root == null and _treeDict.has("type"):
			_root = _treeDict
	elif raw.get("root") is Dictionary:
		_root = raw.get("root")
	# 找不到根节点时记一条导入问题
	if not (_root is Dictionary):
		importIssues.append("行为树缺少根节点。")
		return
	ImportBtNode(_root, "", 0)


# 递归导入一个节点及其子节点, 处理缺 id 与重复 id
func ImportBtNode(node: Dictionary, parentId: String, depth: int) -> void:
	if depth > 64:
		importIssues.append("行为树层级过深，已截断")
		return
	# 节点 id, 缺失时按序号生成
	var _nodeId := str(node.get("id", "")).strip_edges()
	if _nodeId.is_empty():
		_nodeId = "node%d" % (nodes.size() + 1)
	while nodes.has(_nodeId):
		importIssues.append("有重复的节点标识，已自动改名。")
		_nodeId = _nodeId + "Dup"
	# 节点类型
	var _nodeType := str(node.get("type", "action")).strip_edges()
	# 节点属性
	var _props: Dictionary = {}
	if node.get("props") is Dictionary:
		_props = (node.get("props") as Dictionary).duplicate(true)
	else:
		# 没有 props 时把顶层其他键当属性
		for _key in node.keys():
			# 当前键名
			var _keyText := str(_key)
			if _keyText != "id" and _keyText != "type" and _keyText != "children":
				_props[_keyText] = node[_key]
	# 按深度与行号给出的临时摆位
	var _pos := Vector2(80 + depth * 240, 80 + layoutRow * 130)
	layoutRow += 1
	nodes[_nodeId] = {"type": _nodeType, "props": _props, "pos": _pos}
	if not parentId.is_empty():
		AddEdge(parentId, _nodeId)
	# 子节点列表原始值
	var _children: Variant = node.get("children", [])
	if _children is Array:
		# 递归导入每个子节点
		for _child in _children:
			if _child is Dictionary:
				ImportBtNode(_child, _nodeId, depth + 1)


## 把编辑器的位置与折叠等视图状态写回节点.
func ApplyPositions(editorMeta: Variant) -> void:
	if not (editorMeta is Dictionary):
		return
	# 编辑器元信息字典
	var _metaDict: Dictionary = editorMeta
	btManualLayout = bool(_metaDict.get("layoutManual", false))
	ApplyCollapsedMeta(_metaDict.get("collapsed", []))
	ApplyNoteFoldMeta(_metaDict.get("collapsedNotes", []))
	ApplyCardCollapsedMeta(_metaDict.get("cardCollapsed", []))
	# 位置表原始值
	var _positions: Variant = _metaDict.get("positions", null)
	if not (_positions is Dictionary):
		return
	# 位置表字典
	var _positionMap: Dictionary = _positions
	# 遍历位置表恢复每个节点坐标
	for _nodeId in _positionMap.keys():
		# 节点 id 文本
		var _key := str(_nodeId)
		if not nodes.has(_key):
			continue
		# 坐标原始值, 兼容数组与字典
		var _value: Variant = _positionMap[_nodeId]
		if _value is Array:
			# 数组形式的坐标对
			var _pair: Array = _value
			if _pair.size() >= 2:
				nodes[_key]["pos"] = Vector2(float(_pair[0]), float(_pair[1]))
		elif _value is Dictionary:
			# 字典形式的坐标
			var _pairDict: Dictionary = _value
			nodes[_key]["pos"] = Vector2(float(_pairDict.get("x", 80)), float(_pairDict.get("y", 80)))


## 折叠状态属于编辑器视图, 只从 editor.collapsed 读, 不进运行时树数据.
func ApplyCollapsedMeta(raw: Variant) -> void:
	if not (raw is Array):
		return
	# 遍历折叠节点 id 恢复标记
	for _entry in raw:
		# 节点 id 文本
		var _key := str(_entry)
		if nodes.has(_key):
			(nodes[_key] as Dictionary)["collapsed"] = true


## 说明折叠, 同样只存在 editor.collapsedNotes 里.
func ApplyNoteFoldMeta(raw: Variant) -> void:
	if not (raw is Array):
		return
	# 遍历说明折叠节点 id 恢复标记
	for _entry in raw:
		# 节点 id 文本
		var _key := str(_entry)
		if nodes.has(_key):
			(nodes[_key] as Dictionary)["noteFolded"] = true


## 卡片正文折叠 (只留标题), 存在 editor.cardCollapsed, 和整支折叠分开.
func ApplyCardCollapsedMeta(raw: Variant) -> void:
	if not (raw is Array):
		return
	# 遍历卡片折叠节点 id 恢复标记
	for _entry in raw:
		# 节点 id 文本
		var _key := str(_entry)
		if nodes.has(_key):
			(nodes[_key] as Dictionary)["cardCollapsed"] = true


# ------------------------------------------------------------------ 保存

func OnDisplayNameChanged(text: String) -> void:
	if structuredSyncing:
		return
	displayName = text.strip_edges()
	MarkDirty()


## 改用途, 只改过滤, 不动已有节点; 已有不支持的动作与条件由校验报出, 避免静默丢.
func OnUnitChanged(index: int) -> void:
	if structuredSyncing or index < 0 or unitPicker == null:
		return
	# 新用途 id
	var _unit := str(unitPicker.get_item_metadata(index))
	if _unit.is_empty() or _unit == unit:
		return
	unit = _unit
	MarkDirty()
	if not selectedId.is_empty() and nodes.has(selectedId):
		LoadNodeIntoSidebar(selectedId)
	RefreshNodePicker()
	SetStatus("用途已改为「%s」；当前图里不支持的动作/条件会在校验里报出。" % UnitLabel(unit))


# 保存按钮, 没有路径时用当前图 id 拼出默认路径
func OnSave() -> void:
	if treeId.is_empty():
		treeId = "aiTree"
	if filePath.is_empty():
		# 默认保存路径
		var _defaultPath := aiDir + "/" + SafeFileId(treeId) + ".json"
		WriteFile(_defaultPath)
	else:
		WriteFile(filePath)


## "另存为新图" 就是在内存里复制一张新图 (新内部 ID 加 "副本" 名), 点 "保存" 才落盘.
## 不再弹英文文件对话框, 文件 ID 自动生成, 界面只认中文图名.
func OnSaveAs() -> void:
	filePath = ""
	treeId = NewAutoTreeId()
	treeIdAuto = true
	displayName = (displayName + " 副本").strip_edges()
	# 更新图名控件与下拉列表并标脏
	structuredSyncing = true
	displayNameEdit.text = displayName
	structuredSyncing = false
	SyncTreePicker()
	dirty = true
	SetStatus("已复制为新图「%s」，点「保存」写入 AI 图目录。" % displayName)


## 新图或副本的内部 ID, 时间戳加冲突序号 (界面不显示).
func NewAutoTreeId() -> String:
	# 时间戳生成的基础 id
	var _base := "aiTree%d" % int(Time.get_unix_time_from_system())
	# 候选 id
	var _candidate := _base
	# 冲突时追加的序号
	var _counter := 2
	while FileAccess.file_exists(aiDir + "/" + _candidate + ".json"):
		_candidate = "%s%d" % [_base, _counter]
		_counter += 1
	return _candidate


# 校验后把导出数据写成 JSON 文件并刷新界面状态
func WriteFile(targetPath: String) -> void:
	# 统一成正斜杠的路径
	var _normalized := targetPath.replace("\\", "/")
	if not _normalized.begins_with(aiDir + "/"):
		ShowMessage("只能保存到 AI 图目录。")
		return
	if not _normalized.to_lower().ends_with(".json"):
		_normalized = _normalized + ".json"
	SyncPositions()
	# 保存前校验错误
	var _errors := ValidateModel()
	if not _errors.is_empty():
		ShowMessage("校验未通过，已取消保存：\n" + "\n".join(_errors))
		return
	# 导出 id 永远等于文件名，角色数据按 id 选的图和运行时按 id 加载的文件才是同一个
	var _baseName := _normalized.get_file().get_basename()
	treeId = _baseName
	treeIdAuto = false
	displayName = displayNameEdit.text.strip_edges()
	if displayName.is_empty():
		displayName = "未命名图"
	# 目标目录
	var _dirPath := _normalized.get_base_dir()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dirPath))
	# 打开的目标文件
	var _file := FileAccess.open(_normalized, FileAccess.WRITE)
	if _file == null:
		ShowMessage("无法写入文件（错误码 %d）。" % FileAccess.get_open_error())
		return
	# 要写盘的导出数据
	var _data := ExportData()
	_file.store_string(JSON.stringify(_data, "  ", false) + "\n")
	_file.close()
	filePath = _normalized
	displayName = str(_data.get("name", treeId))
	# 回填保存后的图名并刷新列表与黑板页
	structuredSyncing = true
	displayNameEdit.text = displayName
	structuredSyncing = false
	dirty = false
	RefreshTreePicker()
	RefreshBlackboardPage()
	RefreshUsageLabel()
	SetStatus("已保存《%s》。" % displayName)
	ShowMessage("保存成功。\n《%s》" % displayName)


# 导出整张图的数据
func ExportData() -> Dictionary:
	return ExportBt()


# 组装行为树 JSON, 含树体, 位置与各类折叠状态
func ExportBt() -> Dictionary:
	# 导出数据的起始字典
	var _data := {
		"version": 1,
		"type": "behaviorTree",
		"unit": unit,
		"id": treeId,
		"name": displayName if not displayName.is_empty() else "未命名图",
		"tree": {},
	}
	# 行为树根节点 id
	var _rootId := FindBtRoot()
	if not _rootId.is_empty():
		_data["tree"] = {"root": ExportBtNode(_rootId, {}, 0)}
	_data["editor"] = {"positions": ExportPositions(), "layoutManual": btManualLayout}
	# 折叠是编辑器视图状态 (不进运行时树); 只存节点 ID, 读回时恢复.
	var _collapsed := CollapsedIds()
	if not _collapsed.is_empty():
		(_data["editor"] as Dictionary)["collapsed"] = _collapsed
	# 说明的折叠也是编辑器视图状态, 和子节点折叠分开存.
	var _foldedNotes := NoteFoldedIds()
	if not _foldedNotes.is_empty():
		(_data["editor"] as Dictionary)["collapsedNotes"] = _foldedNotes
	# 卡片正文折叠 (只留标题) 也是编辑器视图状态, 与整支折叠分开存.
	var _cardCollapsed := CardCollapsedIds()
	if not _cardCollapsed.is_empty():
		(_data["editor"] as Dictionary)["cardCollapsed"] = _cardCollapsed
	AttachBlackboard(_data)
	return _data


# 递归导出一个节点及其子节点, 带深度与访问保护
func ExportBtNode(nodeId: String, visiting: Dictionary, depth: int) -> Dictionary:
	if depth > 64 or visiting.has(nodeId) or not nodes.has(nodeId):
		return {}
	visiting[nodeId] = true
	# 节点数据
	var _nodeData: Dictionary = nodes[nodeId]
	# 当前节点的导出结果
	var _result := {
		"id": nodeId,
		"type": str(_nodeData.get("type", "action")),
		"props": AsDict(_nodeData.get("props", {})).duplicate(true),
	}
	# 子节点导出结果列表
	var _children: Array = []
	# 遍历出边导出子节点
	for _edge in edges:
		if str(_edge.get("from", "")) == nodeId:
			# 子节点 id
			var _childId := str(_edge.get("to", ""))
			if nodes.has(_childId) and not visiting.has(_childId):
				# 子节点导出结果
				var _childData := ExportBtNode(_childId, visiting, depth + 1)
				if not _childData.is_empty():
					_children.append(_childData)
	if not _children.is_empty():
		_result["children"] = _children
	visiting.erase(nodeId)
	return _result


# 把黑板变量表挂到导出数据的 blackboard 字段
func AttachBlackboard(data: Dictionary) -> void:
	if blackboard.is_empty():
		return
	# 规范化后的变量列表
	var _vars: Array = []
	# 逐个规范化黑板变量
	for _varData in blackboard:
		if not (_varData is Dictionary):
			continue
		# 变量键
		var _key := str((_varData as Dictionary).get("key", "")).strip_edges()
		if _key.is_empty():
			continue
		# 追加规范化后的变量记录
		_vars.append({
			"key": _key,
			"name": str((_varData as Dictionary).get("name", "")),
			"type": str((_varData as Dictionary).get("type", "number")),
			"default": (_varData as Dictionary).get("default", 0),
		})
	if not _vars.is_empty():
		data["blackboard"] = {"vars": _vars}


# 导出节点位置表, 坐标为两元素数组
func ExportPositions() -> Dictionary:
	# 位置表结果
	var _positions := {}
	# 遍历节点记录位置
	for _nodeId in nodes.keys():
		# 节点数据
		var _nodeData: Dictionary = nodes[_nodeId]
		# 位置原始值
		var _posValue: Variant = _nodeData.get("pos", Vector2(80, 80))
		# 合法位置向量
		var _pos := _posValue if _posValue is Vector2 else Vector2(80, 80)
		_positions[str(_nodeId)] = [_pos.x, _pos.y]
	return _positions


# ------------------------------------------------------------------ 图显示

func NodeDisplay(nodeId: String) -> String:
	if not nodes.has(nodeId):
		return "未知节点"
	# 节点数据
	var _nodeData: Dictionary = nodes[nodeId]
	# 节点类型
	var _nodeType := str(_nodeData.get("type", ""))
	# 节点属性
	var _props := AsDict(_nodeData.get("props", {}))
	match _nodeType:
		"condition":
			if ConditionIsComplex(_props):
				return "条件：组合条件"
			return "条件：" + CheckLabel(str(_props.get("check", "always")))
		"action":
			return "动作：" + KindLabel(str(_props.get("action", "cast")))
		"subtree":
			# 引用的图 id
			var _ref := str(_props.get("tree", "")).strip_edges()
			return "子树：" + (TreeDisplay(_ref) if not _ref.is_empty() else "未选引用图")
		_:
			return TypeLabel(_nodeType)


## 下拉里怎么认节点, 条件与动作的名字本身就具体 (如 "条件 -- 怒气大于 59");
## 结构节点只有类型名 (选择 / 顺序 / 子树...), 一张树里好几个同名, 补上说明首句才分得清.
func NodePickerDisplay(nodeId: String) -> String:
	# 基础显示名
	var _base := NodeDisplay(nodeId)
	# 节点数据
	var _nodeData: Dictionary = nodes.get(nodeId, {})
	# 节点类型
	var _nodeType := str(_nodeData.get("type", ""))
	if _nodeType == "action":
		return _base
	if _nodeType == "condition":
		if bool(SchemaCheck(str((_nodeData.get("props", {}) as Dictionary).get("check", ""))).get("operator", false)):
			pass
		else:
			return _base
	# 节点说明首行, 换行压成空格
	var _note := NodeNoteOf(_nodeData).replace("\n", " ").strip_edges()
	if _note.is_empty():
		return _base
	if _note.length() > 14:
		_note = _note.substr(0, 14) + "…"
	return "%s · %s" % [_base, _note]


## 节点 ID 到中文显示名; 重名时加序号, 保证下拉里能区分.
func NodeLabels() -> Dictionary:
	# 最终显示名表
	var _labels := {}
	# 基础显示名出现次数
	var _counts := {}
	# 遍历节点生成不重名的显示名
	for _nodeId in nodes.keys():
		# 节点的基础显示名
		var _base := NodePickerDisplay(str(_nodeId))
		_counts[_base] = int(_counts.get(_base, 0)) + 1
		if int(_counts[_base]) > 1:
			_labels[str(_nodeId)] = "%s（%d）" % [_base, int(_counts[_base])]
		else:
			_labels[str(_nodeId)] = _base
	return _labels


## 过渡的来源与目标状态 (从连线反查).
func ParentOf(nodeId: String) -> String:
	# 从连线里反查指向该节点的起点
	for _edge in edges:
		if str(_edge.get("to", "")) == nodeId and nodes.has(str(_edge.get("from", ""))):
			return str(_edge.get("from", ""))
	return ""


## 按钮上只写现在选中了谁; 清单在弹窗里 (固定高度, 可滚, 可筛).
func RefreshNodePicker() -> void:
	if nodePicker == null:
		return
	nodePicker.disabled = nodes.is_empty()
	FillNodePickerList()


# 按筛选词填充当前节点列表并选中选中项
func FillNodePickerList() -> void:
	if nodeList == null:
		return
	nodeList.clear()
	# 节点显示名表
	var _labels := NodeLabels()
	# 筛选词
	var _query := ""
	if nodeFilter != null:
		_query = nodeFilter.text.strip_edges()
	# 遍历节点筛入列表
	for _nodeId in nodes.keys():
		# 节点 id
		var _id := str(_nodeId)
		# 节点显示名
		var _text := str(_labels.get(_id, NodeDisplay(_id)))
		if not _query.is_empty() and not _text.contains(_query):
			continue
		nodeList.add_item(_text)
		nodeList.set_item_metadata(nodeList.item_count - 1, _id)
		nodeList.set_item_tooltip(nodeList.item_count - 1, _text)
		if _id == selectedId:
			nodeList.select(nodeList.item_count - 1)


# 打开节点选择弹窗并定位到按钮下方
func OpenNodePicker() -> void:
	if nodePanel == null or nodes.is_empty():
		return
	if nodeFilter != null:
		nodeFilter.text = ""
		nodeFilter.placeholder_text = "筛选：这张图共 %d 个节点" % nodes.size()
	FillNodePickerList()
	nodePanel.size = Vector2i(380, 440)
	# 按钮在屏幕上的位置
	var _anchor := nodePicker.get_screen_position()
	nodePanel.popup(Rect2i(Vector2i(_anchor) + Vector2i(0, int(nodePicker.size.y) + 2),
		Vector2i(380, 440)))


# 节点列表选中后切换当前节点并重建画布
func OnNodeListActivated(index: int) -> void:
	if nodeList == null or index < 0:
		return
	# 列表项对应的节点 id
	var _nodeId := str(nodeList.get_item_metadata(index))
	if nodePanel != null:
		nodePanel.hide()
	if _nodeId.is_empty() or not nodes.has(_nodeId):
		return
	# 切换选中节点并刷新画布与侧栏
	selectedRef = ""
	if _nodeId == selectedId:
		return
	selectedId = _nodeId
	LoadNodeIntoSidebar(_nodeId)
	RebuildGraph()


## 用户手动拖过节点, 保留当前位置, 不再每次重建都自动整理.
func OnGraphEndMove() -> void:
	dragActive = false
	dragSyncing = false
	if applyingBtLayout:
		return
	SyncPositions()
	btManualLayout = true
	MarkDirty()


## 拖动开始, 记下每个节点此刻的图坐标, 之后按差值同步整棵子树.
func OnGraphBeginMove() -> void:
	dragActive = true
	dragSyncing = false
	SnapshotOffsets()
	dragMulti.clear()
	if graph == null:
		return
	# 记录开始拖动时被选中的节点
	for _nodeId in idToName.keys():
		# 对应的图节点
		var _graphNode := graph.get_node_or_null(NodePath(str(idToName[_nodeId])))
		if _graphNode is GraphNode and (_graphNode as GraphNode).selected:
			dragMulti[str(_nodeId)] = true


# 记录所有图节点当前坐标作为拖动基准
func SnapshotOffsets() -> void:
	lastOffsets.clear()
	if graph == null:
		return
	# 遍历图节点保存坐标
	for _nodeId in idToName.keys():
		# 对应的图节点
		var _graphNode := graph.get_node_or_null(NodePath(str(idToName[_nodeId])))
		if _graphNode is GraphNode:
			lastOffsets[str(_nodeId)] = (_graphNode as GraphNode).position_offset


## 某个节点被移动, 拖动期间把位移原样传给它的所有子孙 (折叠隐藏的也算).
## 布局与重建里的程序性位移只更新基准, 不带动子树.
func OnGraphNodeMoved(nodeId: String) -> void:
	if graph == null or dragSyncing:
		return
	# 节点 id 对应的图节点名
	var _nodeName := str(idToName.get(nodeId, ""))
	if _nodeName.is_empty():
		return
	# 图节点实例
	var _graphNode := graph.get_node_or_null(NodePath(_nodeName))
	if not (_graphNode is GraphNode):
		return
	# 节点当前坐标
	var _now: Vector2 = (_graphNode as GraphNode).position_offset
	# 上次记录的坐标
	var _last: Variant = lastOffsets.get(nodeId, _now)
	if not (_last is Vector2):
		lastOffsets[nodeId] = _now
		return
	# 本次位移量
	var _delta: Vector2 = _now - (_last as Vector2)
	lastOffsets[nodeId] = _now
	if _delta.length_squared() < 0.0001 or not dragActive:
		return
	dragSyncing = true
	# 本次要跟随移动的子孙节点
	var _moved := DescendantsOf(nodeId)
	# 多选拖动, 被选中的子孙由它自己的事件搬, 避免同一棵子树被搬两遍.
	var _blocked := {}
	if dragMulti.size() > 1:
		# 子孙节点集合, 用于判断被选中的子孙
		var _movedSet := {}
		# 把子孙放进集合
		for _childId in _moved:
			_movedSet[_childId] = true
		# 多选拖动时把被选中子孙及其后代排除
		for _selId in dragMulti.keys():
			# 被选中的节点 id
			var _sid := str(_selId)
			if _sid == nodeId or not _movedSet.has(_sid):
				continue
			_blocked[_sid] = true
			# 被选中节点的后代也排除
			for _childId in DescendantsOf(_sid):
				_blocked[_childId] = true
	# 逐个平移未被排除的子孙节点
	for _childId in _moved:
		if _blocked.has(_childId):
			continue
		# 子孙节点对应的图节点名
		var _childName := str(idToName.get(_childId, ""))
		if _childName.is_empty():
			continue
		# 子孙图节点
		var _childNode := graph.get_node_or_null(NodePath(_childName))
		if _childNode is GraphNode:
			# 类型收窄为图节点
			var _target := _childNode as GraphNode
			_target.position_offset += _delta
			lastOffsets[_childId] = _target.position_offset
	dragSyncing = false
	# 连线由 TreeGraph 按节点实时位置重画, 这里立刻重绘一次让拖动中也是连着的.
	graph.queue_redraw()


## 工具栏 "整理布局", 放弃手动位置, 恢复树形自动排列.
func OnTidyLayout() -> void:
	btManualLayout = false
	MarkDirty()
	RebuildGraph()
	CenterGraphView.call_deferred()
	SetStatus("已按树形整理行为树布局。")


## 树形布局 (BT 习惯的形状),
##   * 顺序 / 并行 / 重复 / 取反 / 冷却 / 强制成功失败, 子节点竖着排 (一条链往下走);
##   * 选择 / 优先级选择 / 随机选择, 分支横着排 (一块挨一块), 父节点居中在各块上方;
##   * 叶子只是一个卡片.
## 只写各节点的 pos 字段, 不碰 GraphNode; 由 RebuildGraph 统一落位.
func ApplyBtLayout() -> void:
	if kind != "behaviorTree" or nodes.is_empty():
		return
	applyingBtLayout = true
	# 节点 id 到子节点 id 列表的映射
	var _children: Dictionary = {}
	# 节点是否有父节点
	var _hasParent: Dictionary = {}
	# 保持节点插入顺序的 id 列表
	var _order: Array = []
	# 初始化每个节点的子列表与有父标记
	for _nodeId in nodes.keys():
		# 节点 id
		var _id := str(_nodeId)
		_children[_id] = []
		_hasParent[_id] = false
		_order.append(_id)
	# 按连线建立父子关系
	for _edge in edges:
		if not (_edge is Dictionary):
			continue
		# 边起点
		var _fromId := str((_edge as Dictionary).get("from", ""))
		# 边终点
		var _toId := str((_edge as Dictionary).get("to", ""))
		if _children.has(_fromId) and nodes.has(_toId):
			(_children[_fromId] as Array).append(_toId)
			_hasParent[_toId] = true
	# 根节点列表
	var _roots: Array = []
	# 没有父节点的节点当根
	for _id in _order:
		if not bool(_hasParent[_id]):
			_roots.append(_id)
	if _roots.is_empty() and not _order.is_empty():
		_roots.append(_order[0])
	# 子树尺寸记忆表
	var _memo := {}
	# 已落位的节点集合
	var _placed := {}
	# 下一棵树根的起始横坐标
	var _cursorX := 80.0
	# 已用到的最大纵坐标
	var _maxY := 80.0
	# 逐棵摆放树的根
	for _root in _roots:
		# 根节点 id 文本
		var _rootId := str(_root)
		if _placed.has(_rootId):
			continue
		# 该根子树占用尺寸
		var _size := BtMeasure(_rootId, _children, _memo, {})
		BtPlace(_rootId, Vector2(_cursorX, 80.0), _children, _memo, _placed)
		_cursorX += _size.x + BT_H_GAP
		_maxY = maxf(_maxY, 80.0 + _size.y)
	# 环或孤立节点兜底, 排到最底下一行, 避免没有位置.
	var _fallbackY := _maxY + BT_V_STEP
	# 环或孤立节点兜底排到最底下一行
	for _id in _order:
		if _placed.has(_id):
			continue
		(nodes[_id] as Dictionary)["pos"] = Vector2(_cursorX, _fallbackY)
		_cursorX += BtCardSize(str(_id)).x + BT_H_GAP
	applyingBtLayout = false


## 卡片实测尺寸; 还没量到 (新图首帧) 时退回固定基准, 保证先有位置可画.
func BtCardSize(nodeId: String) -> Vector2:
	# 实测卡片尺寸, 没有时为空
	var _measured: Variant = btCardSizes.get(nodeId, null)
	if _measured is Vector2 and (_measured as Vector2).x > 1.0 and (_measured as Vector2).y > 1.0:
		return _measured
	return Vector2(BT_NODE_W, BT_NODE_H)


## 量出一棵子树的包围盒 (宽 x 高), 带记忆避免重复计算.
## 节点自身的高宽取实测卡片尺寸, 说明文字换行后卡片会比基准高, 层距必须按真实高度算.
func BtMeasure(nodeId: String, children: Dictionary, memo: Dictionary, visiting: Dictionary) -> Vector2:
	if memo.has(nodeId):
		return memo[nodeId]
	if visiting.has(nodeId):
		return BtCardSize(nodeId)
	visiting[nodeId] = true
	# 直接子节点 id 列表
	var _kids := AsArray(children.get(nodeId, []))
	# 本节点卡片尺寸
	var _own := BtCardSize(nodeId)
	# 整棵子树占用尺寸
	var _size: Vector2
	if _kids.is_empty():
		_size = _own
	else:
		# 孩子一律铺成一行, 它们都是同一个父节点下的平级兄弟.
		var _width := 0.0
		# 子节点行里最高的一行
		var _height := 0.0
		# 逐个测量子节点尺寸并累加宽度
		for _kid in _kids:
			# 当前子节点的尺寸
			var _childSize := BtMeasure(str(_kid), children, memo, visiting)
			_width += _childSize.x
			_height = maxf(_height, _childSize.y)
		_width += BT_H_GAP * float(maxi(_kids.size() - 1, 0))
		_size = Vector2(maxf(_width, _own.x), _own.y + BT_V_GAP + _height)
	visiting.erase(nodeId)
	memo[nodeId] = _size
	return _size


## 以子树左上角为原点, 该节点卡片中心的横坐标偏移.
## 叶子取自身卡宽的一半; 有孩子时取首尾孩子卡片中心的中点, 与 BtPlace 的居中规则一致.
func BtCardCenterX(nodeId: String, children: Dictionary, memo: Dictionary, visiting: Dictionary) -> float:
	# 卡片中心偏移缓存键, 和子树尺寸的键区分开
	var _cacheKey := "center:" + nodeId
	if memo.has(_cacheKey):
		return float(memo[_cacheKey])
	if visiting.has(nodeId):
		return BtCardSize(nodeId).x * 0.5
	visiting[nodeId] = true
	# 本节点卡片尺寸
	var _own := BtCardSize(nodeId)
	# 卡片中心偏移默认取自身卡宽的一半
	var _center := _own.x * 0.5
	# 直接子节点 id 列表
	var _kids := AsArray(children.get(nodeId, []))
	if not _kids.is_empty():
		# 首个子节点卡片中心横偏移
		var _firstCenter := BtCardCenterX(str(_kids[0]), children, memo, visiting)
		# 最后一个子节点 id
		var _lastId := str(_kids[_kids.size() - 1])
		# 所有子节点加间距后的总宽度
		var _totalW := 0.0
		# 累加每个子节点宽度与间距
		for _kid in _kids:
			_totalW += (memo.get(str(_kid), BtCardSize(str(_kid))) as Vector2).x + BT_H_GAP
		_totalW -= BT_H_GAP
		# 末个子节点起点横偏移
		var _lastX := _totalW - (memo.get(_lastId, BtCardSize(_lastId)) as Vector2).x
		# 末个子节点卡片中心横偏移
		var _lastCenter := _lastX + BtCardCenterX(_lastId, children, memo, visiting)
		_center = (_firstCenter + _lastCenter) * 0.5
		# 卡片不能超出本子树块
		var _size: Vector2 = memo.get(nodeId, _own)
		_center = clampf(_center, _own.x * 0.5, maxf(_size.x - _own.x * 0.5, _own.x * 0.5))
	visiting.erase(nodeId)
	memo[_cacheKey] = _center
	return _center


## 以 origin 作为这棵子树左上角落位; 父节点在块内水平居中, 子节点按链或分支规则摆.
func BtPlace(nodeId: String, origin: Vector2, children: Dictionary,
		memo: Dictionary, placed: Dictionary) -> void:
	if placed.has(nodeId):
		return
	placed[nodeId] = true
	# 本节点卡片尺寸
	var _own := BtCardSize(nodeId)
	# 整棵子树占用尺寸
	var _size: Vector2 = memo.get(nodeId, _own)
	# 直接子节点 id 列表
	var _kids := AsArray(children.get(nodeId, []))
	# 父节点默认水平位置居中
	var _posX := origin.x + (_size.x - _own.x) * 0.5
	if not _kids.is_empty():
		# 居中于首尾子节点卡片中心的中点 (窄子块不会把父节点拉偏).
		var _firstCenter := BtCardCenterX(str(_kids[0]), children, memo, {})
		# 最后一个子节点的 id
		var _lastId := str(_kids[_kids.size() - 1])
		# 所有子节点加间距后的总宽度
		var _totalW := 0.0
		# 累加每个子节点宽度与间距
		for _kid in _kids:
			_totalW += (memo.get(str(_kid), BtCardSize(str(_kid))) as Vector2).x + BT_H_GAP
		_totalW -= BT_H_GAP
		# 末个子节点起点横偏移
		var _lastX := _totalW - (memo.get(_lastId, BtCardSize(_lastId)) as Vector2).x
		# 末个子节点卡片中心横偏移
		var _lastCenter := _lastX + BtCardCenterX(_lastId, children, memo, {})
		var _mid := (_firstCenter + _lastCenter) * 0.5
		_posX = clampf(origin.x + _mid - _own.x * 0.5, origin.x,
			origin.x + maxf(_size.x - _own.x, 0.0))
	if nodes.has(nodeId):
		(nodes[nodeId] as Dictionary)["pos"] = Vector2(roundf(_posX), roundf(origin.y))
	if _kids.is_empty():
		return
	# 子节点行的纵坐标
	var _rowY := origin.y + _own.y + BT_V_GAP
	# 子节点从左到右的起始横坐标
	var _colX := origin.x
	# 逐个给子节点落位并右移列坐标
	for _kid in _kids:
		# 子节点 id 文本
		var _kidId := str(_kid)
		# 子节点尺寸
		var _childSize: Vector2 = memo.get(_kidId, BtCardSize(_kidId))
		BtPlace(_kidId, Vector2(_colX, _rowY), children, memo, placed)
		_colX += _childSize.x + BT_H_GAP


## 自动布局后延迟一帧量卡片真实尺寸 (说明换行后高度不一致), 再排一次.
## 只对自动布局生效; 手动布局与正在拖动的图都不碰.
func ScheduleMeasuredLayout() -> void:
	if graph == null or btManualLayout:
		return
	measureSeq += 1
	RelayoutWithMeasuredCards.call_deferred(measureSeq)


# 下一帧按实测卡片尺寸重排, 只在序号未过期且没拖动时生效
func RelayoutWithMeasuredCards(seq: int) -> void:
	if not is_inside_tree() or graph == null:
		return
	await get_tree().process_frame
	if seq != measureSeq or graph == null or btManualLayout or dragActive:
		return
	# 收集实测卡片尺寸
	var _sizes := {}
	# 遍历节点量取图卡片的实际最小尺寸
	for _nodeId in nodes.keys():
		# 对应的图卡片节点
		var _graphNode := graph.get_node_or_null(
			NodePath(str(idToName.get(str(_nodeId), "")))) as GraphNode
		if _graphNode == null:
			continue
		# 实测卡片尺寸
		var _card := _graphNode.get_combined_minimum_size()
		if _card.x < 1.0 or _card.y < 1.0:
			continue
		_sizes[str(_nodeId)] = _card
	if _sizes.is_empty():
		return
	btCardSizes = _sizes
	ApplyBtLayout()
	applyingBtLayout = true
	# 把新位置写回画布节点
	for _nodeId in nodes.keys():
		# 对应的图卡片节点
		var _graphNode := graph.get_node_or_null(
			NodePath(str(idToName.get(str(_nodeId), "")))) as GraphNode
		# 模型里记录的位置
		var _posValue: Variant = (nodes[_nodeId] as Dictionary).get("pos", Vector2.ZERO)
		if _graphNode != null and _posValue is Vector2:
			_graphNode.position_offset = _posValue
	applyingBtLayout = false
	SnapshotOffsets()
	graph.queue_redraw()


## 适应窗口, 按所有节点的包围盒算出刚好装满的缩放与滚动位置.
## 上限 1.0 (不放大到失真), 下限用画布允许的最小缩放 (大图就是缩到能看全).
func OnFitView() -> void:
	FitGraphView()


# 按所有节点包围盒调整缩放与滚动, 让整图装进视口
func FitGraphView() -> void:
	if graph == null or nodes.is_empty():
		return
	# 包围盒左上角
	var _minPos := Vector2(INF, INF)
	# 包围盒右下角
	var _maxPos := Vector2(-INF, -INF)
	# 遍历节点扩展包围盒
	for _nodeId in nodes.keys():
		# 节点位置原始值
		var _p: Variant = (nodes[_nodeId] as Dictionary).get("pos", Vector2.ZERO)
		if not (_p is Vector2):
			continue
		# 节点位置
		var _pos: Vector2 = _p
		# 节点卡片尺寸
		var _card := BtCardSize(str(_nodeId))
		_minPos = Vector2(minf(_minPos.x, _pos.x), minf(_minPos.y, _pos.y))
		# 卡片高度是实测值, 说明换行的节点更高, 包围盒按真实尺寸算.
		_maxPos = Vector2(maxf(_maxPos.x, _pos.x + _card.x), maxf(_maxPos.y, _pos.y + _card.y))
	if _minPos.x == INF or graph.size.x <= 1.0 or graph.size.y <= 1.0:
		return
	# 四周留白
	var _margin := 40.0
	# 包围盒宽高
	var _span := _maxPos - _minPos
	# 按宽度算出的缩放
	var _zoomX := (graph.size.x - _margin * 2.0) / maxf(_span.x, 1.0)
	# 按高度算出的缩放
	var _zoomY := (graph.size.y - _margin * 2.0) / maxf(_span.y, 1.0)
	# 最终缩放, 限制在画布缩放范围内且不超过 1
	var _target := clampf(minf(_zoomX, _zoomY), graph.zoom_min, 1.0)
	graph.zoom = _target
	# 滚动偏移用图坐标, 缩小后整图落进视口, 居中留边.
	var _view := graph.size / _target
	graph.scroll_offset = Vector2(
		maxf(0.0, _minPos.x - (_view.x - _span.x) * 0.5),
		maxf(0.0, _minPos.y - (_view.y - _span.y) * 0.5))
	SetStatus("已适应窗口：缩放 %.2f×（%d 个节点）。" % [_target, nodes.size()])


## 打开或整理后把根节点放到画布可视区中间, 避免根在右边看不见.
func CenterGraphView() -> void:
	if graph == null or graph.size.x <= 0.0:
		return
	# 行为树根节点 id
	var _rootId := FindBtRoot()
	if _rootId.is_empty() or not nodes.has(_rootId):
		return
	# 根节点位置
	var _p: Vector2 = (nodes[_rootId] as Dictionary).get("pos", Vector2.ZERO)
	# 当前缩放, 防止除零
	var _zoom := maxf(graph.zoom, 0.01)
	# 当前视口宽度换算成图坐标
	var _viewW := graph.size.x / _zoom
	# 根节点卡片宽度
	var _rootW := BtCardSize(_rootId).x
	# 让根节点水平居中的滚动横坐标
	var _targetX := maxf(0.0, _p.x + _rootW * 0.5 - _viewW * 0.5)
	# 让根节点靠上显示的滚动纵坐标
	var _targetY := maxf(0.0, _p.y - 40.0 / _zoom)
	graph.scroll_offset = Vector2(_targetX, _targetY)


# 重建整个画布, 清理旧节点与连线, 按模型创建卡片并连接
func RebuildGraph() -> void:
	if graph == null:
		return
	selectedRef = ""
	SyncPositions()
	if not btManualLayout:
		ApplyBtLayout()
	graph.clear_connections()
	# 移除旧的图节点
	for _child in graph.get_children():
		if _child is GraphNode:
			graph.remove_child(_child)
			_child.queue_free()
	nameToId.clear()
	idToName.clear()
	# 图节点自增命名序号
	var _index := 0
	# 为每个业务节点创建图卡片
	for _nodeId in nodes.keys():
		# 节点数据
		var _nodeData: Dictionary = nodes[_nodeId]
		# 新建的图节点卡片
		var _graphNode := GraphNode.new()
		_graphNode.name = StringName("aiNode%d" % _index)
		_index += 1
		# 卡片标题, 先取类型中文名
		var _title := TypeLabel(str(_nodeData.get("type", "")))
		_graphNode.title = _title
		_graphNode.custom_minimum_size = Vector2(190, 0)
		# 标题栏两个按钮, 职责分开,
		#   * 减号按钮整支折叠, 隐藏子孙节点, 卡片本身不动;
		#   * 倒三角按钮只收起这张卡片的内容 (只留标题), 子节点依然显示.
		var _titlebar := _graphNode.get_titlebar_hbox()
		if _titlebar != null:
			if HasChildren(str(_nodeId)):
				_titlebar.add_child(MakeFoldButton(str(_nodeId)))
			_titlebar.add_child(MakeCardFoldButton(str(_nodeId)))
		# 节点位置原始值
		var _posValue: Variant = _nodeData.get("pos", Vector2(80, 80))
		_graphNode.position_offset = _posValue if _posValue is Vector2 else Vector2(80, 80)
		_graphNode.set_meta("aiId", str(_nodeId))
		# 摘要标签
		var _label := Label.new()
		_label.text = NodeSummary(str(_nodeId), _nodeData)
		_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_label.custom_minimum_size = Vector2(170, 0)
		_graphNode.add_child(_label)
		# 节点说明, 选中侧栏可改, 画布上以小字直接显示, 不用点开就知道这个节点干什么.
		var _noteText := NodeNoteOf(_nodeData)
		if not _noteText.is_empty():
			# 说明区有自己的折叠三角, 只收起说明文字, 不动节点的子节点.
			var _noteFolded := bool(_nodeData.get("noteFolded", false))
			# 说明标题栏容器
			var _noteBar := HBoxContainer.new()
			_noteBar.add_theme_constant_override("separation", 4)
			# 说明标题小字
			var _noteTitle := Label.new()
			_noteTitle.text = "说明"
			_noteTitle.modulate = Color(0.60, 0.66, 0.76)
			_noteTitle.add_theme_font_size_override("font_size", 11)
			_noteBar.add_child(_noteTitle)
			# 撑开标题栏的占位控件
			var _noteSpacer := Control.new()
			_noteSpacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_noteBar.add_child(_noteSpacer)
			# 说明折叠三角按钮
			var _noteToggle := Button.new()
			_noteToggle.name = "noteToggle"
			_noteToggle.flat = true
			_noteToggle.focus_mode = Control.FOCUS_NONE
			_noteToggle.custom_minimum_size = Vector2(18, 16)
			_noteToggle.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			_noteToggle.text = "▸" if _noteFolded else "▾"
			# 设置折叠三角样式并绑定点击
			_noteToggle.add_theme_font_size_override("font_size", 12)
			_noteToggle.add_theme_color_override("font_color", Color(0.84, 0.78, 0.58))
			_noteToggle.tooltip_text = "展开说明" if _noteFolded else "折叠说明"
			_noteToggle.pressed.connect(OnToggleNoteFold.bind(str(_nodeId)))
			_noteBar.add_child(_noteToggle)
			_graphNode.add_child(_noteBar)
			if not _noteFolded:
				# 展开时显示的说明文本
				var _noteLabel := Label.new()
				_noteLabel.name = "aiNote"
				_noteLabel.text = _noteText
				_noteLabel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				_noteLabel.custom_minimum_size = Vector2(170, 0)
				_noteLabel.modulate = Color(0.68, 0.76, 0.88)
				_noteLabel.add_theme_font_size_override("font_size", 11)
				_graphNode.add_child(_noteLabel)
		_graphNode.set_slot(0, true, 0, Color(0, 0, 0, 0), true, 0, Color(0, 0, 0, 0))
		# 只收起卡片正文 (标题栏保留); 子节点是独立 GraphNode, 不受影响.
		if IsCardCollapsed(str(_nodeId)):
			# 标题栏容器引用
			var _titlebarRef := _graphNode.get_titlebar_hbox()
			# 隐藏除标题栏外的卡片正文
			for _sub in _graphNode.get_children():
				if _sub == _titlebarRef:
					continue
				if _sub is CanvasItem:
					(_sub as CanvasItem).visible = false
		# 把图节点加入画布并登记双向名字映射
		graph.add_child(_graphNode)
		nameToId[str(_graphNode.name)] = str(_nodeId)
		idToName[str(_nodeId)] = str(_graphNode.name)
		_graphNode.position_offset_changed.connect(OnGraphNodeMoved.bind(str(_nodeId)))
		lastOffsets[str(_nodeId)] = _graphNode.position_offset
		if str(_nodeId) == selectedId:
			_graphNode.selected = true
	# 按边连接各图节点
	for _edge in edges:
			# 边起点图节点名
			var _fromName := str(idToName.get(str(_edge.get("from", "")), ""))
			# 边终点图节点名
			var _toName := str(idToName.get(str(_edge.get("to", "")), ""))
			if _fromName.is_empty() or _toName.is_empty():
				continue
			graph.connect_node(StringName(_fromName), 0, StringName(_toName), 0)
	# 连接完成后同步折叠显隐并刷新节点清单与状态栏
	ApplyCollapseVisibility()
	SnapshotOffsets()
	graph.queue_redraw()
	RefreshNodePicker()
	if graph.get_child_count() > 0:
		SetStatus("节点 %d 个，连接 %d 条。" % [nodes.size(), edges.size()])
	if not btManualLayout:
		ScheduleMeasuredLayout()


# ------------------------------------------------------------------ 折叠 / 子树拖动

## 直接子节点 (按连线顺序).
func ChildrenIds(nodeId: String) -> Array:
	# 收集到的直接子节点
	var _out: Array = []
	# 遍历所有连线筛选起点匹配的边
	for _edge in edges:
		if str(_edge.get("from", "")) == nodeId:
			# 子节点 id
			var _toId := str(_edge.get("to", ""))
			if nodes.has(_toId):
				_out.append(_toId)
	return _out


# 判断节点是否有直接子节点
func HasChildren(nodeId: String) -> bool:
	return not ChildrenIds(nodeId).is_empty()


## 所有子孙 (不含自己; 折叠隐藏的也算, 拖动时要一起走).
func DescendantsOf(nodeId: String) -> Array:
	# 收集到的子孙节点
	var _out: Array = []
	# 已访问集合, 防止环
	var _seen := {nodeId: true}
	# 待展开节点栈
	var _stack: Array = ChildrenIds(nodeId)
	while not _stack.is_empty():
		# 当前弹栈节点
		var _cur := str(_stack.pop_back())
		if _seen.has(_cur):
			continue
		_seen[_cur] = true
		_out.append(_cur)
		_stack.append_array(ChildrenIds(_cur))
	return _out


# 节点是否整支折叠
func IsCollapsed(nodeId: String) -> bool:
	# 节点数据
	var _nodeData: Dictionary = nodes.get(nodeId, {}) as Dictionary
	return bool(_nodeData.get("collapsed", false))


## 只收起卡片正文 (标题仍显示), 子节点不受影响.
func IsCardCollapsed(nodeId: String) -> bool:
	# 节点数据
	var _nodeData: Dictionary = nodes.get(nodeId, {}) as Dictionary
	return bool(_nodeData.get("cardCollapsed", false))


# 收集整支折叠的节点 id 并排序
func CollapsedIds() -> Array:
	# 折叠节点 id 列表
	var _ids: Array = []
	# 遍历节点筛选折叠标记
	for _nodeId in nodes.keys():
		if bool((nodes[_nodeId] as Dictionary).get("collapsed", false)):
			_ids.append(str(_nodeId))
	_ids.sort()
	return _ids


# 收集说明已折叠的节点 id 并排序
func NoteFoldedIds() -> Array:
	# 折叠节点 id 列表
	var _ids: Array = []
	# 遍历节点筛选说明折叠标记
	for _nodeId in nodes.keys():
		if bool((nodes[_nodeId] as Dictionary).get("noteFolded", false)):
			_ids.append(str(_nodeId))
	_ids.sort()
	return _ids


## 卡片正文折叠的节点 (只留标题); 与整支折叠, 说明折叠分开存.
func CardCollapsedIds() -> Array:
	# 折叠节点 id 列表
	var _ids: Array = []
	# 遍历节点筛选卡片折叠标记
	for _nodeId in nodes.keys():
		if bool((nodes[_nodeId] as Dictionary).get("cardCollapsed", false)):
			_ids.append(str(_nodeId))
	_ids.sort()
	return _ids


## 被折叠祖先盖住的节点集合 (这些节点在画布上隐藏, 连线也一并隐藏).
func HiddenByCollapse() -> Dictionary:
	# 被折叠祖先盖住的节点集合
	var _hidden := {}
	# 遍历折叠节点收集其全部子孙
	for _nodeId in nodes.keys():
		# 当前节点 id
		var _id := str(_nodeId)
		if not IsCollapsed(_id):
			continue
		# 把子孙逐个标记为隐藏
		for _childId in DescendantsOf(_id):
			_hidden[_childId] = true
	return _hidden


# 按折叠状态设置各图节点可见性并重绘连线
func ApplyCollapseVisibility() -> void:
	if graph == null:
		return
	# 应隐藏的节点集合
	var _hidden := HiddenByCollapse()
	# 遍历已建图节点同步可见性
	for _nodeId in idToName.keys():
		# 当前节点 id
		var _id := str(_nodeId)
		# 对应的图节点
		var _graphNode := graph.get_node_or_null(NodePath(str(idToName[_id])))
		if _graphNode is GraphNode:
			(_graphNode as GraphNode).visible = not _hidden.has(_id)
	graph.queue_redraw()


## 只折叠说明文字, 节点和子节点都不动.
func OnToggleNoteFold(nodeId: String) -> void:
	if not nodes.has(nodeId):
		return
	# 节点数据
	var _nodeData: Dictionary = nodes[nodeId]
	if bool(_nodeData.get("noteFolded", false)):
		_nodeData.erase("noteFolded")
	else:
		_nodeData["noteFolded"] = true
	MarkDirty()
	RebuildGraph()


# 切换整支折叠并刷新按钮与状态提示
func OnToggleCollapse(nodeId: String) -> void:
	if not nodes.has(nodeId):
		return
	# 节点数据
	var _nodeData: Dictionary = nodes[nodeId]
	# 折叠后的目标状态
	var _fold := not bool(_nodeData.get("collapsed", false))
	if _fold:
		_nodeData["collapsed"] = true
	else:
		_nodeData.erase("collapsed")
	# 标脏并刷新显隐与折叠按钮, 更新状态提示
	MarkDirty()
	ApplyCollapseVisibility()
	RefreshFoldButton(nodeId)
	if _fold:
		SetStatus("已折叠「%s」：%d 个子孙节点隐藏（数据保留，点 + 展开）。"
			% [NodeDisplay(nodeId), DescendantsOf(nodeId).size()])
	else:
		SetStatus("已展开「%s」。" % NodeDisplay(nodeId))


## 只收起这张卡片的正文 (标题和子节点都保留).
func OnToggleCardCollapse(nodeId: String) -> void:
	if not nodes.has(nodeId):
		return
	# 节点数据
	var _nodeData: Dictionary = nodes[nodeId]
	if bool(_nodeData.get("cardCollapsed", false)):
		_nodeData.erase("cardCollapsed")
		SetStatus("已展开「%s」的卡片内容。" % NodeDisplay(nodeId))
	else:
		_nodeData["cardCollapsed"] = true
		SetStatus("已收起「%s」的卡片内容（子节点仍显示，点 ▸ 展开）。"
			% NodeDisplay(nodeId))
	# 标脏并重建画布以反映卡片折叠
	MarkDirty()
	RebuildGraph()


## 标题栏减号按钮, 折叠整支 (隐藏子孙), 卡片本身不动.
func MakeFoldButton(nodeId: String) -> Button:
	# 新建的整支折叠按钮
	var _fold := Button.new()
	_fold.name = "foldButton"
	_fold.flat = true
	_fold.focus_mode = Control.FOCUS_NONE
	_fold.custom_minimum_size = Vector2(20, 20)
	_fold.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# 按钮文字随折叠状态切换并绑定切换动作
	_fold.text = "+" if IsCollapsed(nodeId) else "-"
	_fold.add_theme_font_size_override("font_size", 16)
	_fold.add_theme_color_override("font_color", Color(0.84, 0.78, 0.58))
	_fold.add_theme_color_override("font_hover_color", Color(1.0, 0.94, 0.72))
	_fold.tooltip_text = "展开整支" if IsCollapsed(nodeId) else "折叠整支（隐藏子孙节点）"
	_fold.pressed.connect(OnToggleCollapse.bind(nodeId))
	return _fold


## 标题栏倒三角按钮, 只收起卡片正文, 子节点仍然显示.
func MakeCardFoldButton(nodeId: String) -> Button:
	# 新建的卡片折叠按钮
	var _fold := Button.new()
	_fold.name = "cardFoldButton"
	_fold.flat = true
	_fold.focus_mode = Control.FOCUS_NONE
	_fold.custom_minimum_size = Vector2(20, 20)
	_fold.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# 按钮文字随卡片折叠状态切换并绑定切换动作
	_fold.text = "▸" if IsCardCollapsed(nodeId) else "▾"
	_fold.add_theme_font_size_override("font_size", 16)
	_fold.add_theme_color_override("font_color", Color(0.84, 0.78, 0.58))
	_fold.add_theme_color_override("font_hover_color", Color(1.0, 0.94, 0.72))
	_fold.tooltip_text = "展开卡片内容" if IsCardCollapsed(nodeId) else "只收起卡片内容（子节点仍显示）"
	_fold.pressed.connect(OnToggleCardCollapse.bind(nodeId))
	return _fold


# 增删或刷新节点标题栏上的整支折叠按钮
func RefreshFoldButton(nodeId: String) -> void:
	if graph == null:
		return
	# 节点 id 对应的图节点名
	var _nodeName := str(idToName.get(nodeId, ""))
	if _nodeName.is_empty():
		return
	# 图节点实例
	var _graphNode := graph.get_node_or_null(NodePath(_nodeName)) as GraphNode
	if _graphNode == null:
		return
	# 节点标题栏容器
	var _titlebar := _graphNode.get_titlebar_hbox()
	if _titlebar == null:
		return
	# 已有的整支折叠按钮
	var _fold := _titlebar.get_node_or_null("foldButton") as Button
	# 节点现在是否有直接子节点
	var _hasChildren := HasChildren(nodeId)
	if _hasChildren and _fold == null:
		# 连线上新增子节点, 补上减号按钮, 并保持在倒三角按钮左边.
		var _cardFold := _titlebar.get_node_or_null("cardFoldButton") as Button
		# 新补的折叠按钮
		var _button := MakeFoldButton(nodeId)
		_titlebar.add_child(_button)
		if _cardFold != null:
			_titlebar.move_child(_button, _cardFold.get_index())
	elif not _hasChildren and _fold != null:
		_titlebar.remove_child(_fold)
		_fold.queue_free()
	elif _fold != null:
		# 折叠后的目标状态
		var _folded := IsCollapsed(nodeId)
		_fold.text = "+" if _folded else "-"
		_fold.tooltip_text = "展开整支" if _folded else "折叠整支（隐藏子孙节点）"


## 节点说明, props.note 是用户在面板里手写或修改的说明.
## 兼容早期写进 props.desc 的节点 (只读回退, 不改写数据).
func NodeNoteOf(nodeData: Dictionary) -> String:
	# 节点属性
	var _props := AsDict(nodeData.get("props", {}))
	# 取节点说明, 没有则回退旧字段 desc
	var _note := str(_props.get("note", "")).strip_edges()
	if _note.is_empty():
		_note = str(_props.get("desc", "")).strip_edges()
	return _note


## 写节点说明, 空串就删掉这个键, 保持数据干净.
func SetNodeNote(ownerId: String, text: String) -> void:
	if ownerId.is_empty() or not nodes.has(ownerId):
		return
	# 节点数据
	var _nodeData: Dictionary = nodes[ownerId]
	# 深拷贝节点属性
	var _props := AsDict(_nodeData.get("props", {})).duplicate(true)
	# 去掉首尾空白的说明文本
	var _trimmed := text.strip_edges()
	if _trimmed.is_empty():
		_props.erase("note")
	else:
		_props["note"] = text
	_nodeData["props"] = _props
	nodes[ownerId] = _nodeData
	MarkDirty()
	RebuildGraph()


# 生成画布卡片上的节点摘要文本
func NodeSummary(nodeId: String, nodeData: Dictionary) -> String:
	# 节点类型
	var _nodeType := str(nodeData.get("type", ""))
	# 节点属性
	var _props := AsDict(nodeData.get("props", {}))
	# 直接子节点数量
	var _childCount := 0
	# 统计以本节点为起点的边
	for _edge in edges:
		if str(_edge.get("from", "")) == nodeId:
			_childCount += 1
	# 条件节点按是否组合条件分别取摘要
	match _nodeType:
		"condition":
			if ConditionIsComplex(_props):
				return "名称：组合条件"
			return CheckSummary(_props)
		_:
			pass
	# 业务条件节点走业务表摘要
	if businessIds.has(_nodeType):
		return BusinessSummary(_nodeType, _props)
	match _nodeType:
		"action":
			return ActionSummary(_props)
		"subtree":
			# 引用的图 id
			var _ref := str(_props.get("tree", "")).strip_edges()
			return "引用图：" + (TreeDisplay(_ref) if not _ref.is_empty() else "（未选）")
		"sequence":
			if _childCount == 0:
				return "还没接子节点：按顺序执行，全部成功才算成功"
			return "按顺序执行下面 %d 步：每步成功才继续" % _childCount
		# 选择 优先级与并行节点的摘要文案
		"selector":
			if _childCount == 0:
				return "还没接子节点：从上往下试，命中一个就停"
			return "从上往下试 %d 个分支：命中一个就停" % _childCount
		"prioritySelector":
			return "按优先级从大到小选（%d 个分支）" % _childCount
		"scoreSelector":
			return "先筛条件，再按分挑 1 个分支（共 %d 个）" % _childCount
		"parallel":
			return "同时跑 %d 个分支（动作只取第一个）" % _childCount
		# 随机选择 取反 冷却与强制成功节点的摘要文案
		"randomSelector":
			return "随机挑 1 个分支（共 %d 个）" % _childCount
		"inverter":
			return "把子节点的结果反过来（成功变失败）"
		"cooldown":
			return "冷却中整支失败（%d 个子节点）" % _childCount
		"forceSuccess":
			return "子节点失败也当成功（%d 个子节点）" % _childCount
		# 强制失败 重复与兜底节点的摘要文案
		"forceFail":
			return "子节点成功也当失败（%d 个子节点）" % _childCount
		"repeat":
			return "把子节点重复 %s 次" % str(_props.get("times", 1))
		_:
			return "子节点：%d" % _childCount


## 业务条件节点摘要, 节点名加它自己的参数 (按业务表里的字段走).
func BusinessSummary(nodeType: String, props: Dictionary) -> String:
	# 摘要首行为 名称 加类型中文名
	var _text := "名称：" + TypeLabel(nodeType)
	# 逐个追加业务字段显示
	for _field in AsArray(nodeFields.get(nodeType, [])):
		if not (_field is Dictionary):
			continue
		# 字段键名
		var _key := str((_field as Dictionary).get("key", ""))
		if not props.has(_key):
			continue
		_text += "
%s：%s" % [str((_field as Dictionary).get("label", _key)),
			ValueDisplay(_field, props.get(_key))]
	return _text


## 条件摘要, 中文条件名加目标 (NPC / 状态 / 技能 / 物品 / 任务) 加数值 (带单位).
func CheckSummary(cond: Dictionary) -> String:
	# 条件 id
	var _check := str(cond.get("check", "always"))
	# 摘要首行为 名称 加条件中文名
	var _text := "名称：" + CheckLabel(_check)
	# 条件登记项
	var _entry := SchemaCheck(_check)
	if bool(_entry.get("operator", false)):
		# 左值 id
		var _leftId := str(cond.get("left", ""))
		# 左值显示名
		var _leftLabel := _leftId
		# 在左值表里查中文名
		for _item in AsArray(schema.get("leftValues", [])):
			if _item is Dictionary and str((_item as Dictionary).get("id", "")) == _leftId:
				_leftLabel = str((_item as Dictionary).get("label", _leftId))
				break
		_text += "
左值：" + _leftLabel
		# 左值附加的目标变量键
		var _theKey := str(cond.get("key", "")).strip_edges()
		if not _theKey.is_empty():
			_text += " · " + BbKeyDisplay(_theKey)
		if _check != "exists":
			_text += "
数值：" + str(cond.get("value", ""))
		return _text
	# 条件字段定义
	var _fields := AsArray(_entry.get("fields", []))
	# 逐字段追加目标与数值
	for _field in _fields:
		if not (_field is Dictionary):
			continue
		# 字段键名
		var _key := str((_field as Dictionary).get("key", ""))
		if not cond.has(_key):
			continue
		# 字段当前值
		var _value: Variant = cond.get(_key)
		if _key == "key":
			_text += "\n目标：" + ValueDisplay(_field, _value)
		elif _key == "value":
			_text += "\n数值：" + ValueDisplay(_field, _value)
	return _text


## 动作摘要, 中文动作名加关键参数 (写变量 / 引用图 / 技能 / 道具).
func ActionSummary(props: Dictionary) -> String:
	# 动作类型 id
	var _kind := str(props.get("action", "cast"))
	# 摘要首行为 名称 加动作中文名
	var _text := "名称：" + KindLabel(_kind)
	if _kind == "cast":
		# 技能 id
		var _skill := str(props.get("skillId", ""))
		if not _skill.is_empty():
			_text += "\n技能：" + SkillDisplay(_skill)
		else:
			_text += "\n按标签：" + SkillTagLabel(str(props.get("tag", "attack")))
	elif _kind == "set" or _kind == "add":
		_text += "\n" + BbWriteSummary(props)
	elif _kind == "useItem":
		# 道具 id
		var _item := str(props.get("item", ""))
		_text += "\n道具：" + (ItemDisplay(_item) if not _item.is_empty() else "（自动挑）")
	return _text


# 黑板写值动作的摘要, 显示变量中文名与值
func BbWriteSummary(props: Dictionary) -> String:
	# 目标变量键
	var _key := str(props.get("key", ""))
	# 写入值的显示文本
	var _valueText := ValueText(props.get("value", ""))
	if str(bbValueSources.get(_key, "")) == "npc":
		_valueText = NpcDisplay(str(props.get("value", "")))
	return "变量：%s = %s" % [BbKeyDisplay(_key), _valueText]


# 按人物 id 查中文名, 找不到给未知人物
func NpcDisplay(npcId: String) -> String:
	# 在人物选项里按值匹配
	for _option in NpcOptions():
		if _option is Dictionary and SameValue((_option as Dictionary).get("value", ""), npcId):
			return str((_option as Dictionary).get("label", "未知人物"))
	return "未知人物"


# 按技能 id 查中文名, 找不到给未知技能
func SkillDisplay(skillId: String) -> String:
	# 在技能选项里按值匹配
	for _option in SkillOptions():
		if _option is Dictionary and SameValue((_option as Dictionary).get("value", ""), skillId):
			return str((_option as Dictionary).get("label", "未知技能"))
	return "未知技能"


# 按物品 id 查中文名, 找不到给未知物品
func ItemDisplay(itemId: String) -> String:
	# 在物品选项里按值匹配
	for _option in ItemOptions():
		if _option is Dictionary and SameValue((_option as Dictionary).get("value", ""), itemId):
			return str((_option as Dictionary).get("label", "未知物品"))
	return "未知物品"


## 字段值的中文显示, 下拉类走数据表或黑板中文名, 数值带单位.
func ValueDisplay(field: Dictionary, value: Variant) -> String:
	# 字段类型
	var _fieldType := str(field.get("type", "text"))
	match _fieldType:
		"npc":
			# 人物下拉取值对应中文名
			for _option in NpcOptions():
				if _option is Dictionary and SameValue((_option as Dictionary).get("value", ""), value):
					return str((_option as Dictionary).get("label", "未知人物"))
			return "未知人物"
		"status":
			# 状态下拉取值对应中文名
			for _option in StatusOptions():
				if _option is Dictionary and SameValue((_option as Dictionary).get("value", ""), value):
					return str((_option as Dictionary).get("label", "未知状态"))
			return "未知状态"
		"skill":
			return SkillDisplay(IdText(value))
		"item":
			return ItemDisplay(IdText(value))
		"quest":
			# 任务下拉取值对应中文名
			for _option in QuestOptions():
				if _option is Dictionary and SameValue((_option as Dictionary).get("value", ""), value):
					return str((_option as Dictionary).get("label", "未知任务"))
			return "未知任务"
		"tree":
			# 引用图 黑板键与事件等类型的显示
			return TreeDisplay(str(value))
		"bbKey":
			return BbKeyDisplay(str(value))
		"event":
			return str(emotionEvents.get(str(value), "未知事件"))
		"speechLine":
			# 台词下拉取值对应中文名
			for _option in SpeechLineOptions():
				if _option is Dictionary and SameValue((_option as Dictionary).get("value", ""), value):
					return str((_option as Dictionary).get("label", "未知台词"))
			return "未知台词"
		"skillTag":
			return SkillTagLabel(str(value))
		"place":
			# 地点种类下拉取值对应中文名, 留空显示按坐标
			for _option in PlaceOptions():
				if _option is Dictionary and SameValue((_option as Dictionary).get("value", ""), value):
					return str((_option as Dictionary).get("label", "未知地点"))
			return "未知地点"
		"relationAxis":
			# 关系轴下拉取值对应中文名, 留空显示未选择
			if str(value).is_empty():
				return "（未选择）"
			return AxisLabelOf("valueAxes.json", str(value))
		"scopeRole":
			# 角色范围身份中文名
			var _roleKey := str(value)
			if _roleKey.is_empty():
				return "（未指定）"
			return ROLE_SCOPE.LabelOf(_roleKey)
		"knowledgeType":
			# 知识类别中文名，id 为 int
			var _typeId := int(value) if (value is int or value is float) else 0
			if _typeId <= 0:
				return "（未选择知识类型）"
			for _typeRow in AsArray(DataDict("knowledge.json").get("types", [])):
				if _typeRow is Dictionary and int((_typeRow as Dictionary).get("id", 0)) == _typeId:
					return str((_typeRow as Dictionary).get("name", _typeId))
			return str(_typeId)
		"scopeTags":
			# 目标类别多选中文名
			var _tagNames: Array = []
			for _tagRaw in AsArray(value):
				var _tagKey := str(_tagRaw)
				var _tagLabel := _tagKey
				for _optRaw in ROLE_SCOPE.TagOptions():
					if str((_optRaw as Dictionary).get("value", "")) == _tagKey:
						_tagLabel = str((_optRaw as Dictionary).get("label", _tagKey))
						break
				_tagNames.append(_tagLabel)
			if _tagNames.is_empty():
				return "（未指定类别）"
			return " / ".join(_tagNames)
		"scoreRef":
			# 分值引用中文名（留空 = 固定值）
			var _refKey := str(value)
			if _refKey.is_empty():
				return "（固定值）"
			for _refOpt in ScoreRefOptions():
				if _refOpt is Dictionary and SameValue((_refOpt as Dictionary).get("value", ""), _refKey):
					return str((_refOpt as Dictionary).get("label", _refKey))
			return _refKey
		"enum":
			# 枚举字段取值对应中文名
			for _option in AsArray(field.get("options", [])):
				if _option is Dictionary and SameValue((_option as Dictionary).get("value", ""), value):
					return str((_option as Dictionary).get("label", "未知选项"))
			return "未知选项"
	# 字段后缀单位
	var _suffix := str(field.get("suffix", ""))
	if value is Array:
		return "%s ~ %s%s" % [
			ValueText(value[0]) if value.size() > 0 else "",
			ValueText(value[1]) if value.size() > 1 else "", _suffix]
	return ValueText(value) + _suffix


## 数值显示, 整数值不显示 .0; 其余保留两位以内.
func ValueText(value: Variant) -> String:
	if value is int:
		return str(value)
	if value is float:
		# 浮点整数化或用两位小数显示
		if is_equal_approx(value, roundf(value)):
			return str(int(roundf(value)))
		return String.num(value, 2)
	if value is bool:
		return "开" if bool(value) else "关"
	return str(value)


# 把画布上节点的实际位置同步回模型, 有位移就标脏
func SyncPositions() -> void:
	if graph == null:
		return
	# 遍历所有已建图节点的 id
	for _nodeId in idToName.keys():
		# 对应的图节点名
		var _nodeName := str(idToName[_nodeId])
		# 图里的节点实例
		var _graphNode := graph.get_node_or_null(NodePath(_nodeName))
		if _graphNode is GraphNode:
			if nodes.has(_nodeId):
				# 画布上的当前位置
				var _newPos: Vector2 = (_graphNode as GraphNode).position_offset
				# 模型里记录的旧位置
				var _oldPos: Variant = (nodes[_nodeId] as Dictionary).get("pos", Vector2(80, 80))
				if not (_oldPos is Vector2) or (_oldPos as Vector2).distance_to(_newPos) > 0.5:
					nodes[_nodeId]["pos"] = _newPos
					MarkDirty()


# 选中图节点后刷新侧栏参数
func OnNodeSelected(node: Node) -> void:
	if not (node is GraphNode):
		return
	# 节点元数据里存的业务 id
	var _nodeId := str(node.get_meta("aiId", ""))
	if _nodeId.is_empty() or not nodes.has(_nodeId):
		return
	selectedRef = ""
	if _nodeId == selectedId:
		return
	selectedId = _nodeId
	LoadNodeIntoSidebar(_nodeId)


# 取消选中时的占位回调
func OnNodeDeselected(node: Node) -> void:
	if node is GraphNode:
		pass


# 删除当前选中节点
func OnDeleteSelected() -> void:
	if selectedId.is_empty():
		SetStatus("没有选中的节点。")
		return
	DeleteIds([selectedId])


# 批量删除节点及相连的边, 并清理选中状态
func DeleteIds(ids: Array) -> void:
	if ids.is_empty():
		return
	importIssues.clear()
	# 逐个从模型里移除节点
	for _nodeId in ids:
		nodes.erase(str(_nodeId))
	edges = edges.filter(func(edge: Dictionary) -> bool:
		return not ids.has(str(edge.get("from", ""))) and not ids.has(str(edge.get("to", "")))
	)
	MarkDirty()
	# 删到选中节点时清空参数区并收起轨迹入口
	if ids.has(selectedId):
		selectedId = ""
		ClearParams()
		if pathButton != null:
			pathButton.visible = false
		SyncPathEditorTarget()
	RebuildGraph()
	SetStatus("已删除 %d 个节点。" % ids.size())


# 画布上请求连线时写入边并同步折叠显隐
func OnConnectionRequest(fromNode: StringName, fromPort: int, toNode: StringName, toPort: int) -> void:
	# 起点业务 id
	var _fromId := str(nameToId.get(str(fromNode), ""))
	# 终点业务 id
	var _toId := str(nameToId.get(str(toNode), ""))
	if _fromId.is_empty() or _toId.is_empty():
		return
	if _fromId == _toId:
		SetStatus("节点不能连接到自己。")
		return
	if HasEdge(_fromId, _toId):
		return
	# 写入新边并同步画布连线与折叠按钮
	importIssues.clear()
	edges.append({"from": _fromId, "to": _toId})
	MarkDirty()
	graph.connect_node(fromNode, fromPort, toNode, toPort)
	RefreshFoldButton(_fromId)
	ApplyCollapseVisibility()
	SetStatus("已添加连接：%s → %s" % [NodeDisplay(_fromId), NodeDisplay(_toId)])


# 画布上断开连线时从模型删边并同步折叠显隐
func OnDisconnectionRequest(fromNode: StringName, fromPort: int, toNode: StringName, toPort: int) -> void:
	# 起点业务 id
	var _fromId := str(nameToId.get(str(fromNode), ""))
	# 终点业务 id
	var _toId := str(nameToId.get(str(toNode), ""))
	importIssues.clear()
	# 倒序找匹配的边后删除
	for _i in range(edges.size() - 1, -1, -1):
		# 当前遍历到的边
		var _edge: Dictionary = edges[_i]
		if str(_edge.get("from", "")) == _fromId and str(_edge.get("to", "")) == _toId:
			edges.remove_at(_i)
			break
	MarkDirty()
	graph.disconnect_node(fromNode, fromPort, toNode, toPort)
	RefreshFoldButton(_fromId)
	ApplyCollapseVisibility()
	SetStatus("已删除连接：%s → %s" % [NodeDisplay(_fromId), NodeDisplay(_toId)])


# 画布删除请求, 把图节点名换成业务 id 后批量删除
func OnDeleteNodesRequest(nodeNames: Array) -> void:
	# 收集到的业务 id
	var _ids: Array = []
	# 把每个图节点名换成业务 id
	for _nodeName in nodeNames:
		# 业务 id
		var _nodeId := str(nameToId.get(str(_nodeName), ""))
		if not _nodeId.is_empty():
			_ids.append(_nodeId)
	DeleteIds(_ids)


# ------------------------------------------------------------------ 节点属性编辑

func LoadNodeIntoSidebar(nodeId: String) -> void:
	if not nodes.has(nodeId):
		return
	selectedId = nodeId
	# 选中节点数据
	var _nodeData: Dictionary = nodes[nodeId]
	RefreshTypeOptions()
	# 选中节点类型
	var _nodeType := str(_nodeData.get("type", ""))
	# 节点类型下拉里的下标
	var _typeIndex := typeValues.find(_nodeType)
	if _typeIndex < 0:
		typeValues.append(_nodeType)
		nodeTypePicker.add_item(TypeLabel(_nodeType))
		nodeTypePicker.set_item_metadata(nodeTypePicker.item_count - 1, _nodeType)
		_typeIndex = typeValues.size() - 1
	structuredSyncing = true
	nodeTypePicker.select(_typeIndex)
	structuredSyncing = false
	# 节点属性
	var _props := AsDict(_nodeData.get("props", {}))
	# 轨迹预设按钮只跟着 "动作 -- 轨迹" 叶子走, 其他节点上没有这个功能.
	if pathButton != null:
		pathButton.visible = _nodeType == "action" and str(_props.get("action", "")) == "path"
	RebuildParams(_nodeType, _props)
	RefreshNodePicker()
	# 类型说明放在 RebuildParams 之后写 (重建参数区会先清空这块).
	if typeDescLabel != null:
		typeDescLabel.text = TypeDesc(_nodeType)
	# 选中或类型变化后, 轨迹编辑窗口还开着但目标已经不是它编辑的节点就收起来.
	SyncPathEditorTarget()


## 收起动态参数区 (没有选中节点时).
func ClearParams() -> void:
	if typeDescLabel != null:
		typeDescLabel.text = ""
	if paramsBox == null:
		return
	# 逐个移除并释放参数区子控件
	for _child in paramsBox.get_children():
		paramsBox.remove_child(_child)
		_child.queue_free()
	# 清空旧控件指针与条件编辑上下文
	btActionPicker = null
	whenPicker = null
	graphPicker = null
	condActive = false
	condWriter = Callable()
	condRoot = {}
	condPath = []


# 添加节点按钮, 解析添加列表的值并建节点
func OnAddNode() -> void:
	importIssues.clear()
	# 添加列表当前选中下标
	var _index := addTypePicker.selected
	if _index < 0 or _index >= addTypeValues.size():
		return
	# 添加列表里的原始值
	var _rawType := str(addTypeValues[_index])
	if _rawType.is_empty():
		return
	# 实际要建的节点类型
	var _nodeType := _rawType
	# 条件预设的检查 id
	var _presetCheck := ""
	if _rawType.begins_with("cond:"):
		_nodeType = "condition"
		_presetCheck = _rawType.trim_prefix("cond:")
	CreateNode(_nodeType, _presetCheck)


## 建一个节点并选中它 (添加列表和探针共用; presetCheck 只对条件节点生效).
func CreateNode(nodeType: String, presetCheck: String = "") -> String:
	# 新节点唯一 id
	var _nodeId := UniqueId(nodeType + "1")
	# 新节点默认属性
	var _props := NewNodeProps(nodeType)
	if not presetCheck.is_empty():
		_props["check"] = presetCheck
		FillConditionDefaults(_props, presetCheck)
	# 冷却键是内部标识 (界面不显示), 新节点直接用节点 id, 避免让用户填英文键.
	if nodeType == "cooldown" and str(_props.get("key", "")).is_empty():
		_props["key"] = _nodeId
	# 新节点自带一句说明 (来自参数表的 desc), 用户可以改成自己的话.
	var _autoNote := SchemaDescOf(nodeType, _props)
	if not _autoNote.is_empty():
		_props["note"] = _autoNote
	# 按网格自动摆位的新节点坐标
	var _pos := Vector2(80 + (nodes.size() % 4) * 240, 80 + int(nodes.size() / 4) * 140)
	nodes[_nodeId] = {"type": nodeType, "props": _props, "pos": _pos}
	MarkDirty()
	selectedId = _nodeId
	RebuildGraph()
	LoadNodeIntoSidebar(_nodeId)
	SetStatus("已添加：%s" % NodeDisplay(_nodeId))
	return _nodeId


## 新算子条件的默认左值, 挑第一个不需要键的 (状态时长 / 敌人数 / 回合数...),
## 免得刚选完 "大于" 就红一条 "左值还缺一个目标".
func DefaultLeftId() -> String:
	# 优先找不需要额外目标的左值
	for _entry in LeftValueEntries():
		# 当前左值定义
		var _item: Dictionary = _entry
		if str(_item.get("needsKey", "")).is_empty():
			return str(_item.get("id", ""))
	# 全部可用左值
	var _lefts := LeftValueEntries()
	return str((_lefts[0] as Dictionary).get("id", "")) if not _lefts.is_empty() else ""


## 条件节点的默认参数, 算子补左值 (和比较值), 专用条件补它自己字段的默认.
func FillConditionDefaults(props: Dictionary, check: String) -> void:
	# 条件登记项
	var _entry := SchemaCheck(check)
	if bool(_entry.get("operator", false)):
		props["left"] = DefaultLeftId()
		if check != "exists":
			props["value"] = "" if (check == "eq" or check == "neq") else 0
		return
	# 按参数表填自动字段默认值
	for _field in AsArray(_entry.get("fields", [])):
		if not (_field is Dictionary):
			continue
		if not bool((_field as Dictionary).get("auto", true)):
			continue
		props[str((_field as Dictionary).get("key", ""))] = FieldDefault(_field)


## 新节点的默认属性, 动作与状态用参数表里的规范动作; 结构节点用参数表默认字段.
func NewNodeProps(nodeType: String) -> Dictionary:
	match nodeType:
		"condition":
			return {"check": "always"}
		"action":
			# 动作 引用 重复与冷却节点的默认属性
			return CanonicalAction(DefaultActionKind(), {})
		"subtree":
			return {"tree": ""}
		"repeat":
			return FieldsDefaults(AsArray(nodeFields.get("repeat", [])))
		"cooldown":
			return FieldsDefaults(AsArray(nodeFields.get("cooldown", [])))
	# 业务条件节点, 自己的字段默认值 (距离 / 概率...) 直接按业务表生成.
	if businessIds.has(nodeType):
		return FieldsDefaults(AsArray(nodeFields.get(nodeType, [])))
	return {}


# 按字段定义表生成默认值字典
func FieldsDefaults(fields: Array) -> Dictionary:
	# 默认值结果
	var _out: Dictionary = {}
	# 逐个字段取默认值
	for _field in fields:
		if not (_field is Dictionary):
			continue
		# 字段键名
		var _key := str((_field as Dictionary).get("key", ""))
		if _key.is_empty():
			continue
		if str((_field as Dictionary).get("type", "")) == "point":
			continue
		_out[_key] = FieldDefault(_field)
	return _out


## 节点类型下拉即时生效, 选中即转换, 不靠 "应用修改".
## 属性按新类型重置; 画布标题, 摘要, 轨迹预设按钮一起跟上.
func OnNodeTypeChanged(index: int) -> void:
	if structuredSyncing:
		return
	if index < 0 or index >= typeValues.size():
		return
	if selectedId.is_empty() or not nodes.has(selectedId):
		return
	# 新类型
	var _newType := str(typeValues[index])
	# 选中节点数据
	var _nodeData: Dictionary = nodes[selectedId]
	# 旧类型
	var _oldType := str(_nodeData.get("type", ""))
	if _newType == _oldType:
		return
	importIssues.clear()
	_nodeData["type"] = _newType
	# 按新类型重建属性, 冷却节点补内部键
	_nodeData["props"] = ConvertedProps(_oldType, _newType, AsDict(_nodeData.get("props", {})))
	if _newType == "cooldown":
		(_nodeData["props"] as Dictionary)["key"] = selectedId
	nodes[selectedId] = _nodeData
	MarkDirty()
	RebuildGraph()
	LoadNodeIntoSidebar(selectedId)
	SetStatus("节点类型已切换：%s → %s，属性已按新类型重置。" % [TypeLabel(_oldType), TypeLabel(_newType)])


## 类型转换规则, 展示字段 (name 与 desc) 尽量保留, 其余按新类型的参数表重建.
func ConvertedProps(oldType: String, newType: String, props: Dictionary) -> Dictionary:
	# 需要保留的展示字段
	var _keep := {}
	# 保留名称与说明两个字段
	for _key in ["name", "desc"]:
		if props.has(_key):
			_keep[_key] = props[_key]
	match newType:
		"condition":
			return {"check": "always"}
		"action":
			# 按默认动作生成的规范动作
			var _action := CanonicalAction(DefaultActionKind(), {})
			# 把保留字段写回新动作属性
			for _key in _keep.keys():
				_action[_key] = _keep[_key]
			return _action
		"repeat":
			_keep["times"] = int(props.get("times", 1))
			return _keep
		"subtree":
			_keep["tree"] = str(props.get("tree", ""))
			return _keep
		# 冷却类型转换保留旧键并取默认秒数
		"cooldown":
			_keep["key"] = str(props.get("key", ""))
			_keep["seconds"] = float(props.get("seconds", 5))
			return _keep
		_:
			return _keep


## 下拉选动作后生成的规范动作, 默认参数全部来自参数表 (面板不写死动作字段).
func CanonicalAction(kind: String, oldAction: Dictionary) -> Dictionary:
	if str(oldAction.get("action", "")) == kind:
		return oldAction.duplicate(true)
	# 规范动作的起始字典
	var _out := {"action": kind}
	# 动作登记项
	var _entry := SchemaAction(kind)
	# 按参数表填自动字段默认值
	for _field in AsArray(_entry.get("fields", [])):
		if not (_field is Dictionary):
			continue
		if not bool((_field as Dictionary).get("auto", true)):
			continue
		# 字段类型
		var _fieldType := str((_field as Dictionary).get("type", "text"))
		if _fieldType == "point":
			if bool((_field as Dictionary).get("optional", false)):
				continue
			_out[str((_field as Dictionary).get("xKey", "x"))] = (_field as Dictionary).get("defaultX", 0)
			_out[str((_field as Dictionary).get("yKey", "y"))] = (_field as Dictionary).get("defaultY", 0)
			continue
		_out[str((_field as Dictionary).get("key", ""))] = FieldDefault(_field)
	return _out




# 取属性的 when 条件字典, 不是字典时给空字典
func WhenOf(props: Dictionary) -> Dictionary:
	# 属性里的 when 值
	var _when: Variant = props.get("when", {})
	return _when if _when is Dictionary else {}


# ------------------------------------------------------------------ 参数表单

## 只有 "优先级选择" 的直接子节点才显示优先级; 其它节点不出现这个字段.
func AddPriorityField(ownerId: String, props: Dictionary, nodeType: String) -> void:
	if kind != "behaviorTree":
		return
	# 父节点 id
	var _parentId := ParentOf(ownerId)
	if _parentId.is_empty() or not nodes.has(_parentId):
		return
	if str((nodes[_parentId] as Dictionary).get("type", "")) != "prioritySelector":
		return
	# 优先级字段定义
	var _field := AsDict(schema.get("btPriorityField", {}))
	if _field.is_empty():
		return
	AddField(_field, props, ownerId, nodeType)


## 只有 "按分选择" 的直接子节点才显示基础分与权重; 其它节点不出现这些字段.
func AddScoreFields(ownerId: String, props: Dictionary, nodeType: String) -> void:
	if kind != "behaviorTree":
		return
	var _parentId := ParentOf(ownerId)
	if _parentId.is_empty() or not nodes.has(_parentId):
		return
	if str((nodes[_parentId] as Dictionary).get("type", "")) != "scoreSelector":
		return
	for _rawField in AsArray(schema.get("btScoreFields", [])):
		if _rawField is Dictionary:
			AddField(_rawField, props, ownerId, nodeType)


# 性格 / 心情权重控件：按数据表列出的全部维度逐行一个数值框，写回 {维度键: 系数}
func AddScoreWeightsField(field: Dictionary, values: Dictionary, ownerId: String, nodeType: String) -> void:
	var _key := str(field.get("key", "scoreWeights"))
	var _current := AsDict(values.get(_key, {}))
	var _dimensions: Array = []
	for _rawAxis in PersonalityAxes():
		if not (_rawAxis is Dictionary):
			continue
		var _axisId := int((_rawAxis as Dictionary).get("id", 0))
		if _axisId <= 0:
			continue
		_dimensions.append({"value": "personality." + str(_axisId),
			"label": "%s（性格）" % PersonalityAxisName(_axisId)})
	for _rawEmotion in EmotionList():
		var _emotion := str(_rawEmotion)
		if _emotion.is_empty():
			continue
		var _emotionLabel := str(emotionNames.get(_emotion, _emotion))
		_dimensions.append({"value": "emotion." + _emotion,
			"label": "%s（情绪）" % _emotionLabel})
	if _dimensions.is_empty():
		AddNotice("没有可用的性格 / 情绪维度；请先在数据编辑器配置性格库与情绪表。")
		return
	for _rawDim in _dimensions:
		var _dim: Dictionary = _rawDim
		var _dimKey := str(_dim.get("value", ""))
		var _row := HBoxContainer.new()
		_row.add_theme_constant_override("separation", 6)
		var _label := Label.new()
		_label.text = str(_dim.get("label", _dimKey))
		_label.custom_minimum_size = Vector2(112, 0)
		_label.clip_text = true
		_row.add_child(_label)
		var _spin := SpinBox.new()
		_spin.name = FieldControlName(_key) + "_" + _dimKey.replace(".", "_")
		_spin.min_value = -5.0
		_spin.max_value = 5.0
		_spin.step = 0.1
		_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_spin.value = float(_current.get(_dimKey, 0.0))
		_spin.value_changed.connect(func(valueNow: float) -> void:
			if structuredSyncing or not nodes.has(ownerId):
				return
			var _nodeData: Dictionary = nodes[ownerId]
			var _props := AsDict(_nodeData.get("props", {}))
			var _next := AsDict(_props.get(_key, {})).duplicate(true)
			if absf(valueNow) < 0.0001:
				_next.erase(_dimKey)
			else:
				_next[_dimKey] = valueNow
			WriteField(ownerId, nodeType, _key, _next, false))
		_row.add_child(_spin)
		paramsBox.add_child(_row)


## 过渡的来源与目标状态由下拉决定, 先清同类连线, 再按选择接上.
func RebuildParams(nodeType: String, props: Dictionary) -> void:
	ClearParams()
	if paramsBox == null or selectedId.is_empty() or not nodes.has(selectedId):
		return
	# 当前编辑的节点 id
	var _ownerId := selectedId
	formActionIds = UnitActionIds()
	formCheckIds = UnitCheckIds()
	# 所有节点通用的 "说明", 写一句这个节点在做什么. 改完立刻落到画布卡片上.
	RenderNodeNote(_ownerId)
	# 作为「按分选择」子节点时，带出候选自身的基础分与性格/心情权重
	AddScoreFields(_ownerId, props, nodeType)
	match nodeType:
		"condition":
			AddPriorityField(_ownerId, props, nodeType)
			RenderConditionEditor(_ownerId, "condition", props)
		"action":
			AddPriorityField(_ownerId, props, nodeType)
			# 当前动作类型 id
			var _kind := str(props.get("action", "cast"))
			btActionPicker = AddChoicePicker("动作",
				IdsWithCurrent(formActionIds, _kind), KindLabel, _kind,
				func(index: int) -> void: OnBtActionChanged(index))
			RenderActionFields(_ownerId, nodeType, _kind, props)
		# 其它结构节点渲染说明字段与通用字段
		_:
			AddPriorityField(_ownerId, props, nodeType)
			if nodeType == "prioritySelector":
				AddNotice("优先级选择：子节点按「优先级」从大到小依次判断；数字相同按连线顺序。选中子节点可改优先级。")
			if nodeType == "scoreSelector":
				AddNotice("按分选择：先淘汰条件不成立的候选，再按各子节点的基础分 + 性格/心情权重算分。选中子节点可改基础分与权重。")
			RenderFields(AsArray(nodeFields.get(nodeType, [])), props, _ownerId, nodeType)


## 节点说明编辑, 多行文本, 失焦或回车提交; 空表示不显示说明.
func RenderNodeNote(ownerId: String) -> void:
	if paramsBox == null:
		return
	# 当前节点数据
	var _nodeData: Dictionary = nodes.get(ownerId, {})
	# 说明多行编辑框
	var _edit := TextEdit.new()
	_edit.name = "fieldNote"
	_edit.text = NodeNoteOf(_nodeData)
	_edit.placeholder_text = "这个节点在做什么（会显示在画布上）"
	_edit.custom_minimum_size = Vector2(0, 54)
	_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_edit.scroll_fit_content_height = true
	# 失焦时提交说明文本
	_edit.focus_exited.connect(func() -> void:
		SetNodeNote(ownerId, _edit.text))
	paramsBox.add_child(MakeLabel("说明"))
	paramsBox.add_child(_edit)


# 在参数区追加一条橙色提示标签
func AddNotice(text: String) -> void:
	# 提示标签
	var _note := Label.new()
	_note.text = text
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.modulate = Color(1.0, 0.82, 0.55)
	paramsBox.add_child(_note)


## 组合条件 (多条件与/或/取反), 参数表单不拆, 原样保留, 避免把语义改掉.
func ConditionIsComplex(cond: Dictionary) -> bool:
	return cond.has("all") or cond.has("any") or cond.has("not")


# 判断条件形状为 all any not 或 single
func ConditionShape(cond: Variant) -> String:
	if cond is Array:
		return "all"
	if cond is Dictionary:
		# 按包装键判定 all any not 形状
		if (cond as Dictionary).has("all"):
			return "all"
		if (cond as Dictionary).has("any"):
			return "any"
		if (cond as Dictionary).has("not"):
			return "not"
	return "single"


# 取组条件的子项深拷贝, single 返回空数组
func ConditionChildren(cond: Variant) -> Array:
	if cond is Array:
		return (cond as Array).duplicate(true)
	if cond is Dictionary:
		# 按包装键取出子项列表副本
		if cond.get("all") is Array:
			return (cond["all"] as Array).duplicate(true)
		if cond.get("any") is Array:
			return (cond["any"] as Array).duplicate(true)
		if cond.has("not"):
			return [cond.get("not")]
	return []


# 按路径取条件树里的节点值, 路径无效返回 null
func CondAt(root: Variant, path: Array) -> Variant:
	# 沿路径推进的当前值
	var _current: Variant = root
	# 逐段下标或键往下走
	for _step in path:
		if _step is int:
			if not (_current is Array) or int(_step) < 0 or int(_step) >= (_current as Array).size():
				return null
			_current = (_current as Array)[int(_step)]
		# 字典键路径按字符串取值
		else:
			if not (_current is Dictionary) or not (_current as Dictionary).has(str(_step)):
				return null
			_current = (_current as Dictionary)[str(_step)]
	return _current


# 按路径改写条件树里的某个节点值
func CondSetAt(root: Variant, path: Array, value: Variant) -> void:
	if path.is_empty():
		return
	# 路径末段之前的父节点
	var _parent := CondAt(root, path.slice(0, path.size() - 1))
	if _parent == null:
		return
	# 路径末段
	var _last: Variant = path[path.size() - 1]
	if _last is int and _parent is Array:
		# 父节点是数组时取数组引用
		var _arr: Array = _parent
		# 数组下标
		var _index := int(_last)
		if _index >= 0 and _index < _arr.size():
			_arr[_index] = value
	elif _last is String and _parent is Dictionary:
		(_parent as Dictionary)[str(_last)] = value


# 按路径删除条件树里的某个节点
func CondRemoveAt(root: Variant, path: Array) -> void:
	if path.is_empty():
		return
	# 路径末段之前的父节点
	var _parent := CondAt(root, path.slice(0, path.size() - 1))
	if _parent == null:
		return
	# 路径末段
	var _last: Variant = path[path.size() - 1]
	if _last is int and _parent is Array:
		# 数组下标
		var _index := int(_last)
		if _index >= 0 and _index < (_parent as Array).size():
			(_parent as Array).remove_at(_index)
	elif _last is String and _parent is Dictionary:
		(_parent as Dictionary).erase(str(_last))


# 深度优先找第一片叶子条件, 没有返回空字典
func CondFirstLeaf(cond: Variant) -> Dictionary:
	if cond is Dictionary:
		# 当前条件形状
		var _shape := ConditionShape(cond)
		if _shape == "single":
			return (cond as Dictionary).duplicate(true)
		# 递归查找每个子项的第一片叶子
		for _child in ConditionChildren(cond):
			# 子项里的第一片叶子
			var _leaf := CondFirstLeaf(_child)
			if not _leaf.is_empty():
				return _leaf
	return {}


# 收集所有叶子的路径, 供条件树定位与编辑
func CondLeafPaths(cond: Variant, path: Array) -> Array:
	# 当前条件形状
	var _shape := ConditionShape(cond)
	if _shape == "single":
		return [path]
	# 收集所有叶子路径
	var _out: Array = []
	if cond is Array:
		# 数组条件的每个下标拼进路径继续找
		for _i in range((cond as Array).size()):
			_out.append_array(CondLeafPaths((cond as Array)[_i], path + [_i]))
	elif cond is Dictionary:
		# 当前字典形式的条件
		var _d: Dictionary = cond
		if _d.get("all") is Array:
			# all 组的子项带 all 与下标拼路径
			for _i in range((_d["all"] as Array).size()):
				_out.append_array(CondLeafPaths((_d["all"] as Array)[_i], path + ["all", _i]))
		elif _d.get("any") is Array:
			# any 组的子项带 any 与下标拼路径
			for _i in range((_d["any"] as Array).size()):
				_out.append_array(CondLeafPaths((_d["any"] as Array)[_i], path + ["any", _i]))
		elif _d.has("not"):
			_out.append_array(CondLeafPaths(_d.get("not"), path + ["not"]))
	return _out


# 生成写回条件根的回调, 只对条件节点生效
func ConditionWriter(ownerId: String, nodeType: String, entryIndex: int) -> Callable:
	return func(newCond: Dictionary) -> void:
		if not nodes.has(ownerId):
			return
		# 条件节点数据
		var _nodeData: Dictionary = nodes[ownerId]
		# 深拷贝节点属性
		var _props := AsDict(_nodeData.get("props", {})).duplicate(true)
		match nodeType:
			"condition":
				_props = newCond.duplicate(true)
			_:
				return
		# 把新条件根写回节点并重建画布
		_nodeData["props"] = _props
		nodes[ownerId] = _nodeData
		MarkDirty()
		RebuildGraph()


# 提交新的条件根, 调用写回回调并按需重建侧栏
func CommitCondition(newRoot: Dictionary, rebuildSidebar: bool) -> void:
	condRoot = newRoot.duplicate(true)
	if condWriter.is_valid():
		condWriter.call(condRoot)
	if rebuildSidebar and not selectedId.is_empty() and nodes.has(selectedId):
		LoadNodeIntoSidebar(selectedId)


# 修改当前编辑中的叶子字段并提交
func WriteCondLeaf(key: String, value: Variant) -> void:
	if not condActive:
		return
	# 深拷贝条件根
	var _root := condRoot.duplicate(true)
	# 当前叶子位置的节点值
	var _leafV: Variant = CondAt(_root, condPath)
	if not (_leafV is Dictionary):
		return
	# 叶子字典引用
	var _leaf: Dictionary = _leafV
	_leaf[key] = value
	CondSetAt(_root, condPath, _leaf)
	CommitCondition(_root, false)


# 构建条件编辑区, 单条件直接出表单, 组合条件出树与叶子编辑
func RenderConditionEditor(ownerId: String, nodeType: String, root: Dictionary, entryIndex := -1) -> void:
	condActive = true
	condOwner = ownerId
	condNodeType = nodeType
	condEntryIndex = entryIndex
	condRoot = root.duplicate(true)
	condWriter = ConditionWriter(ownerId, nodeType, entryIndex)
	# 单条件直接出简化表单
	if ConditionShape(condRoot) == "single":
		condPath = []
		AddCondModeRow(ownerId, nodeType, [], "single")
		RenderConditionSimple(ownerId, nodeType, condRoot, entryIndex)
		return
	# 所有叶子路径
	var _leaves := CondLeafPaths(condRoot, [])
	# 之前选中的叶子路径是否还有效
	var _selectedOk := false
	# 检查当前路径是否仍指向某片叶子
	for _leafPath in _leaves:
		if _leafPath == condPath:
			_selectedOk = true
			break
	if not _selectedOk:
		condPath = _leaves[0] if not _leaves.is_empty() else []
	RenderConditionTree(ownerId, nodeType, condRoot, [], 0)
	if not condPath.is_empty():
		RenderConditionLeafEditor(ownerId, nodeType)


# 添加条件模式下拉, 切换时改写条件形状
func AddCondModeRow(ownerId: String, nodeType: String, path: Array, current: String) -> OptionButton:
	paramsBox.add_child(MakeLabel("条件模式"))
	# 条件模式下拉框
	var _picker := OptionButton.new()
	_picker.fit_to_longest_item = false
	# 可选条件模式与中文标签
	var _modes := [["single", "单一条件"], ["all", "全部满足（AND）"], ["any", "任一满足（OR）"], ["not", "取反（NOT）"]]
	# 当前模式对应下标
	var _selected := 0
	# 逐项添加模式选项
	for _i in range(_modes.size()):
		_picker.add_item(str(_modes[_i][1]))
		_picker.set_item_metadata(_i, str(_modes[_i][0]))
		if str(_modes[_i][0]) == current:
			_selected = _i
	# 选中当前模式并接切换回调
	_picker.select(_selected)
	_picker.item_selected.connect(func(index: int) -> void:
		ChangeCondMode(ownerId, nodeType, path, str(_picker.get_item_metadata(index))))
	paramsBox.add_child(_picker)
	return _picker


# 单条件模式的编辑区, 条件下拉加字段
func RenderConditionSimple(ownerId: String, nodeType: String, cond: Dictionary, entryIndex: int) -> void:
	# 当前条件 id
	var _check := str(cond.get("check", "always"))
	whenPicker = AddChoicePicker("检查条件",
		IdsWithCurrent(formCheckIds, _check), CheckLabel, _check,
		func(index: int) -> void: OnWhenChanged(index))
	RenderCheckFields(ownerId, nodeType, _check, cond)
	AddEmotionThresholdHint(_check, cond)


## 情绪阈值提示 (不阻止保存), 图里的 bb 大于与小于条件和 emotions.json 的阈值不一致时亮一句.
func AddEmotionThresholdHint(check: String, cond: Dictionary) -> void:
	if str(cond.get("left", "")) != "bb" or (check != "gt" and check != "lt"):
		return
	# 条件作用的黑板变量键
	var _key := str(cond.get("key", "")).strip_edges()
	if not _key.begins_with("emotion."):
		return
	# 去掉前缀后的情绪名
	var _emotion := _key.trim_prefix("emotion.")
	# 情绪表里的进入与离开阈值
	var _thresholds := AsDict(DataDict("emotions.json").get("thresholds", {}))
	if not _thresholds.has(_emotion):
		return
	# 该情绪的阈值
	var _threshold := float(_thresholds[_emotion])
	# 图里填的比较值
	var _value := float(cond.get("value", 0))
	# 情绪中文名
	var _label := str(emotionNames.get(_emotion, _emotion))
	if check == "gt" and not is_equal_approx(_value, _threshold):
		AddNotice("提示：「%s」的情绪层阈值是 %s，图里进入值是 %s；对白/社交判定按情绪层阈值。" % [_label, str(_threshold), str(_value)])
	elif check == "lt" and _value >= _threshold:
		AddNotice("提示：「%s」的离开值 %s 不应高于进入阈值 %s，否则状态可能来回抖。" % [_label, str(_value), str(_threshold)])


# 递归渲染条件树的一行, 含模式下拉与编辑添加删除按钮
func RenderConditionTree(ownerId: String, nodeType: String, cond: Variant, path: Array, depth: int) -> void:
	# 当前条件的形状
	var _shape := ConditionShape(cond)
	# 按深度生成缩进
	var _prefix := "　".repeat(depth)
	# 当前行容器
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	paramsBox.add_child(_row)
	# 当前编辑项前加箭头, 其余用缩进
	var _marker := "▶ " if path == condPath else _prefix
	# 行标题
	var _title := ""
	match _shape:
		"all":
			_title = "组：全部满足"
		"any":
			_title = "组：任一满足"
		# 取反组与叶子条件的标题
		"not":
			_title = "组：取反"
		_:
			_title = "条件：" + CheckLabel(str((cond as Dictionary).get("check", "always"))) if cond is Dictionary else "条件"
	# 行标题标签
	var _label := Label.new()
	_label.text = _marker + _title
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.clip_text = true
	_row.add_child(_label)
	# 节点形状下拉
	var _modePicker := OptionButton.new()
	_modePicker.fit_to_longest_item = false
	# 形状选项与中文标签
	var _modes := [["single", "单一"], ["all", "全部满足"], ["any", "任一满足"], ["not", "取反"]]
	# 当前形状对应下标
	var _selected := 0
	# 逐项添加形状选项
	for _i in range(_modes.size()):
		_modePicker.add_item(str(_modes[_i][1]))
		_modePicker.set_item_metadata(_i, str(_modes[_i][0]))
		if str(_modes[_i][0]) == _shape:
			_selected = _i
	# 选中当前形状并接切换回调
	_modePicker.select(_selected)
	_modePicker.item_selected.connect(func(index: int) -> void:
		ChangeCondMode(ownerId, nodeType, path, str(_modePicker.get_item_metadata(index))))
	_row.add_child(_modePicker)
	if _shape == "single":
		# 进入叶子编辑的按钮
		var _edit := Button.new()
		_edit.text = "编辑"
		# 闭包捕获的叶子路径
		var _selectPath := path.duplicate()
		_edit.pressed.connect(func() -> void:
			condPath = _selectPath
			if not selectedId.is_empty() and nodes.has(selectedId):
				LoadNodeIntoSidebar(selectedId))
		_row.add_child(_edit)
	else:
		# 添加条件叶子按钮
		var _addLeaf := Button.new()
		_addLeaf.text = "＋条件"
		# 闭包捕获的父路径
		var _addPath := path.duplicate()
		_addLeaf.pressed.connect(func() -> void: AddCondChild(ownerId, nodeType, _addPath, false))
		_row.add_child(_addLeaf)
		# 添加子组按钮
		var _addGroup := Button.new()
		_addGroup.text = "＋子组"
		# 闭包捕获的父路径
		var _groupPath := path.duplicate()
		_addGroup.pressed.connect(func() -> void: AddCondChild(ownerId, nodeType, _groupPath, true))
		_row.add_child(_addGroup)
	if not path.is_empty():
		# 删除当前节点按钮
		var _del := Button.new()
		_del.text = "删除"
		# 闭包捕获的待删路径
		var _delPath := path.duplicate()
		_del.pressed.connect(func() -> void: DeleteCondNode(ownerId, nodeType, _delPath))
		_row.add_child(_del)
	if _shape == "single":
		return
	if cond is Array:
		# 数组组的子项逐个递归渲染
		for _i in range((cond as Array).size()):
			RenderConditionTree(ownerId, nodeType, (cond as Array)[_i], path + [_i], depth + 1)
	elif cond is Dictionary:
		# 当前字典形式的条件
		var _d: Dictionary = cond
		if _d.get("all") is Array:
			# all 组子项逐个递归渲染
			for _i in range((_d["all"] as Array).size()):
				RenderConditionTree(ownerId, nodeType, (_d["all"] as Array)[_i], path + ["all", _i], depth + 1)
		elif _d.get("any") is Array:
			# any 组子项逐个递归渲染
			for _i in range((_d["any"] as Array).size()):
				RenderConditionTree(ownerId, nodeType, (_d["any"] as Array)[_i], path + ["any", _i], depth + 1)
		elif _d.has("not"):
			RenderConditionTree(ownerId, nodeType, _d.get("not"), path + ["not"], depth + 1)


# 渲染当前选中叶子的条件下拉与字段
func RenderConditionLeafEditor(ownerId: String, nodeType: String) -> void:
	# 当前路径指向的叶子值
	var _leafV: Variant = CondAt(condRoot, condPath)
	if not (_leafV is Dictionary):
		AddNotice("选中的是条件组，不是叶子条件；在上面的组里点「编辑」选一个条件。")
		return
	# 叶子字典引用
	var _leaf: Dictionary = _leafV
	# 叶子当前条件 id
	var _check := str(_leaf.get("check", "always"))
	paramsBox.add_child(MakeLabel("正在编辑：%s" % CheckLabel(_check)))
	AddChoicePicker("条件", IdsWithCurrent(formCheckIds, _check), CheckLabel, _check,
		func(index: int) -> void: ChangeCondLeafCheck(ownerId, nodeType, condPath, index))
	RenderCheckFields(ownerId, nodeType, _check, _leaf)
	AddEmotionThresholdHint(_check, _leaf)


# 切换某个节点的条件形状并提交
func ChangeCondMode(ownerId: String, nodeType: String, path: Array, mode: String) -> void:
	# 深拷贝条件根
	var _root := condRoot.duplicate(true)
	# 待改节点当前值
	var _current: Variant = CondAt(_root, path)
	if _current == null:
		return
	# 改写后的新节点值
	var _replacement: Variant = _current
	# 当前形状
	var _shape := ConditionShape(_current)
	match mode:
		"single":
			_replacement = CondFirstLeaf(_current)
			if _replacement.is_empty():
				_replacement = {"check": "always"}
		"all", "any":
			# 子节点列表, 单条件转组时包成只含自己的列表
			var _children := ConditionChildren(_current)
			if _shape == "single":
				_children = [_current]
			_replacement = {mode: _children}
		# 取反模式只包一层 not
		"not":
			if _shape != "not":
				_replacement = {"not": _current}
	if path.is_empty():
		_root = _replacement if _replacement is Dictionary else {"check": "always"}
	else:
		CondSetAt(_root, path, _replacement)
	condPath = []
	CommitCondition(_root, true)


# 在组节点下添加叶子或子组, 单条件先包成 all 组
func AddCondChild(ownerId: String, nodeType: String, path: Array, isGroup: bool) -> void:
	# 深拷贝条件根
	var _root := condRoot.duplicate(true)
	# 目标节点当前值
	var _current: Variant = CondAt(_root, path)
	if _current == null:
		return
	# 当前形状
	var _shape := ConditionShape(_current)
	if _shape == "single":
		# 单条件被包进 all 组后的新值
		var _wrapped := {"all": [_current]}
		if path.is_empty():
			_root = _wrapped
		else:
			CondSetAt(_root, path, _wrapped)
		_current = _wrapped
		_shape = "all"
	if _shape != "all" and _shape != "any":
		return
	# 新子项, 叶子或子组
	var _newChild: Variant = {"check": "always"} if not isGroup else {"all": [{"check": "always"}]}
	# 新子项的路径
	var _childPath: Array = []
	if _current is Array:
		(_current as Array).append(_newChild)
		_childPath = path + [(_current as Array).size() - 1]
	else:
		# 目标组使用的包装键 all 或 any
		var _key := "all" if (_current as Dictionary).get("all") is Array else "any"
		# 组内子项数组
		var _arr: Array = _current[_key]
		_arr.append(_newChild)
		_current[_key] = _arr
		_childPath = path + [_key, _arr.size() - 1]
	condPath = _childPath
	CommitCondition(_root, true)


# 删除条件树里某个非根节点
func DeleteCondNode(ownerId: String, nodeType: String, path: Array) -> void:
	if path.is_empty():
		return
	# 深拷贝条件根
	var _root := condRoot.duplicate(true)
	CondRemoveAt(_root, path)
	condPath = []
	CommitCondition(_root, true)


# 换叶子条件并按参数表预填默认字段
func ChangeCondLeafCheck(ownerId: String, nodeType: String, path: Array, index: int) -> void:
	# 当前可用条件 id 列表
	var _ids := formCheckIds if not formCheckIds.is_empty() else checkIds
	if index < 0 or index >= _ids.size() or path.is_empty():
		return
	# 新条件 id
	var _check := str(_ids[index])
	# 新建的叶子字典
	var _leaf := {"check": _check}
	# 新条件的登记项
	var _schema := SchemaCheck(_check)
	# 按参数表填入自动字段默认值
	for _field in AsArray(_schema.get("fields", [])):
		if not (_field is Dictionary):
			continue
		if not bool((_field as Dictionary).get("auto", true)):
			continue
		if str((_field as Dictionary).get("type", "")) == "bbValue":
			continue
		_leaf[str((_field as Dictionary).get("key", ""))] = FieldDefault(_field)
	# 算子条件再补左值与比较值默认
	if bool(_schema.get("operator", false)):
		FillConditionDefaults(_leaf, _check)
	# 深拷贝条件根
	var _root := condRoot.duplicate(true)
	CondSetAt(_root, path, _leaf)
	CommitCondition(_root, true)


# 通用选择下拉, 按回调返回并写回
func AddChoicePicker(title: String, ids: Array, labeler: Callable, current: String, callback: Callable) -> OptionButton:
	paramsBox.add_child(MakeLabel(title))
	# 选择下拉框
	var _picker := OptionButton.new()
	_picker.fit_to_longest_item = false
	_picker.clip_text = true
	_picker.custom_minimum_size = Vector2(0, 0)
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 当前值对应下标
	var _selected := 0
	# 逐项添加候选项
	for _i in range(ids.size()):
		# 候选项 id
		var _id := str(ids[_i])
		_picker.add_item(str(labeler.call(_id)))
		_picker.set_item_metadata(_i, _id)
		if _id == current:
			_selected = _i
	# 有选项时选中当前值并接回调
	if _picker.item_count > 0:
		_picker.select(_selected)
	_picker.item_selected.connect(callback)
	paramsBox.add_child(_picker)
	return _picker


# 按条件登记渲染参数, 算子条件走专用表单
func RenderCheckFields(ownerId: String, nodeType: String, check: String, cond: Dictionary) -> void:
	# 条件登记项
	var _entry := SchemaCheck(check)
	if bool(_entry.get("operator", false)):
		RenderOperatorFields(ownerId, nodeType, check, cond)
		return
	if not _entry.is_empty() and not EntrySupports(_entry, unit):
		AddNotice("当前用途（%s）不支持这个检查条件；请换掉，或把图用途改成支持它的类型。" % UnitLabel(unit))
	# 条件字段定义
	var _fields := AsArray(_entry.get("fields", []))
	if _fields.is_empty():
		# 无参数提示标签
		var _hint := Label.new()
		_hint.text = "（这个条件没有参数）"
		_hint.modulate = Color(0.7, 0.75, 0.85)
		paramsBox.add_child(_hint)
		return
	RenderFields(_fields, cond, ownerId, nodeType)


## 算子条件, 左值 (数据表里的 leftValues) 加比较值; 左值需要键时再多一个键下拉.
## 左值换了就重建这块表单 (键下拉和有或无, 数值或文本跟着变).
func RenderOperatorFields(ownerId: String, nodeType: String, check: String, cond: Dictionary) -> void:
	# 当前用途可用的左值列表
	var _lefts := LeftValueEntries()
	if _lefts.is_empty():
		AddNotice("当前用途（%s）没有可用的左值。" % UnitLabel(unit))
		return
	# 当前左值 id
	var _currentLeft := str(cond.get("left", "")).strip_edges()
	if _currentLeft.is_empty():
		_currentLeft = DefaultLeftId()
	# 当前左值定义
	var _leftEntry := {}
	# 找到当前左值的定义
	for _entry in _lefts:
		if str((_entry as Dictionary).get("id", "")) == _currentLeft:
			_leftEntry = _entry
			break
	paramsBox.add_child(MakeLabel("左值"))
	# 左值下拉框
	var _picker := OptionButton.new()
	_picker.name = FieldControlName("left")
	_picker.fit_to_longest_item = false
	_picker.clip_text = true
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 逐项添加左值
	for _i in range(_lefts.size()):
		# 左值定义
		var _item: Dictionary = _lefts[_i]
		_picker.add_item(str(_item.get("label", _item.get("id", ""))))
		_picker.set_item_metadata(_i, str(_item.get("id", "")))
		if str(_item.get("id", "")) == _currentLeft:
			_picker.select(_i)
	_picker.item_selected.connect(func(index: int) -> void:
		OnLeftValueChanged(ownerId, nodeType, str(_picker.get_item_metadata(index))))
	paramsBox.add_child(_picker)
	# 左值需要额外目标时的字段类型
	var _needs := str(_leftEntry.get("needsKey", ""))
	if not _needs.is_empty():
		AddField({"key": "key", "label": str(_leftEntry.get("keyLabel", "目标")), "type": _needs},
			cond, ownerId, nodeType, cond.get("key", ""))
	if check != "exists":
		# 比较值字段类型, 相等比较用文本其余用浮点
		var _valueType := "text" if (check == "eq" or check == "neq") else "float"
		# 比较值默认值
		var _defaultValue: Variant = "" if _valueType == "text" else 0
		AddField({"key": "value", "label": "比较值", "type": _valueType, "default": _defaultValue},
			cond, ownerId, nodeType, cond.get("value", _defaultValue))
	# 老节点没有左值时补一个默认, 保证运行时能解析.
	if str(cond.get("left", "")).strip_edges().is_empty():
		WriteField(ownerId, nodeType, "left", _currentLeft, false)


# 左值换掉后清理旧目标并重建参数区
func OnLeftValueChanged(ownerId: String, nodeType: String, leftId: String) -> void:
	# 新左值需要额外目标时的字段类型
	var _needs := ""
	# 查出新左值的定义
	for _entry in LeftValueEntries():
		if str((_entry as Dictionary).get("id", "")) == leftId:
			_needs = str((_entry as Dictionary).get("needsKey", ""))
			break
	WriteField(ownerId, nodeType, "left", leftId, false)
	if _needs.is_empty():
		WriteField(ownerId, nodeType, "key", "", false)
	# 重新取节点属性用于重建参数区
	var _props := AsDict((nodes.get(ownerId, {}) as Dictionary).get("props", {}))
	RebuildParams(nodeType, _props)


## 某个条件能用 (算子, 它的 units 里包含当前用途).
func LeftValueEntries() -> Array:
	# 收集过滤后的左值
	var _out: Array = []
	# 遍历全部左值定义
	for _entry in AsArray(schema.get("leftValues", [])):
		if _entry is Dictionary and EntrySupports(_entry, unit):
			_out.append(_entry)
	return _out


# 按动作登记渲染全部参数, 含黑板写值与共用字段
func RenderActionFields(ownerId: String, nodeType: String, kind: String, action: Dictionary) -> void:
	# 动作登记项
	var _entry := SchemaAction(kind)
	if not _entry.is_empty() and not EntrySupports(_entry, unit):
		AddNotice("当前用途（%s）不支持这个动作；请换掉，或把图用途改成支持它的类型。" % UnitLabel(unit))
	# 动作字段定义
	var _fields := AsArray(_entry.get("fields", []))
	if _fields.is_empty():
		# 无参数提示标签
		var _hint := Label.new()
		_hint.text = "（这个动作没有参数）"
		_hint.modulate = Color(0.7, 0.75, 0.85)
		paramsBox.add_child(_hint)
		return
	# 已处理过的字段键
	var _usedKeys := {}
	# 逐个字段生成控件
	for _field in _fields:
		if not (_field is Dictionary):
			continue
		# 字段类型
		var _fieldType := str((_field as Dictionary).get("type", "text"))
		_usedKeys[str((_field as Dictionary).get("key", ""))] = true
		# 条件显示：字段声明 showWhen 时，只有动作当前属性满足条件才渲染（如按 type 分组的参数）。
		if not FieldShown(_field, action):
			continue
		if _fieldType == "bbValue":
			AddBbValueField(_field, action, ownerId, nodeType)
			continue
		if kind == "add" and str((_field as Dictionary).get("key", "")) == "value":
			AddAddValueField(_field, action, ownerId, nodeType)
			continue
		AddField(_field, action, ownerId, nodeType)
	# 当前用途共用的动作字段 (目前只有 NPC 的最短持续 hold).
	for _field in AsArray(commonActionFields.get(unit, [])):
		if _field is Dictionary and not _usedKeys.has(str((_field as Dictionary).get("key", ""))):
			AddField(_field, action, ownerId, nodeType)


## 字段条件显示：showWhen 声明 {key, in:[...]} 或 {key, equals:值}，不满足就不渲染。
## 目前用于通用动作按 type 分组显示参数；没写 showWhen 的字段照常全部显示。
func FieldShown(field: Dictionary, values: Dictionary) -> bool:
	# 取字段上的显示条件, 没写就始终显示
	var _raw: Variant = field.get("showWhen", null)
	if not (_raw is Dictionary):
		return true
	var _when: Dictionary = _raw
	# 被依赖的字段当前值
	var _depKey := str(_when.get("key", "")).strip_edges()
	if _depKey.is_empty():
		return true
	var _current: Variant = values.get(_depKey, null)
	# equals 写法：值相等才显示
	if _when.has("equals"):
		return SameValue(_current, _when.get("equals"))
	# in 写法：当前值在列表里才显示
	if _when.has("in") and _when.get("in") is Array:
		for _allowed in _when.get("in"):
			if SameValue(_current, _allowed):
				return true
		return false
	return true


# 批量渲染字段列表
func RenderFields(fields: Array, values: Dictionary, ownerId: String, nodeType: String) -> void:
	# 每个字段生成控件
	for _field in fields:
		if not (_field is Dictionary):
			continue
		# 字段键名
		var _key := str((_field as Dictionary).get("key", ""))
		# 字段当前值
		var _current: Variant = values.get(_key, FieldDefault(_field))
		AddField(_field, values, ownerId, nodeType, _current)


## 一个字段, 标签加控件; 控件变化立刻写回节点属性 (不用再点 "应用").
func AddField(field: Dictionary, values: Dictionary, ownerId: String, nodeType: String,
		currentOverride: Variant = null) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 字段标签
	var _label := str(field.get("label", _key))
	# 字段类型
	var _fieldType := str(field.get("type", "text"))
	# 字段当前值
	var _current: Variant = currentOverride
	if _current == null:
		_current = values.get(_key, FieldDefault(field))
	paramsBox.add_child(MakeLabel(_label))
	# 字段变化后是否需要整块刷新图面
	var _refresh := SummaryRefreshes(_fieldType, _key)
	match _fieldType:
		"int", "percent":
			# 整数或百分比步进框
			var _spin := SpinBox.new()
			_spin.name = FieldControlName(_key)
			_spin.min_value = float(field.get("min", -1000000))
			_spin.max_value = float(field.get("max", 1000000))
			_spin.step = 1
			_spin.suffix = str(field.get("suffix", ""))
			_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_spin.value = float(_current) if (_current is int or _current is float) else 0.0
			# 数值变化取整写回字段
			_spin.value_changed.connect(func(valueNow: float) -> void:
				WriteField(ownerId, nodeType, _key, int(round(valueNow)), _refresh))
			paramsBox.add_child(_spin)
		"float":
			# 浮点步进框
			var _spin := SpinBox.new()
			_spin.name = FieldControlName(_key)
			_spin.min_value = float(field.get("min", -1000000))
			_spin.max_value = float(field.get("max", 1000000))
			_spin.step = float(field.get("step", 0.5))
			_spin.suffix = str(field.get("suffix", ""))
			_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_spin.value = float(_current) if (_current is int or _current is float) else 0.0
			# 浮点变化原样写回字段
			_spin.value_changed.connect(func(valueNow: float) -> void:
				WriteField(ownerId, nodeType, _key, valueNow, _refresh))
			paramsBox.add_child(_spin)
		"range":
			# 范围字段的当前起止值
			var _pair := AsArray(_current)
			# 起止值同排容器
			var _row := HBoxContainer.new()
			_row.add_theme_constant_override("separation", 4)
			paramsBox.add_child(_row)
			# 范围下界步进框
			var _low := MakeRangeSpin(field, FieldControlName(_key) + "Min", 0, _row)
			# 范围上界步进框
			var _high := MakeRangeSpin(field, FieldControlName(_key) + "Max", 1, _row)
			if _pair.size() >= 2:
				_low.value = float(_pair[0]) if (_pair[0] is int or _pair[0] is float) else 0.0
				_high.value = float(_pair[1]) if (_pair[1] is int or _pair[1] is float) else 0.0
			_low.value_changed.connect(func(valueNow: float) -> void:
				WriteField(ownerId, nodeType, _key, [valueNow, _high.value], _refresh))
			_high.value_changed.connect(func(valueNow: float) -> void:
				WriteField(ownerId, nodeType, _key, [_low.value, valueNow], _refresh))
		"bool":
			# 布尔开关
			var _check := CheckButton.new()
			_check.name = FieldControlName(_key)
			_check.button_pressed = bool(_current)
			_check.text = "开" if bool(_current) else "关"
			_check.toggled.connect(func(on: bool) -> void:
				_check.text = "开" if on else "关"
				WriteField(ownerId, nodeType, _key, on, _refresh))
			paramsBox.add_child(_check)
		"multiline":
			# 多行文本编辑框
			var _edit := TextEdit.new()
			_edit.name = FieldControlName(_key)
			_edit.custom_minimum_size = Vector2(0, 64)
			_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
			_edit.text = str(_current)
			_edit.text_changed.connect(func() -> void:
				WriteField(ownerId, nodeType, _key, _edit.text, false))
			paramsBox.add_child(_edit)
		"text":
			# 单行文本输入框
			var _edit := LineEdit.new()
			_edit.name = FieldControlName(_key)
			_edit.text = str(_current)
			_edit.text_changed.connect(func(textNow: String) -> void:
				WriteField(ownerId, nodeType, _key, textNow.strip_edges(), false))
			paramsBox.add_child(_edit)
		"enum":
			# 枚举下拉框
			var _picker := AddOptionControl(_key, AsArray(field.get("options", [])), _current)
			_picker.item_selected.connect(func(index: int) -> void:
				# 枚举选项的原始值
				var _raw: Variant = _picker.get_item_metadata(index)
				WriteField(ownerId, nodeType, _key, _raw, _refresh))
		# 技能标签与人物等数据表下拉
		"skillTag":
			AddDataPicker(_key, SkillTagOptions(), _current, ownerId, nodeType, _refresh, "")
		"npc":
			AddDataPicker(_key, NpcOptions(), _current, ownerId, nodeType, _refresh, str(field.get("emptyLabel", "")))
		"skill":
			AddDataPicker(_key, SkillOptions(), _current, ownerId, nodeType, _refresh, str(field.get("emptyLabel", "")))
		"status":
			AddDataPicker(_key, StatusOptions(), _current, ownerId, nodeType, _refresh, str(field.get("emptyLabel", "")))
		# 物品 任务 事件与台词下拉
		"item":
			AddDataPicker(_key, ItemOptions(), _current, ownerId, nodeType, _refresh, str(field.get("emptyLabel", "")))
		"quest":
			AddDataPicker(_key, QuestOptions(), _current, ownerId, nodeType, _refresh, str(field.get("emptyLabel", "")))
		"event":
			AddDataPicker(_key, EventOptions(), _current, ownerId, nodeType, _refresh, "")
		"speechLine":
			AddDataPicker(_key, SpeechLineOptions(), _current, ownerId, nodeType, _refresh, "")
		# 地点种类下拉, 数据来自地点库表 places.json
		"place":
			AddDataPicker(_key, PlaceOptions(), _current, ownerId, nodeType, _refresh, "")
		# 关系轴下拉, 数据来自关系规则表 valueAxes.json 的 axes
		"relationAxis":
			AddDataPicker(_key, RelationAxisOptions(), _current, ownerId, nodeType, _refresh, "")
		# 角色范围身份下拉（受控角色 / NPC / 怪 / 精英）
		"scopeRole":
			AddDataPicker(_key, ROLE_SCOPE.Options(), _current, ownerId, nodeType, _refresh, str(field.get("emptyLabel", "")))
		# 知识类别下拉（来自 knowledge.json 的 types）
		"knowledgeType":
			AddDataPicker(_key, KnowledgeTypeOptions(), _current, ownerId, nodeType, _refresh, "")
		# 目标类别（tag）多选
		"scopeTags":
			AddScopeTagsField(field, values, ownerId, nodeType)
		# 分值引用下拉（数值参数随库值/镜像值变化）
		"scoreRef":
			AddDataPicker(_key, ScoreRefOptions(), _current, ownerId, nodeType, _refresh, "")
		# 性格 / 心情权重表（键为 personality.<轴id> / emotion.<情绪名>）
		"scoreWeights":
			AddScoreWeightsField(field, values, ownerId, nodeType)
		# 引用图与黑板变量下拉
		"tree":
			AddTreePicker(_key, _current, ownerId, nodeType)
		"bbKey":
			AddBbKeyPicker(_key, _current, ownerId, nodeType)
		# 点位 点列表与地形多选控件
		"point":
			AddPointField(field, values, ownerId, nodeType)
		"points":
			AddPointsField(field, values, ownerId, nodeType)
		"landKinds":
			AddLandKindsField(field, values, ownerId, nodeType)
		_:
			# 未识别字段类型的兜底输入框
			var _edit := LineEdit.new()
			_edit.name = FieldControlName(_key)
			_edit.text = str(_current)
			_edit.text_changed.connect(func(textNow: String) -> void:
				WriteField(ownerId, nodeType, _key, textNow, false))
			paramsBox.add_child(_edit)


# 创建范围字段的一侧步进框并挂到父节点
func MakeRangeSpin(field: Dictionary, controlName: String, _index: int, parent: Node) -> SpinBox:
	# 新建步进框
	var _spin := SpinBox.new()
	_spin.name = controlName
	_spin.min_value = float(field.get("min", -1000000))
	_spin.max_value = float(field.get("max", 1000000))
	_spin.step = float(field.get("step", 0.5))
	_spin.suffix = str(field.get("suffix", ""))
	_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(_spin)
	return _spin


# 通用枚举下拉控件, 按选项值写回
func AddOptionControl(key: String, options: Array, current: Variant) -> OptionButton:
	# 枚举下拉框
	var _picker := OptionButton.new()
	_picker.name = FieldControlName(key)
	_picker.fit_to_longest_item = false
	_picker.clip_text = true
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker.custom_minimum_size = Vector2(0, 0)
	# 当前值对应下标, 未找到时保持负值
	var _selected := -1
	# 逐项添加枚举选项
	for _i in range(options.size()):
		if not (options[_i] is Dictionary):
			continue
		# 当前枚举选项
		var _option: Dictionary = options[_i]
		# 选项显示文本
		var _text := str(_option.get("label", _option.get("value", "")))
		_picker.add_item(_text)
		_picker.set_item_metadata(_picker.item_count - 1, _option.get("value", ""))
		if SameValue(_option.get("value", ""), current):
			_selected = _picker.item_count - 1
	# 没有匹配时退回第一项
	if _selected < 0 and options.size() > 0:
		_selected = 0
	if _picker.item_count > 0:
		_picker.select(maxi(_selected, 0))
	paramsBox.add_child(_picker)
	return _picker


## 数据表下拉, 显示中文名, 写回英文 id; 当前值已不在表里时也保留一项, 不静默丢值.
func AddDataPicker(key: String, options: Array, current: Variant, ownerId: String,
		nodeType: String, refresh: bool, emptyLabel: String) -> void:
	# 新建数据表下拉框
	var _picker := OptionButton.new()
	_picker.name = FieldControlName(key)
	_picker.fit_to_longest_item = false
	_picker.clip_text = true
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 当前值对应的下拉下标
	var _selected := 0
	# 逐项填入数据表选项
	for _i in range(options.size()):
		if not (options[_i] is Dictionary):
			continue
		# 当前选项定义
		var _option: Dictionary = options[_i]
		# 选项显示文本, 首个空值项可用 emptyLabel 覆盖
		var _label := str(_option.get("label", _option.get("value", "")))
		if _i == 0 and not emptyLabel.is_empty():
			_label = emptyLabel
		_picker.add_item(_label)
		_picker.set_item_metadata(_picker.item_count - 1, _option.get("value", ""))
		if SameValue(_option.get("value", ""), current):
			_selected = _picker.item_count - 1
	if not current is String or (current is String and not str(current).is_empty()):
		# 当前值是否在列表里找到
		var _found := false
		# 再扫一遍下拉项核对当前值
		for _i in range(_picker.item_count):
			if SameValue(_picker.get_item_metadata(_i), current):
				_found = true
				break
		# 当前值不在列表里时保留一项原值
		if not _found:
			_picker.add_item("（原值未识别，已保留）")
			_picker.set_item_metadata(_picker.item_count - 1, IdText(current))
			_selected = _picker.item_count - 1
	if _picker.item_count > 0:
		_picker.select(_selected)
	_picker.item_selected.connect(func(index: int) -> void:
		WriteField(ownerId, nodeType, key, _picker.get_item_metadata(index), refresh))
	paramsBox.add_child(_picker)


# 引用图下拉, 附带打开选中行为树的按钮
func AddTreePicker(key: String, current: Variant, ownerId: String, nodeType: String) -> void:
	# 新建引用图下拉框
	var _picker := OptionButton.new()
	_picker.name = FieldControlName(key)
	_picker.fit_to_longest_item = false
	_picker.clip_text = true
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker.add_item("（未选）")
	_picker.set_item_metadata(0, "")
	# 当前引用图对应下标
	var _selected := 0
	# "引用图" 是选阶段体或子流程的地方, 子流程要能在这里选到.
	var _options := TreeOptions(false, unit, "behaviorTree", true, true)
	# 填入可选引用图
	for _i in range(_options.size()):
		# 当前图选项
		var _option: Dictionary = _options[_i]
		_picker.add_item(str(_option.get("label", "")))
		_picker.set_item_metadata(_picker.item_count - 1, str(_option.get("value", "")))
		if str(_option.get("value", "")) == str(current):
			_selected = _picker.item_count - 1
	_picker.select(_selected)
	_picker.item_selected.connect(func(index: int) -> void:
		# 选中的引用图 id
		var _treeId := str(_picker.get_item_metadata(index))
		WriteField(ownerId, nodeType, key, _treeId, true))
	# 下拉与打开按钮同排容器
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	paramsBox.add_child(_row)
	_row.add_child(_picker)
	# 打开引用图按钮
	var _openButton := Button.new()
	_openButton.text = "打开行为树"
	_openButton.tooltip_text = "打开选中的引用行为树"
	_openButton.pressed.connect(func() -> void:
		if _picker.selected >= 0:
			OpenReferencedTree(str(_picker.get_item_metadata(_picker.selected))))
	_row.add_child(_openButton)
	graphPicker = _picker


# 在新面板打开指定的引用图, 空 id 直接忽略
func OpenReferencedTree(treeId: String) -> void:
	if treeId.is_empty():
		return
	OpenPath(aiDir + "/" + treeId + ".json")


# 黑板变量下拉, 读类可挑系统键, 写类只给可写系统键, 旁边附新增按钮
func AddBbKeyPicker(key: String, current: Variant, ownerId: String, nodeType: String) -> void:
	# 下拉与新增按钮同排容器
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	paramsBox.add_child(_row)
	# 新建黑板变量下拉框
	var _picker := OptionButton.new()
	_picker.name = FieldControlName(key)
	_picker.fit_to_longest_item = false
	_picker.clip_text = true
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 黑板变量候选项
	var _options := BbOptions()
	# 当前变量对应下标
	var _selected := 0
	# 当前变量键文本
	var _currentText := str(current)
	# 填入已登记的黑板变量
	for _i in range(_options.size()):
		# 当前变量选项
		var _option: Dictionary = _options[_i]
		_picker.add_item(str(_option.get("label", "")))
		_picker.set_item_metadata(_picker.item_count - 1, str(_option.get("value", "")))
		if str(_option.get("value", "")) == _currentText:
			_selected = _picker.item_count - 1
	# 读类节点 (条件或过渡) 可以直接选全部系统键; 写类节点只开放 "社交目标".
	var _sysOptions: Array = []
	if nodeType == "condition":
		_sysOptions = SystemKeyOptions()
	elif nodeType == "action":
		_sysOptions = WritableSystemKeyOptions()
	if not _sysOptions.is_empty():
		# 是否已经插入系统键分隔项
		var _added := false
		# 追加系统键选项
		for _option in _sysOptions:
			if not (_option is Dictionary):
				continue
			# 系统键名
			var _sysKey := str((_option as Dictionary).get("value", ""))
			# 该键是否已在下拉里
			var _dup := false
			# 查重已有下拉项
			for _i in range(_picker.item_count):
				if str(_picker.get_item_metadata(_i)) == _sysKey:
					_dup = true
					break
			# 跳过已有系统键, 只在首次插入分隔标题
			if _dup:
				continue
			if not _added:
				_picker.add_separator("系统键（只读）" if nodeType == "condition" else "系统键")
				_added = true
			# 追加系统键选项并同步选中项
			_picker.add_item(str((_option as Dictionary).get("label", "")))
			_picker.set_item_metadata(_picker.item_count - 1, _sysKey)
			if _sysKey == _currentText:
				_selected = _picker.item_count - 1
	if not _currentText.is_empty() and BbVarOf(_currentText).is_empty():
		# 当前值是否已在下拉里
		var _dupCurrent := false
		# 查重当前值
		for _i in range(_picker.item_count):
			if str(_picker.get_item_metadata(_i)) == _currentText:
				_dupCurrent = true
				break
		if not _dupCurrent:
			# 当前值的显示名
			var _currentLabel := SystemKeyLabel(_currentText)
			if _currentLabel.is_empty():
				_currentLabel = "（未登记变量）"
			_picker.add_item(_currentLabel)
			_picker.set_item_metadata(_picker.item_count - 1, _currentText)
			_selected = _picker.item_count - 1
	# 选中当前变量并接写回刷新回调
	_picker.select(_selected)
	_picker.item_selected.connect(func(index: int) -> void:
		WriteField(ownerId, nodeType, key, str(_picker.get_item_metadata(index)), true)
		LoadNodeIntoSidebar(ownerId))
	_row.add_child(_picker)
	# 新增黑板变量按钮
	var _addButton := Button.new()
	_addButton.text = "＋"
	_addButton.tooltip_text = "新增黑板变量"
	_addButton.pressed.connect(func() -> void: OpenBbDialog(-1, _currentText))
	_row.add_child(_addButton)


## 写黑板的值控件, 按变量的声明类型换控件; 没登记的键按文本输入, 数字自动转数值.
func AddBbValueField(field: Dictionary, action: Dictionary, ownerId: String, nodeType: String) -> void:
	# 字段键名
	var _key := str(field.get("key", "value"))
	# 字段标签
	var _label := str(field.get("label", "写入值"))
	# 动作写入的目标变量键
	var _varKey := str(action.get("key", ""))
	# 目标变量登记信息
	var _varData := BbVarOf(_varKey)
	# 目标变量类型 id
	var _typeId := str(_varData.get("type", ""))
	if _varKey.is_empty():
		AddNotice("先在「黑板变量」下拉里选一个变量；没有就点旁边的「＋」新建。")
		return
	if _varKey.begins_with("emotion."):
		AddNotice("情绪值只能由情绪层写，行为图里不能直接赋值。")
		return
	# 当前写入值
	var _current: Variant = action.get(_key, FieldDefault(field))
	# 系统键的取值来源 (target.npc 对应 NPC 表 id), 用中文 NPC 下拉, 别让用户敲 id.
	if str(bbValueSources.get(_varKey, "")) == "npc":
		paramsBox.add_child(MakeLabel(_label))
		AddDataPicker(_key, NpcOptions(), _current, ownerId, nodeType, true, "（最近）")
		return
	if _varData.is_empty():
		# 没登记就不给自由输入, 先去 "黑板" 页签把变量 (中文名 / 类型 / 初值) 定下来.
		AddNotice("这个变量还没登记：先到「黑板」页签登记（中文名 / 类型 / 初值），这里才会出现对应的输入控件。")
		# 登记变量按钮
		var _registerButton := Button.new()
		_registerButton.text = "登记这个变量"
		# 闭包捕获的目标变量键
		var _registerKey := _varKey
		_registerButton.pressed.connect(func() -> void: OpenBbDialog(-1, _registerKey))
		paramsBox.add_child(_registerButton)
		return
	_label += "（%s）" % BbTypeLabel(_typeId)
	paramsBox.add_child(MakeLabel(_label))
	match _typeId:
		"string":
			# 文本类变量的输入框
			var _edit := LineEdit.new()
			_edit.name = FieldControlName(_key)
			_edit.text = str(_current)
			_edit.text_changed.connect(func(textNow: String) -> void:
				WriteField(ownerId, nodeType, _key, textNow, true))
			paramsBox.add_child(_edit)
		"bool":
			# 布尔类变量的开关
			var _check := CheckButton.new()
			_check.name = FieldControlName(_key)
			_check.button_pressed = bool(_current)
			_check.text = "开" if bool(_current) else "关"
			_check.toggled.connect(func(on: bool) -> void:
				_check.text = "开" if on else "关"
				WriteField(ownerId, nodeType, _key, on, true))
			paramsBox.add_child(_check)
		"number":
			# 数值类变量的步进框
			var _spin := SpinBox.new()
			_spin.name = FieldControlName(_key)
			_spin.min_value = -1000000
			_spin.max_value = 1000000
			_spin.step = 1
			_spin.value = float(_current) if (_current is int or _current is float) else 0.0
			# 数值变化取整写回字段
			_spin.value_changed.connect(func(valueNow: float) -> void:
				WriteField(ownerId, nodeType, _key, int(round(valueNow)), true))
			paramsBox.add_child(_spin)
		_:
			# 未识别类型的兜底输入框
			var _edit := LineEdit.new()
			_edit.name = FieldControlName(_key)
			_edit.text = str(_current)
			_edit.text_changed.connect(func(textNow: String) -> void:
				WriteField(ownerId, nodeType, _key, CoerceNumber(textNow), true))
			paramsBox.add_child(_edit)


## 累加变量, 只对已登记的 "数值" 变量开放; 没登记就先去黑板登记.
func AddAddValueField(field: Dictionary, action: Dictionary, ownerId: String, nodeType: String) -> void:
	# 累加的目标变量键
	var _varKey := str(action.get("key", ""))
	if _varKey.is_empty():
		AddNotice("先在「黑板变量」下拉里选一个变量；没有就点旁边的「＋」新建。")
		return
	# 情绪值不能由累加动作修改
	if _varKey.begins_with("emotion."):
		AddNotice("情绪值只能由情绪层写，行为图里不能直接累加。")
		return
	if _varKey == "target.npc":
		AddNotice("「社交目标」不是数值变量，不能累加。")
		return
	# 目标变量登记信息
	var _varData := BbVarOf(_varKey)
	if _varData.is_empty():
		AddNotice("这个变量还没登记：先到「黑板」页签登记（中文名 / 类型 / 初值），这里才会出现累加控件。")
		# 登记变量按钮
		var _registerButton := Button.new()
		_registerButton.text = "登记这个变量"
		# 闭包捕获的目标变量键
		var _registerKey := _varKey
		_registerButton.pressed.connect(func() -> void: OpenBbDialog(-1, _registerKey))
		paramsBox.add_child(_registerButton)
		return
	if str(_varData.get("type", "number")) != "number":
		AddNotice("累加只对「数值」变量有效；当前变量是「%s」。" % BbTypeLabel(str(_varData.get("type", ""))))
		return
	paramsBox.add_child(MakeLabel(str(field.get("label", "累加量"))))
	# 累加量步进框
	var _spin := SpinBox.new()
	_spin.name = FieldControlName("value")
	_spin.min_value = -1000000
	_spin.max_value = 1000000
	_spin.step = 1
	_spin.suffix = str(field.get("suffix", ""))
	_spin.value = float(action.get("value", FieldDefault(field)))
	# 累加量变化立即写回
	_spin.value_changed.connect(func(valueNow: float) -> void:
		WriteField(ownerId, nodeType, "value", valueNow, false))
	paramsBox.add_child(_spin)


# 把输入文本转成整数或浮点, 不是数字就保留文本
func CoerceNumber(text: String) -> Variant:
	# 去掉首尾空白的文本
	var _trimmed := text.strip_edges()
	if _trimmed.is_valid_int():
		return int(_trimmed)
	if _trimmed.is_valid_float():
		return float(_trimmed)
	return _trimmed


# 单个可选点位控件, 勾选后写入 x 与 y
func AddPointField(field: Dictionary, values: Dictionary, ownerId: String, nodeType: String) -> void:
	# 点位字段名
	var _key := str(field.get("key", "point"))
	# X 坐标字段名
	var _xKey := str(field.get("xKey", "x"))
	# Y 坐标字段名
	var _yKey := str(field.get("yKey", "y"))
	# 是否允许不指定点位
	var _optional := bool(field.get("optional", false))
	# 当前属性里是否已有坐标
	var _hasPoint := values.has(_xKey) and values.has(_yKey)
	# X Y 与开关同排容器
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	paramsBox.add_child(_row)
	# 坐标框是否可编辑
	var _enabled := not _optional or _hasPoint
	if _optional:
		# 指定点位开关
		var _toggle := CheckButton.new()
		_toggle.name = FieldControlName(_key) + "On"
		_toggle.text = "指定点位"
		_toggle.button_pressed = _enabled
		_row.add_child(_toggle)
		# 开关切换时写入默认点位或删掉坐标
		_toggle.toggled.connect(func(on: bool) -> void:
			if on:
				WriteField(ownerId, nodeType, _xKey, field.get("defaultX", 0), false)
				WriteField(ownerId, nodeType, _yKey, field.get("defaultY", 0), false)
			else:
				EraseFields(ownerId, nodeType, [_xKey, _yKey])
			LoadNodeIntoSidebar(ownerId))
	# X 坐标步进框
	var _xSpin := SpinBox.new()
	_xSpin.name = FieldControlName(_key) + "X"
	_xSpin.min_value = -100000
	_xSpin.max_value = 100000
	_xSpin.step = 1
	_xSpin.suffix = " X"
	_xSpin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 设置 X 框可编辑并回填当前值
	_xSpin.editable = _enabled
	if values.has(_xKey) and (values[_xKey] is int or values[_xKey] is float):
		_xSpin.value = float(values[_xKey])
	_row.add_child(_xSpin)
	# Y 坐标步进框
	var _ySpin := SpinBox.new()
	_ySpin.name = FieldControlName(_key) + "Y"
	_ySpin.min_value = -100000
	_ySpin.max_value = 100000
	_ySpin.step = 1
	_ySpin.suffix = " Y"
	_ySpin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 设置 Y 框可编辑并回填当前值, 再接两个坐标框的写回回调
	_ySpin.editable = _enabled
	if values.has(_yKey) and (values[_yKey] is int or values[_yKey] is float):
		_ySpin.value = float(values[_yKey])
	_row.add_child(_ySpin)
	_xSpin.value_changed.connect(func(valueNow: float) -> void:
		WriteField(ownerId, nodeType, _xKey, int(round(valueNow)), false))
	_ySpin.value_changed.connect(func(valueNow: float) -> void:
		WriteField(ownerId, nodeType, _yKey, int(round(valueNow)), false))


# 巡逻点列表控件, 每行一对坐标带删除按钮, 底部可添加
func AddPointsField(field: Dictionary, values: Dictionary, ownerId: String, nodeType: String) -> void:
	# 点列表字段名
	var _key := str(field.get("key", "points"))
	# 当前点列表
	var _points := AsArray(values.get(_key, []))
	# 每个点生成一行坐标输入
	for _index in range(_points.size()):
		if not (_points[_index] is Array) or (_points[_index] as Array).size() < 2:
			continue
		# 当前点的坐标对
		var _pair: Array = _points[_index]
		# 当前点的行容器
		var _row := HBoxContainer.new()
		_row.add_theme_constant_override("separation", 4)
		paramsBox.add_child(_row)
		# 当前点的 X 坐标框
		var _xSpin := SpinBox.new()
		_xSpin.name = FieldControlName(_key) + str(_index) + "X"
		_xSpin.min_value = -100000
		_xSpin.max_value = 100000
		_xSpin.step = 1
		_xSpin.suffix = " X"
		_xSpin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_xSpin.value = float(_pair[0]) if (_pair[0] is int or _pair[0] is float) else 0.0
		_row.add_child(_xSpin)
		# 当前点的 Y 坐标框
		var _ySpin := SpinBox.new()
		_ySpin.name = FieldControlName(_key) + str(_index) + "Y"
		_ySpin.min_value = -100000
		_ySpin.max_value = 100000
		_ySpin.step = 1
		_ySpin.suffix = " Y"
		_ySpin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_ySpin.value = float(_pair[1]) if (_pair[1] is int or _pair[1] is float) else 0.0
		_row.add_child(_ySpin)
		# 闭包捕获的点下标
		var _pointIndex := _index
		_xSpin.value_changed.connect(func(valueNow: float) -> void:
			WritePoint(_key, _pointIndex, 0, int(round(valueNow)), ownerId, nodeType))
		_ySpin.value_changed.connect(func(valueNow: float) -> void:
			WritePoint(_key, _pointIndex, 1, int(round(valueNow)), ownerId, nodeType))
		# 删除当前点按钮
		var _del := Button.new()
		_del.text = "删除"
		_del.pressed.connect(func() -> void:
			RemovePoint(_key, _pointIndex, ownerId, nodeType))
		_row.add_child(_del)
	# 添加巡逻点按钮
	var _add := Button.new()
	_add.name = FieldControlName(_key) + "Add"
	_add.text = "＋ 添加巡逻点"
	_add.pressed.connect(func() -> void: AddPoint(_key, ownerId, nodeType))
	paramsBox.add_child(_add)
	if _points.is_empty():
		# 空列表提示标签
		var _hint := Label.new()
		_hint.text = "（还没有巡逻点）"
		_hint.modulate = Color(0.7, 0.75, 0.85)
		paramsBox.add_child(_hint)


# 地形种类多选控件, 勾选结果写回数组
func AddLandKindsField(field: Dictionary, values: Dictionary, ownerId: String, nodeType: String) -> void:
	# 种类字段名
	var _key := str(field.get("key", "kinds"))
	# 可选种类定义
	var _options := AsArray(field.get("options", []))
	# 当前已选种类
	var _current := AsArray(values.get(_key, []))
	# 自动换行容器
	var _flow := HFlowContainer.new()
	_flow.add_theme_constant_override("h_separation", 8)
	paramsBox.add_child(_flow)
	# 每个种类生成一个勾选按钮
	for _option in _options:
		if not (_option is Dictionary):
			continue
		# 种类值
		var _kind := str((_option as Dictionary).get("value", ""))
		# 种类勾选按钮
		var _check := CheckButton.new()
		_check.name = FieldControlName(_key) + str(_kind)
		_check.text = str((_option as Dictionary).get("label", _kind))
		_check.button_pressed = _current.has(_kind)
		# 闭包捕获的字段名
		var _fieldKey := _key
		_check.toggled.connect(func(_on: bool) -> void:
			# 重新收集的已选种类
			var _picked: Array = []
			# 遍历所有勾选框收集选中项
			for _child in _flow.get_children():
				if _child is CheckButton and (_child as CheckButton).button_pressed:
					_picked.append(str((_child as CheckButton).name).trim_prefix(FieldControlName(_fieldKey)))
			WriteField(ownerId, nodeType, _fieldKey, _picked, false))
		_flow.add_child(_check)


# 目标类别（tag）多选控件, 勾选结果写回数组（选项来自 RoleScope）.
func AddScopeTagsField(field: Dictionary, values: Dictionary, ownerId: String, nodeType: String) -> void:
	# 字段名
	var _key := str(field.get("key", "targetTags"))
	# 当前已选类别
	var _current := AsArray(values.get(_key, []))
	# 自动换行容器
	var _flow := HFlowContainer.new()
	_flow.add_theme_constant_override("h_separation", 8)
	paramsBox.add_child(_flow)
	# 每个类别生成一个勾选按钮
	for _rawOption in ROLE_SCOPE.TagOptions():
		var _option: Dictionary = _rawOption
		var _tag := str(_option.get("value", ""))
		var _check := CheckButton.new()
		_check.name = FieldControlName(_key) + _tag
		_check.text = str(_option.get("label", _tag))
		_check.button_pressed = _current.has(_tag)
		# 闭包捕获的字段名
		var _fieldKey := _key
		_check.toggled.connect(func(_on: bool) -> void:
			# 重新收集的已选类别
			var _picked: Array = []
			for _child in _flow.get_children():
				if _child is CheckButton and (_child as CheckButton).button_pressed:
					_picked.append(str((_child as CheckButton).name).trim_prefix(FieldControlName(_fieldKey)))
			WriteField(ownerId, nodeType, _fieldKey, _picked, false))
		_flow.add_child(_check)


# 该字段变化后是否需要整块刷新图面以更新摘要
func SummaryRefreshes(fieldType: String, key: String) -> bool:
	if fieldType in ["npc", "scopeRole", "scopeTags", "scoreRef", "scoreWeights", "knowledgeType", "status", "skill", "item", "quest", "tree", "bbKey", "event", "enum", "speechLine", "place", "relationAxis"]:
		return true
	if key == "value" or key == "key":
		return true
	return false


# ------------------------------------------------------------------ 写回 / 切换

## 往当前节点正确的层写一个字段, 一律写进 props 顶层 (条件组的叶子除外).
func WriteField(ownerId: String, nodeType: String, key: String, value: Variant, refresh: bool) -> void:
	if structuredSyncing or ownerId.is_empty() or not nodes.has(ownerId):
		return
	# 条件组编辑中, 叶子字段写进当前叶子的字典, 再由 writer 写回节点.
	if condActive and condOwner == ownerId and key != "name" and key != "desc" \
			and key != "priority" and nodeType == "condition":
		WriteCondLeaf(key, value)
		return
	# 要写回的节点数据
	var _nodeData: Dictionary = nodes[ownerId]
	# 深拷贝节点属性
	var _props := AsDict(_nodeData.get("props", {})).duplicate(true)
	_props[key] = value
	# 通用表演动作换类型时，清掉新类型下不再显示的字段，避免隐藏参数残留在数据里。
	if key == "type" and str(_props.get("action", "")) == "perform":
		for _field in AsArray(SchemaAction("perform").get("fields", [])):
			if not (_field is Dictionary) or not (_field as Dictionary).has("showWhen"):
				continue
			if FieldShown(_field, _props):
				continue
			_props.erase(str((_field as Dictionary).get("key", "")))
	_nodeData["props"] = _props
	nodes[ownerId] = _nodeData
	MarkDirty()
	if refresh:
		RebuildGraph()
		# 枚举类字段（通用表演动作的 type）会改变其余字段的显隐，重建侧栏让参数区跟着换。
		if key == "type":
			LoadNodeIntoSidebar(ownerId)
	elif key == "name":
		RefreshNodeTitle(ownerId)
## 可选点位关掉时把 x 与 y 从 props 里删掉 (执行器按 "没给点位" 处理).
func EraseFields(ownerId: String, nodeType: String, keys: Array) -> void:
	if structuredSyncing or ownerId.is_empty() or not nodes.has(ownerId):
		return
	# 要写回的节点数据
	var _nodeData: Dictionary = nodes[ownerId]
	# 深拷贝节点属性
	var _props := AsDict(_nodeData.get("props", {})).duplicate(true)
	# 逐个删除指定字段
	for _key in keys:
		_props.erase(str(_key))
	_nodeData["props"] = _props
	nodes[ownerId] = _nodeData
	MarkDirty()


# 只刷新图节点标题, 不重建整张图
func RefreshNodeTitle(ownerId: String) -> void:
	if graph == null or not nodes.has(ownerId):
		return
	# 节点 id 对应的图节点名
	var _nodeName := str(idToName.get(ownerId, ""))
	if _nodeName.is_empty():
		return
	# 图里的节点实例
	var _graphNode := graph.get_node_or_null(NodePath(_nodeName))
	if not (_graphNode is GraphNode):
		return
	# 节点数据
	var _nodeData: Dictionary = nodes[ownerId]
	# 节点属性
	var _props := AsDict(_nodeData.get("props", {}))
	# 标题主体为 类型 / 节点 id
	var _title := "%s / %s" % [TypeLabel(str(_nodeData.get("type", ""))), ownerId]
	# 自定义显示名
	var _display := str(_props.get("name", "")).strip_edges()
	if not _display.is_empty():
		_title += " · " + _display
	(_graphNode as GraphNode).title = _title


# 改写点列表里某个坐标轴的值
func WritePoint(key: String, index: int, axis: int, value: int, ownerId: String, nodeType: String) -> void:
	if ownerId.is_empty() or not nodes.has(ownerId):
		return
	# 节点数据
	var _nodeData: Dictionary = nodes[ownerId]
	# 深拷贝节点属性
	var _props := AsDict(_nodeData.get("props", {})).duplicate(true)
	# 当前点列表
	var _points := AsArray(_props.get(key, []))
	if index < 0 or index >= _points.size():
		return
	# 当前点坐标对, 不足两位补零
	var _pair: Array = _points[index] if _points[index] is Array else [0, 0]
	while _pair.size() < 2:
		_pair.append(0)
	_pair[axis] = value
	_points[index] = _pair
	WriteField(ownerId, nodeType, key, _points, false)


# 在点列表末尾追加一个原点
func AddPoint(key: String, ownerId: String, nodeType: String) -> void:
	if ownerId.is_empty() or not nodes.has(ownerId):
		return
	# 节点数据
	var _nodeData: Dictionary = nodes[ownerId]
	# 节点属性
	var _props := AsDict(_nodeData.get("props", {}))
	# 深拷贝点列表后追加
	var _points := AsArray(_props.get(key, [])).duplicate(true)
	_points.append([0, 0])
	WriteField(ownerId, nodeType, key, _points, false)
	LoadNodeIntoSidebar(ownerId)


# 删除点列表里指定下标的点
func RemovePoint(key: String, index: int, ownerId: String, nodeType: String) -> void:
	if ownerId.is_empty() or not nodes.has(ownerId):
		return
	# 节点数据
	var _nodeData: Dictionary = nodes[ownerId]
	# 节点属性
	var _props := AsDict(_nodeData.get("props", {}))
	# 深拷贝点列表后删除
	var _points := AsArray(_props.get(key, [])).duplicate(true)
	if index < 0 or index >= _points.size():
		return
	_points.remove_at(index)
	WriteField(ownerId, nodeType, key, _points, false)
	LoadNodeIntoSidebar(ownerId)


## "动作" 下拉, 直接换行为树动作叶子的动作, 不再手写 JSON 对接.
## 换成 path 时轨迹编辑面板自动弹出.
func OnBtActionChanged(index: int) -> void:
	if structuredSyncing:
		return
	# 当前表单可用的动作 id 列表
	var _ids := formActionIds if not formActionIds.is_empty() else actionIds
	if index < 0 or index >= _ids.size():
		return
	if selectedId.is_empty() or not nodes.has(selectedId):
		return
	# 选中节点数据
	var _nodeData: Dictionary = nodes[selectedId]
	if str(_nodeData.get("type", "")) != "action":
		return
	# 新选的动作类型 id
	var _kind := str(_ids[index])
	# 深拷贝节点属性
	var _props := AsDict(_nodeData.get("props", {})).duplicate(true)
	# 改前的动作属性, 用于保留可复用字段
	var _oldAction := _props
	_props = CanonicalAction(_kind, _oldAction)
	_nodeData["props"] = _props
	nodes[selectedId] = _nodeData
	MarkDirty()
	RebuildGraph()
	LoadNodeIntoSidebar(selectedId)
	# 动作改成 "轨迹", 直接把轨迹编辑面板带出来, 省得再点一次按钮.
	if _kind == "path":
		OpenPathEditorFor(selectedId)
	SetStatus("动作已改为：%s。" % KindLabel(_kind))


## "过渡条件 / 检查条件" 下拉, Transition 改 when.check, BT 条件节点改 props.check;
## 带数值的条件自动预填参数表里的默认值.
func OnWhenChanged(index: int) -> void:
	if structuredSyncing:
		return
	# 当前表单可用的条件 id 列表
	var _ids := formCheckIds if not formCheckIds.is_empty() else checkIds
	if index < 0 or index >= _ids.size():
		return
	if selectedId.is_empty() or not nodes.has(selectedId):
		return
	# 新选的条件 id
	var _check := str(_ids[index])
	# 选中节点数据
	var _nodeData: Dictionary = nodes[selectedId]
	# 选中节点类型
	var _nodeType := str(_nodeData.get("type", ""))
	# 新建条件字典
	var _cond := {"check": _check}
	# 条件登记项
	var _entry := SchemaCheck(_check)
	# 按参数表给带默认值的字段预填
	for _field in AsArray(_entry.get("fields", [])):
		if not (_field is Dictionary):
			continue
		if not bool((_field as Dictionary).get("auto", true)):
			continue
		# 字段类型
		var _fieldType := str((_field as Dictionary).get("type", "text"))
		if _fieldType == "bbValue":
			continue
		_cond[str((_field as Dictionary).get("key", ""))] = FieldDefault(_field)
	if bool(_entry.get("operator", false)):
		_cond["left"] = DefaultLeftId()
		if _check != "exists":
			_cond["value"] = "" if (_check == "eq" or _check == "neq") else 0
	# 深拷贝节点属性后写回条件
	var _props := AsDict(_nodeData.get("props", {})).duplicate(true)
	if _nodeType == "condition":
		_props = _cond
	else:
		_props["when"] = _cond
	# 把新条件写回节点并刷新界面
	_nodeData["props"] = _props
	nodes[selectedId] = _nodeData
	MarkDirty()
	RebuildGraph()
	LoadNodeIntoSidebar(selectedId)
	SetStatus("条件已改为：%s。" % CheckLabel(_check))


# ------------------------------------------------------------------ 轨迹预设

## 侧栏按钮入口, 选中 "动作 -- 轨迹" 节点后直接打开轨迹编辑面板.
## 把动作选成 "轨迹 (画飞行路线)" 时面板也会自动弹出.
func OnOpenPathPreset() -> void:
	if selectedId.is_empty() or not nodes.has(selectedId):
		ShowMessage("先在图上选中一个「动作：轨迹」节点。")
		return
	if not IsPathActionNode(selectedId):
		ShowMessage("轨迹编辑面板只属于「动作：轨迹」节点。

当前选中的是「%s」。

要用它：新建一个动作节点，把动作选成「轨迹（画飞行路线）」，面板会自动弹出来。" % [
			NodeDisplay(selectedId)])
		return
	OpenPathEditorFor(selectedId)


## 参数表里这个节点的默认说明, 动作与条件按词条 desc, 结构节点按类型 desc.
func SchemaDescOf(nodeType: String, props: Dictionary) -> String:
	if nodeType == "action":
		return str(SchemaAction(str(props.get("action", ""))).get("desc", ""))
	if nodeType == "condition":
		return str(SchemaCheck(str(props.get("check", ""))).get("desc", ""))
	# 在行为树类型表里找对应节点类型
	for _entry in SchemaTypes("behaviorTree"):
		if _entry is Dictionary and str(_entry.get("id", "")) == nodeType:
			return str(_entry.get("desc", ""))
	return ""


## 这个节点是不是 "动作 -- 轨迹" 叶子 (轨迹编辑面板的服务对象).
func IsPathActionNode(nodeId: String) -> bool:
	if not nodes.has(nodeId):
		return false
	# 要判断的节点数据
	var _nodeData: Dictionary = nodes[nodeId]
	if str(_nodeData.get("type", "")) != "action":
		return false
	return str(AsDict(_nodeData.get("props", {})).get("action", "")).to_lower() == "path"


## 真正把轨迹编辑窗口带出来 (只对 "动作 -- 轨迹" 生效).
## 窗口实例跨开关复用; 脚本热重载后旧实例可能没有 OpenFor (表现为点了按钮没反应),
## 这时重建一个, 别让旧实例卡死入口.
func OpenPathEditorFor(nodeId: String) -> void:
	if nodeId.is_empty() or not nodes.has(nodeId):
		return
	# 取出要写入轨迹的节点数据
	var _nodeData: Dictionary = nodes[nodeId]
	if pathWindow == null or not is_instance_valid(pathWindow) \
			or not pathWindow.has_method("OpenFor"):
		# 窗口实例失效时重建并连接应用信号
		if pathWindow != null and is_instance_valid(pathWindow):
			pathWindow.queue_free()
		pathWindow = PATH_WINDOW.new()
		add_child(pathWindow)
		pathWindow.Applied.connect(OnPathPresetApplied)
	pathWindowNodeId = nodeId
	pathWindow.call("OpenFor", AsDict(_nodeData.get("props", {})))
	SetStatus("轨迹编辑面板已打开（正在编辑：%s）。" % NodeDisplay(nodeId))


## 选中的节点不再是窗口正在编辑的那个 "动作 -- 轨迹" 节点时, 收起窗口,
## 窗口的 "保存到节点" 写回的是当前选中节点, 不收起就会把路线写进别的节点.
func SyncPathEditorTarget() -> void:
	if pathWindow == null or not is_instance_valid(pathWindow) or not pathWindow.visible:
		return
	if not IsPathActionNode(pathWindowNodeId) or selectedId != pathWindowNodeId:
		pathWindow.visible = false
		pathWindowNodeId = ""


## 窗口产出, 记录库写进 "动作 -- 轨迹" 节点的 props (props 本身就是那条 path 动作).
## 顶层 pick / view / zoom / routes 始终等于当前生效记录, 运行时只读顶层, 不用改;
## records 与 record 是编辑器的记录库 (新建 N 条加浏览以往记录), 运行时按 key 取值, 多出的键不影响.
func OnPathPresetApplied(data: Dictionary) -> void:
	# 双保险, 窗口正在编辑的节点已经不是当前选中 (切走或删掉) 就不写, 防止路线进错节点.
	if pathWindowNodeId.is_empty() or selectedId != pathWindowNodeId:
		return
	if not nodes.has(selectedId):
		return
	# 从窗口产出里收集记录库
	var _records: Array = []
	if data.get("records") is Array:
		_records = (data["records"] as Array).duplicate(true)
	if _records.is_empty():
		SetStatus("轨迹数据为空，没有写回。")
		return
	# 当前生效记录下标, 越界时夹到有效范围
	var _active := clampi(int(data.get("active", 0)), 0, _records.size() - 1)
	# 当前生效的那条记录
	var _current: Dictionary = _records[_active]
	# 取出当前选中节点
	var _nodeData: Dictionary = nodes[selectedId]
	# 深拷贝节点属性后改写轨迹字段
	var _props := AsDict(_nodeData.get("props", {})).duplicate(true)
	_props["action"] = "path"
	_props["pick"] = str(_current.get("pick", "random"))
	# 视野参照, 兼容 Vector2 与数组两种写法
	var _viewVal: Variant = _current.get("view", [1920.0, 1080.0])
	if _viewVal is Vector2:
		_viewVal = [(_viewVal as Vector2).x, (_viewVal as Vector2).y]
	_props["view"] = _viewVal
	# 写入缩放 路线与记录库字段
	_props["zoom"] = float(_current.get("zoom", 0.5))
	_props["routes"] = (_current.get("routes", []) as Array).duplicate(true)
	_props["records"] = _records
	_props["record"] = _active
	# 写回节点属性并刷新图面与侧栏
	_nodeData["props"] = _props
	nodes[selectedId] = _nodeData
	MarkDirty()
	RebuildGraph()
	if selectedId == pathWindowNodeId:
		RebuildParams(str(_nodeData.get("type", "")), _props)
	SetStatus("轨迹已写入「%s」（共 %d 条记录，当前生效第 %d 条 / %d 条路径）。" % [
		NodeDisplay(selectedId), _records.size(), _active + 1,
		(_current.get("routes", []) as Array).size()])


# 校验按钮, 同步位置后运行模型校验并弹出结果
func OnValidate() -> void:
	SyncPositions()
	# 收集全部校验问题
	var _errors := ValidateModel()
	if _errors.is_empty():
		SetStatus("校验通过：节点 %d 个，连接 %d 条。" % [nodes.size(), edges.size()])
		ShowMessage("校验通过。\n节点 %d 个，连接 %d 条。" % [nodes.size(), edges.size()])
	else:
		SetStatus("校验失败：共 %d 个问题。" % _errors.size())
		ShowMessage("校验失败：\n" + "\n".join(_errors))


# 逐项校验节点属性与连接, 返回错误文案列表
func ValidateModel() -> Array:
	# 累积的错误文案
	var _errors: Array = []
	# 导入阶段留下的问题先记入
	for _issue in importIssues:
		_errors.append(str(_issue))
	if not unitLabels.has(unit):
		_errors.append("这张图没有有效的用途（人物 / 怪物 / 飞鸟 / 棋战）。")
	if nodes.is_empty():
		_errors.append("图中没有任何节点")
		return _errors
	# 记录已出现的节点标识以查重
	var _seenIds: Dictionary = {}
	# 当前允许的节点类型列表
	var _allowedTypes: Array = typeValues if not typeValues.is_empty() \
		else (SchemaTypes(kind).map(func(entry: Dictionary) -> String: return str(entry.get("id", ""))))
	# 遍历每个节点做基础校验
	for _nodeId in nodes.keys():
		# 节点标识转文本
		var _idText := str(_nodeId)
		if _idText.strip_edges().is_empty():
			_errors.append("存在空的节点标识。")
		if _seenIds.has(_idText):
			_errors.append("有重复的节点标识：" + NodeDisplay(_idText))
		_seenIds[_idText] = true
		# 节点数据
		var _nodeData: Dictionary = nodes[_nodeId]
		# 节点类型
		var _nodeType := str(_nodeData.get("type", ""))
		if not _allowedTypes.has(_nodeType):
			_errors.append("「%s」的类型不受支持。" % NodeDisplay(_idText))
		# 节点属性, 必须是字典
		var _props: Variant = _nodeData.get("props", {})
		if not (_props is Dictionary):
			_errors.append("「%s」的属性必须是对象。" % NodeDisplay(_idText))
			continue
		# 类型收窄为字典
		var _propsDict: Dictionary = _props
		if businessIds.has(_nodeType):
			# 业务条件的登记项
			var _bizEntry := SchemaCheck(_nodeType)
			if _bizEntry.is_empty() or not EntrySupports(_bizEntry, unit):
				_errors.append("「%s」的业务条件「%s」不支持当前用途（%s）。" % [
					NodeDisplay(_idText), TypeLabel(_nodeType), UnitLabel(unit)])
		# 按节点类型走对应的词表或引用校验
		elif _nodeType == "condition":
			ValidateConditionVocab(_propsDict, _errors, _idText)
		elif _nodeType == "action":
			ValidateActionVocab(_propsDict, _errors, _idText)
		elif _nodeType == "subtree":
			ValidateTreeRef(str(_propsDict.get("tree", "")).strip_edges(), _idText, _errors)
	# 遍历所有连接检查两端是否存在
	for _edge in edges:
		# 连接起点
		var _fromId := str(_edge.get("from", ""))
		# 连接终点
		var _toId := str(_edge.get("to", ""))
		if not nodes.has(_fromId):
			_errors.append("连接起点不存在（已丢失）。")
		if not nodes.has(_toId):
			_errors.append("连接终点不存在（已丢失）。")
		if not _fromId.is_empty() and _fromId == _toId:
			_errors.append("「%s」不能连接到自己。" % NodeDisplay(_fromId))
	ValidateBt(_errors)
	return _errors


## 条件词表校验, 组合条件 (数组 / all / any / not) 递归, 叶子必须是当前用途支持的 check.
func ValidateConditionVocab(cond: Variant, errors: Array, nodeId: String) -> void:
	if cond is Array:
		# 数组形式视为按顺序都要满足, 递归校验每个子项
		for _entry in cond:
			ValidateConditionVocab(_entry, errors, nodeId)
		return
	if not (cond is Dictionary):
		return
	# 当前字典形式的条件
	var _d: Dictionary = cond
	# 校验 all 与 any 包装里的子条件
	for _wrapper in ["all", "any"]:
		if _d.get(_wrapper) is Array:
			# 逐个校验包装下的子项
			for _entry in _d.get(_wrapper):
				ValidateConditionVocab(_entry, errors, nodeId)
	if _d.has("not"):
		ValidateConditionVocab(_d.get("not"), errors, nodeId)
	# 叶子条件的检查 id
	var _check := str(_d.get("check", "")).strip_edges()
	if _check.is_empty():
		return
	# 查条件登记项
	var _entry := SchemaCheck(_check)
	if _entry.is_empty() or not EntrySupports(_entry, unit):
		errors.append("「%s」的条件「%s」不支持当前用途（%s）。" % [
			NodeDisplay(nodeId), CheckLabel(_check), UnitLabel(unit)])
	if bool(_entry.get("operator", false)):
		# 比较类条件的左值 id
		var _leftId := str(_d.get("left", "")).strip_edges()
		if _leftId.is_empty():
			errors.append("「%s」没有选左值。" % NodeDisplay(nodeId))
		else:
			# 左值需要额外目标时记录所需键名
			var _needs := ""
			# 左值是否在登记表里
			var _known := false
			# 查左值定义
			for _item in AsArray(schema.get("leftValues", [])):
				if _item is Dictionary and str((_item as Dictionary).get("id", "")) == _leftId:
					_known = true
					_needs = str((_item as Dictionary).get("needsKey", ""))
					break
			if not _known:
				errors.append("「%s」的左值「%s」不认识。" % [NodeDisplay(nodeId), _leftId])
			elif not _needs.is_empty() and str(_d.get("key", "")).strip_edges().is_empty():
				errors.append("「%s」的左值还缺一个目标。" % NodeDisplay(nodeId))


## 动作词表校验, 动作必须是当前用途支持, 且带齐必填字段.
func ValidateActionVocab(action: Dictionary, errors: Array, nodeId: String) -> void:
	# 动作类型 id
	var _kind := str(action.get("action", "cast")).strip_edges()
	# 查动作登记项
	var _entry := SchemaAction(_kind)
	if _entry.is_empty() or not EntrySupports(_entry, unit):
		errors.append("「%s」的动作「%s」不支持当前用途（%s）。" % [
			NodeDisplay(nodeId), KindLabel(_kind), UnitLabel(unit)])
	if (_kind == "set" or _kind == "add") and str(action.get("key", "")).strip_edges().is_empty():
		errors.append("「%s」缺少黑板变量。" % NodeDisplay(nodeId))


# 校验引用图, 检查是否选择, 是否自引用, 是否存在, 用途是否一致
func ValidateTreeRef(ref: String, nodeId: String, errors: Array) -> void:
	if ref.is_empty():
		errors.append("「%s」没有选择引用图。" % NodeDisplay(nodeId))
		return
	if ref == treeId:
		errors.append("「%s」不能引用当前图自己。" % NodeDisplay(nodeId))
		return
	# 引用文件不存在时报错
	if not FileAccess.file_exists(aiDir + "/" + ref + ".json"):
		errors.append("「%s」引用的图不存在。" % NodeDisplay(nodeId))
		return
	EnsureTreeMeta(false)
	# 引用图的元信息
	var _meta := AsDict(treeMeta.get(ref, {}))
	if _meta.is_empty():
		errors.append("「%s」引用的图无法解析。" % NodeDisplay(nodeId))
		return
	# 引用图的用途
	var _refUnit := str(_meta.get("unit", "")).strip_edges()
	if not _refUnit.is_empty() and _refUnit != unit:
		errors.append("「%s」引用的图用途不一致（%s ≠ %s）。" % [
			NodeDisplay(nodeId), UnitLabel(_refUnit), UnitLabel(unit)])


# 校验树结构, 检查多父节点, 根数量, 环与不可达节点
func ValidateBt(errors: Array) -> void:
	# 没有父节点的根节点列表
	var _roots: Array = []
	# 每个节点被指向的次数
	var _incoming: Dictionary = {}
	# 统计每条连接入度
	for _edge in edges:
		# 被指向的节点
		var _toId := str(_edge.get("to", ""))
		_incoming[_toId] = int(_incoming.get(_toId, 0)) + 1
		if int(_incoming[_toId]) > 1:
			errors.append("「%s」有多个父节点。" % NodeDisplay(_toId))
	# 入度为 0 的节点当作根
	for _nodeId in nodes.keys():
		if not _incoming.has(str(_nodeId)):
			_roots.append(str(_nodeId))
	if _roots.is_empty():
		errors.append("行为树缺少根节点（所有节点都有父节点）")
		return
	if _roots.size() > 1:
		# 多个根时收集显示名用于提示
		var _rootNames: Array = []
		# 依次取根节点的显示名
		for _rootId in _roots:
			_rootNames.append(NodeDisplay(str(_rootId)))
		errors.append("行为树存在多个根节点：" + " / ".join(_rootNames))
		return
	# 唯一根节点
	var _rootId := str(_roots[0])
	DetectCycle(_rootId, {}, errors)
	# 从根可达的节点集合
	var _reachable: Dictionary = {}
	CollectReachable(_rootId, _reachable)
	# 检查是否有节点从根不可达
	for _nodeId in nodes.keys():
		if not _reachable.has(str(_nodeId)):
			errors.append("「%s」从根节点不可达。" % NodeDisplay(str(_nodeId)))


# 深度优先查环, 发现环就记录错误
func DetectCycle(nodeId: String, visiting: Dictionary, errors: Array) -> void:
	if visiting.has(nodeId):
		errors.append("行为树存在环：「%s」。" % NodeDisplay(nodeId))
		return
	visiting[nodeId] = true
	# 找当前节点的所有出边
	for _edge in edges:
		if str(_edge.get("from", "")) == nodeId:
			# 子节点 id
			var _childId := str(_edge.get("to", ""))
			if nodes.has(_childId):
				DetectCycle(_childId, visiting, errors)
	visiting.erase(nodeId)


# 深度优先收集从某节点可达的全部节点
func CollectReachable(nodeId: String, reachable: Dictionary) -> void:
	if reachable.has(nodeId):
		return
	reachable[nodeId] = true
	# 沿出边继续向下遍历
	for _edge in edges:
		if str(_edge.get("from", "")) == nodeId:
			CollectReachable(str(_edge.get("to", "")), reachable)


# ------------------------------------------------------------------ 下拉框 / 工具

func RefreshTreePicker() -> void:
	if treePicker == null:
		return
	EnsureTreeMeta(true)
	pickerKind = kind
	if treeLabel != null:
		treeLabel.text = "  行为树："
	suppressPicker = true
	# 填充行为树下拉并得到真实数量
	var _count := FillGraphPicker(treePicker, "（选择行为树）", "behaviorTree", treeId)
	suppressPicker = false
	SetStatus("图列表已刷新：行为树 %d 个。" % _count)


## 填当前模式的图列表; 返回真实图数量 (不含占位项). 选中项按 treeId 定位.
## 子流程不进主列表; 但当正打开的就是某个子流程时, 把它单独列出来, 免得下拉显示成 "未选中".
func FillGraphPicker(picker: OptionButton, placeholder: String, filterType: String,
		selectedTreeId: String) -> int:
	picker.clear()
	picker.add_item(placeholder)
	picker.set_item_metadata(0, "")
	# 选中项下标, 默认 0 为占位项
	var _selected := 0
	# 真实图数量
	var _count := 0
	# 取当前过滤条件下的图选项
	var _options := TreeOptions(true, "", filterType, false)
	# 当前打开的图是否已在列表里
	var _hasSelected := false
	# 检查当前图是否出现在选项里
	for _option in _options:
		if not (_option is Dictionary):
			continue
		# 选项的图 id
		var _value := str((_option as Dictionary).get("value", ""))
		if not selectedTreeId.is_empty() and _value == selectedTreeId:
			_hasSelected = true
	if not _hasSelected and not selectedTreeId.is_empty() \
			and bool(AsDict(treeMeta.get(selectedTreeId, {})).get("sub", false)):
		_options.push_front({"value": selectedTreeId,
			"label": "%s（子流程·当前）" % TreeDisplay(selectedTreeId)})
	# 正式填充下拉项并记录元数据
	for _option in _options:
		if not (_option is Dictionary):
			continue
		# 选项的图 id
		var _value := str((_option as Dictionary).get("value", ""))
		picker.add_item(str((_option as Dictionary).get("label", "")))
		# 刚加入项的索引
		var _index := picker.item_count - 1
		picker.set_item_metadata(_index, _value)
		_count += 1
		if not selectedTreeId.is_empty() and _value == selectedTreeId:
			_selected = _index
	picker.select(_selected)
	return _count


# 扫描 AI 目录并返回排序后的图文件名列表
func ScanTrees() -> Array:
	# 扫描结果
	var _result: Array = []
	# 打开 AI 目录
	var _dir := DirAccess.open(aiDir)
	if _dir == null:
		return _result
	_dir.list_dir_begin()
	# 第一个目录项
	var _fileName := _dir.get_next()
	while not _fileName.is_empty():
		if not _dir.current_is_dir() and _fileName.get_extension().to_lower() == "json":
			_result.append(_fileName.get_basename())
		_fileName = _dir.get_next()
	_dir.list_dir_end()
	_result.sort()
	return _result


## 图列表选中即打开; 当前图有未保存改动时先确认, 避免下拉一换就丢改动.
func OnGraphPickerSelected(picker: OptionButton, index: int) -> void:
	if suppressPicker or picker == null:
		return
	if index < 0 or index >= picker.item_count:
		return
	# 下拉项对应的图 id
	var _treeId := str(picker.get_item_metadata(index))
	if _treeId.is_empty() or _treeId == treeId:
		return
	# 列表只列当前模式, 正常不会跨类型; 这里仍校验一次, 防止外部数据把类型标错.
	if str(treeMeta.get(_treeId, {}).get("type", "behaviorTree")) != kind:
		RefreshTreePicker()
		return
	# 有未保存改动时先弹确认框
	if dirty:
		confirmOpenGraph.set_meta("treeId", _treeId)
		confirmOpenGraph.dialog_text = "当前图有未保存改动。\n\n打开另一张图会丢掉这些改动；要保留就先取消，用顶栏「保存」。"
		confirmOpenGraph.popup_centered(Vector2i(520, 260))
		SyncTreePicker()
		return
	OpenPath(aiDir + "/" + _treeId + ".json")


# 确认切换图后打开目标图
func OnOpenGraphConfirmed() -> void:
	# 确认框里暂存的目标图 id
	var _treeId := str(confirmOpenGraph.get_meta("treeId", ""))
	if _treeId.is_empty():
		return
	OpenPath(aiDir + "/" + _treeId + ".json")


# 弹出居中消息框
func ShowMessage(text: String) -> void:
	if message == null:
		return
	message.dialog_text = text
	message.popup_centered(Vector2i(520, 260))


# 更新状态栏文字
func SetStatus(text: String) -> void:
	if status != null:
		status.text = text


# ------------------------------------------------------------------ 小工具

func AddEdge(fromId: String, toId: String) -> void:
	if fromId.is_empty() or toId.is_empty():
		return
	if HasEdge(fromId, toId):
		return
	edges.append({"from": fromId, "to": toId})


# 判断两个节点间是否已有连接
func HasEdge(fromId: String, toId: String) -> bool:
	# 遍历已有连接比对
	for _edge in edges:
		if str(_edge.get("from", "")) == fromId and str(_edge.get("to", "")) == toId:
			return true
	return false


# 找行为树的根节点, 没有则返回空串
func FindBtRoot() -> String:
	# 记录有父节点的节点集合
	var _incoming: Dictionary = {}
	# 统计所有被指向的节点
	for _edge in edges:
		_incoming[str(_edge.get("to", ""))] = true
	# 第一个没有被指向的节点就是根
	for _nodeId in nodes.keys():
		if not _incoming.has(str(_nodeId)):
			return str(_nodeId)
	return ""


# 取字典里第一个节点 id
func FirstNodeId() -> String:
	# 第一个键直接返回
	for _nodeId in nodes.keys():
		return str(_nodeId)
	return ""


## 生成不重复的节点 id, base / base2 / base3 ...
func UniqueId(base: String) -> String:
	# 候选 id, 从 base 开始试
	var _candidate := base
	# 冲突时追加的序号
	var _counter := 2
	while nodes.has(_candidate):
		_candidate = "%s%d" % [base, _counter]
		_counter += 1
	return _candidate


# 把文本清理成可用的文件名, 非法字符替换为下划线
func SafeFileId(text: String) -> String:
	# 去掉首尾空白后的候选文件名
	var _safe := text.strip_edges()
	if _safe.is_empty():
		_safe = "aiTree"
	# 逐个替换非法文件名字符
	for _bad in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|", " "]:
		_safe = _safe.replace(str(_bad), "_")
	return _safe


# 非字典值统一转成空字典
func AsDict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


# 非数组值统一转成空数组
func AsArray(value: Variant) -> Array:
	return value if value is Array else []


## 参数控件名, field 加键名首字母大写 (探针按这个名字找控件).
func FieldControlName(key: String) -> String:
	return "field" + key.substr(0, 1).to_upper() + key.substr(1)


## 统一 ID 文本, Godot 的 JSON 数字都会变成 float, 85.0 要按 "85" 对数据表.
## 与 ConstDefine.IdText 规则一致 (这里自带一份, 编辑器插件不依赖运行时).
func IdText(value: Variant) -> String:
	if value is int:
		return str(value)
	if value is float and is_equal_approx(value, roundf(value)):
		return str(int(value))
	# 转成去掉空白的文本
	var _text := str(value).strip_edges()
	if _text.is_valid_int():
		return str(int(_text))
	if _text.is_valid_float():
		# 转回浮点判断是否整数
		var _number := float(_text)
		if is_equal_approx(_number, roundf(_number)):
			return str(int(_number))
	return _text


# 数值按近似比较, 文本按字符串比较, 其余按 ID 文本比较
func SameValue(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return is_equal_approx(float(a), float(b))
	if a is String and b is String:
		return str(a) == str(b)
	return IdText(a) == IdText(b)


# ------------------------------------------------------------------ 调试接口 (测试用)

func DebugState() -> Dictionary:
	return {
		"kind": kind,
		"unit": unit,
		"treeId": treeId,
		# 记录图名 节点与连接数量等运行快照
		"displayName": displayName,
		"nodes": nodes.size(),
		"edges": edges.size(),
		"selected": selectedId,
		"filePath": filePath,
		"blackboard": blackboard.size(),
	}


# 测试用, 返回排序后的节点 id 列表
func DebugNodeIds() -> Array:
	# 节点 id 副本
	var _ids: Array = nodes.keys()
	_ids.sort()
	return _ids


# 测试用, 返回所有连接的深拷贝
func DebugEdges() -> Array:
	return edges.duplicate(true)


# 测试用, 返回导入阶段的问题列表
func DebugIssues() -> Array:
	return importIssues.duplicate()


# 测试用, 同步位置后返回校验结果
func DebugValidate() -> Array:
	SyncPositions()
	return ValidateModel()


# 测试用, 返回导出的图数据
func DebugExport() -> Dictionary:
	return ExportData()


# 测试用, 按类型名添加节点并返回新节点 id
func DebugAddNode(typeName: String) -> String:
	# 在当前添加列表里找该类型
	var _index := addTypeValues.find(typeName)
	if _index >= 0:
		addTypePicker.select(_index)
		OnAddNode()
		return selectedId
	# 添加列表里现在直接列具体条件, 通用 "条件" 不在列表内; 按类型名建一个默认条件.
	for _entry in SchemaTypes(kind):
		if _entry is Dictionary and str((_entry as Dictionary).get("id", "")) == typeName:
			return CreateNode(typeName, "")
	return ""


# 测试用, 直接连接两个节点, 成功返回真
func DebugConnect(fromId: String, toId: String) -> bool:
	if not nodes.has(fromId) or not nodes.has(toId):
		return false
	if fromId == toId or HasEdge(fromId, toId):
		return false
	importIssues.clear()
	edges.append({"from": fromId, "to": toId})
	return true


# ---- 参数表 / 黑板 / 字段控件的测试入口 (不写界面逻辑, 只读或驱动真实控件)


func DebugChecks() -> Array:
	return UnitCheckIds()


# 测试用, 返回全部条件 id
func DebugAllChecks() -> Array:
	return checkIds.duplicate()


# 测试用, 返回当前用途可用动作 id
func DebugActions() -> Array:
	return UnitActionIds()


# 测试用, 返回全部动作 id
func DebugAllActions() -> Array:
	return actionIds.duplicate()


# 测试用, 返回全部状态动作 id
func DebugAllStateActions() -> Array:
	return actionIds.duplicate()


## 测试用, 切换图用途并刷新下拉与侧栏.
func DebugSetUnit(unitId: String) -> void:
	if not unitLabels.has(unitId):
		return
	unit = unitId
	SyncEditors()
	if not selectedId.is_empty() and nodes.has(selectedId):
		LoadNodeIntoSidebar(selectedId)
	RefreshNodePicker()


# 测试用, 返回某类节点类型 id 列表
func DebugTypes(kind: String) -> Array:
	# 收集的类型 id
	var _out: Array = []
	# 遍历该类的类型定义
	for _entry in SchemaTypes(kind):
		if _entry is Dictionary:
			_out.append(str(_entry.get("id", "")))
	return _out


# 测试用, 取动作类型显示名
func DebugKindLabel(kind: String) -> String:
	return KindLabel(kind)


# 测试用, 取条件显示名
func DebugCheckLabel(check: String) -> String:
	return CheckLabel(check)


# 测试用, 返回黑板变量深拷贝
func DebugBlackboard() -> Array:
	return blackboard.duplicate(true)


# 测试用, 返回黑板变量深拷贝, 供旧探针读取
func DebugBlackboardVars() -> Array:
	return blackboard.duplicate(true)


# 测试用, 覆盖指定下标的黑板变量并刷新页面
func DebugBlackboardSet(index: int, varData: Dictionary) -> void:
	if index >= 0 and index < blackboard.size():
		blackboard[index] = varData.duplicate(true)
		RefreshBlackboardPage()


# 测试用, 追加一条黑板变量并刷新页面
func DebugBlackboardAdd(varData: Dictionary) -> void:
	blackboard.append(varData.duplicate(true))
	RefreshBlackboardPage()


## 找当前参数区里的控件 (按 field 加键名首字母大写命名).
func DebugField(controlName: String) -> Control:
	if paramsBox == null:
		return null
	return paramsBox.find_child(controlName, true, false) as Control


## 直接按字段写回 (等价于用户改控件), 测试可绕过控件的数值步进.
func DebugWriteField(key: String, value: Variant) -> void:
	if selectedId.is_empty() or not nodes.has(selectedId):
		return
	# 当前选中节点的类型
	var _nodeType := str((nodes[selectedId] as Dictionary).get("type", ""))
	WriteField(selectedId, _nodeType, key, value, true)


