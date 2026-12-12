extends SceneTree

## AI 运行参数面板探针：面板 new + 真实 aiSettings.json（全程只读）。
## 保存/备份语义用 user:// 临时副本验证。断言面：
##   1) 字段数量按数据自动生成（布尔/标量/嵌套组，探针侧按同一份 JSON 独立推算）；
##   2) 任务点名的 8 个字段全部可编辑（走真实 CheckBox/SpinBox 编辑链路，类型不漂）；
##   3) 改 far_decision_interval 保存后 JSON 真写回且备份存在；
##   4) 类型不漂移（磁盘文本断言：整数字段写 2/8 不写 2.0/8.0，浮点字段保留 .0，布尔保持 true）；
##   5) 全程真实 aiSettings.json 字节不动（首尾比对）。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/TestAiSettingsPanel.gd

const PANEL_SCRIPT := preload("res://Addons/AiGraph/AiSettingsPanel.gd")
const REAL_PATH := "res://Assets/Config/data/aiSettings.json"
const TEMP_DIR := "user://aiSettingsPanelProbe"
const TEMP_JSON := TEMP_DIR + "/aiSettings.json"
const BACKUP_SUFFIX := ".bakAiSettings_2026-11-14"

var passCount := 0
var fail := 0
var firstFail := ""


func _initialize() -> void:
	print("=== AI 运行参数面板 探针 ===")
	RemoveDir(TEMP_DIR)
	if DirAccess.make_dir_recursive_absolute(TEMP_DIR) != OK:
		Check(false, "创建临时目录")
		Finish()
		return
	Run()


func Run() -> void:
	var _realText := FileAccess.get_file_as_string(REAL_PATH)
	var _data: Variant = JSON.parse_string(_realText)
	if not (_data is Dictionary):
		Check(false, "真 aiSettings.json 可解析")
		Finish()
		return
	Check(not (_data as Dictionary).is_empty(), "真 aiSettings.json 可解析且非空")
	var _page: Control = PANEL_SCRIPT.new()
	get_root().add_child(_page)
	await process_frame

	TestFieldCounts(_page, _data as Dictionary)
	TestRequiredFields(_page)
	_page.DebugLoad()  # 覆盖率段改过的字段从磁盘读回来，别带进保存段
	TestSaveAndBackup(_page, _realText)
	TestManualDict(_page)
	Check(FileAccess.get_file_as_string(REAL_PATH) == _realText, "全程真实 aiSettings.json 未被改动")
	_page.queue_free()
	Finish()


## 字段数量按数据自动生成：面板侧控件数，探针侧按同一份 JSON 独立推算。
func TestFieldCounts(page: Control, data: Dictionary) -> void:
	print("-- 字段数量（按数据自动生成）")
	var _state: Dictionary = page.DebugState()
	Check(bool(_state.get("loaded", false)), "面板 _ready 自动加载真实数据")
	var _expectedBool := 0
	var _expectedScalar := 0
	var _expectedSection := 0
	var _expectedNested := 0
	for _key in data.keys():
		var _value: Variant = data[_key]
		if _value is bool:
			_expectedBool += 1
		elif _value is int or _value is float:
			_expectedScalar += 1
		elif _value is Dictionary:
			_expectedSection += 1
			for _childKey in (_value as Dictionary).keys():
				var _child: Variant = (_value as Dictionary)[_childKey]
				if _child is bool or _child is int or _child is float:
					_expectedNested += 1
	Check(int(_state.get("boolCount", -1)) == _expectedBool, "顶层布尔字段 %d 个" % _expectedBool)
	Check(int(_state.get("scalarCount", -1)) == _expectedScalar, "顶层标量字段 %d 个" % _expectedScalar)
	Check(int(_state.get("sectionCount", -1)) == _expectedSection, "嵌套组 %d 个" % _expectedSection)
	Check(int(_state.get("nestedFieldCount", -1)) == _expectedNested,
		"嵌套字段 %d 个" % _expectedNested)
	Check(int(_state.get("fieldTotal", -1)) == _expectedBool + _expectedScalar + _expectedNested,
		"可编辑字段合计 %d 个" % (_expectedBool + _expectedScalar + _expectedNested))


