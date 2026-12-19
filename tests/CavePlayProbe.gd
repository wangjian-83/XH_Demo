extends Node

## 洞（副本FB）游戏内逻辑探针：模板读取 → 生成器落洞与附加NPC → 运行时渲染规格/挡路/进入副本。

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const MAP_DOC := preload("res://Assets/Scripts/Adventure/MapDocument.gd")
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const OBJECT_STREAM := preload("res://Assets/Scripts/Adventure/ObjectStreamLayer.gd")
const WORLD_SIM := preload("res://Assets/Scripts/Adventure/sim/WorldSim.gd")
const INTERACTION_SERVICE := preload("res://Assets/Scripts/Adventure/InteractionService.gd")
const ENTER_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/EnterProvider.gd")
const TOPICS := preload("res://Assets/Scripts/Core/events/Topics.gd")

var passCount := 0
var fail := 0


class FakeStore:
	extends RefCounted
	var objects: Array = []
	func All() -> Array:
		return objects
	func CellOf(obj: Dictionary) -> Vector2i:
		return Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))


class FakeEvents:
	extends RefCounted
	var dispatched: Array = []
	func Dispatch(topic: Variant, payload: Variant = {}) -> void:
		dispatched.append({"topic": str(topic), "payload": payload})


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _rows: Array = INTERACT_SHAPES.LoadCaveRows()
	if _rows.is_empty():
		Check(false, "副本表 caves.json 至少有一行测试副本")
		Finish()
		return
	var _row: Dictionary = _rows[0]
	var _caveId := RowKey(_row)
	var _caveKey := INTERACT_SHAPES.WorldKeyForRow("caves", _row)
	var _variant := _caveKey.trim_prefix("cave:")
	TestMapDocument(_caveId)
	TestGenerate(_row, _caveId, _caveKey, _variant)
	TestRuntime(_row, _caveId, _caveKey, _variant)
	Finish()


func TestMapDocument(caveId: String) -> void:
	var _doc = MAP_DOC.new()
	_doc.ApplyMap("res://probe/caves", {"caves": [{"caveId": caveId, "x": 3, "y": 4}], "groups": [], "options": {}})
	Check(_doc.Caves.size() == 1, "MapDocument 读取 caves")
	var _options: Dictionary = _doc.Options()
	Check(_options.get("caves") is Array and (_options.get("caves") as Array).size() == 1, "MapDocument Options 带出 caves")


