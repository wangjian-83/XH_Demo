extends Node

## 心法系统探针：节点定义效果、旧存档迁移、修炼结算（按角色）、面板切角色、废弃按钮确认删除。
## 运行：godot --headless --path . res://tests/HeartSystemProbe.tscn

const HEART_DEFINE := preload("res://Assets/Scripts/Data/HeartMethodDefine.gd")

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _ok: bool = await Kernel.Boot()
	Check(_ok, "kernelBoot")
	if not _ok:
		Finish()
		return
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false
	var _meta = Kernel.GetService("meta")
	_meta.EnsureStructure()
	CheckDefs()
	CheckMigration(_meta)
	CheckEffects(_meta)
	await CheckPanel(_meta)
	Finish()


func CheckDefs() -> void:
	var _ok := true
	for _heart in HEART_DEFINE.HEARTS:
		var _name := str((_heart as Dictionary).get("name", ""))
		var _tree: Dictionary = HEART_DEFINE.TREES.get(_name, {})
		var _nodes: Array = _tree.get("nodes", [])
		if _nodes.is_empty():
			_ok = false
			print("  MISSING TREE ", _name)
			continue
		for _i in range(_nodes.size()):
			var _node: Dictionary = _nodes[_i]
			if int(_node.get("r", 0)) <= 0:
				continue
			if not (_node.has("mods") or _node.has("skillMods") or _node.has("skill")):
				_ok = false
				print("  NO EFFECT ", _name, " #", _i, " ", str(_node.get("t", "")))
		for _edge in _tree.get("edges", []):
			var _pair: Array = _edge
			if int(_pair[0]) < 0 or int(_pair[0]) >= _nodes.size() or int(_pair[1]) < 0 or int(_pair[1]) >= _nodes.size():
				_ok = false
				print("  BAD EDGE ", _name, " ", _pair)
	Check(_ok, "9 套心法节点树齐全，非根节点都有真实效果，连线下标合法")


func CheckMigration(meta) -> void:
	var _root: Dictionary = meta.Meta()
	_root["heartProgress"] = {"玄水心法": {"rate": 55.0, "nodes": {"1": 2}}}
	_root["heroHeartMethods"] = {}
	meta.EnsureStructure()
	var _all: Dictionary = _root.get("heartProgress", {})
	var _migrated := not _all.has("玄水心法") and _all.get("剑客") is Dictionary \
		and (_all["剑客"] as Dictionary).has("玄水心法") \
		and absf(float((_all["剑客"]["玄水心法"] as Dictionary).get("rate", 0.0)) - 55.0) < 0.01
	Check(_migrated, "旧全局进度迁到队伍第一人（剑客）名下")
	Check((meta.HeroHeartMethods("剑客") as Array).has("玄水心法"), "迁移后剑客记入已掌握列表")
	Check(not (_meta_bool(meta, "蚌精", "玄水心法")), "迁移不影响其他角色")


func _meta_bool(meta, heroId: String, heartName: String) -> bool:
	return (meta.HeroHeartMethods(heroId) as Array).has(heartName)


