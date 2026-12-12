extends Control

## 状态表现自检：一排棋子各带一种状态，校验底色/动效层参数并截图到 res://tests/_status_visual.png。
## 运行：Godot_v4.5.2-stable_win64.exe --path <项目> res://tests/StatusVisual.tscn

const TOKEN_SCRIPT := preload("res://Assets/Scripts/Battle/BattleUnitToken.gd")
const ART := "res://Assets/Resources/Texture/units/battle/baigujing.webp"
const FLAME := 1
const EMBER := 2
const ARC := 4
const FLASH := 8
const JITTER := 16
const BUBBLE := 32
const SHARD := 64

var fail := 0
var passCount := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	await Kernel.Boot()
	var _bg := ColorRect.new()
	_bg.color = Color("0b0e14")
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	var _cases: Array = [
		["无状态", [], 0, 0],
		["石化", ["petrify"], 1, 0],
		["冰冻", ["freeze"], 2, 0],
		["冻结", ["frozen"], 3, SHARD],
		["灼烧", ["burn"], 4, FLAME | EMBER],
		["麻痹", ["paralyze"], 5, ARC | FLASH | JITTER],
		["中毒", ["poison"], 6, BUBBLE],
		["石化+中毒", ["poison", "petrify"], 1, BUBBLE],
		["中毒+石化", ["petrify", "poison"], 6, BUBBLE],
		["灼烧+麻痹", ["burn", "paralyze"], 5, FLAME | EMBER | ARC | FLASH | JITTER],
	]
	var _index := 0
	for _entry in _cases:
		var _statusIds: Array = _entry[1]
		var _statuses := {}
		var _seq := 1
		for _rawId in _statusIds:
			_statuses[str(_rawId)] = {"stacks": 1, "duration": 3, "seq": _seq}
			_seq += 1
		var _token := TOKEN_SCRIPT.new()
		add_child(_token)
		_token.setup({
			"uid": "u%d" % _index,
			"side": "blue" if _index % 2 == 0 else "red",
			"name": str(_entry[0]),
			"sprite": ART,
			"maxHp": 100.0,
			"hp": 100.0,
			"size": Vector2i(1, 1),
			"statuses": _statuses,
		})
		_token.position = Vector2(40 + (_index % 5) * 150, 60 + int(_index / 5) * 180)
		var _body: int = int(_token.bodyMaterial.get_shader_parameter("body_mode"))
		var _fx: int = int(_token.bodyMaterial.get_shader_parameter("fx_mask"))
		var _wantFx: int = int(_entry[3]) & (FLAME | EMBER | FLASH | JITTER | BUBBLE)
		Check(_body == int(_entry[2]), "%s 底色 %d" % [str(_entry[0]), _body])
		Check(_fx == _wantFx, "%s 贴身动效 %d" % [str(_entry[0]), _fx])
		var _auraFx: int = int(_token.auraMaterial.get_shader_parameter("fx_mask"))
		var _wantAura: int = int(_entry[3]) & (FLAME | EMBER | ARC | SHARD)
		Check(_auraFx == _wantAura, "%s 外圈动效 %d" % [str(_entry[0]), _auraFx])
		_index += 1
	await get_tree().create_timer(0.9).timeout
	await RenderingServer.frame_post_draw
	var _image := get_viewport().get_texture().get_image()
	var _result := _image.save_png("res://tests/statusVisual.png")
	print("STATUS_VISUAL_SAVE ", _result, " ", _image.get_width(), "x", _image.get_height())
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 and _result == OK else 1)


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)