## 任务点名的 8 个字段全部可编辑：enabled + 4 个顶层标量 + modulation 3 个嵌套字段。
## 全走真实 CheckBox/SpinBox 链路（程序赋值同样触发信号），改完核对 _data 的值与类型。
func TestRequiredFields(page: Control) -> void:
	print("-- 任务点名字段覆盖率（真实编辑链路）")
	Check(page.DebugSetBool("enabled", false), "enabled 走 CheckBox 关掉")
	Check(page.DebugValues().get("enabled", true) == false, "enabled=false 落进数据（bool 型）")
	Check(page.DebugSetBool("enabled", true), "enabled 恢复勾上")
	Check(page.DebugValues().get("enabled", false) == true, "enabled=true 落进数据（bool 型）")
	Check(page.DebugSetScalar("nearDecisionInterval", 0.5), "near_decision_interval 走 SpinBox")
	Check(is_equal_approx(float(page.DebugValues().get("nearDecisionInterval", -1.0)), 0.5),
		"near_decision_interval=0.5 落进数据")
	Check(page.DebugSetScalar("farDecisionInterval", 2.0), "far_decision_interval 走 SpinBox")
	Check(is_equal_approx(float(page.DebugValues().get("farDecisionInterval", -1.0)), 2.0),
		"far_decision_interval=2.0 落进数据")
	Check(page.DebugSetScalar("viewHysteresisCells", 3.0), "view_hysteresis_cells 走 SpinBox")
	Check(page.DebugValues().get("viewHysteresisCells", -1) == 3
			and typeof(page.DebugValues().get("viewHysteresisCells", null)) == TYPE_INT,
		"view_hysteresis_cells=3 落进数据且仍是 int")
	Check(page.DebugSetScalar("perceiveRadiusCells", 9.0), "perceive_radius_cells 走 SpinBox")
	Check(page.DebugValues().get("perceiveRadiusCells", -1) == 9
			and typeof(page.DebugValues().get("perceiveRadiusCells", null)) == TYPE_INT,
		"perceive_radius_cells=9 落进数据且仍是 int")
	Check(page.DebugSetNested("modulation", "angerSpeedBonus", 0.9), "anger_speed_bonus 走 SpinBox")
	Check(is_equal_approx(
			float(page.DebugValues().get("modulation", {}).get("angerSpeedBonus", -1.0)), 0.9),
		"modulation.anger_speed_bonus=0.9 落进数据")
	Check(page.DebugSetNested("modulation", "fearSpeedBonus", -0.5), "fear_speed_bonus 走 SpinBox")
	Check(is_equal_approx(
			float(page.DebugValues().get("modulation", {}).get("fearSpeedBonus", 0.0)), -0.5),
		"modulation.fear_speed_bonus=-0.5 落进数据")
	Check(page.DebugSetNested("modulation", "angerWanderRadiusBonus", 2.0),
		"anger_wander_radius_bonus 走 SpinBox")
	Check(is_equal_approx(float(page.DebugValues().get("modulation", {})
			.get("angerWanderRadiusBonus", -1.0)), 2.0),
		"modulation.anger_wander_radius_bonus=2.0 落进数据")
	Check(not page.DebugSetScalar("noSuchField", 1.0), "未知字段拒绝（不凭空造控件）")
	Check(not page.DebugSetNested("noSuchSection", "x", 1.0), "未知嵌套组拒绝")


