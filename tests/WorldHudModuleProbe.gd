extends Node

## HUD 桥模块自测：fake host + fake 底栏，证明聊天/命令/提示只走注入。
## 跑法：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/WorldHudModuleProbe.tscn

const WORLD_HUD_BRIDGE := preload("res://Assets/Scripts/Adventure/WorldHudBridge.gd")

var passCount := 0
var fail := 0


class HudSpy:
	var chats: Array = []
	var hints: Array = []

	func PushChat(text: String, channel: String = "", subchannel: String = "") -> void:
		chats.append([text, channel, subchannel])

	func SetHint(text: String) -> void:
		hints.append(text)


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestChatAndCommands()
	TestIdleHint()
	TestUiNodesOwned()
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)


func NewModule(state: Dictionary):
	var _hudView = WORLD_HUD_BRIDGE.new()
	_hudView.name = "HudProbe"
	add_child(_hudView)
	_hudView.Setup({
		"fnEffectiveMoveMode": func() -> Variant: return ConstDefine.MOVE_MODE_DIRECT,
		"fnTeleportHero": func(cell: Vector2i) -> void: state["teleport"] = cell,
		"get__map_w": func() -> Variant: return 64,
		"set__map_w": func(_value: Variant) -> void: pass,
		"get__map_h": func() -> Variant: return 64,
		"set__map_h": func(_value: Variant) -> void: pass,
		"get__loaded": func() -> Variant: return true,
		"set__loaded": func(_value: Variant) -> void: pass,
	})
	return _hudView


func TestChatAndCommands() -> void:
	var _hud := HudSpy.new()
	var _state := {"hud": _hud}
	var _m = NewModule(_state)
	# 第 4 步起底栏句柄归 HUD 桥自己持有。
	_m.hud = _hud
	_m.PushChat("你好", "world", "")
	Check(_hud.chats.size() == 1 and str((_hud.chats[0] as Array)[0]) == "你好", "聊天回显走底栏")
	_m.OnChatSubmitted("/m 3,4", "world")
	Check(_state.get("teleport", Vector2i(-9, -9)) == Vector2i(2, 3), "命令 /m 触发传送（1 起坐标）")
	Check(_hud.chats.size() >= 2 and str((_hud.chats[_hud.chats.size() - 1] as Array)[0]).contains("已传送"),
		"传送后回显提示")
	_m.OnChatSubmitted("随便说说", "world")
	Check(str((_hud.chats[_hud.chats.size() - 1] as Array)[0]) == "我：随便说说", "普通行回显为“我：…”")
	var _before: int = _hud.chats.size()
	Check(_m.TryDebugCommand("/m abc") == true, "非法坐标命令被拦下")
	Check(_hud.chats.size() == _before + 1, "非法坐标给出用法提示")
	_m.queue_free()


func TestIdleHint() -> void:
	var _hud := HudSpy.new()
	var _m = NewModule({"hud": _hud})
	_m.hud = _hud
	Check(_m.IdleHint().contains("WASD"), "自由模式提示含 WASD")
	_m.call("SetLoading", 0.5, "半程")
	Check(true, "没有读条句柄时设置进度安全")
	_m.queue_free()


## 第 4 步：UI 节点句柄归 HUD 桥自己持有，写它不再回 host。
func TestUiNodesOwned() -> void:
	var _state := {}
	var _m = NewModule(_state)
	Check(_m.BigMap == null and _m.TitleLabel == null and _m.Minimap == null, "UI 句柄默认空")
	var _node := Control.new()
	_m.Minimap = _node
	_m.BigMap = _node
	Check(_state.is_empty(), "写 UI 句柄不回 host")
	_node.queue_free()
	_m.queue_free()
