extends Node

## 任务面板回归实测：数据读取器 + 追踪面板 + 详情面板 + HUD/输入/改键装配。
## 只加载真实资源（quests.json / QuestStore.gd / 三个 tscn / WorldHud / keybind_view），
## 断言全部可机器判定；视觉落点（右侧小地图下方、行高观感）留给人在游戏里验收。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/TestQuestPanel.tscn

const QUEST_STORE := preload("res://Assets/Scripts/Quest/QuestStore.gd")
const TRACKER_SCENE := preload("res://Assets/Resources/UI/Quest/QuestTracker.tscn")
const DETAIL_SCENE := preload("res://Assets/Resources/UI/Quest/QuestDetail.tscn")
const HUD_SCENE := preload("res://Assets/Resources/UI/World/WorldHud.tscn")
const KEYBIND_SCENE := preload("res://Assets/Resources/UI/Views/KeybindView.tscn")
const INPUT_MODEL := preload("res://Assets/Scripts/Input/InputModel.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Check(cond: bool, label: String) -> void:
	if cond:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)


## 内存合成一个含 n 条「不同编号」道具奖励的任务，用来压道具格换行/滑动条，不写 quests.json。
## 编号各不相同，堆叠合并后仍是 n 格（若全用同一编号会被并成 1 格，压不出多排）。
func MakeItemQuest(qid: String, n: int) -> Dictionary:
	var _rewards: Array = []
	for _i in range(n):
		_rewards.append({"type": "item", "id": str(81 + _i), "value": _i + 1})
	return {"id": qid, "name": "合成道具任务", "description": "", "objectives": [], "conditions": [], "rewards": _rewards}


func AreaHeight(detail: Control) -> float:
	var _area := detail.get_node("%RewardItemArea") as Control
	return _area.offset_bottom - _area.offset_top


