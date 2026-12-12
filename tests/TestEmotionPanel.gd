extends SceneTree

## 情绪调参面板探针：面板 new + 手动塞数据，不依赖编辑器全局状态。
## 真实 emotions.json 全程只读；保存/备份语义用 user:// 临时副本验证。
## 断言面：字段数量按数据自动生成、保存真写回且备份存在、gift×3 → happy 60 →
## current=happy → 衰减回落、面板字段改动（阈值/衰减/冲量）立刻反映到模拟。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/TestEmotionPanel.gd

const PANEL_SCRIPT := preload("res://Addons/AiGraph/EmotionTuningPanel.gd")
const REAL_PATH := "res://Assets/Config/data/emotions.json"
const TEMP_DIR := "user://emotion_panel_probe"
const TEMP_JSON := TEMP_DIR + "/emotions.json"
const BACKUP_SUFFIX := ".bakEmotionPanel_2026-11-14"

var passCount := 0
var fail := 0
var firstFail := ""


func _initialize() -> void:
	print("=== 情绪调参面板 探针 ===")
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
		Check(false, "真 emotions.json 可解析")
		Finish()
		return
	Check(not (_data as Dictionary).is_empty(), "真 emotions.json 可解析且非空")
	var _page: Control = PANEL_SCRIPT.new()
	get_root().add_child(_page)
	# 探针手动 tick：关掉面板 _process，避免真实 delta 的衰减打乱精确断言。
	_page.set_process(false)
	await process_frame

	TestFieldCounts(_page, _data as Dictionary)
	TestSimulation(_page)
	TestSaveAndBackup(_page, _realText)
	TestManualDict(_page)
	Check(FileAccess.get_file_as_string(REAL_PATH) == _realText, "全程真实 emotions.json 未被改动")
	_page.queue_free()
	Finish()


## 字段数量按数据自动生成：面板侧数控件，探针侧按同一份 JSON 独立推算。
func TestFieldCounts(page: Control, data: Dictionary) -> void:
	print("-- 字段数量（按数据自动生成）")
	var _state: Dictionary = page.DebugState()
	Check(bool(_state.get("loaded", false)), "面板 _ready 自动加载真实数据")
	var _channels: Array = _state.get("channels", [])
	var _expectedChannels: Array = data.get("emotions", [])
	Check(_channels.size() == _expectedChannels.size(),
		"通道数 = %d（实际 %d）" % [_expectedChannels.size(), _channels.size()])
	var _channelsSame := true
	for _i in range(mini(_channels.size(), _expectedChannels.size())):
		if str(_channels[_i]) != str(_expectedChannels[_i]):
			_channelsSame = false
	Check(_channelsSame, "通道名与数据一致（%s）" % str(_channels))
	var _thresholds: Dictionary = data.get("thresholds", {})
	var _events: Dictionary = data.get("events", {})
	var _personalities: Dictionary = data.get("personalities", {})
	var _expectedScalar := 0
	for _key in data.keys():
		if not (data[_key] is Dictionary) and not (data[_key] is Array):
			_expectedScalar += 1
	var _expectedEventFields := 0
	for _eventId in _events.keys():
		if _events[_eventId] is Dictionary:
			_expectedEventFields += (_events[_eventId] as Dictionary).size()
	var _expectedPersonalityFields := 0
	for _personality in _personalities.keys():
		if _personalities[_personality] is Dictionary:
			_expectedPersonalityFields += (_personalities[_personality] as Dictionary).size()
	Check(int(_state.get("scalarCount", -1)) == _expectedScalar, "顶层标量字段 %d 个" % _expectedScalar)
	Check(int(_state.get("thresholdCount", -1)) == _thresholds.size(), "阈值字段 %d 个" % _thresholds.size())
	Check(int(_state.get("eventCount", -1)) == _events.size(), "事件组 %d 个" % _events.size())
	Check(int(_state.get("eventFieldCount", -1)) == _expectedEventFields,
		"事件冲量字段 %d 个" % _expectedEventFields)
	Check(int(_state.get("personalityCount", -1)) == _personalities.size(), "性格组 %d 个" % _personalities.size())
	Check(int(_state.get("personalityFieldCount", -1)) == _expectedPersonalityFields,
		"性格系数字段 %d 个" % _expectedPersonalityFields)