func CheckEffects(meta) -> void:
	var _root: Dictionary = meta.Meta()
	_root["heroHeartMethods"] = {}
	_root["heartProgress"] = {}
	meta.EnsureStructure()
	var _baseJk: Dictionary = meta.BuildHeroUnit("剑客")
	var _baseBj: Dictionary = meta.BuildHeroUnit("蚌精")
	var _learned: Dictionary = meta.LearnHeartMethod("剑客", "焚心心法")
	Check(bool(_learned.get("ok", false)), "剑客学会焚心心法")
	meta.UpdateHeartProgress("剑客", "焚心心法", {
		"rate": 100.0,
		"nodes": {"1": 1, "2": 2, "14": 1},
	})
	var _unit: Dictionary = meta.BuildHeroUnit("剑客")
	var _critDelta := float(_unit.get("crit", 0.0)) - float(_baseJk.get("crit", 0.0))
	Check(absf(_critDelta - 0.08) < 0.0001, "暴击 +4%%/层 两层叠成 +8%%（实测 +%.4f）" % _critDelta)
	var _hasSkill14 := false
	for _skill in _unit.get("skills", []):
		if str((_skill as Dictionary).get("id", "")) == "14":
			_hasSkill14 = true
	Check(_hasSkill14, "焚天节点授予技能 流星火雨(14) 进入技能列表")
	var _flameMod := false
	for _mod in _unit.get("skillMods", []):
		if str((_mod as Dictionary).get("type", "")) == "skillDamage" \
				and str((_mod as Dictionary).get("tag", "")) == "flame" \
				and absf(float((_mod as Dictionary).get("value", 0.0)) - 0.18) < 0.0001:
			_flameMod = true
	Check(_flameMod, "火焰增伤节点写入 skillMods（flame +18%）")
	var _other: Dictionary = meta.BuildHeroUnit("蚌精")
	Check(absf(float(_other.get("crit", 0.0)) - float(_baseBj.get("crit", 0.0))) < 0.0001, "其他角色属性不受剑客修炼影响")
	var _otherHasSkill := false
	for _skill in _other.get("skills", []):
		if str((_skill as Dictionary).get("id", "")) == "14":
			_otherHasSkill = true
	Check(not _otherHasSkill, "其他角色技能列表不受剑客修炼影响")


