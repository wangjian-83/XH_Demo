extends Node

## 三中心拆分自检（2026-11-10）：world_hud / world_loading 两个新 UI 场景可独立装载、薄句柄齐全。
## 用法：Godot --headless --path . res://tests/UiSplitLoadProbe.tscn

const HUD_SCENE := "res://Assets/Resources/UI/World/WorldHud.tscn"
const LOADING_SCENE := "res://Assets/Resources/UI/World/WorldLoading.tscn"

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(Finish)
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
	print("UI_SPLIT_LOAD %d/%d%s" % [passCount, passCount + fail,
		"" if fail == 0 else "  首败: " + firstFail])
	get_tree().quit(1 if fail > 0 else 0)


func Run() -> void:
	if not await Kernel.Boot():
		print("PROBE FAIL boot")
		Finish()
		return
	var _hud := (load(HUD_SCENE) as PackedScene).instantiate()
	add_child(_hud)
	await get_tree().process_frame
	Check(_hud.get("Minimap") != null, "HUD 句柄 minimap")
	Check(_hud.get("MiniTexture") != null, "HUD 句柄 mini_texture")
	Check(_hud.get("MiniMarkers") != null, "HUD 句柄 mini_markers")
	Check(_hud.get("MiniHero") != null, "HUD 句柄 mini_hero")
	Check(_hud.get_node_or_null("MiniPanel/MiniMargin/Minimap/MiniMarkers") != null, "MiniMarkers 节点在")
	Check(_hud.get("BottomBar") != null, "HUD 句柄 bottom_bar")
	Check(_hud.get("ChatPopup") != null, "HUD 句柄 chat_popup")
	Check(_hud.get("DebugPanel") != null, "HUD 句柄 debug_panel")
	Check(_hud.get("TeamToggle") != null, "HUD 句柄 team_toggle")
	Check(_hud.get("TeamSlotBar") != null, "HUD 句柄 team_slot_bar")
	Check(_hud.get("TeamEditPanel") != null, "HUD 句柄 team_edit_panel")
	Check(_hud.get("AIPanel") != null, "HUD 句柄 ai_panel")
	Check(_hud.get("VirtualJoystick") != null, "HUD 句柄 virtual_joystick")
	Check(_hud.get("BigMap") != null, "HUD 句柄 big_map")
	Check(_hud.get("RoleBadge") != null, "HUD 句柄 role_badge")
	Check(_hud.get("MapButton") != null, "HUD 句柄 map_button")
	Check(_hud.get("BackButton") != null, "HUD 句柄 back_button")
	Check(_hud.get("SettingsButton") != null, "HUD 句柄 settings_button")
	Check(_hud.get("AIButton") != null, "HUD 句柄 ai_button")
	Check(_hud.get("TitleLabel") != null, "HUD 句柄 title_label")
	var _loading := (load(LOADING_SCENE) as PackedScene).instantiate()
	add_child(_loading)
	await get_tree().process_frame
	Check(_loading.get("loadingRoot") != null, "读条句柄 loading_root")
	Check(_loading.get("loadingStatus") != null, "读条句柄 loading_status")
	Check(_loading.get("loadingProgress") != null, "读条句柄 loading_progress")
	Check(_loading.get("loadingPercent") != null, "读条句柄 loading_percent")
	Check(int(_loading.get("layer")) == 10, "读条 layer=10 压顶")
	Finish()