## 保存写回 / 备份：只在 user:// 临时副本上验证，真实 aiSettings.json 不动。
func TestSaveAndBackup(page: Control, realText: String) -> void:
	print("-- 保存写回 / 备份 / 类型不漂移（user:// 临时副本）")
	var _file := FileAccess.open(TEMP_JSON, FileAccess.WRITE)
	_file.store_string(realText)
	_file.close()
	var _before := FileAccess.get_file_as_string(TEMP_JSON)
	page.set("dataPath", TEMP_JSON)
	Check(page.DebugLoad(), "临时副本加载成功")
	Check(page.DebugSetScalar("farDecisionInterval", 2.0), "far_decision_interval 改 2.0（走 SpinBox）")
	Check(page.DebugSetScalar("viewHysteresisCells", 3.0), "view_hysteresis_cells 改 3（走 SpinBox）")
	Check(page.DebugSetNested("modulation", "fearSpeedBonus", -0.5), "fear_speed_bonus 改 -0.5（走 SpinBox）")
	Check(page.DebugSave(), "保存写回")
	var _savedText := FileAccess.get_file_as_string(TEMP_JSON)
	var _saved: Variant = JSON.parse_string(_savedText)
	Check(_saved is Dictionary, "写回文件仍是合法 JSON")
	var _savedDict := _saved as Dictionary
	Check(int(_savedDict.get("farDecisionInterval", -1)) == 2, "写回后 far_decision_interval = 2")
	Check(int(_savedDict.get("viewHysteresisCells", -1)) == 3, "写回后 view_hysteresis_cells = 3")
	Check(bool(_savedDict.get("enabled", false)) == true, "enabled 原样保留（true）")
	var _savedMod: Dictionary = _savedDict.get("modulation", {})
	Check(is_equal_approx(float(_savedMod.get("fearSpeedBonus", 0.0)), -0.5),
		"写回后 modulation.fear_speed_bonus = -0.5")
	Check(is_equal_approx(float(_savedMod.get("angerSpeedBonus", 0.0)), 0.5),
		"modulation 其它字段原样保留（0.5）")
	# 类型不漂移直接断言写盘文本：JSON.parse_string 看不出整数（全读成 float）。
	Check(_savedText.contains("\"farDecisionInterval\": 2.0"),
		"far_decision_interval 写盘仍是浮点 2.0")
	Check(_savedText.contains("\"viewHysteresisCells\": 3")
			and not _savedText.contains("\"viewHysteresisCells\": 3.0"),
		"view_hysteresis_cells 写盘是整数 3（无 .0 漂移）")
	Check(_savedText.contains("\"perceiveRadiusCells\": 8")
			and not _savedText.contains("\"perceiveRadiusCells\": 8.0"),
		"未动的 perceive_radius_cells 写盘仍是整数 8")
	Check(_savedText.contains("\"nearDecisionInterval\": 0.0"),
		"未动的 near_decision_interval 写盘仍是 0.0")
	Check(_savedText.contains("\"enabled\": true"), "enabled 写盘仍是布尔 true")
	Check(_savedText.contains("\"fearSpeedBonus\": -0.5"), "负浮点写盘不漂（-0.5）")
	var _backupPath := TEMP_JSON + BACKUP_SUFFIX
	Check(FileAccess.file_exists(_backupPath), "备份存在：%s" % BACKUP_SUFFIX)
	Check(FileAccess.get_file_as_string(_backupPath) == _before, "备份内容 = 保存前的原数据")
	Check(_savedText != _before, "文件内容真的写回了")
	# 第二次保存不得覆盖首份备份
	Check(page.DebugSetScalar("farDecisionInterval", 3.0), "far_decision_interval 再改 3.0")
	Check(page.DebugSave(), "第二次保存")
	Check(FileAccess.get_file_as_string(_backupPath) == _before, "第二次保存不覆盖首份备份")
	Check(FileAccess.get_file_as_string(REAL_PATH) == realText, "保存测试期间真实 aiSettings.json 未被改动")


## 手动塞数据：不经过磁盘，字段照数据生成（遍历键，新键自动多出一行）。
func TestManualDict(page: Control) -> void:
	print("-- 手动塞数据（不经过磁盘，验证字段按 JSON 键自动生成）")
	var _custom := {
		"enabled": false,
		"nearDecisionInterval": 0.25,
		"farDecisionInterval": 2.5,
		"viewHysteresisCells": 4,
		"perceiveRadiusCells": 6,
		"modulation": {
			"angerSpeedBonus": 0.8,
			"fearSpeedBonus": -0.3,
			"angerWanderRadiusBonus": 1.5,
			"futureField": 7,
		},
		"futureSection": {"ratio": 0.5},
		"tags": ["a", "b"],
	}
	Check(page.DebugLoadDict(_custom), "debug_load_dict 成功")
	var _state: Dictionary = page.DebugState()
	Check(int(_state.get("boolCount", -1)) == 1 and int(_state.get("scalarCount", -1)) == 4,
		"自定义数据：1 布尔 / 4 标量")
	Check(int(_state.get("sectionCount", -1)) == 2 and int(_state.get("nestedFieldCount", -1)) == 5,
		"自定义数据：2 嵌套组 / 5 嵌套字段（新键自动生成：modulation.future_field + future_section.ratio）")
	Check(page.DebugSetNested("modulation", "futureField", 9.0), "新嵌套字段也能走 SpinBox 编辑链路")
	Check(page.DebugValues().get("modulation", {}).get("futureField", -1) == 9,
		"新嵌套字段改值落进数据")
	Check(page.DebugSetScalar("viewHysteresisCells", 1.0), "整数字段可改")
	Check(page.DebugValues().get("viewHysteresisCells", -1) == 1
			and typeof(page.DebugValues().get("viewHysteresisCells", null)) == TYPE_INT,
		"改后仍保持 int（写回不漂型）")
	Check(page.DebugLoadDict({}), "空字典也能装载（不崩）")
	Check(int(page.DebugState().get("fieldTotal", -1)) == 0, "空数据字段数为 0")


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
	if not firstFail.is_empty():
		print("first_fail: " + firstFail)
	var _total := passCount + fail
	if fail == 0:
		print("RESULT: ALL PASS (%d/%d)" % [passCount, _total])
		quit(0)
	else:
		print("RESULT: FAIL (%d failed / %d checks)" % [fail, _total])
		quit(1)


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("  FAIL  " + label)