func CheckPanel(meta) -> void:
	var _root: Dictionary = meta.Meta()
	_root["heroHeartMethods"] = {"剑客": ["焚心心法", "玄水心法"], "蚌精": []}
	_root["heartProgress"] = {"剑客": {"焚心心法": {"rate": 100.0, "nodes": {"2": 1}}}}
	meta.EnsureStructure()
	var _ui = Kernel.GetService("ui")
	var _view = _ui.OpenPopup(&"heartMethod")
	Check(_view != null, "心法面板打开")
	if _view == null:
		return
	for _i in range(4):
		await get_tree().process_frame
	Check(str(_view.get("heroId")) == "剑客", "默认按队伍第一人（剑客）")
	var _heroButton: Button = _view.find_child("HeroButton", true, false)
	Check(_heroButton != null and _heroButton.text.contains("剑客"), "顶部角色按钮显示当前角色（%s）" % (_heroButton.text if _heroButton != null else "null"))
	var _caption: Label = _view.find_child("LeftCaption", true, false)
	Check(_caption != null and _caption.text.contains("2 / 10"), "左侧显示已掌握 2 / 10（%s）" % (_caption.text if _caption != null else "null"))
	var _rows: Array = _view.get("rows")
	Check(_rows.size() == 2, "左侧只列已掌握心法（%d 行）" % _rows.size())
	Check(StateText(_rows, 0) == "已激活 2 / 17", "已掌握并修炼的行显示已激活（%s）" % StateText(_rows, 0))
	Check(StateText(_rows, 1) == "已激活 1 / 10", "已掌握未修炼的行显示根节点已激活（%s）" % StateText(_rows, 1))
	var _canvas: Control = _view.get("canvas")
	Check(int(_canvas.call("LevelOf", 2)) == 1, "剑客焚心节点 2 已修炼 1 层")

	# 切换角色到蚌精：未掌握任何心法 → 列表为空、不显示未掌握条目、右侧清空
	_view.call("OnHeroPressed")
	await get_tree().process_frame
	Check(str(_view.get("heroId")) == "蚌精", "点角色按钮切到蚌精")
	_rows = _view.get("rows")
	Check(_rows.is_empty(), "蚌精未掌握心法时左侧列表为空（%d 行）" % _rows.size())
	Check((_canvas.get("nodes") as Array).is_empty(), "蚌精没有可显示的节点树")
	Check((_view.find_child("TreeTitle", true, false) as Label).text.contains("未掌握任何心法"), "右侧提示未掌握任何心法")
	Check(_view.find_child("EmptyHint", true, false) != null, "左侧显示未掌握提示")
	var _cultivate: Button = _view.find_child("CultivateButton", true, false)
	Check(_cultivate.disabled and _cultivate.text == "未掌握", "未掌握时修炼按钮置灰并显示未掌握")
	_view.call("OnCultivatePressed")
	Check(not bool(_view.get("cultivating")), "未掌握的心法不能开始修炼")

	# 切回剑客：之前掌握与进度还在
	_view.call("OnHeroPressed")
	_view.call("OnHeroPressed")
	await get_tree().process_frame
	Check(str(_view.get("heroId")) == "剑客", "循环一圈回到剑客")
	_rows = _view.get("rows")
	Check(_rows.size() == 2, "回到剑客后恢复两行已掌握心法")
	Check(int(_canvas.call("LevelOf", 2)) == 1, "剑客自己的修炼层数保留")
	Check(StateText(_rows, 0) == "已激活 2 / 17", "剑客行状态恢复已激活")

	# 废弃按钮：弹确认框，确定后该心法从列表消失、清进度、腾出名额
	var _abandon: Button = _view.find_child("AbandonButton", true, false)
	Check(_abandon != null and not _abandon.disabled, "已掌握时废弃按钮可用")
	_view.call("OnAbandonPressed")
	await get_tree().process_frame
	Check(bool(_ui.IsViewOpen(&"confirm")), "点废弃弹出确认框")
	var _stack: Array = _ui.get("stack")
	var _confirm = null
	if not _stack.is_empty():
		_confirm = (_stack[_stack.size() - 1] as Dictionary).get("view")
	var _body := ""
	var _okButton: Button = null
	var _cancelButton: Button = null
	if _confirm != null:
		_body = str((_confirm.find_child("Body", true, false) as Label).text) if _confirm.find_child("Body", true, false) != null else ""
		_okButton = _confirm.find_child("OkButton", true, false) as Button
		_cancelButton = _confirm.find_child("CancelButton", true, false) as Button
	Check(_body.contains("焚心心法") and _okButton != null and _okButton.text == "确定" \
		and _cancelButton != null and _cancelButton.text == "取消", "确认框有确定/取消并指出要废弃的心法")
	if _okButton != null:
		_okButton.pressed.emit()
	await get_tree().process_frame
	Check(not (meta.HeroHeartMethods("剑客") as Array).has("焚心心法"), "确定后剑客失去焚心心法")
	_rows = _view.get("rows")
	Check(_rows.size() == 1, "废弃后该心法从左侧列表消失（剩 %d 行）" % _rows.size())
	Check(HeartNameText(_rows, 0) == "玄水心法", "列表只剩另一套已掌握心法（%s）" % HeartNameText(_rows, 0))
	Check(int(_view.get("selected")) == 0 and (_canvas.get("nodes") as Array).size() == 10, "选中项落到剩余的玄水心法")
	Check((_view.find_child("TreeTitle", true, false) as Label).text.contains("玄水心法"), "右侧切到剩余心法的节点树")
	var _prog: Dictionary = meta.HeartProgress("剑客", "焚心心法")
	Check(((_prog.get("nodes", {}) as Dictionary).is_empty()) and absf(float(_prog.get("rate", 0.0)) - 100.0) < 0.01, "废弃后该角色该心法进度清空回 100%")
	Check(not bool(_ui.IsViewOpen(&"confirm")), "确定后确认框关闭")
	# 腾出名额后可以学习新心法
	var _newLearn: Dictionary = meta.LearnHeartMethod("剑客", "流云心法")
	Check(bool(_newLearn.get("ok", false)) and (meta.HeroHeartMethods("剑客") as Array).has("流云心法"), "废弃后可以学习新心法")
	_view.Close()
	await get_tree().process_frame


func HeartNameText(rows: Array, index: int) -> String:
	if index < 0 or index >= rows.size():
		return ""
	var _name := (rows[index] as Button).get_node_or_null("HeartName") as Label
	return _name.text if _name != null else ""


func StateText(rows: Array, index: int) -> String:
	if index < 0 or index >= rows.size():
		return ""
	var _state := (rows[index] as Button).get_node_or_null("State") as Label
	return _state.text if _state != null else ""


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	if not firstFail.is_empty():
		print("FIRST FAIL: " + firstFail)
	get_tree().quit(0 if fail == 0 else 1)
