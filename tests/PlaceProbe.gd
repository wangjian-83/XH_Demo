extends SceneTree

## 地点库冒烟（1.3 第一个真库）：
##   1) 地点模型 PlaceModel 解析真实 places.json；
##   2) 地点服务 PlaceService 查最近实例/距离表/索引失效，只认 type=prop 的变体；
##   3) 门面 PlaceMgr + 空壳 NullPlaceService 的挂/拔/单认当前服务；
##   4) placeNear 业务条件经 NodeCatalog 派发；
##   5) NpcBrain 的 place 目标解析（place 优先于 x/y，查不到不退回 x/y）与 ctx.placeDists；
##   6) 真实城镇日常Bt 经真 AIService：庙 / 客栈 / 楼阁三条白天支线与优先级，夜里回家优先。
## 真实地点表/行为图（res://Assets/Config）+ 真物件仓库，假 module 喂 AIService，不依赖 Kernel。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/PlaceProbe.gd

const PLACE_MODEL := preload("res://Assets/Scripts/AI/libraries/place/PlaceModel.gd")
const PLACE_SERVICE := preload("res://Assets/Scripts/AI/libraries/place/PlaceService.gd")
const NULL_SERVICE := preload("res://Assets/Scripts/AI/libraries/place/NullPlaceService.gd")
const PLACE_MGR := preload("res://Assets/Scripts/AI/libraries/place/PlaceMgr.gd")
const PLACE_NEAR := preload("res://Assets/Scripts/AI/nodes/business/PlaceNear.gd")
const NODE_CATALOG := preload("res://Assets/Scripts/AI/nodes/NodeCatalog.gd")
const AISERVICE_SCRIPT := preload("res://Assets/Scripts/AI/AIService.gd")
const NPC_WORLD := preload("res://Assets/Scripts/Adventure/NpcWorld.gd")
const NPC_BRAIN := preload("res://Assets/Scripts/Adventure/NpcBrain.gd")
const WORLD_STORE := preload("res://Assets/Scripts/Adventure/WorldObjectStore.gd")

var passCount := 0
var fail := 0
var firstFail := ""
var service = null


## 读真实配置文件的资源网关，places.json 可替换成坏数据测失败路径。
class RealAssets extends RefCounted:
	var placesOverride: Variant = null

	func LoadJson(path: String, fallback: Variant = null) -> Variant:
		if path.get_file() == "places.json" and placesOverride != null:
			return placesOverride
		var _full := "res://Assets/Config/" + path
		if not FileAccess.file_exists(_full):
			return fallback
		var _raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(_full))
		return _raw if _raw != null else fallback


class FakeModule extends RefCounted:
	var assetsRef = null

	func Assets():
		return assetsRef


func _initialize() -> void:
	Run()


func Run() -> void:
	TestModel()
	TestService()
	TestFacade()
	TestCondition()
	TestBrain()
	TestTree()
	Finish()


func TestModel() -> void:
	var _data: Variant = ReadJson("res://Assets/Config/data/places.json")
	Check(_data is Dictionary, "地点表 places.json 可解析")
	var _model = PLACE_MODEL.new()
	Check(_model.Load(_data as Dictionary), "PlaceModel.Load 真实地点表成功")
	Check(_model.Has("inn") and _model.Has("lantern"), "地点种类含 inn 和 lantern")
	Check(not _model.Has("nope"), "未知种类 Has 为假")
	Check(_model.NameOf("inn") == "客栈", "NameOf(inn) = 客栈（实际 %s）" % _model.NameOf("inn"))
	var _variants: Array = _model.VariantsOf("lantern")
	Check(_variants.has("lantern") and _variants.has("streetLamp"),
		"lantern 种类含两个变体（%s）" % str(_variants))
	Check(_model.Matches("inn", "inn") and not _model.Matches("inn", "cottage"),
		"Matches 按变体集合判定")
	Check(_model.KindOfVariant("streetLamp") == "lantern", "KindOfVariant(streetLamp) = lantern")
	Check(_model.KindOfVariant("treePine").is_empty(), "非地点变体 KindOfVariant 为空")
	Check(not PLACE_MODEL.new().Load({}), "缺 kinds 的表 Load 失败")
	Check(not PLACE_MODEL.new().Load({"kinds": []}), "空 kinds 表 Load 失败")