## 事件回放模拟：注入 / 衰减 / 字段改动实时反映，全部走真实 SpinBox 编辑链路。
func TestSimulation(page: Control) -> void:
	print("-- 事件回放模拟（gift×3 → happy 60 → 衰减回落）")
	page.DebugReset()
	Check(page.DebugSetPersonality("default"), "性格选 default")
	for _i in range(3):
		Check(page.DebugInject("gift"), "第 %d 次注入 gift" % (_i + 1))
	var _values: Dictionary = page.DebugValues()
	Check(is_equal_approx(float(_values.get("happy", 0.0)), 60.0),
		"gift×3 → happy 60（实际 %s）" % str(_values.get("happy")))
	Check(str(page.DebugState().get("currentEmotion", "")) == "happy", "current = happy")
	# 阈值字段改动立刻反映到模拟
	Check(page.DebugSetThreshold("happy", 70.0), "阈值 happy 调到 70（走 SpinBox）")
	Check(str(page.DebugState().get("currentEmotion", "")) == "calm", "happy 60 < 70 → 回 calm")
	Check(page.DebugSetThreshold("happy", 50.0), "阈值调回 50")
	Check(str(page.DebugState().get("currentEmotion", "")) == "happy", "60 ≥ 50 → 又是 happy")
	# 衰减 tick 后回落
	page.DebugTick(1800.0)
	_values = page.DebugValues()
	Check(float(_values.get("happy", 0.0)) <= 0.001,
		"30 分钟衰减 → happy 回落（%s）" % str(_values.get("happy")))
	Check(str(page.DebugState().get("currentEmotion", "")) == "calm", "衰减后 current = calm")
	# 衰减字段改动立刻反映到模拟
	page.DebugReset()
	page.DebugInject("gift")
	page.DebugInject("gift")
	Check(is_equal_approx(float(page.DebugValues().get("happy", 0.0)), 40.0), "gift×2 → happy 40")
	Check(page.DebugSetDecay(60.0), "每分钟衰减调到 60（走 SpinBox）")
	page.DebugTick(60.0)
	_values = page.DebugValues()
	Check(float(_values.get("happy", 0.0)) <= 0.001,
		"新衰减率下 1 分钟 tick 即清零（%s）" % str(_values.get("happy")))
	# 冲量字段改动立刻反映到模拟
	page.DebugReset()
	Check(page.DebugSetEventImpulse("gift", "happy", 50.0), "gift.happy 冲量改 50（走 SpinBox）")
	page.DebugInject("gift")
	_values = page.DebugValues()
	Check(is_equal_approx(float(_values.get("happy", 0.0)), 50.0),
		"新冲量注入一次 → happy 50（实际 %s）" % str(_values.get("happy")))
	Check(str(page.DebugState().get("currentEmotion", "")) == "happy", "50 ≥ 阈值 50 → current = happy")
	# 性格系数走 personalities 键（先把上一段的冲量改动调回 20，重置只清情绪值不清规则）
	page.DebugReset()
	Check(page.DebugSetEventImpulse("gift", "happy", 20.0), "冲量调回 20")
	Check(page.DebugSetPersonality("grumpy"), "性格选 grumpy")
	page.DebugInject("gift")
	Check(is_equal_approx(float(page.DebugValues().get("happy", 0.0)), 14.0),
		"grumpy 收礼 happy 14（20×0.7）")
	# 重置
	page.DebugReset()
	Check(is_equal_approx(float(page.DebugValues().get("happy", 0.0)), 0.0), "重置后归零")


