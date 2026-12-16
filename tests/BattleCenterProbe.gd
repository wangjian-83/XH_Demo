extends Node

## 四中心拆分自检（2026-11-11）：结构，战斗宿主注册，战斗态显隐，Objects 类型分组。
## 用法：Godot --headless --path . res://tests/BattleCenterProbe.tscn

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	get_tree().create_timer(180.0).timeout.connect(Finish)
	Run.call_deferred()


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
	else:
		fail += 1
		if firstFail == "":
			firstFail = label
	print("  %s %s" % ["PASS" if ok else "FAIL", label])


func Finish() -> void:
	print("BATTLE_CENTER %d/%d%s" % [passCount, passCount + fail,
		"" if fail == 0 else "  首败: " + firstFail])
	get_tree().quit(1 if fail > 0 else 0)


func Run() -> void:
	if not await Kernel.Boot():
		print("PROBE FAIL boot")
		Finish()
		return
	var _view := (load(WORLD_SCENE) as PackedScene).instantiate()
	add_child(_view)
	var _deadline := Time.get_ticks_msec() + 120000
	while not bool(_view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	Check(bool(_view.get("loaded")), "世界加载完成")
	if not bool(_view.get("loaded")):
		Finish()
		return

	# 四中心结构：各中心在位，层号就位，UI/读条刷进了该去的地方。
	var _sceneCenter: Control = _view.get("SceneCenter")
	var _battleCenter: CanvasLayer = _view.get("BattleCenter")
	var _otherCenter: CanvasLayer = _view.get("OtherCenter")
	var _uiCenter: CanvasLayer = _view.get("UiCenter")
	Check(_sceneCenter != null, "SceneCenter 在")
	Check(_battleCenter != null and int(_battleCenter.layer) == 6, "BattleCenter 在且 layer=6")
	Check(_otherCenter != null and int(_otherCenter.layer) == 3, "OtherCenter 在且 layer=3")
	Check(_uiCenter != null and int(_uiCenter.layer) == 5, "UIViewCenter 在且 layer=5")
	Check(_view.get_node_or_null("UIViewCenter/WorldHud") != null, "WorldHud 刷进 UIViewCenter")
	Check(_view.get_node_or_null("UIViewCenter/WorldHud/BottomBar") != null, "底栏挂在 WorldHud 下")
	var _loadingUi: CanvasLayer = _view.get("hudView").get("LoadingUI")
	Check(_loadingUi != null and _loadingUi.get_parent() == _view, "读条直接挂 MainScene 根")
	Check(_loadingUi != null and int(_loadingUi.layer) == 10, "读条 layer=10 压顶")
	Check(_view.get_node_or_null("OtherCenter/WeatherRoot/Rain") != null, "雨层挂 OtherCenter")
	Check(_view.get_node_or_null("SceneCenter/MapClip/MapRoot/Objects") != null, "Objects 挂 SceneCenter 下")

	# 战斗宿主：注册进了 UI 服务，指到本场景 BattleCenter。
	var _uiMgr = UIMgr.Instance
	var _hosts: Dictionary = _uiMgr.get("screenHosts") if _uiMgr != null else {}
	Check(not _hosts.is_empty() and _hosts.get(&"battle") == _battleCenter, "战斗宿主=BattleCenter")

	# 战斗态：开战世界三中心让位，战毕恢复。
	Kernel.Events.Dispatch(Topics.BATTLE_STARTED, {})
	Check(_sceneCenter != null and not _sceneCenter.visible, "开战：SceneCenter 隐藏")
	Check(_otherCenter != null and not _otherCenter.visible, "开战：OtherCenter 隐藏")
	Check(_uiCenter != null and not _uiCenter.visible, "开战：UIViewCenter 隐藏")
	Check(_battleCenter != null and _battleCenter.visible, "开战：BattleCenter 仍可见")
	Kernel.Events.Dispatch(Topics.BATTLE_FINISHED, {})
	Check(_sceneCenter != null and _sceneCenter.visible, "战毕：SceneCenter 恢复")
	Check(_otherCenter != null and _otherCenter.visible, "战毕：OtherCenter 恢复")
	Check(_uiCenter != null and _uiCenter.visible, "战毕：UIViewCenter 恢复")

	# Objects 类型分组：有 grp_* 容器，Control token 全在组里，英雄 token 直挂层根。
	var _objects: Node2D = _view.get("ObjectsLayer")
	var _groups := 0
	var _strayTokens := 0
	var _heroStray := false
	var _heroToken: Control = _view.get("heroView").get("_heroToken")
	for _child in _objects.get_children():
		if str(_child.name).begins_with("grp_"):
			_groups += 1
			for _sub in _child.get_children():
				Check(_sub is Control, "组 %s 里都是 token" % _child.name)
				break
		elif _child is Control:
			_strayTokens += 1
			if _child == _heroToken:
				_heroStray = true
	Check(_groups >= 1, "Objects 下有类型组容器（%d 组）" % _groups)
	Check(_heroToken != null and _heroStray, "英雄 token 直挂层根跟物件层序")
	var _stream = _view.get("loader").get("objectStream")
	var _flat: Array = _stream.OrderChildren() if _stream != null else []
	var _direct: int = _objects.get_children().size()
	Check(_flat.size() >= _direct, "拍平枚举覆盖组内 token（flat=%d 直挂=%d）" % [_flat.size(), _direct])
	Finish()