func TestService() -> void:
	service = PLACE_SERVICE.new()
	var _assets := RealAssets.new()
	var _store = WORLD_STORE.new()
	# 夹具：两家客栈 / 茅屋 / 路灯（lantern 的第二个变体）/ 树 / 普通 NPC / 冒充 inn 变体的 NPC
	var _objects: Array = [
		{"id": "inn_a", "type": "prop", "variant": "inn", "name": "客栈", "x": 10, "y": 10},
		{"id": "inn_b", "type": "prop", "variant": "inn", "name": "客栈", "x": 30, "y": 10},
		{"id": "cottage_a", "type": "prop", "variant": "cottage", "name": "茅屋", "x": 12, "y": 12},
		{"id": "lamp_a", "type": "prop", "variant": "streetLamp", "name": "路灯", "x": 14, "y": 10},
		{"id": "tree_a", "type": "prop", "variant": "treePine", "name": "松树", "x": 11, "y": 10},
		{"id": "npc_a", "type": "npc", "variant": "5", "name": "小翠", "x": 10, "y": 11},
		{"id": "npc_fake_inn", "type": "npc", "variant": "inn", "name": "假客栈NPC", "x": 10, "y": 12},
	]
	_store.LoadFrom(_objects)
	Check(service.Setup(_assets, _store), "PlaceService.Setup 成功（真实地点表 + 真物件仓库）")
	var _hit: Dictionary = service.Nearest("inn", Vector2i(11, 10))
	Check(str(_hit.get("id", "")) == "inn_a" and _hit.get("cell", Vector2i(-1, -1)) == Vector2i(10, 10),
		"Nearest(inn) 取最近实例 inn_a（%s）" % str(_hit))
	Check(is_equal_approx(float(_hit.get("dist", -1.0)), 1.0), "Nearest 距离 = 1.0")
	Check(str(_hit.get("kind", "")) == "inn" and str(_hit.get("name", "")) == "客栈",
		"Nearest 结果带 kind 与 name")
	Check(str(service.Nearest("inn", Vector2i(29, 10)).get("id", "")) == "inn_b",
		"Nearest 换起点取到另一家 inn_b")
	var _lamp: Dictionary = service.Nearest("lantern", Vector2i(13, 10))
	Check(str(_lamp.get("id", "")) == "lamp_a" and str(_lamp.get("variant", "")) == "streetLamp",
		"lantern 种类命中 streetLamp 变体")
	Check(str(service.Nearest("inn", Vector2i(10, 12)).get("id", "")) == "inn_a",
		"type=npc 的 inn 变体物件不算地点")
	Check(service.Nearest("temple", Vector2i(11, 10)).is_empty(), "没有庙宇时 Nearest 返回空字典")
	Check(service.Near("inn", Vector2i(11, 10), 1.0), "Near(inn, 1.0) 成立")
	Check(not service.Near("inn", Vector2i(11, 10), 0.5), "Near(inn, 0.5) 不成立")
	Check(not service.Near("temple", Vector2i(11, 10), 999.0), "没有的种类 Near 恒假")
	Check(service.Exists("inn") and not service.Exists("temple"), "Exists 按仓库实例判定")
	Check(not service.Exists("treePine"), "树不是地点种类，Exists 为假")
	var _dists: Dictionary = service.Distances(Vector2i(11, 10))
	Check(is_equal_approx(float(_dists.get("inn", -1.0)), 1.0), "Distances 的 inn = 1.0")
	Check(is_equal_approx(float(_dists.get("cottage", -1.0)), sqrt(5.0)),
		"Distances 的 cottage = √5（实际 %s）" % str(_dists.get("cottage", null)))
	Check(not _dists.has("temple") and not _dists.has("bonfire"), "Distances 只列仓库里有的种类")
	# 索引失效：仓库新增物件后不 Invalidate 仍是旧结果，Invalidate 后能看到新实例
	Check(_store.Add({"id": "inn_c", "type": "prop", "variant": "inn", "name": "客栈", "x": 11, "y": 8}),
		"仓库新增一件 inn_c")
	Check(str(service.Nearest("inn", Vector2i(11, 8)).get("id", "")) == "inn_a",
		"未 Invalidate 时索引仍返回旧结果")
	service.Invalidate()
	var _fresh: Dictionary = service.Nearest("inn", Vector2i(11, 8))
	Check(str(_fresh.get("id", "")) == "inn_c" and is_equal_approx(float(_fresh.get("dist", -1.0)), 0.0),
		"Invalidate 后 Nearest 取到新实例 inn_c")
	# Setup 失败路径
	Check(not PLACE_SERVICE.new().Setup(null, _store), "无 assets 时 Setup 失败")
	Check(not PLACE_SERVICE.new().Setup(_assets, null), "无物件仓库时 Setup 失败")
	var _broken := RealAssets.new()
	_broken.placesOverride = {"kinds": []}
	Check(not PLACE_SERVICE.new().Setup(_broken, _store), "地点表为空时 Setup 失败")