## 保存写回 / 备份：只在 user:// 临时副本上验证，真实 emotions.json 不动。
func TestSaveAndBackup(page: Control, realText: String) -> void:
	print("-- 保存写回 / 备份（user:// 临时副本）")
	var _file := FileAccess.open(TEMP_JSON, FileAccess.WRITE)
	_file.store_string(realText)
	_file.close()
	var _before := FileAccess.get_file_as_string(TEMP_JSON)
	page.set("dataPath", TEMP_JSON)
	Check(page.DebugLoad(), "临时副本加载成功")
	Check(page.DebugSetThreshold("happy", 77.0), "阈值 happy 改 77（走 SpinBox）")
	Check(page.DebugSave(), "保存写回")
	var _savedText := FileAccess.get_file_as_string(TEMP_JSON)
	var _saved: Variant = JSON.parse_string(_savedText)
	Check(_saved is Dictionary, "写回文件仍是合法 JSON")
	var _savedDict := _saved as Dictionary
	var _savedThresholds: Dictionary = _savedDict.get("thresholds", {})
	Check(int(_savedThresholds.get("happy", -1)) == 77, "写回后 thresholds.happy = 77")
	Check(int(_savedThresholds.get("angry", -1)) == 60, "其它阈值原样保留（angry 60）")
	Check(typeof(_savedDict.get("decayPerMinute", null)) == TYPE_FLOAT,
		"decay_per_minute 仍按浮点写盘")
	# JSON.parse_string 看不出整数（4.5 把所有数字读成 float），类型保持直接断言写盘文本：
	# 整数字段不带 .0、浮点字段保留 .0， untouched 字段的数字格式原样。
	Check(_savedText.contains("\"reunion_days\": 3\n"), "reunion_days 写盘仍是整数 3（无 .0 漂移）")
	Check(_savedText.contains("\"decay_per_minute\": 2.0"), "decay_per_minute 写盘仍是 2.0")
	Check(_savedText.contains("\"angry\": 60,"), "thresholds 整数写盘不带 .0（angry 60）")
	var _savedEvents: Dictionary = _savedDict.get("events", {})
	var _gift: Dictionary = _savedEvents.get("gift", {})
	Check(int(_gift.get("happy", -1)) == 20, "事件冲量原样保留（gift.happy 20）")
	var _backupPath := TEMP_JSON + BACKUP_SUFFIX
	Check(FileAccess.file_exists(_backupPath), "备份存在：%s" % BACKUP_SUFFIX)
	Check(FileAccess.get_file_as_string(_backupPath) == _before, "备份内容 = 保存前的原数据")
	Check(_savedText != _before, "文件内容真的写回了")
	# 第二次保存不得覆盖首份备份
	Check(page.DebugSetThreshold("happy", 78.0), "阈值再改 78")
	Check(page.DebugSave(), "第二次保存")
	Check(FileAccess.get_file_as_string(_backupPath) == _before, "第二次保存不覆盖首份备份")
	Check(FileAccess.get_file_as_string(REAL_PATH) == realText, "保存测试期间真实 emotions.json 未被改动")


## 手动塞数据：不经过磁盘，字段照数据生成，模拟照常可跑。
func TestManualDict(page: Control) -> void:
	print("-- 手动塞数据（不经过磁盘）")
	var _custom := {
		"emotions": ["angry", "happy"],
		"decayPerMinute": 10.0,
		"thresholds": {"angry": 40, "happy": 30},
		"events": {"praise": {"happy": 35}},
		"personalities": {"default": {}, "sunny": {"happy": 2.0}},
		"reunionDays": 1,
	}
	Check(page.DebugLoadDict(_custom), "DebugLoadDict 成功")
	var _state: Dictionary = page.DebugState()
	Check(int(_state.get("thresholdCount", -1)) == 2 and int(_state.get("eventCount", -1)) == 1
			and int(_state.get("personalityCount", -1)) == 2 and int(_state.get("scalarCount", -1)) == 2,
			"自定义数据的字段数自动生成（2 阈值 / 1 事件 / 2 性格 / 2 标量）")
	var _channels: Array = _state.get("channels", [])
	Check(_channels.size() == 2 and str(_channels[0]) == "angry" and str(_channels[1]) == "happy",
		"通道随数据生成（%s）" % str(_channels))
	Check(page.DebugSetPersonality("sunny"), "性格选 sunny")
	Check(page.DebugInject("praise"), "注入 praise")
	var _values: Dictionary = page.DebugValues()
	Check(is_equal_approx(float(_values.get("happy", 0.0)), 70.0),
		"sunny 系数 2.0 → happy 70（35×2）")
	Check(str(page.DebugState().get("currentEmotion", "")) == "happy", "70 ≥ 30 → current = happy")
	Check(not page.DebugInject("nope"), "未知事件注入被拒")
	Check(page.DebugLoadDict({}), "空字典也能装载（不崩）")
	Check(int(page.DebugState().get("scalarCount", -1)) == 0, "空数据字段数为 0")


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
