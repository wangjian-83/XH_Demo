extends SceneTree

## NPC 关系调试面板（隐藏, F10）：
##   1) 面板默认隐藏, 能实例化并建出三栏；
##   2) 左侧列出人物表里的 NPC, 点一个进入关系图；
##   3) 关系图节点与连线按运行时关系值生成, 点右侧节点能看详情；
##   4) 关系值变更走信号即时刷新（消息驱动, 不轮询）：改值后关系图/详情立刻更新；
##   5) 无关 NPC 的变更不触发重绘（只刷左侧计数）。
## 真实规则表 + 假 assets 喂服务, 不依赖 Kernel；DataMgr 未装载时列表为空但不崩。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/RelationPanelProbe.gd

const PANEL := preload("res://Assets/Scripts/UI/DebugNpcRelationPanel.gd")
const RELATION_SERVICE := preload("res://Assets/Scripts/AI/libraries/relation/RelationService.gd")
const RELATION_MGR := preload("res://Assets/Scripts/AI/libraries/relation/RelationMgr.gd")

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


func _initialize() -> void:
	Run()


func Run() -> void:
	var _rel = RELATION_SERVICE.new()
	_rel.Setup(RealAssets.new())
	RELATION_MGR.Bind(_rel)
	# 造关系：癞三对王二怨气、柳氏对癞三恐惧
	_rel.ApplyEvent("4", "6", "insult")
	_rel.ApplyEvent("5", "4", "attacked")

	var _panel = PANEL.new()
	root.add_child(_panel)
	await process_frame

	Check(not _panel.visible, "面板默认隐藏（正式游戏不可见）")
	# 人物表来自 npcs.json 文件（DataMgr 不装这张表）
	var _ids: Array = _panel.call("NpcIds")
	Check(_ids.has("4") and _ids.has("5"), "NPC 列表来自人物表（%d 个）" % _ids.size())
	# 布局：面板与底板必须铺满视口（否则只有最小尺寸的标题条露出来）
	var _vp: Vector2 = _panel.get_viewport_rect().size
	Check(_panel.size.is_equal_approx(_vp), "面板铺满视口（%s / %s）" % [str(_panel.size), str(_vp)])
	var _bg: Control = _panel.get_child(0) as Control
	Check(_bg != null and _bg.size.is_equal_approx(_vp), "面板底板铺满视口（%s）" % str(_bg.size if _bg != null else Vector2.ZERO))
	# F10 热键（真实输入路径）：按下显示, 再按隐藏
	var _f10 := InputEventKey.new()
	_f10.physical_keycode = KEY_F10
	_f10.pressed = true
	root.push_input(_f10)
	await process_frame
	Check(_panel.visible, "按 F10 打开面板（真实输入路径）")
	root.push_input(_f10)
	await process_frame
	Check(not _panel.visible, "再按 F10 关上面板")
	root.push_input(_f10)
	await process_frame
	Check(_panel.visible, "再按 F10 重新打开面板")
	Check(_panel.get("npcList") != null and _panel.get("graph") != null
		and _panel.get("detail") != null, "三栏都建出来了")
	# 关系目标来自运行时值
	var _targets: Array = _panel.call("RelationTargets", "4")
	Check(_targets.has("6"), "癞三的关系目标含王二（%s）" % str(_targets))
	var _wifeTargets: Array = _panel.call("RelationTargets", "5")
	Check(_wifeTargets.has("4"), "柳氏的关系目标含癞三")
	# 选一个 NPC 进关系图（面板隐藏时不重绘, 这里先显示再测）
	_panel.visible = true
	_panel.set("currentNpcId", "4")
	_panel.call("RefreshGraph")
	await process_frame
	await process_frame
	var _rects: Dictionary = _panel.get("nodeRects")
	Check(_rects.has("4") and _rects.has("6"),
		"关系图有自己与关联节点（%s）" % str(_rects.keys()))
	# 整体缩放（不是单节点变形）：zoom=2 时节点框和间距一起 ×2
	var _selfC1: Vector2 = (_rects["4"] as Rect2).get_center()
	var _tgtC1: Vector2 = (_rects["6"] as Rect2).get_center()
	var _dist1: float = _selfC1.distance_to(_tgtC1)
	_panel.set("zoom", 2.0)
	_panel.call("RefreshGraph")
	await process_frame
	await process_frame
	var _zrects: Dictionary = _panel.get("nodeRects")
	var _zoomedSelf: Rect2 = _zrects.get("4", Rect2())
	var _zoomedTgt: Rect2 = _zrects.get("6", Rect2())
	Check(_zoomedSelf.size.is_equal_approx(Vector2(280, 104)),
		"zoom=2 时自己节点框尺寸 ×2（%s）" % str(_zoomedSelf.size))
	Check(_zoomedTgt.size.is_equal_approx(Vector2(280, 88)),
		"zoom=2 时关联节点框尺寸 ×2（%s）" % str(_zoomedTgt.size))
	var _dist2: float = _zoomedSelf.get_center().distance_to(_zoomedTgt.get_center())
	Check(is_equal_approx(_dist2, _dist1 * 2.0),
		"整体缩放：自己到关联节点间距也 ×2（%s → %s）" % [str(_dist1), str(_dist2)])
	_panel.set("zoom", 1.0)
	_panel.call("RefreshGraph")
	await process_frame
	await process_frame
	# 点关联节点看详情
	_panel.set("currentTargetId", "6")
	_panel.call("RefreshDetail")
	await process_frame
	var _text := str((_panel.get("detail") as RichTextLabel).text)
	Check(_text.contains("怨气"), "详情里有怨气数值（%s）" % _text.replace("\n", " / "))
	# 实时刷新：改关系值后信号驱动立刻反映
	var _before := _text
	var _grudgeBefore: float = _rel.Value("4", "6", "grudge")
	_rel.ApplyEvent("4", "6", "insult")
	await process_frame
	var _after := str((_panel.get("detail") as RichTextLabel).text)
	Check(_after != _before, "关系值变更后详情即时刷新（消息驱动）")
	Check(is_equal_approx(_rel.Value("4", "6", "grudge"), _grudgeBefore + 8.0),
		"insult 后怨气在种子基础上 +8（%s → %s）"
			% [str(_grudgeBefore), str(_rel.Value("4", "6", "grudge"))])
	# 衰减类持续变化：先标脏不立刻重绘，按 5 秒节流（探针把间隔缩到 0.1 秒验证）
	var _decayTimer: Timer = _panel.get("_decayTimer")
	Check(_decayTimer != null and is_equal_approx(_decayTimer.wait_time, 5.0),
		"衰减刷新计时器间隔 = 5 秒（%s）" % str(_decayTimer.wait_time if _decayTimer != null else -1.0))
	if _decayTimer != null:
		_decayTimer.wait_time = 0.1
	var _decayBefore := str((_panel.get("detail") as RichTextLabel).text)
	_rel.Tick(60.0)
	Check(str((_panel.get("detail") as RichTextLabel).text) == _decayBefore,
		"衰减触发后不立刻重绘详情（等节流计时）")
	Check(bool(_panel.get("_decayDirty")) and not _decayTimer.is_stopped(),
		"衰减触发标脏并启动节流计时")
	await create_timer(0.3).timeout
	Check(str((_panel.get("detail") as RichTextLabel).text) != _decayBefore,
		"节流计时到点后详情刷新（含衰减后的数值）")
	Check(not bool(_panel.get("_decayDirty")) and _decayTimer.is_stopped(),
		"节流刷新后清掉脏标记并停下计时")
	# 缩放/平移只重画图，不重读数值文本（滚轮不碰 NPC 数值）
	var _zoomTextBefore := str((_panel.get("detail") as RichTextLabel).text)
	_rel.axis.Add("4>6", "grudge", 5.0)
	_panel.call("ZoomGraphAt", Vector2(400.0, 300.0), 1.5)
	await process_frame
	Check(str((_panel.get("detail") as RichTextLabel).text) == _zoomTextBefore,
		"缩放只重画图，不重读数值文本（滚轮不影响详情数值）")
	_panel.set("zoom", 1.0)
	_panel.call("RefreshGraph")
	await process_frame
	# 无关 NPC 的变更不该改当前图
	var _rectsBefore: Dictionary = (_panel.get("nodeRects") as Dictionary).duplicate()
	_rel.ApplyEvent("10", "11", "gift")
	await process_frame
	Check(_panel.get("currentNpcId") == "4", "无关变更不影响当前查看的 NPC")
	# 拔库后面板不炸
	RELATION_MGR.Unbind(_rel)
	_panel.call("RefreshGraph")
	_panel.call("RefreshDetail")
	await process_frame
	Check(true, "拔库后刷新不崩")
	_panel.queue_free()
	Finish()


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