func Run() -> void:
	var _store := QUEST_STORE.new()
	Check(_store.LoadAll(), "QuestStore.LoadAll 成功")
	Check(_store.quests().size() == 3, "任务表读出 3 条（实际 %d）" % _store.quests().size())

	print("---- 数据层：名称按表分命名空间，编号转整数 ----")
	Check(_store.ObjectiveText("1", 0) == "击杀 白泽 0/3", "目标文案 击杀白泽（实际 %s）" % _store.ObjectiveText("1", 0))
	Check(_store.ObjectiveText("1", 1) == "收集 兽肉 0/5", "目标文案 收集兽肉（实际 %s）" % _store.ObjectiveText("1", 1))
	Check(_store.ObjectiveText("2", 0) == "击杀 山魈 0/2", "怪 id 2 解析为山魈（实际 %s）" % _store.ObjectiveText("2", 0))
	Check(_store.ObjectiveText("3", 0) == "收集 木材 0/8", "物品 id 81 解析为木材（实际 %s）" % _store.ObjectiveText("3", 0))
	Check(_store.ObjectiveText("3", 1) == "收集 石料 0/6", "物品 id 82 解析为石料（实际 %s）" % _store.ObjectiveText("3", 1))
	Check(_store.ConditionText({"type": "level", "value": 2}) == "等级 ≥ 2", "条件文案 等级")
	Check(_store.ConditionText({"type": "character", "target": "heroSword"}) == "拥有角色 剑客", "条件文案 角色（实际 %s）" % _store.ConditionText({"type": "character", "target": "heroSword"}))
	Check(_store.ConditionText({"type": "manual", "target": "1"}) == "修习心法 焚心心法", "条件文案 心法（实际 %s）" % _store.ConditionText({"type": "manual", "target": "1"}))
	Check(_store.ConditionText({"type": "sect", "target": "武当"}).contains("未开放"), "门派条件标注未开放")
	Check(_store.RewardText({"type": "gold", "value": 100}) == "金币 ×100", "奖励文案 金币")
	Check(_store.RewardText({"type": "item", "id": "81", "value": 2}) == "木材 ×2", "奖励文案 物品（实际 %s）" % _store.RewardText({"type": "item", "id": "81", "value": 2}))
	_store.SetObjectiveCurrent("1", 0, 3)
	_store.SetObjectiveCurrent("1", 1, 5)
	Check(_store.IsComplete("1"), "两条目标满进度后判定完成")
	Check(_store.ObjectiveText("1", 0) == "击杀 白泽 3/3", "进度回写进文案")

	print("---- 追踪面板：点对点行布局 + 三行省略 + 折叠 ----")
	var _root := Control.new()
	add_child(_root)
	_root.size = Vector2(1280, 720)
	var _tracker := TRACKER_SCENE.instantiate()
	_root.add_child(_tracker)
	_tracker.SetQuests(_store.quests())
	await get_tree().process_frame
	await get_tree().process_frame
	var _body := _tracker.get_node("Body") as Control
	Check(_body.get_child_count() == 3, "追踪面板渲染 3 行（实际 %d）" % _body.get_child_count())
	Check(is_equal_approx(_tracker.offset_bottom, 421.0), "展开高度 offset_bottom=421（实际 %.0f）" % _tracker.offset_bottom)
	Check(is_equal_approx((_body.get_child(0) as Control).offset_top, 0.0), "第1行 top=0")
	Check(is_equal_approx((_body.get_child(2) as Control).offset_top, 156.0), "第3行 top=156（行索引×78）")
	var _row0 := _body.get_child(0)
	Check((_row0.get_node("%RowContent") as Label).max_lines_visible == 3, "内容标签 max_lines_visible=3")
	Check((_row0.get_node("%RowContent") as Label).text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS, "内容标签超出省略号")
	_tracker.SetCollapsed(true)
	Check(is_equal_approx(_tracker.offset_bottom, 187.0), "折叠后 offset_bottom=187（实际 %.0f）" % _tracker.offset_bottom)
	Check(not _body.visible, "折叠后 Body 隐藏")
	Check(_tracker.QuestIds() == ["1", "2", "3"], "questIds 顺序正确")
	_tracker.SetCollapsed(false)

	print("---- 详情面板：默认隐藏 / Open / Close ----")
	var _detail := DETAIL_SCENE.instantiate()
	_root.add_child(_detail)
	_detail.setup(_store)
	Check(not _detail.visible, "详情面板默认隐藏")
	_detail.open("1")
	await get_tree().process_frame
	Check(_detail.visible, "open 后可见")
	Check((_detail.get_node("%DetailTitle") as Label).text == "村长的委托", "详情标题正确")
	Check((_detail.get_node("%ObjectivesBody") as Label).text == "击杀 白泽 3/3\n收集 兽肉 5/5", "详情目标文案（含进度）")
	Check((_detail.get_node("%ConditionsBody") as Label).text == "等级 ≥ 2", "详情条件文案")
	Check((_detail.get_node("%RewardNumeric") as Label).text == "金币 ×100 · 灵气 ×10", "数值奖励横排（实际 %s）" % (_detail.get_node("%RewardNumeric") as Label).text)
	var _content := _detail.get_node("%RewardItemArea/RewardItemContent") as Control
	Check((_detail.get_node("%RewardItemArea") as Control).visible, "quest1 含道具奖励，道具区可见")
	Check(_content.get_child_count() == 4, "quest1 渲染 4 个道具格（实际 %d）" % _content.get_child_count())
	_detail.close()
	Check(not _detail.visible, "close 后隐藏")

	print("---- 奖励道具格：图标 + 堆叠角标 + 换行 + 两排上限 + 滑动条 ----")
	_detail.open("2")
	await get_tree().process_frame
	Check((_detail.get_node("%RewardNumeric") as Label).text == "金币 ×60", "quest2 数值横排只剩金币")
	Check(_content.get_child_count() == 5, "quest2 渲染 5 个道具格（实际 %d）" % _content.get_child_count())
	var _cell0 := _content.get_child(0)
	Check((_cell0.get_node("%Icon") as TextureRect).texture != null, "道具格图标加载成功（木材 scroll-unfurled）")
	Check((_cell0.get_node("%Qty") as Label).text == "2", "道具格堆叠角标=奖励数量 2")
	Check(is_equal_approx(_cell0.offset_left, 0.0) and is_equal_approx(_cell0.offset_top, 0.0), "首格落在 (0,0)")
	Check(not (_detail.get_node("%RewardItemScroll") as VScrollBar).visible, "单排不出滑动条")

	# 真实数据 quest3 挂 17 条道具奖励，其中木材×8 与木材×2 堆叠成一格 → 16 格：游戏里按 L 即可见两排+滑动条。
	_detail.open("3")
	await get_tree().process_frame
	Check((_detail.get_node("%RewardNumeric") as Label).text == "天赋点 ×1", "quest3 数值横排天赋点")
	Check(_content.get_child_count() == 16, "quest3 渲染 16 个道具格（实际 %d）" % _content.get_child_count())
	var _scroll3 := _detail.get_node("%RewardItemScroll") as VScrollBar
	Check(_scroll3.visible, "quest3 超两排出现滑动条")
	Check(is_equal_approx(_scroll3.max_value, 3.0) and is_equal_approx(_scroll3.page, 2.0), "quest3 滑动条 max=3排 page=2排")
	Check(is_equal_approx(AreaHeight(_detail), 100.0), "quest3 只显示两排高 100")

	# 内存合成任务（不改 quests.json）：7→1排，14→2排，16→3排出滑动条。列宽固定 7。
	var _q7 := MakeItemQuest("90", 7)
	var _q14 := MakeItemQuest("91", 14)
	var _q16 := MakeItemQuest("92", 16)
	_store.quests().append(_q7)
	_store.quests().append(_q14)
	_store.quests().append(_q16)
	_detail.open("90")
	await get_tree().process_frame
	Check(_content.get_child_count() == 7, "7 道具渲染 7 格")
	Check(not (_detail.get_node("%RewardItemScroll") as VScrollBar).visible, "7 道具单排不出滑动条")
	Check(is_equal_approx(AreaHeight(_detail), 50.0), "单排道具区高 50（实际 %.0f）" % AreaHeight(_detail))
	_detail.open("91")
	await get_tree().process_frame
	Check(_content.get_child_count() == 14, "14 道具渲染 14 格")
	Check(is_equal_approx((_content.get_child(7) as Control).offset_top, 50.0), "第8格换到第2排 top=50（索引×格距）")
	Check(not (_detail.get_node("%RewardItemScroll") as VScrollBar).visible, "恰好两排不出滑动条")
	Check(is_equal_approx(AreaHeight(_detail), 100.0), "两排道具区高 100（实际 %.0f）" % AreaHeight(_detail))
	_detail.open("92")
	await get_tree().process_frame
	Check(_content.get_child_count() == 16, "16 道具渲染 16 格")
	var _scroll := _detail.get_node("%RewardItemScroll") as VScrollBar
	Check(_scroll.visible, "超两排出现滑动条")
	Check(is_equal_approx(_scroll.max_value, 3.0) and is_equal_approx(_scroll.page, 2.0), "滑动条 max=3排 page=2排")
	Check(is_equal_approx(AreaHeight(_detail), 100.0), "超两排仍只显示两排高 100")
	_scroll.value = 1.0
	Check(is_equal_approx(_content.offset_top, -50.0), "滑一排内容上移 50（实际 %.0f）" % _content.offset_top)
	_detail.close()

	print("---- 奖励堆叠：同编号合并 / 数量累加 / 数值合并 / 顺序保留 ----")
	# 内存合成（不改 quests.json）：81 出现两次（2+3）、82 一次、金币两次（10+5），且 81 的第二条排在 82 之后。
	var _qmerge := {
		"id": "93", "name": "合成堆叠任务", "description": "", "objectives": [], "conditions": [],
		"rewards": [
			{"type": "item", "id": "81", "value": 2},
			{"type": "item", "id": "82", "value": 1},
			{"type": "item", "id": "81", "value": 3},
			{"type": "gold", "value": 10},
			{"type": "gold", "value": 5},
		]
	}
	_store.quests().append(_qmerge)
	_detail.open("93")
	await get_tree().process_frame
	Check(_content.get_child_count() == 2, "重复编号合并成 2 格（实际 %d）" % _content.get_child_count())
	var _mcell0 := _content.get_child(0)
	var _mcell1 := _content.get_child(1)
	Check((_mcell0.get_node("%Qty") as Label).text == "5", "木材 2+3 堆叠成 ×5（实际 %s）" % (_mcell0.get_node("%Qty") as Label).text)
	Check((_mcell1.get_node("%Qty") as Label).text == "1", "石料保持 ×1（实际 %s）" % (_mcell1.get_node("%Qty") as Label).text)
	Check((_detail.get_node("%RewardNumeric") as Label).text == "金币 ×15", "金币 10+5 合并成 ×15（实际 %s）" % (_detail.get_node("%RewardNumeric") as Label).text)
	Check(is_equal_approx(_mcell0.offset_left, 0.0) and is_equal_approx(_mcell1.offset_left, 50.0), "合并后保留首次出现顺序（81 在前 82 在后）")
	Check(_mcell0.tooltip_text.contains("木材 ×5"), "堆叠后悬停说明数量同步 ×5（实际 %s）" % _mcell0.tooltip_text)
	Check(int(_qmerge["rewards"][0]["value"]) == 2, "合并不回写原始奖励数据（首条仍 ×2，实际 %d）" % int(_qmerge["rewards"][0]["value"]))
	_detail.close()

	print("---- 奖励格交互：说明字段 / 悬停 / 点击 / 滚轮 / 拖拽 ----")
	var _v81 := _store.RewardView({"type": "item", "id": "81", "value": 8})
	Check(int(_v81.get("tier", 0)) == 1, "RewardView 带 tier=1")
	Check(str(_v81.get("categoryName", "")) == "材料", "RewardView 带 categoryName=材料")
	Check(not str(_v81.get("desc", "")).is_empty(), "RewardView 带 desc")
	_detail.open("3")
	await get_tree().process_frame
	var _area := _detail.get_node("%RewardItemArea") as Control
	var _content3 := _detail.get_node("%RewardItemArea/RewardItemContent") as Control
	var _scrollI := _detail.get_node("%RewardItemScroll") as VScrollBar
	var _info := _detail.get_node("%RewardInfoArea/RewardInfo") as Label
	var _infoArea := _detail.get_node("%RewardInfoArea") as Control
	Check(_area.mouse_filter == Control.MOUSE_FILTER_STOP, "道具区接收输入（非 IGNORE）")
	Check(_content3.mouse_filter == Control.MOUSE_FILTER_STOP, "道具平面接收输入（非 IGNORE）")
	var _icell := _content3.get_child(0)
	Check(_icell.mouse_filter == Control.MOUSE_FILTER_STOP, "道具格接收输入（非 IGNORE）")
	Check(_icell.tooltip_text.contains("普通人 · 材料 · 木材 ×10"), "悬停说明含品阶·类别·名称×数量（实际 %s）" % _icell.tooltip_text)
	Check(_icell.tooltip_text.contains("\n"), "悬停说明含描述行")
	Check(_detail.get_node_or_null("%DetailHint") == null, "底部「按 L…」提示已移除")
	Check(_infoArea.visible, "有道具时说明区可见")
	Check(_infoArea.clip_contents, "说明区裁剪内容")
	Check(_infoArea.mouse_filter == Control.MOUSE_FILTER_STOP, "说明区接收滚轮/拖拽")
	Check(is_equal_approx(_infoArea.offset_bottom - _infoArea.offset_top, 120.0), "说明区加高到 120（实际 %.0f）" % (_infoArea.offset_bottom - _infoArea.offset_top))
	Check(_info.text == "点击道具查看说明", "说明区默认提示")

	# 滚轮向下：格子与空白平面都把滚动转发到滑动条，内容上移一排。
	_scrollI.value = 0.0
	var _wheel := InputEventMouseButton.new()
	_wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	_wheel.pressed = true
	_icell._gui_input(_wheel)
	Check(is_equal_approx(_scrollI.value, 1.0), "格子上滚轮下一行滑动条=1（实际 %.2f）" % _scrollI.value)
	Check(is_equal_approx(_content3.offset_top, -50.0), "滚轮后内容上移 50（实际 %.0f）" % _content3.offset_top)
	_scrollI.value = 0.0
	_content3._gui_input(_wheel)
	Check(is_equal_approx(_scrollI.value, 1.0), "空白平面滚轮同样推进滑动条（实际 %.2f）" % _scrollI.value)

	# 拖拽：按住左键上拖 60px 折算成行推进滑动条；拖拽抬起不算点击，不填说明。
	_scrollI.value = 0.0
	_info.text = "点击道具查看说明"
	var _press := InputEventMouseButton.new()
	_press.button_index = MOUSE_BUTTON_LEFT
	_press.pressed = true
	var _release := InputEventMouseButton.new()
	_release.button_index = MOUSE_BUTTON_LEFT
	_release.pressed = false
	var _motion := InputEventMouseMotion.new()
	_motion.relative = Vector2(0, -60)
	_icell._gui_input(_press)
	_icell._gui_input(_motion)
	Check(_scrollI.value > 0.0 and _content3.offset_top < 0.0, "拖拽上滑推进滚动（value=%.2f top=%.0f）" % [_scrollI.value, _content3.offset_top])
	_icell._gui_input(_release)
	Check(_info.text == "点击道具查看说明", "拖拽抬起不触发点击说明")

	# 干净点击：按下抬起无位移 → 说明行填该格描述，且不滚动。
	_scrollI.value = 0.0
	_icell._gui_input(_press)
	_icell._gui_input(_release)
	Check(_info.text.contains("木材 ×10"), "点击道具格说明行显示描述（实际 %s）" % _info.text)
	Check(is_equal_approx(_scrollI.value, 0.0), "干净点击不滚动")

	# 阈值：位移 3px（<8）仍算点击，不滚动。
	_scrollI.value = 0.0
	_info.text = "点击道具查看说明"
	var _tiny := InputEventMouseMotion.new()
	_tiny.relative = Vector2(0, -3)
	_icell._gui_input(_press)
	_icell._gui_input(_tiny)
	_icell._gui_input(_release)
	Check(is_equal_approx(_scrollI.value, 0.0), "阈值内微动不滚动")
	Check(_info.text.contains("木材 ×10"), "阈值内微动仍算点击看说明")

	# 说明区滚动：长描述超出可视高度可滚（无滑动条），短描述不滚。
	Check(_infoArea.get_node_or_null("VScrollBar") == null, "说明区不显示滑动条")
	_info.text = "第一行说明\n第二行说明\n第三行说明\n第四行说明\n第五行说明\n第六行说明\n第七行说明\n第八行说明\n第九行说明\n第十行说明"
	await get_tree().process_frame
	_detail.call("RefreshInfoScroll")
	Check(_detail.get("infoMax") > 0.0, "长描述产生可滚范围（max=%.1f）" % _detail.get("infoMax"))
	var _infoWheel := InputEventMouseButton.new()
	_infoWheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	_infoWheel.pressed = true
	_infoArea._gui_input(_infoWheel)
	Check(_info.offset_top < 0.0, "说明区滚轮下滚内容上移（top=%.1f）" % _info.offset_top)
	_info.text = "点击道具查看说明"
	await get_tree().process_frame
	_detail.call("RefreshInfoScroll")
	Check(is_equal_approx(_detail.get("infoMax"), 0.0), "短描述不滚动")
	_detail.close()

	print("---- 装配：WorldHud 句柄 + L 键 + 改键面板 ----")
	var _hud := HUD_SCENE.instantiate()
	add_child(_hud)
	await get_tree().process_frame
	await get_tree().process_frame
	Check(_hud.questTracker != null, "WorldHud 薄脚本 QuestTracker 句柄就位")
	Check(_hud.questDetail != null, "WorldHud 薄脚本 QuestDetail 句柄就位")
	Check(_hud.get_node("%QuestTracker").has_method("SetQuests"), "QuestTracker 实例带 SetQuests")
	Check(_hud.questDetail.has_method("Open"), "QuestDetail 实例带 Open")
	Check(INPUT_MODEL.ACTION_QUEST == &"quest", "ACTION_QUEST 定义")
	Check(INPUT_MODEL.DEFAULT_KEYS[INPUT_MODEL.ACTION_QUEST] == [KEY_L], "L 键默认绑定")
	Check(INPUT_MODEL.DISCRETE_ACTIONS.has(INPUT_MODEL.ACTION_QUEST), "任务动作进离散表")
	Check(INPUT_MODEL.ACTION_ORDER.has(INPUT_MODEL.ACTION_QUEST), "任务动作进顺序表")
	Check(INPUT_MODEL.INPUT_ACTION_NAMES[INPUT_MODEL.ACTION_QUEST] == &"gameQuest", "InputMap 名 gameQuest")
	var _kb := KEYBIND_SCENE.instantiate()
	add_child(_kb)
	await get_tree().process_frame
	_kb.OnOpen()
	var _questKey := _kb.get_node("%QuestKey")
	Check(_questKey != null, "改键面板含任务详情键槽")
	Check(_questKey != null and _questKey.text == "L", "改键面板任务键默认显示 L")

	print("")
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)