func TestGenerate(row: Dictionary, caveId: String, caveKey: String, variant: String) -> void:
	var _fixedOptions := {
		"width": 64, "height": 64, "seed": 246810, "players": 1,
		"water": 0.12, "rock": 0.08, "forest": 0.16, "sea": 0.0,
		"groups": [], "caves": [{"caveId": caveId, "x": 20, "y": 20,
			"npc": "npcXingjiao", "npcX": 1, "npcY": 0}],
	}
	var _map: Dictionary = GEN.Generate(_fixedOptions)
	var _caves: Array = []
	var _npcs: Array = []
	for _raw in _map.get("objects", []):
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) == "cave":
			_caves.append(_obj)
		elif str(_obj.get("type", "")) == "npc":
			_npcs.append(_obj)
	Check(_caves.size() == 1, "生成器落出 1 个洞")
	if _caves.size() == 1:
		var _cave: Dictionary = _caves[0]
		Check(int(_cave.get("x", -1)) == 20 and int(_cave.get("y", -1)) == 20, "固定定位洞落在地图坐标 20,20")
		Check(str(_cave.get("caveId", "")) == caveId, "洞物件记下 caveId")
		Check(str(_cave.get("variant", "")) == variant, "洞物件 variant 与世界键一致")
		Check(str(_cave.get("name", "")) == str(row.get("name", "")), "洞物件名来自副本行")
		Check(bool(_cave.get("block", false)), "洞物件标记 block")
		Check(GEN.ObjectName(_cave) == str(row.get("name", "")), "ObjectName 返回副本行名字")
	Check(_npcs.size() == 1, "洞附加 NPC 生成 1 个")
	if _npcs.size() == 1:
		var _npc: Dictionary = _npcs[0]
		Check(str(_npc.get("variant", "")) == "npcXingjiao", "附加 NPC 身份正确")
		Check(str(_npc.get("caveId", "")) == caveId, "附加 NPC 关联 caveId")
		var _dx := absi(int(_npc.get("x", 0)) - 20)
		var _dy := absi(int(_npc.get("y", 0)) - 20)
		Check(maxi(_dx, _dy) <= 6, "附加 NPC 落在洞附近")
	# 随机定位: 不填 x/y 也要落出一个洞
	var _randomOptions := {
		"width": 64, "height": 64, "seed": 97531, "players": 1,
		"water": 0.12, "rock": 0.08, "forest": 0.16, "sea": 0.0,
		"groups": [], "caves": [{"caveId": caveId}],
	}
	var _randomMap: Dictionary = GEN.Generate(_randomOptions)
	var _randomCaves := 0
	for _raw in _randomMap.get("objects", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "cave":
			_randomCaves += 1
	Check(_randomCaves == 1, "随机定位洞也能落出 1 个")
	# 副本表带画布形状时, 生成器按该键读形状
	var _shapes: Dictionary = INTERACT_SHAPES.LoadShapes()
	Check(INTERACT_SHAPES.HasShape(_shapes, caveKey), "交互形状表含洞的世界键")


func TestRuntime(row: Dictionary, caveId: String, caveKey: String, variant: String) -> void:
	var _shapes: Dictionary = INTERACT_SHAPES.LoadShapes()
	var _sprites: Dictionary = INTERACT_SHAPES.LoadSprites()
	var _sprite := str(row.get("sprite", ""))
	if not _sprite.is_empty() and _sprite != INTERACT_SHAPES.DefaultArt(caveKey):
		Check(str(_sprites.get(caveKey, "")) == _sprite, "洞的立绘覆盖表按 cave 键写入")
	var _caveObj := {
		"id": "cave_0", "type": "cave", "x": 20, "y": 20,
		"variant": variant, "caveId": caveId, "name": str(row.get("name", "洞")), "block": true,
	}
	# 运行时渲染规格(假贴图, 只验规格字段不读真实图片)
	var _fakeTex := ImageTexture.create_from_image(Image.create(8, 8, false, Image.FORMAT_RGBA8))
	var _stream = OBJECT_STREAM.new()
	_stream.textureLoader = func(_path: String) -> Texture2D: return _fakeTex
	_stream.fitTexture = func(size: Vector2, _texture: Texture2D, offset: Vector2) -> Rect2:
		return Rect2(offset, size)
	_stream.artOverrides = _sprites
	var _spec: Dictionary = _stream.ObjectSpec(_caveObj)
	Check(str(_spec.get("type", "")) == "cave", "ObjectSpec 识别 cave 类型")
	Check(str(_spec.get("key", "")) == "cave:%s" % variant, "ObjectSpec key 为 cave:<variant>")
	if not _sprite.is_empty():
		Check(str(_spec.get("path", "")) == _sprite, "ObjectSpec 使用副本表立绘")
	var _specSize: Vector2 = _spec.get("size", Vector2.ZERO)
	Check(_specSize.x >= 8.0 and _specSize.y >= 8.0, "ObjectSpec 算出有效尺寸")
	_stream.free()
	# 挡路判定
	var _sim = WORLD_SIM.new()
	_sim.interactShapes = _shapes
	Check(bool(_sim.BlocksCell(_caveObj)), "WorldSim BlocksCell 认洞挡路")
	Check(bool(_sim.BlocksKind(&"cave", _caveObj)), "WorldSim BlocksKind 认洞挡路")
	# 交互入口
	var _events := FakeEvents.new()
	var _store := FakeStore.new()
	var _rowWithScene: Dictionary = row.duplicate(true)
	_rowWithScene["sceneMode"] = "fixed"
	_rowWithScene["sceneId"] = "RoomDefault"
	var _service = INTERACTION_SERVICE.new()
	_service.Setup(_store, _events, null, func(_text: String) -> void: pass,
		func(_cell: Vector2i) -> bool: return true, {}, {}, [], Callable(), Callable(), Callable(),
		Vector2(176.0, 88.0), [_rowWithScene])
	Check(bool(_service.HandlesObject(_caveObj)), "InteractionService 认领洞为可交互物件")
	var _provider = ENTER_PROVIDER.new()
	Check(bool(_provider.Matches(_caveObj)), "EnterProvider 认领 cave")
	var _handled: bool = _provider.Interact(_service, _caveObj, Vector2i(20, 20))
	Check(_handled, "EnterProvider 处理洞交互")
	var _expected := str(TOPICS.ROOM_ENTER_REQUESTED)
	Check(_events.dispatched.size() == 1 and str((_events.dispatched[0] as Dictionary).get("topic", "")) == _expected,
		"洞交互派发 ROOM_ENTER_REQUESTED")
	if _events.dispatched.size() == 1:
		var _payload: Dictionary = ( _events.dispatched[0] as Dictionary).get("payload", {})
		Check(str(_payload.get("scenePath", "")) == "RoomDefault", "洞进入目标取副本表 sceneId")
		Check(str(_payload.get("kind", "")) == "scene", "洞 fixed 模式按 scene 进入")


func RowKey(row: Dictionary) -> String:
	var _key := str(row.get("tag", "")).strip_edges()
	if _key.is_empty():
		_key = str(row.get("name", "")).strip_edges()
	if _key.is_empty():
		_key = str(row.get("id", "")).strip_edges()
	return _key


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