func TestFacade() -> void:
	Check(not PLACE_MGR.IsLive(), "初始门面未挂真实服务")
	Check(PLACE_MGR.Instance is NULL_SERVICE, "初始门面实例是空壳")
	Check(PLACE_MGR.Instance.Nearest("inn", Vector2i(11, 10)).is_empty(), "空壳 Nearest 返回空字典")
	Check(not PLACE_MGR.Instance.Near("inn", Vector2i(11, 10), 999.0), "空壳 Near 恒假")
	Check(not PLACE_MGR.Instance.Exists("inn"), "空壳 Exists 恒假")
	Check((PLACE_MGR.Instance.Distances(Vector2i(11, 10)) as Dictionary).is_empty(),
		"空壳 Distances 返回空表")
	PLACE_MGR.Instance.Invalidate()
	Check(true, "空壳 Invalidate 不崩")
	PLACE_MGR.Bind(service)
	Check(PLACE_MGR.IsLive() and PLACE_MGR.Instance == service, "Bind 后门面指向真实服务")
	Check(str(PLACE_MGR.Instance.Nearest("inn", Vector2i(11, 10)).get("id", "")) == "inn_a",
		"Bind 后 Nearest 经门面可查")
	var _other = PLACE_SERVICE.new()
	PLACE_MGR.Bind(_other)
	PLACE_MGR.Unbind(service)
	Check(PLACE_MGR.IsLive() and PLACE_MGR.Instance == _other, "Unbind 传非当前服务时不解绑")
	PLACE_MGR.Unbind(_other)
	Check(not PLACE_MGR.IsLive() and PLACE_MGR.Instance is NULL_SERVICE, "Unbind 当前服务后回到空壳")
	Check(PLACE_MGR.Instance.Nearest("inn", Vector2i(11, 10)).is_empty(), "解绑后 Nearest 返回空")


