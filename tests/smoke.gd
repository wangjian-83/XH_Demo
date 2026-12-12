extends Node

## 移植冒烟：模块装载 + 数据表 + 战斗内核 + 横版界面参数。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/Smoke.tscn

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	PrepareSave()
	var _bootOk: bool = await Kernel.Boot()
	Check(_bootOk, "Kernel.boot 返回 true")
	for _id in ["input", "data", "pool", "ui", "ai", "meta", "battle"]:
		Check(Kernel.IsModuleActive(_id), "模块已激活 " + _id)
	var _data: DataService = Kernel.GetService("data")
	var _meta: MetaService = Kernel.GetService("meta")
	Check(_data != null, "data 服务存在")
	Check(_meta != null, "meta 服务存在")
	if _data == null or _meta == null:
		Finish()
		return
	Check((_data.Table("heroes") as Array).size() >= 3, "英雄表 >= 3")
	Check((_data.Table("skills") as Array).size() >= 8, "技能表 >= 8")
	Check((_data.Table("enemies") as Array).size() >= 6, "敌人表 >= 6")
	ImportCheck("skills", _data.Table("skills"))
	ImportCheck("statuses", _data.Table("statuses"))
	var _party: Array = _meta.BuildWorldParty()
	Check(_party.size() == 3, "战斗队伍 3 人（当前队伍全员 + 分离队员）")
	await LayoutBattle()
	Finish()


func PrepareSave() -> void:
	var _path := "user://saves/smokeSlot.json"
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Kernel.Saves.SlotId = "smokeSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Data["meta"]["team"] = ["剑客"]
	Kernel.Saves.Data["meta"]["splitTeam"] = ["蚌精", "狐灵"]
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()


func ImportCheck(label: String, Table: Variant) -> void:
	var _ok := Table is Array and not (Table as Array).is_empty()
	Check(_ok, label + " 表可读取")


func InstantiateLayout(path: String) -> Control:
	var _scene := load(path) as PackedScene
	if _scene == null:
		Check(false, "场景可加载 " + path)
		return null
	var _node := _scene.instantiate()
	if not (_node is Control):
		_node.queue_free()
		Check(false, "场景根是 Control " + path)
		return null
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	_host.add_child(_node)
	return _host


func LayoutBattle() -> void:
	var _host := InstantiateLayout("res://Assets/Resources/UI/Battle/TacticsView.tscn")
	if _host == null:
		return
	await get_tree().process_frame
	await get_tree().process_frame
	var _board := _host.find_child("Board", true, false) as Control
	var _side := _host.find_child("SidePanel", true, false) as Control
	var _logPanel := _host.find_child("LogPanel", true, false) as PanelContainer
	Check(_board != null and _board.size.x > 600.0, "战场区域已排版 w=%.0f" % (_board.size.x if _board != null else 0.0))
	Check(_board != null and _board.size.y > 300.0, "战场区域高度 h=%.0f" % (_board.size.y if _board != null else 0.0))
	Check(_side != null and _side.size.x >= 300.0, "侧栏已排版 w=%.0f" % (_side.size.x if _side != null else 0.0))
	if _board != null and _side != null:
		var _bg := _board.get_global_rect()
		var _sg := _side.get_global_rect()
		Check(_bg.end.x <= _sg.position.x + 1.0, "战场与侧栏不重叠")
		Check(_sg.end.x <= 1280.0, "侧栏在视口内")
	if _logPanel != null:
		var _lg := _logPanel.get_global_rect()
		Check(_lg.end.y <= 720.0, "日志面板在视口内 y=%.0f" % _lg.end.y)
	_host.queue_free()


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)


func Finish() -> void:
	print("")
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
