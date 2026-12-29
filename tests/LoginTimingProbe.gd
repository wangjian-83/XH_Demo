extends Node

## 登录时序探针：冷启动装模块 → 拉档 → PLAYER_LOADED 重放（新手包 / 自定义键位）。
## 判据：
## 1. Kernel.Boot() 后（拉档前）不写存档：dirty == false（防 20 秒防抖打未鉴权上传→自动重登）；
## 2. 假服务器返回空档：load_remote 后新手包落进新档（flag=true，board 非空，dirty=true）；
## 3. 服务器档带自定义键位：load_remote 后 InputMap 生效；
## 4. PLAYER_LOADED 幂等：二次派发不再重复发新手包。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/LoginTimingProbe.tscn

const INPUT_MODEL := preload("res://Assets/Scripts/Input/InputModel.gd")

var passCount := 0
var fail := 0
var playerLoadedHits := 0
var hitsHandle := -1


class FakeBackend extends RefCounted:
	var cloud: Dictionary = {"version": 3}

	func Available() -> bool:
		return true

	func LoadRemote() -> Dictionary:
		await (Engine.get_main_loop() as SceneTree).process_frame
		return {"ok": true, "saveRev": 7, "data": cloud.duplicate(true)}

	func Upload(_rev: int, _body: Dictionary, _requestId: String = "") -> Dictionary:
		return {"ok": true, "saveRev": 8}


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _bootOk: bool = await Kernel.Boot()
	Check("bootOk", _bootOk)
	if not _bootOk:
		Finish()
		return
	# 1. 拉档前：模块 setup 不许写存档
	var _preFlags: Dictionary = Kernel.Saves.Data.get("flags", {})
	Check("preNoStarter", not bool(_preFlags.get("starterGranted", false)))
	Check("preNotDirty", not Kernel.Saves.Dirty)
	hitsHandle = Kernel.Events.Subscribe(Topics.PLAYER_LOADED, OnPlayerLoaded, 0, false, self)
	# 2. 假服务器档：带一套自定义键位（第一个动作的 0 号槽改成 F9）
	var _action: StringName = INPUT_MODEL.ACTION_ORDER[0]
	var _actionName := INPUT_MODEL.InputActionName(_action)
	var _fake := FakeBackend.new()
	_fake.cloud = {
		"version": 3,
		"settings": {"keybinds": {String(_action): [KEY_F9]}},
	}
	Kernel.Saves.Backend = _fake
	var _result: Dictionary = await Kernel.Saves.LoadRemote()
	Check("loadOk", bool(_result.get("ok", false)))
	Check("loadRev", Kernel.Saves.SaveRev == 7)
	Check("dispatchOnce", playerLoadedHits == 1)
	# 3. 新手包落进服务器档（不再被整包替换扔掉）
	var _postFlags: Dictionary = Kernel.Saves.Data.get("flags", {})
	Check("starterGranted", bool(_postFlags.get("starterGranted", false)))
	Check("starterDirty", Kernel.Saves.Dirty)
	var _board: Variant = Kernel.Saves.Data.get("board", [])
	Check("starterItems", _board is Array and (_board as Array).size() > 0)
	# 4. 键位重放：数据层 + InputMap 都生效
	var _inputSvc: Variant = Kernel.Services.Require(ConstDefine.SERVICE_INPUT)
	var _keys: Array = _inputSvc.call("BindingKeys", _action)
	Check("bindingsReloaded", not _keys.is_empty() and int(_keys[0]) == KEY_F9)
	Check("inputmapApplied", InputmapHas(_actionName, KEY_F9))
	# 5. 幂等：二次派发不再发第二份新手包
	var _boardSize: int = (_board as Array).size()
	Kernel.Events.Dispatch(Topics.PLAYER_LOADED, {"created": false, "saveRev": 7})
	Check("dispatchTwice", playerLoadedHits == 2)
	var _boardAfter: Variant = Kernel.Saves.Data.get("board", [])
	Check("starterIdempotent", _boardAfter is Array and (_boardAfter as Array).size() == _boardSize)
	Finish()


func InputmapHas(actionName: StringName, code: int) -> bool:
	if actionName == &"" or not InputMap.has_action(actionName):
		return false
	for _event in InputMap.action_get_events(actionName):
		if _event is InputEventKey and (_event as InputEventKey).physical_keycode == code:
			return true
	return false


func OnPlayerLoaded(_payload: Variant) -> void:
	playerLoadedHits += 1


func Finish() -> void:
	if hitsHandle >= 0:
		Kernel.Events.Unsubscribe(Topics.PLAYER_LOADED, hitsHandle)
		hitsHandle = -1
	print("[LOGIN_TIMING] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func Check(label: String, ok: bool) -> void:
	print("CHECK ", label, "=", ok)
	if ok:
		passCount += 1
	else:
		fail += 1
