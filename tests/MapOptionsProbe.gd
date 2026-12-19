extends Node

## 编辑器参数进游戏：存档写的是多少宽高，游戏就必须用多少，不能落回默认 64×64。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/MapOptionsProbe.tscn

const CONST_DEFINE := preload("res://Assets/Scripts/Core/define/ConstDefine.gd")
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const MAP_DOC := preload("res://Assets/Scripts/Adventure/MapDocument.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _doc: Variant = MAP_DOC.new()
	var _opened: bool = _doc.Open(CONST_DEFINE.MAP_INDEX_PATH)
	Check(_opened, "地图文档可打开")
	var _saved: Dictionary = _doc.Map if _opened else {}
	var _expectedW := int(_saved.get("width", 0))
	var _expectedH := int(_saved.get("height", 0))
	Check(_expectedW > 0 and _expectedH > 0, "存档宽高有效 %d×%d" % [_expectedW, _expectedH])
	if _expectedW <= 0 or _expectedH <= 0:
		Finish()
		return
	var _opts: Dictionary = _doc.Options()
	Check(int(_opts.get("width", 0)) == _expectedW, "文档 options 宽一致（%d）" % int(_opts.get("width", 0)))
	Check(int(_opts.get("height", 0)) == _expectedH, "文档 options 高一致（%d）" % int(_opts.get("height", 0)))
	Check(str(_doc.ContentMode) == str(_saved.get("contentMode", "random")), "模式读回一致")
	# 模板 options 里的山脉缝合间距必须传进生成参数, 不能落回默认.
	var _tplOptions: Dictionary = _saved.get("options", {})
	var _wantGap := int(_tplOptions.get("ridgeMergeGap", GEN.RIDGE_MERGE_GAP_DEFAULT))
	Check(int(_opts.get("ridgeMergeGap", -1)) == _wantGap, "文档 options 山脉缝合间距一致（%d）" % _wantGap)
	Check(int(_opts.get("monsterBase", -1)) == int(_saved.get("monsterBase", 2)), "文档 options 单区怪物基数一致")
	Check(int(_opts.get("monsterRespawnDays", -1)) == int(_saved.get("monsterRespawnDays", 0)), "文档 options 刷新天数一致")
	Check((_opts.get("dig", {}) as Dictionary) == (_saved.get("dig", {}) as Dictionary), "文档 options 挖掘配置一致")

	Kernel.Saves.SlotId = "worldSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	Check(await Kernel.Boot(), "Kernel.boot")
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	Check(_packed != null, "世界场景可加载")
	if _packed == null:
		Finish()
		return
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	var _view := _packed.instantiate()
	_host.add_child(_view)
	var _deadline := Time.get_ticks_msec() + 60000
	while not bool(_view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	Check(bool(_view.get("loaded")), "世界加载完成")
	if not bool(_view.get("loaded")):
		Finish()
		return
	var _map: Dictionary = _view.get("loader").get("Map")
	var _gameW := int(_map.get("width", 0))
	var _gameH := int(_map.get("height", 0))
	Check(_gameW == _expectedW, "游戏地图宽 == 编辑器 %d（实测 %d）" % [_expectedW, _gameW])
	Check(_gameH == _expectedH, "游戏地图高 == 编辑器 %d（实测 %d）" % [_expectedH, _gameH])
	var _savedOptions: Dictionary = _saved.get("options", {})
	var _gameOptions: Dictionary = _map.get("options", {})
	Check(absf(float(_gameOptions.get("water", -1.0)) - float(_savedOptions.get("water", -2.0))) < 0.0001,
		"水密度一致")
	Check(int(_gameOptions.get("zoneLandCells", 0)) == int(_savedOptions.get("zoneLandCells", -1)),
		"区格数一致")
	Finish()


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)