func TestCondition() -> void:
	var _cond = PLACE_NEAR.new()
	var _innCtx := {"placeDists": {"inn": 3.0}}
	Check(_cond.Evaluate({"place": "inn", "value": 8}, {}, _innCtx, 1.0), "placeNear：inn 距 3 格 ≤ 8 成立")
	Check(not _cond.Evaluate({"place": "inn", "value": 2}, {}, _innCtx, 1.0), "placeNear：inn 距 3 格 > 2 不成立")
	Check(not _cond.Evaluate({"place": "temple", "value": 8}, {}, _innCtx, 1.0),
		"placeNear：ctx 里没有的种类不成立")
	Check(not _cond.Evaluate({"place": "", "value": 8}, {}, _innCtx, 1.0), "placeNear：空种类判否")
	Check(not _cond.Evaluate({"place": "inn", "value": 8}, {}, {}, 1.0), "placeNear：ctx 无 placeDists 判否")
	Check(not _cond.Evaluate({"place": "inn", "value": 8}, {}, {"placeDists": {}}, 1.0),
		"placeNear：空 placeDists（拔库）判否")
	var _node = NODE_CATALOG.Business("placeNear")
	Check(_node != null and _node.Evaluate({"place": "inn", "value": 8}, {}, _innCtx, 1.0),
		"NodeCatalog 按 id placeNear 派发到同一实现")


func TestBrain() -> void:
	var _world = NPC_WORLD.new()
	_world.PlaceNearest = func(kind: String, from: Vector2i) -> Dictionary:
		return PLACE_MGR.Instance.Nearest(kind, from)
	_world.PlaceStandCell = func(hit: Dictionary, _selfObj: Dictionary) -> Vector2i:
		var _cell: Vector2i = hit.get("cell", Vector2i(-1, -1))
		return _cell + Vector2i(0, 1)
	_world.PlaceDistances = func(from: Vector2i) -> Dictionary:
		return PLACE_MGR.Instance.Distances(from)
	var _brain = NPC_BRAIN.new()
	_brain.Setup(_world)
	PLACE_MGR.Bind(service)
	var _unit := {"cell": Vector2i(11, 10), "obj": {"id": "npc_probe", "type": "npc"}}
	var _use: Vector2i = _brain.NpcActionTarget(_unit, {"action": "useObject", "place": "inn", "duration": [3, 6]})
	Check(_use == Vector2i(10, 11), "useObject place=inn 目标格 = 最近客栈落脚格（实际 %s）" % str(_use))
	var _goto: Vector2i = _brain.NpcActionTarget(_unit, {"action": "goto", "place": "inn", "x": 0, "y": 0})
	Check(_goto == Vector2i(10, 11), "goto 同时带 place 和 x/y 时 place 优先")
	Check(_brain.NpcActionTarget(_unit, {"action": "goto", "x": 5, "y": 6}) == Vector2i(5, 6),
		"goto 不带 place 照旧读 x/y")
	Check(_brain.NpcActionTarget(_unit, {"action": "goto", "place": "temple", "x": 5, "y": 6})
		== Vector2i(-1, -1), "place 查不到时不退回 x/y（给 -1,-1）")
	var _ctx: Dictionary = _brain.NpcCtx(_unit)
	var _pd: Dictionary = _ctx.get("placeDists", {})
	Check(is_equal_approx(float(_pd.get("inn", -1.0)), 1.0),
		"NpcCtx.placeDists 的 inn = 1.0（实际 %s）" % str(_pd.get("inn", null)))
	Check(_pd.has("cottage") and not _pd.has("temple"), "NpcCtx.placeDists 只含仓库有的种类")
	PLACE_MGR.Unbind(service)
	Check(_brain.NpcActionTarget(_unit, {"action": "useObject", "place": "inn"}) == Vector2i(-1, -1),
		"拔库后 place 动作目标格为 -1,-1")
	Check((_brain.NpcCtx(_unit).get("placeDists", {}) as Dictionary).is_empty(),
		"拔库后 NpcCtx.placeDists 为空表")


func TestTree() -> void:
	var _svc = AISERVICE_SCRIPT.new()
	var _assets := RealAssets.new()
	var _module := FakeModule.new()
	_module.assetsRef = _assets
	Check(_svc.Setup(_module), "AIService.Setup 成功（真实情绪/设置/行为图）")
	var _actor := {"uid": "probe:place:1", "name": "npc", "side": "neutral", "ai": "城镇日常Bt",
		"hp": 1.0, "maxHp": 1.0, "personality": "default"}
	var _plain: Dictionary = _svc.ChooseIntent(_actor, {"round": 0, "isDay": true, "isNight": false})
	Check(str(_plain.get("state", "")) == "leafWander",
		"城镇日常Bt：没有 placeDists → 退回闲逛（%s）" % str(_plain.get("state")))
	Check(str((_plain.get("action", {}) as Dictionary).get("action", "")) == "wander",
		"闲逛动作 = wander")
	var _near: Dictionary = _svc.ChooseIntent(_actor,
		{"round": 0, "isDay": true, "isNight": false, "placeDists": {"inn": 3.0}})
	Check(str(_near.get("state", "")) == "leafInnUse",
		"城镇日常Bt：8 格内有客栈 → 客栈歇脚分支（%s）" % str(_near.get("state")))
	var _nearAction: Dictionary = _near.get("action", {})
	Check(str(_nearAction.get("action", "")) == "useObject" and str(_nearAction.get("place", "")) == "inn",
		"歇脚动作 = useObject place=inn（%s）" % str(_nearAction))
	var _far: Dictionary = _svc.ChooseIntent(_actor,
		{"round": 0, "isDay": true, "isNight": false, "placeDists": {"inn": 20.0}})
	Check(str(_far.get("state", "")) == "leafWander", "客栈超过 8 格 → 不歇脚，退回闲逛")
	var _night: Dictionary = _svc.ChooseIntent(_actor,
		{"round": 0, "isDay": false, "isNight": true, "placeDists": {"inn": 1.0}})
	Check(str(_night.get("state", "")) == "leafHome",
		"夜晚分支优先于客栈歇脚（%s）" % str(_night.get("state")))
	# 庙宇 / 楼阁两条白天支线
	var _temple: Dictionary = _svc.ChooseIntent(_actor,
		{"round": 0, "isDay": true, "isNight": false, "placeDists": {"temple": 6.0}})
	Check(str(_temple.get("state", "")) == "leafTempleSit",
		"10 格内有庙宇 → 庙前坐下分支（%s）" % str(_temple.get("state")))
	var _templeAction: Dictionary = _temple.get("action", {})
	Check(str(_templeAction.get("action", "")) == "sit"
		and str(_templeAction.get("place", "")) == "temple",
		"庙宇动作 = sit place=temple（%s）" % str(_templeAction))
	var _tower: Dictionary = _svc.ChooseIntent(_actor,
		{"round": 0, "isDay": true, "isNight": false, "placeDists": {"tower": 6.0}})
	Check(str(_tower.get("state", "")) == "leafTowerWork",
		"8 格内有楼阁 → 上楼阁工作分支（%s）" % str(_tower.get("state")))
	var _towerAction: Dictionary = _tower.get("action", {})
	Check(str(_towerAction.get("action", "")) == "work"
		and str(_towerAction.get("place", "")) == "tower",
		"楼阁动作 = work place=tower（%s）" % str(_towerAction))
	# 支线先后顺序：庙宇优先于客栈，客栈优先于楼阁
	var _order: Dictionary = _svc.ChooseIntent(_actor, {"round": 0, "isDay": true, "isNight": false,
		"placeDists": {"temple": 6.0, "inn": 3.0, "tower": 3.0}})
	Check(str(_order.get("state", "")) == "leafTempleSit",
		"庙 / 客栈 / 楼阁都在附近时先逛庙（%s）" % str(_order.get("state")))


func ReadJson(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func Check(condition: bool, label: String, detail: String = "") -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = "%s: %s" % [label, detail]
		print("  FAIL  %s%s" % [label, "" if detail.is_empty() else "  [" + detail + "]"])


func Finish() -> void:
	print("")
	if not firstFail.is_empty():
		print("first_fail: " + firstFail)
	var _total := passCount + fail
	if fail == 0:
		print("RESULT: ALL PASS (%d/%d)" % [passCount, _total])
		quit(0)
	else:
		print("RESULT: FAIL (%d failed / %d checks)" % [fail, _total])
		quit(1)
