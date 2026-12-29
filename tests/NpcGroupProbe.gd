extends Node

## 组 + NPC 冒烟探针（组库全量落组版）：
##   1) 组库里的组生成时全部落图（组库即配置，不再有 per-map 引用），每个实例成员一件不少
##      （整组必现），全部落在自动盒内（盒子大小 = Gen.GroupBoxSize 按成员算，成员各自随机挑格）；
##   2) 组元素不落路面/水/岩，也不压已占格；
##   3) interaction_service 认得 npc 类型，交互抛 NPC_TALK_REQUESTED，payload 带对话 id；
##   4) 空对象成员（variant/npc 为 null）= 只定种类，落组时同表随机挑一个，一件不少；
##   5) 建筑元素的附加NPC（element.npc）刷在建筑脚印旁（切比雪夫距离 ≤ 1）；
##   6) fixed=true 的组按 def.x/def.y 指定落位：盒区清场（零散随机物件移除，地形抹草），
##      整盒进占用/预约，后续随机流避让；
##   7) 成员级局部定位（三层结构的第三层定位）：元素带 x/y = 组框内局部坐标，落位 =
##      组锚点 + 局部坐标（刚性布局随组走），盒子自动撑到罩住它；不带 x/y 的成员照旧盒内随机；
##      局部坐标互相冲突时宽容降级（被占的退回盒内随机），组不散，不重格。
##   8) 附加NPC可定位：带 npc_x/npc_y 按组框内固定位置刷（没定位仍贴建筑）；固定位压进
##      建筑脚印时宽容降级贴建筑。NPC 行 ai/dialogue，建筑行 scene_id = 覆盖字段：
##      填了抄到物件上（运行时优先于表行），不填物件不带键（读角色/建筑数据）；
##      交互服务对对话覆盖与房间覆盖都认。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/NpcGroupProbe.tscn

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const INTERACTION_SERVICE := preload("res://Assets/Scripts/Adventure/InteractionService.gd")
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const WORLD_NPC_VIEW := preload("res://Assets/Scripts/Adventure/WorldNpcView.gd")
const WORLD_STORE := preload("res://Assets/Scripts/Adventure/WorldObjectStore.gd")
const NPC_BRAIN := preload("res://Assets/Scripts/Adventure/NpcBrain.gd")
const NPC_WORLD := preload("res://Assets/Scripts/Adventure/NpcWorld.gd")
const PLACE_MGR := preload("res://Assets/Scripts/AI/libraries/place/PlaceMgr.gd")

var passCount := 0
var fail := 0


class FakeEvents extends RefCounted:
	var dispatched: Array = []

	func Dispatch(topic: StringName, payload: Variant = null) -> void:
		dispatched.append({"topic": str(topic), "payload": payload})


## 最小物件仓库：rebuild_cover 只用 all()/cell_of()/footprint_at() 三个口。
class FakeStore extends RefCounted:
	var objects: Array = []

	func All() -> Array:
		return objects

	func CellOf(obj: Dictionary) -> Vector2i:
		return Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))

	func FootprintAt(_cell: Vector2i) -> Array:
		return []

	func RemoveAt(cell: Vector2i) -> Dictionary:
		for _i in range(objects.size()):
			var _obj: Dictionary = objects[_i]
			if Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1))) == cell:
				objects.remove_at(_i)
				return _obj
		return {}


## 最小数据门面：宝箱发奖只碰 item/add_item/add_currency/grant_loot 四个口。
class FakeData extends RefCounted:
	var items: Dictionary = {}
	var gold := 0
	var lootCalls: Array = []

	func Item(id: String) -> Dictionary:
		return {"id": id, "name": "物品_" + id}

	func AddItem(id: String, value: int) -> void:
		items[id] = int(items.get(id, 0)) + value

	func AddCurrency(type: String, value: int) -> void:
		if type == "gold":
			gold += value

	func NextRequestId(_domain: String) -> String:
		return "probe-req"

	func AddCurrencyAsync(type: String, value: int, _reqId: String) -> Dictionary:
		AddCurrency(type, value)
		return {"ok": true}

	func AddItemAsync(id: String, value: int, _bagIndex: int, _reqId: String) -> Dictionary:
		AddItem(id, value)
		return {"ok": true}

	func GrantLoot(key: String, count: int) -> Array:
		lootCalls.append([key, count])
		return [{"name": "表掉落"}]


func _ready() -> void:
	call_deferred("Run")


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		print("PROBE %s FAIL" % label)


func Run() -> void:
	var _groupId := CheckGroupsData()
	var _map := GenerateWithGroups(_groupId)
	if not _map.is_empty():
		if not _groupId.is_empty():
			CheckGroupObjects(_map, _groupId)
		CheckGroupMonster(_map)
	CheckNpcInteraction()
	CheckNullMembers()
	CheckAttachNpc()
	CheckAttachLocalAndOverrides()
	await CheckChestRewardOverride()
	CheckFixedGroup()
	CheckLocalMembers()
	CheckHomeCell()
	CheckEnterBuilding()
	CheckBuildingMessagesToHud()
	CheckPlaceLibrary()
	print("PROBE npc_group done pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


# —— 1) 数据表与组库（内容无关：样例可被用户删改，取第一个组测）——

func CheckGroupsData() -> String:
	var _groups := GEN.LoadGroups()
	Check(_groups.size() >= 1, "组库读出 %d 组" % _groups.size())
	# 组库内容归用户：取第一个带成员的组做落位检查；全是空组就跳过（硬编码测试组另有检查）。
	var _groupId := ""
	for _raw in _groups:
		if _raw is Dictionary and not ((_raw as Dictionary).get("elements", []) as Array).is_empty():
			_groupId = str((_raw as Dictionary).get("id", ""))
			break
	if _groupId.is_empty():
		Check(true, "组库没有带成员的组，跳过组库落位检查")
	else:
		Check(true, "组库首个带成员的组：%s" % _groupId)
	var _npcs := GEN.LoadNpcs()
	Check(_npcs.size() >= 3, "NPC 表读出 %d 行" % _npcs.size())
	var _row: Dictionary = GEN.NpcOf(_npcs, "1")
	Check(not _row.is_empty() and not str(_row.get("dialogue", "")).is_empty(),
		"NPC 行带对话 id")
	# 盒子自动尺寸单测（纯函数，虚数据，不依赖样例库）：装得越多盒越大，正方形。
	Check(GEN.GroupBoxSize({}).x == 2, "空组 → 盒子 2×2")
	Check(GEN.GroupBoxSize({"elements": [{"kind": "npc", "npc": "a"}]}).x == 2,
		"1 NPC → 盒子 2×2")
	Check(GEN.GroupBoxSize({"elements": [{"kind": "monster", "enemy": "a"}]}).x == 2,
		"1 怪 → 盒子 2×2")
	var _four := []
	for _i in range(4):
		_four.append({"kind": "npc", "npc": "a"})
	var _nine := []
	for _i in range(9):
		_nine.append({"kind": "npc", "npc": "a"})
	Check(GEN.GroupBoxSize({"elements": _four}).x == 3, "4 NPC → 盒子 3×3")
	Check(GEN.GroupBoxSize({"elements": _nine}).x == 4, "9 NPC → 盒子 4×4")
	# 无 shapes 表时建筑按 1+3 格估整块画格（编辑器/探针口径；生成器传真表算得更准）。
	Check(GEN.GroupBoxSize({"elements": [
		{"kind": "building", "variant": "x"}, {"kind": "npc", "npc": "a"}]}).x == 3,
		"1 建筑(估 4 格)+1 NPC → 盒子 3×3")
	var _fivePlain := []
	var _fiveAttach := []
	for _i in range(5):
		_fivePlain.append({"kind": "building", "variant": "x"})
		_fiveAttach.append({"kind": "building", "variant": "x", "npc": "a"})
	Check(GEN.GroupBoxSize({"elements": _fivePlain}).x == 6, "5 建筑（估 4 格）→ 盒子 6×6")
	Check(GEN.GroupBoxSize({"elements": _fiveAttach}).x == 7,
		"建筑带附加NPC多占一格（5×(1+3+1) → 盒子 7×7）")
	return _groupId


# —— 2) 生成含组的地图 ——

## 组随模板传：探针把样例库当这张图的组传进 options（生成器不再自己读 groups.json）。
## 地图取 384²：样例组 grp_test_npc 钉在 (115,295)，96² 的图装不下会在范围检查里整组跳过。
## 另挂一个自带的固定怪组：验证"组内刷怪 + 成员局部坐标"。
func GenerateWithGroups(_groupId: String) -> Dictionary:
	var _groups: Array = GEN.LoadGroups().duplicate(true)
	_groups.append({
		"id": "grpProbeMonster", "name": "探针怪组", "fixed": true, "x": 200, "y": 200,
		"elements": [{"kind": "monster", "enemy": "白泽", "level": 3, "x": 1, "y": 1}],
	})
	var _options := {
		"width": 384, "height": 384, "players": 2, "seed": 20261111,
		"water": 0.12, "rock": 0.08, "forest": 0.16, "sea": 0.0,
		"groups": _groups,
	}
	var _map: Dictionary = GEN.Generate(_options)
	Check(not _map.is_empty(), "组库全量参与时地图可生成")
	return _map


## 组内怪物：固定组 + 成员局部坐标 → 按 enemy_id/level 落 1 只，位置 = 锚点 + 局部坐标。
func CheckGroupMonster(map: Dictionary) -> void:
	var _found: Dictionary = {}
	for _raw in map.get("objects", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("group", "")) == "grpProbeMonster":
			_found = _raw
			break
	Check(not _found.is_empty(), "组内怪物已刷出")
	if _found.is_empty():
		return
	Check(str(_found.get("type", "")) == "monster", "组怪类型 = monster")
	Check(str(_found.get("enemyId", "")) == "白泽", "组怪 enemy_id 写对")
	Check(int(_found.get("level", 0)) == 3, "组怪等级写对（3）")
	Check(int(_found.get("x", -1)) == 201 and int(_found.get("y", -1)) == 201,
		"组怪按局部坐标落位（200+1, 200+1）")


func CheckGroupObjects(map: Dictionary, groupId: String) -> void:
	var _objects: Array = map.get("objects", [])
	var _tiles: Array = map.get("tiles", [])
	var _npcs := GEN.LoadNpcs()
	var _def: Dictionary = GEN.GroupOf(GEN.LoadGroups(), groupId)
	var _members: Array = _def.get("elements", [])
	var _npcObjs: Array = []
	var _groupObjs: Array = []
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) == "npc":
			_npcObjs.append(_obj)
		if not str(_obj.get("group", "")).is_empty():
			_groupObjs.append(_obj)
	Check(not _groupObjs.is_empty(), "组物件 %d 件" % _groupObjs.size())
	var _byAnchor: Dictionary = InstancesByAnchor(_groupObjs, groupId)
	Check(_byAnchor.size() == 1, "组实例 %d 个（组库全量各落 1 处）" % _byAnchor.size())
	var _box: Vector2i = GEN.GroupBoxSize(_def, GEN.INTERACT_SHAPES.LoadShapes())
	var _boxW := _box.x
	var _boxH := _box.y
	# 落图件数 = 成员数 + 建筑附加NPC数（附加NPC不是独立成员，但会和建筑一起刷）。
	var _expected := _members.size()
	for _raw in _members:
		if _raw is Dictionary and str((_raw as Dictionary).get("kind", "")) == "building" \
				and not str((_raw as Dictionary).get("npc", "")).is_empty():
			_expected += 1
	var _complete := true
	var _inBox := true
	for _key in _byAnchor.keys():
		var _entry: Dictionary = _byAnchor[_key]
		if (_entry.get("cells", []) as Array).size() != _expected:
			_complete = false
		var _anchor: Vector2i = _entry.get("anchor", Vector2i(-1, -1))
		for _rawCell in _entry.get("cells", []):
			var _rel: Vector2i = (_rawCell as Vector2i) - _anchor
			if _rel.x < 0 or _rel.y < 0 or _rel.x >= _boxW or _rel.y >= _boxH:
				_inBox = false
	Check(_complete, "每个实例成员齐全（%d 件/组，一件不少）" % _expected)
	Check(_inBox, "成员全部落在自动盒内（尺寸按成员算：%d×%d）" % [_boxW, _boxH])
	var _badNpc := 0
	for _raw in _npcObjs:
		var _obj: Dictionary = _raw
		var _npcRow: Dictionary = GEN.NpcOf(_npcs, str(_obj.get("variant", "")))
		if _npcRow.is_empty() or str(_obj.get("portrait", "")).is_empty() \
				or str(_npcRow.get("dialogue", "")).is_empty():
			_badNpc += 1
	Check(_badNpc == 0, "NPC 物件都能回 NPC 表（立绘/对话齐全）")
	var _badCell := 0
	for _raw in _groupObjs:
		var _obj: Dictionary = _raw
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _cell.x <= 0 or _cell.y <= 0 or _cell.y >= _tiles.size() or _cell.x >= (_tiles[0] as Array).size():
			_badCell += 1
			continue
		var _terrain := int(_tiles[_cell.y][_cell.x])
		if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.ROCK \
				or _terrain == ADVENTURE_MODEL_DEFINE.LAVA or IsPath(_terrain):
			_badCell += 1
	Check(_badCell == 0, "组元素都落在合法地格（%d 个坏格）" % _badCell)
	# 组元素上写死的 AI / 对话覆盖：生成时抄到对应 NPC 物件上（测试组就是用这条挂数据）。
	var _missingOverride := 0
	for _raw in _members:
		if not (_raw is Dictionary):
			continue
		var _element: Dictionary = _raw
		var _wantAi := str(_element.get("ai", _element.get("npc_ai", "")))
		var _wantDialogue := str(_element.get("dialogue", _element.get("npc_dialogue", "")))
		if _wantAi.is_empty() and _wantDialogue.is_empty():
			continue
		var _key := str(_element.get("npc", ""))
		var _matched := false
		for _rawObj in _groupObjs:
			var _obj: Dictionary = _rawObj
			if str(_obj.get("variant", "")) != _key:
				continue
			if str(_obj.get("ai", "")) == _wantAi and str(_obj.get("dialogue", "")) == _wantDialogue:
				_matched = true
				break
		if not _matched:
			_missingOverride += 1
	Check(_missingOverride == 0, "组元素写死的 AI/对话抄到物件上（%d 个没抄到）" % _missingOverride)


func IsPath(terrain: int) -> bool:
	return terrain >= ADVENTURE_MODEL_DEFINE.ROAD and terrain <= ADVENTURE_MODEL_DEFINE.BRIDGE


## 按组 id 把物件归到组实例（group_anchor）；cells 收各成员的绝对格。
func InstancesByAnchor(objs: Array, groupId: String) -> Dictionary:
	var _byAnchor: Dictionary = {}
	for _raw in objs:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("group", "")) != groupId:
			continue
		var _anchorRaw: Variant = _obj.get("groupAnchor", null)
		if not (_anchorRaw is Array) or (_anchorRaw as Array).size() != 2:
			continue
		var _anchor := Vector2i(int((_anchorRaw as Array)[0]), int((_anchorRaw as Array)[1]))
		var _key := "%d,%d" % [_anchor.x, _anchor.y]
		if not _byAnchor.has(_key):
			_byAnchor[_key] = {"anchor": _anchor, "cells": []}
		(_byAnchor[_key]["cells"] as Array).append(
			Vector2i(int(_obj.get("x", 0)), int(_obj.get("y", 0))))
	return _byAnchor


# —— 3) NPC 交互 ——

func CheckNpcInteraction() -> void:
	var _service = INTERACTION_SERVICE.new()
	var _events := FakeEvents.new()
	var _store := FakeStore.new()
	var _notified: Array = []
	_service.Setup(_store, _events, null,
		func(line: String) -> void: _notified.append(line),
		func(_cell: Vector2i) -> bool: return true)
	var _obj := {"id": "npc0", "type": "npc", "variant": "1",
		"name": "行脚商人", "x": 5, "y": 5}
	_store.objects = [_obj]
	_service.RebuildCover()
	Check(_service.HandlesObject(_obj), "交互服务认得 npc 类型")
	Check(not _service.ObjectAt(Vector2i(5, 5)).is_empty(), "NPC 所在格可点击命中")
	Check(_service.Interact(_obj, Vector2i(5, 4)), "相邻一格可触发 NPC 交互")
	Check(_events.dispatched.size() == 1, "NPC 交互只抛一次事件")
	if _events.dispatched.size() == 1:
		var _payload: Dictionary = (_events.dispatched[0] as Dictionary).get("payload", {})
		Check(str((_events.dispatched[0] as Dictionary).get("topic", "")) == "npc.talkRequested",
			"事件名是 npc.talkRequested")
		Check(str(_payload.get("dialogue", "")) == "npc1", "payload 带对话 id npc1")
		Check(str(_payload.get("npcId", "")) == "1", "payload 带 npc_id")
		Check(str(_payload.get("ai", "")) == "城镇日常Bt"
			and str(_payload.get("quest", ""))
				== str((INTERACTION_SERVICE.TEST_TALK_BINDINGS.get("1", {}) as Dictionary).get("quest", "")),
			"AI 走 NPC 表，任务走写死的测试绑定（表里没有 quest）")
	# 没配交互点的 NPC 也要认 E：范围更新后按一次键应直接触发同一段对话。
	_service.UpdateHeroCell(Vector2i(5, 4), true)
	# update_hero_cell 自己会发 range_entered，先清掉再数 E 的对话事件。
	_events.dispatched.clear()
	var _eOk: bool = _service.TryInteractKey(Vector2i(5, 4))
	Check(_eOk and _events.dispatched.size() == 1,
		"E 键可交互相邻 NPC（没配交互点也认）")
	var _ghost := {"id": "npcX", "type": "npc", "variant": "npcMissing", "name": "幽灵", "x": 1, "y": 1}
	_store.objects.append(_ghost)
	_service.RebuildCover()
	var _beforeNotified := _notified.size()
	Check(_service.Interact(_ghost, Vector2i(1, 1)) and _notified.size() == _beforeNotified + 1,
		"表里没有的 NPC 只发提示不崩")
	# 物件带对话/AI/任务覆盖（组元素写死的）→ 优先于 NPC 表该行；没带的回落读表。
	var _override := {"id": "npc2", "type": "npc", "variant": "1",
		"name": "行脚商人", "x": 8, "y": 8,
		"dialogue": "npc2", "ai": "城镇日常Bt", "quest": "1"}
	_store.objects = [_obj, _override, _ghost]
	_service.RebuildCover()
	_events.dispatched.clear()
	Check(_service.Interact(_override, Vector2i(8, 7)), "带对话覆盖的 NPC 可交互")
	if _events.dispatched.size() == 1:
		var _overridePayload: Dictionary = (_events.dispatched[0] as Dictionary).get("payload", {})
		Check(str(_overridePayload.get("dialogue", "")) == "npc2",
			"物件对话覆盖优先于 NPC 表行（npc_2）")
		Check(str(_overridePayload.get("ai", "")) == "城镇日常Bt"
			and str(_overridePayload.get("quest", "")) == "1",
			"物件 AI/任务覆盖随事件带出去（组元素写死的值）")
	# 建筑：物件带房间定义（组编辑器附加的）→ 直接抛进房间事件，不走建筑数据。
	_events.dispatched.clear()
	var _roomObj := {"id": "prop1", "type": "prop", "variant": "watchtower",
		"name": "岗楼", "x": 12, "y": 12,
		"sceneId": "res://Assets/Resources/Scene/Room/RoomDefault.tscn"}
	_store.objects.append(_roomObj)
	_service.RebuildCover()
	Check(_service.Interact(_roomObj, Vector2i(12, 11)), "带房间定义的建筑可交互")
	if _events.dispatched.size() == 1:
		var _roomPayload: Dictionary = (_events.dispatched[0] as Dictionary).get("payload", {})
		Check(str((_events.dispatched[0] as Dictionary).get("topic", "")) == "room.enterRequested"
			and str(_roomPayload.get("scenePath", "")).ends_with("RoomDefault.tscn")
			and str(_roomPayload.get("kind", "")) == "scene",
			"物件房间覆盖 → 直接抛进房间事件（scene）")
	# 没带覆盖键的建筑 → 走建筑数据；这里数据行没配场景 → 提示不崩（交互照常受理）。
	var _plainRoom := {"id": "prop2", "type": "prop", "variant": "watchtower",
		"name": "岗楼", "x": 15, "y": 15}
	_store.objects.append(_plainRoom)
	_service.RebuildCover()
	_events.dispatched.clear()
	Check(_service.Interact(_plainRoom, Vector2i(15, 14)) and _events.dispatched.is_empty(),
		"没带房间覆盖的建筑读建筑数据（没配就只提示）")
	# 进屋隐藏的 NPC 不参与点击/范围/E 键/直接交互。
	var _hiddenNpc := {"id": "npcHide", "type": "npc", "variant": "1",
		"name": "行脚商人", "x": 18, "y": 5}
	_store.objects = [_hiddenNpc]
	_service.SetNpcHiddenCheck(func(obj: Dictionary) -> bool:
		return str(obj.get("id", "")) == "npcHide")
	_service.RebuildCover()
	_service.UpdateHeroCell(Vector2i(18, 4), false)
	Check(_service.ObjectAt(Vector2i(18, 5)).is_empty(), "进屋的 NPC 点击命中为空")
	Check(not (_service.get("inRange") as Dictionary).has("npcHide"), "进屋的 NPC 不进交互范围表")
	_events.dispatched.clear()
	Check(not _service.TryInteractKey(Vector2i(18, 4)), "进屋的 NPC 按 E 不交互")
	Check(not _service.Interact(_hiddenNpc, Vector2i(18, 4), "key") and _events.dispatched.is_empty(),
		"进屋的 NPC 直接交互被拒（hidden）")
	# 出屋显形后恢复正常交互。
	_service.SetNpcHiddenCheck(func(_obj: Dictionary) -> bool: return false)
	_service.RebuildCover()
	_service.UpdateHeroCell(Vector2i(18, 4), false)
	Check(not _service.ObjectAt(Vector2i(18, 5)).is_empty(), "出屋显形后 NPC 点击命中恢复")
	_events.dispatched.clear()
	Check(_service.TryInteractKey(Vector2i(18, 4)) and _events.dispatched.size() == 1,
		"出屋显形后按 E 恢复交互")


# —— 3b) 宝箱奖励覆盖：物件带 params.rewards → 直接发奖；没带 → 读宝箱表（表里无配置则不开） ——

func CheckChestRewardOverride() -> void:
	var _service = INTERACTION_SERVICE.new()
	var _events := FakeEvents.new()
	var _store := FakeStore.new()
	var _data := FakeData.new()
	var _notified: Array = []
	_service.Setup(_store, _events, _data,
		func(line: String) -> void: _notified.append(line),
		func(_cell: Vector2i) -> bool: return true)
	var _chest := {"id": "chest1", "type": "chest", "name": "宝箱", "x": 4, "y": 4,
		"params": {"rewards": [
			{"Type": "Item", "Id": "matWood", "Value": 3},
			{"Type": "gold", "Value": 10},
		]}}
	_store.objects = [_chest]
	_service.RebuildCover()
	Check(_service.Interact(_chest, Vector2i(4, 3)), "带奖励覆盖的宝箱可交互")
	# 奖励经 call_deferred(DispatchRewardAsync) 异步派发，等两帧落账后再核账
	await get_tree().process_frame
	await get_tree().process_frame
	Check(int(_data.items.get("matWood", 0)) == 3 and _data.gold == 10,
		"params.rewards 直接发奖（物品×3 + 金币10）")
	Check(_data.lootCalls.is_empty(), "有奖励覆盖时不读宝箱表掉落")
	Check(_store.objects.is_empty(), "开箱后物件移除")
	# 没带奖励覆盖且没有可读宝箱表：提示且不消耗物件（宝箱产出由宝箱表 outputs 驱动）。
	var _plain := {"id": "chest2", "type": "chest", "name": "宝箱", "x": 6, "y": 6}
	_store.objects = [_plain]
	_service.RebuildCover()
	Check(not _service.Interact(_plain, Vector2i(6, 5)), "无产出配置的宝箱不开启")
	Check(_store.objects.size() == 1, "开箱失败不消耗物件")


# —— 4) 空对象成员（任意·生成时随机）——

## 成员只定种类不定对象（variant/npc 为 null）：落组时同表随机挑一个，一件不少。
## 直接喂 _place_group_instance 虚数据，不写组库文件。
func CheckNullMembers() -> void:
	var _box := GEN.GroupBoxSize({"elements": [
		{"kind": "building", "variant": ""}, {"kind": "npc", "npc": ""}]})
	Check(_box.x == 3, "空对象成员也估占地（1建筑估4格+1NPC → 盒子3×3）")
	var _size := 24
	var _tiles: Array = []
	for _y in range(_size):
		var _row: Array = []
		for _x in range(_size):
			_row.append(ADVENTURE_MODEL_DEFINE.GRASS)
		_tiles.append(_row)
	var _rng := RandomNumberGenerator.new()
	_rng.seed = 4242
	var _objects: Array = []
	var _def := {
		"id": "probeNullGroup",
		"elements": [
			{"kind": "building", "variant": ""},
			{"kind": "npc", "npc": ""},
		],
	}
	var _ok := GEN.PlaceGroupInstance(_tiles, _size, _size, _objects, {}, {}, {},
		{}, _rng, _def, GEN.LoadNpcs())
	Check(_ok, "空对象成员的组可整组落位")
	Check(_objects.size() == 2, "空对象成员一件不少（落了 %d 件）" % _objects.size())
	if _objects.size() == 2:
		var _prop: Dictionary = _objects[0]
		var _npcObj: Dictionary = _objects[1]
		Check(str(_prop.get("type", "")) == "prop"
			and not str(_prop.get("variant", "")).is_empty(),
			"任意建筑落成了具体景物（%s）" % str(_prop.get("variant", "")))
		var _npcs := GEN.LoadNpcs()
		Check(str(_npcObj.get("type", "")) == "npc"
			and not GEN.NpcOf(_npcs, str(_npcObj.get("variant", ""))).is_empty()
			and not str(_npcObj.get("portrait", "")).is_empty(),
			"任意NPC落成了表里的人（%s，立绘齐全）" % str(_npcObj.get("variant", "")))
		var _badTag := 0
		for _raw in _objects:
			var _obj: Dictionary = _raw
			if str(_obj.get("group", "")) != "probeNullGroup":
				_badTag += 1
		Check(_badTag == 0, "随机成员也带组标记")


# —— 5) 附加NPC：建筑旁刷 ——

## 建筑元素带 npc 字段 = 附加NPC：落完建筑后贴着脚印找位（切比雪夫距离 ≤ 1）。
## 全草地小图直喂 _place_group_instance，不写组库文件。
func CheckAttachNpc() -> void:
	var _size := 16
	var _tiles: Array = []
	for _y in range(_size):
		var _row: Array = []
		for _x in range(_size):
			_row.append(ADVENTURE_MODEL_DEFINE.GRASS)
		_tiles.append(_row)
	var _rng := RandomNumberGenerator.new()
	_rng.seed = 777
	var _objects: Array = []
	var _def := {
		"id": "probeAttachGroup",
		"elements": [
			{"kind": "building", "variant": "watchtower", "npc": "1"},
			{"kind": "npc", "npc": "3"},
		],
	}
	# 附加NPC贴脚印判距用的是 shapes 真表（空表 = 无占地偏移，贴墙判不成立）。
	var _shapes := GEN.INTERACT_SHAPES.LoadShapes()
	var _ok := GEN.PlaceGroupInstance(_tiles, _size, _size, _objects, {}, {}, {},
		_shapes, _rng, _def, GEN.LoadNpcs())
	Check(_ok, "带附加NPC的组可整组落位")
	var _building := {}
	var _attach := {}
	var _standalone := 0
	for _raw in _objects:
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) == "prop":
			_building = _obj
		elif str(_obj.get("variant", "")) == "1":
			_attach = _obj
		elif str(_obj.get("variant", "")) == "3":
			_standalone += 1
	Check(not _building.is_empty() and not _attach.is_empty(), "建筑与附加NPC都落了")
	Check(_standalone == 1, "独立NPC行照常落")
	if not _building.is_empty() and not _attach.is_empty():
		var _b := Vector2i(int(_building.get("x", -9)), int(_building.get("y", -9)))
		var _a := Vector2i(int(_attach.get("x", -9)), int(_attach.get("y", -9)))
		var _near := false
		for _rawOff in GEN.ShapeOffsets("prop:watchtower", _shapes):
			var _part: Vector2i = _b + (_rawOff as Vector2i)
			if maxi(absi(_a.x - _part.x), absi(_a.y - _part.y)) <= 1:
				_near = true
				break
		Check(_near, "附加NPC紧贴建筑脚印（任一脚印格切比雪夫距离 ≤ 1）")
		Check(not _building.has("sceneId"), "建筑没定义房间 → 物件不带 scene_id（读建筑数据）")
		# 建筑模型 npcs 字段的实例副本：只放这栋楼绑定的附加 NPC。
		var _boundList: Variant = _building.get("npcs", null)
		Check(_boundList is Array and (_boundList as Array).size() == 1
			and str((_boundList as Array)[0]) == "1",
			"建筑实例 npcs 绑定名单只收这栋楼的附加 NPC（%s）" % str(_boundList))
		Check(not _building.has("insideNpcs"), "建筑实例初始不带在屋名单")
		# 附加NPC 物件记下绑定建筑锚点格（运行时按它取家格）。
		var _bound: Variant = _attach.get("homeBuilding", null)
		Check(_bound is Array and (_bound as Array).size() == 2
			and int((_bound as Array)[0]) == _b.x and int((_bound as Array)[1]) == _b.y,
			"附加NPC物件记下绑定建筑锚点格")
		# 独立NPC成员不记绑定建筑（家=出生格）。
		var _plainStandalone := true
		for _raw5 in _objects:
			var _obj5: Dictionary = _raw5
			if str(_obj5.get("variant", "")) == "3" and _obj5.has("homeBuilding"):
				_plainStandalone = false
		Check(_plainStandalone, "独立NPC成员不记绑定建筑（家=出生格）")


# —— 5b) 附加NPC定位 + AI/事件/房间覆盖 ——

## 附加NPC带 npc_x/npc_y（组框内局部坐标）：按组点+局部坐标固定位置刷（不贴建筑）；
## 固定位压进建筑脚印（数据冲突）→ 宽容降级贴建筑。NPC 行 ai/dialogue，建筑行 scene_id：
## 元素上填了才抄到物件上（运行时覆盖表行），不填物件不带键（读角色/建筑数据）。
func CheckAttachLocalAndOverrides() -> void:
	var _shapes := GEN.INTERACT_SHAPES.LoadShapes()
	var _box := GEN.GroupBoxSize({"elements": [
		{"kind": "building", "variant": "watchtower", "npc": "1",
			"npcX": 6, "npcY": 0}]}, _shapes)
	Check(_box.x >= 7, "附加NPC定位撑盒（≥7，实测 %d）" % _box.x)
	var _size := 16
	var _tiles: Array = []
	for _y in range(_size):
		var _row: Array = []
		for _x in range(_size):
			_row.append(ADVENTURE_MODEL_DEFINE.GRASS)
		_tiles.append(_row)
	var _rng := RandomNumberGenerator.new()
	_rng.seed = 888
	var _objects: Array = []
	var _def := {
		"id": "probeAttachLocalGroup",
		"elements": [
			{"kind": "building", "variant": "watchtower", "npc": "1",
				"npcX": 6, "npcY": 0},
			{"kind": "npc", "npc": "3", "ai": "enemyMelee", "dialogue": "npc2"},
		],
	}
	var _ok := GEN.PlaceGroupInstance(_tiles, _size, _size, _objects, {}, {}, {},
		_shapes, _rng, _def, GEN.LoadNpcs())
	Check(_ok, "带定位附加NPC的组可整组落位")
	var _anchor := Vector2i(-9, -9)
	var _attach := Vector2i(-9, -9)
	var _overrideNpc: Dictionary = {}
	for _raw in _objects:
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) == "prop":
			_anchor = Vector2i(int((_obj.get("groupAnchor", [0, 0]) as Array)[0]),
				int((_obj.get("groupAnchor", [0, 0]) as Array)[1]))
		elif str(_obj.get("variant", "")) == "1":
			_attach = Vector2i(int(_obj.get("x", -9)), int(_obj.get("y", -9)))
		elif str(_obj.get("variant", "")) == "3":
			_overrideNpc = _obj
	Check(_attach.x >= 0 and _anchor.x >= 0, "建筑与定位附加NPC都落了")
	if _attach.x >= 0 and _anchor.x >= 0:
		Check(_attach == _anchor + Vector2i(6, 0),
			"附加NPC按组框内固定位置刷（组点+局部(6,0)）")
	Check(str(_overrideNpc.get("ai", "")) == "enemyMelee"
		and str(_overrideNpc.get("dialogue", "")) == "npc2",
		"NPC 行附加的 AI/事件抄到物件上（覆盖角色数据）")
	# NPC 行没填 AI/事件 → 物件不带键（本组建筑旁那路附加NPC就是没填的实例）。
	var _plainNpc := true
	for _raw2 in _objects:
		var _obj2: Dictionary = _raw2
		if str(_obj2.get("variant", "")) == "1" \
				and (_obj2.has("ai") or _obj2.has("dialogue")):
			_plainNpc = false
	Check(_plainNpc, "没附加 AI/事件的 NPC 物件不带覆盖键")
	# 建筑行定义进入房间 → scene_id 抄到物件上。
	_rng.seed = 890
	var _objects3: Array = []
	var _def3 := {
		"id": "probeRoomGroup",
		"elements": [
			{"kind": "building", "variant": "watchtower",
				"sceneId": "res://Assets/Resources/Scene/Room/RoomDefault.tscn"},
		],
	}
	var _ok3 := GEN.PlaceGroupInstance(_tiles, _size, _size, _objects3, {}, {}, {},
		_shapes, _rng, _def3, GEN.LoadNpcs())
	Check(_ok3, "带房间定义的组可整组落位")
	var _roomProp: Dictionary = {}
	for _raw3 in _objects3:
		if str((_raw3 as Dictionary).get("type", "")) == "prop":
			_roomProp = _raw3
	Check(str(_roomProp.get("sceneId", "")).ends_with("RoomDefault.tscn"),
		"建筑行房间抄到物件上（覆盖建筑数据）")
	# 附加NPC固定位压进建筑脚印（数据冲突）→ 宽容降级贴建筑，不整组跳过。
	_rng.seed = 889
	var _objects2: Array = []
	var _def2 := {
		"id": "probeAttachClashGroup",
		"elements": [
			{"kind": "building", "variant": "watchtower", "npc": "1",
				"x": 0, "y": 0, "npcX": 0, "npcY": 0},
		],
	}
	var _ok2 := GEN.PlaceGroupInstance(_tiles, _size, _size, _objects2, {}, {}, {},
		_shapes, _rng, _def2, GEN.LoadNpcs())
	Check(_ok2, "附加固定位与建筑脚印冲突时组仍落位")
	var _b2 := Vector2i(-9, -9)
	var _a2 := Vector2i(-9, -9)
	var _clashProp: Dictionary = {}
	for _raw4 in _objects2:
		var _obj4: Dictionary = _raw4
		if str(_obj4.get("type", "")) == "prop":
			_b2 = Vector2i(int(_obj4.get("x", -9)), int(_obj4.get("y", -9)))
			_clashProp = _obj4
		elif str(_obj4.get("variant", "")) == "1":
			_a2 = Vector2i(int(_obj4.get("x", -9)), int(_obj4.get("y", -9)))
	Check(not _clashProp.has("sceneId"), "建筑没定义房间就不带键（冲突组实例）")
	if _b2.x >= 0 and _a2.x >= 0:
		var _near2 := false
		for _rawOff in GEN.ShapeOffsets("prop:watchtower", _shapes):
			var _part: Vector2i = _b2 + (_rawOff as Vector2i)
			if maxi(absi(_a2.x - _part.x), absi(_a2.y - _part.y)) <= 1:
				_near2 = true
				break
		Check(_near2 and _a2 != _b2, "冲突时附加NPC降级贴建筑（不落在脚印上）")


# —— 6) 固定位置：指定落点 + 清场 + 避让 ——

## fixed=true 的组按 def.x/def.y 指定落位：盒区清场（零散随机物件移除，地形抹草，
## 占用/预约释放），落组，整盒进占用/预约——后续随机流查重过不去。
func CheckFixedGroup() -> void:
	var _size := 30
	var _tiles: Array = []
	for _y in range(_size):
		var _row: Array = []
		for _x in range(_size):
			_row.append(ADVENTURE_MODEL_DEFINE.GRASS)
		_tiles.append(_row)
	# 固定点上摆一片水，压一棵树，占一个 occupied/reserved：清场必须全抹掉。
	_tiles[10][12] = ADVENTURE_MODEL_DEFINE.WATER
	var _objects: Array = [
		{"id": "tree1", "type": "prop", "variant": "tree", "x": 13, "y": 11},
		{"id": "treeFar", "type": "prop", "variant": "tree", "x": 26, "y": 26},
	]
	var _occupied := {Vector2i(13, 11): "tree1"}
	var _reserved := {Vector2i(12, 10): "junk"}
	var _rng := RandomNumberGenerator.new()
	_rng.seed = 99
	var _def := {
		"id": "probeFixedGroup",
		"fixed": true, "x": 12, "y": 10,
		"elements": [
			{"kind": "building", "variant": "watchtower", "x": 0, "y": 0},
			{"kind": "npc", "npc": "1", "x": 1, "y": 1},
		],
	}
	var _box := GEN.GroupBoxSize(_def, {})
	var _ok := GEN.PlaceFixedGroup(_tiles, _size, _size, _objects, _occupied, _reserved, {},
		{}, _rng, _def, GEN.LoadNpcs())
	Check(_ok, "固定位置组按 X/Y 落位（%d,%d）" % [int(_def.get("x", 0)), int(_def.get("y", 0))])
	var _inBox := true
	var _groupCount := 0
	for _raw in _objects:
		var _obj: Dictionary = _raw
		if str(_obj.get("group", "")) != "probeFixedGroup":
			continue
		_groupCount += 1
		var _rel := Vector2i(int(_obj.get("x", -9)), int(_obj.get("y", -9))) - Vector2i(12, 10)
		if _rel.x < 0 or _rel.y < 0 or _rel.x >= _box.x or _rel.y >= _box.y:
			_inBox = false
	Check(_groupCount == 2, "固定组成员齐全（%d 件）" % _groupCount)
	Check(_inBox, "成员全部落在指定盒内（%d×%d @ %d,%d）" % [_box.x, _box.y, 12, 10])
	# 成员带局部坐标：固定组里按（组点 + 局部坐标）精确落位，第三层定位闭环。
	var _at := {}
	for _raw in _objects:
		var _obj: Dictionary = _raw
		if str(_obj.get("group", "")) == "probeFixedGroup":
			_at[str(_obj.get("variant", ""))] = Vector2i(int(_obj.get("x", -9)), int(_obj.get("y", -9)))
	Check(_at.get("watchtower", Vector2i(-9, -9)) == Vector2i(12, 10),
		"固定组+局部坐标：建筑精确落在组点（12,10）")
	Check(_at.get("1", Vector2i(-9, -9)) == Vector2i(13, 11),
		"固定组+局部坐标：NPC 精确落在组点+(1,1)")
	Check(_tiles[10][12] == ADVENTURE_MODEL_DEFINE.GRASS, "盒内的水被抹成草地")
	var _ids := {}
	for _raw in _objects:
		_ids[str((_raw as Dictionary).get("id", ""))] = true
	Check(not _ids.has("tree1") and _ids.has("treeFar"), "盒内随机物件被清场移除，盒外不受影响")
	# 清场后组会重新占用部分格子，所以查「旧物件的占用/预约引用不再悬挂」，不是格子必须为空。
	var _staleRef := false
	for _key in _occupied.keys():
		if str(_occupied[_key]) == "tree1":
			_staleRef = true
	for _key in _reserved.keys():
		if str(_reserved[_key]) == "junk":
			_staleRef = true
	Check(not _staleRef, "被移除物件的占用/预约引用已释放（无悬挂 id）")
	var _freeInBox := 0
	for _y in range(10, 10 + _box.y):
		for _x in range(12, 12 + _box.x):
			if not _occupied.has(Vector2i(_x, _y)) and not _reserved.has(Vector2i(_x, _y)):
				_freeInBox += 1
	Check(_freeInBox == 0, "整盒进占用/预约：后续随机物件避让")


# —— 7) 成员局部定位：组框内刚性布局 ——

## 元素带 x/y = 组框内局部坐标（0 基）：落位 = 组锚点 + 局部坐标（刚性布局，随组走）；
## 盒子自动撑到罩住它（含建筑负向画格）；不带 x/y 的成员照旧盒内随机；
## 局部坐标冲突宽容降级（被占的退回盒内随机），组不散，不重格。
func CheckLocalMembers() -> void:
	# 盒子撑大：NPC@(5,3) → 6×6；建筑（无形状表）@(2,2) → 3×3。
	Check(GEN.GroupBoxSize({"elements": [{"kind": "npc", "npc": "a", "x": 5, "y": 3}]}).x == 6,
		"局部定位成员撑大盒子（NPC@(5,3) → 6×6）")
	Check(GEN.GroupBoxSize({"elements": [{"kind": "building", "variant": "x", "x": 2, "y": 2}]}).x == 3,
		"建筑@(2,2)（估 1 格）→ 盒子 3×3")
	var _size := 20
	var _tiles: Array = []
	for _y in range(_size):
		var _row: Array = []
		for _x in range(_size):
			_row.append(ADVENTURE_MODEL_DEFINE.GRASS)
		_tiles.append(_row)
	var _rng := RandomNumberGenerator.new()
	_rng.seed = 555
	var _objects: Array = []
	var _shapes := GEN.INTERACT_SHAPES.LoadShapes()
	# 瞭望塔画格往左/上伸（x∈[-3..0]）：局部 (4,6) 让整块画格留在盒内；NPC 在 (0,0)。
	var _def := {
		"id": "probeLocalGroup",
		"elements": [
			{"kind": "building", "variant": "watchtower", "x": 4, "y": 6, "npc": "1"},
			{"kind": "npc", "npc": "3", "x": 0, "y": 0},
			{"kind": "npc", "npc": "2"},
		],
	}
	var _box := GEN.GroupBoxSize(_def, _shapes)
	Check(_box.x >= 11, "局部定位建筑按整块画格撑盒（瞭望塔@(4,6) → 盒 ≥ 11，实测 %d）" % _box.x)
	var _ok := GEN.PlaceGroupInstance(_tiles, _size, _size, _objects, {}, {}, {},
		_shapes, _rng, _def, GEN.LoadNpcs())
	Check(_ok, "局部定位组可整组落位")
	var _at := {}
	for _raw in _objects:
		var _obj: Dictionary = _raw
		_at[str(_obj.get("variant", ""))] = Vector2i(int(_obj.get("x", -9)), int(_obj.get("y", -9)))
	if _ok and _at.has("watchtower") and _at.has("3"):
		var _base: Vector2i = _at["watchtower"]
		Check((_at["3"] as Vector2i) - _base == Vector2i(-4, -6),
			"局部定位成员按相对坐标刚性落位（道人-塔 = (-4,-6)，实测 %s）"
			% str((_at["3"] as Vector2i) - _base))
		var _near := false
		for _rawOff in GEN.ShapeOffsets("prop:watchtower", _shapes):
			var _part: Vector2i = _base + (_rawOff as Vector2i)
			if maxi(absi(((_at.get("1", Vector2i(-9, -9)) as Vector2i) - _part).x),
					absi(((_at.get("1", Vector2i(-9, -9)) as Vector2i) - _part).y)) <= 1:
				_near = true
				break
		Check(_near, "建筑带局部坐标时附加NPC仍贴建筑脚印")
	# 局部坐标冲突（两个成员同格）：宽容降级——组仍落齐，不重格。
	var _clash := {
		"id": "probeClashGroup",
		"elements": [
			{"kind": "npc", "npc": "3", "x": 1, "y": 1},
			{"kind": "npc", "npc": "2", "x": 1, "y": 1},
		],
	}
	var _clashObjects: Array = []
	var _ok2 := GEN.PlaceGroupInstance(_tiles, _size, _size, _clashObjects, {}, {}, {},
		{}, _rng, _clash, GEN.LoadNpcs())
	Check(_ok2 and _clashObjects.size() == 2,
		"局部坐标冲突宽容降级：组仍落齐（%d 件）" % _clashObjects.size())
	if _clashObjects.size() == 2:
		var _seen := {}
		var _distinct := true
		for _raw in _clashObjects:
			var _cell := Vector2i(int((_raw as Dictionary).get("x", -9)), int((_raw as Dictionary).get("y", -9)))
			if _seen.has(_cell):
				_distinct = false
			_seen[_cell] = true
		Check(_distinct, "降级成员不与定位成员重格")


# —— 8) 家格 = 绑定建筑大门口的可站格 ——

## 附加NPC物件记了 homeBuilding 后，运行时家格取建筑大门格（门格可站用门格，门格在红格内退门前最近可站格）；
## 没画门 / 没记绑定 / 建筑不在 / 出生格本来就贴着建筑且能站 → 按原逻辑回退。
func CheckHomeCell() -> void:
	var _shapes := GEN.INTERACT_SHAPES.LoadShapes()
	var _building := {"id": "probeCottage", "type": "prop", "variant": "cottage", "x": 6, "y": 6,
		"block": true}
	var _store = WORLD_STORE.new()
	_store.LoadFrom([_building])
	# 建筑占地 = 手画红格（运行时 ObjectFootprint 有 blocked 就只封 blocked，通道格运行时放行）
	var _offsets: Array = GEN.BlockedOffsets("prop:cottage", _shapes)
	_store.SetFootprint(Vector2i(6, 6), _offsets)
	var _grid := AStarGrid2D.new()
	_grid.region = Rect2i(0, 0, 20, 20)
	_grid.cell_size = Vector2(1, 1)
	_grid.update()
	var _parts := {}
	for _rawOff in _offsets:
		_parts[Vector2i(6, 6) + (_rawOff as Vector2i)] = true
	for _rawPart in _parts.keys():
		_grid.set_point_solid(_rawPart, true)
	var _view = WORLD_NPC_VIEW.new()
	add_child(_view)
	_view.Setup({
		"refs": {},
		"get__map_w": func() -> Variant: return 20,
		"set__map_w": func(_value: Variant) -> void: pass,
		"get__map_h": func() -> Variant: return 20,
		"set__map_h": func(_value: Variant) -> void: pass,
		"get__object_store": func() -> Variant: return _store,
		"set__object_store": func(_value: Variant) -> void: pass,
		"get__grid": func() -> Variant: return _grid,
		"set__grid": func(_value: Variant) -> void: pass,
		"get__interact_shapes": func() -> Variant: return _shapes,
		"set__interact_shapes": func(_value: Variant) -> void: pass,
	})
	var _npc := {"id": "probeNpc", "type": "npc", "x": 1, "y": 1, "variant": "3",
		"homeBuilding": [6, 6]}
	var _home: Vector2i = _view.NpcHomeCell(_npc, Vector2i(1, 1))
	# cottage 的门格偏移 (-1,-1) 在红格里，家格应退到门前最近可站格（画面下方 dy >= 0）。
	var _doorCell := Vector2i(5, 5)
	Check(not _parts.has(_doorCell) or _grid.is_point_solid(_doorCell),
		"cottage 门格在建筑红格内（不可直接站）")
	Check(_home != Vector2i(1, 1), "绑定建筑的 NPC 家格不再是远处的出生格")
	Check(_home == _doorCell + Vector2i(0, 1),
		"家格 = 门格门前最近可站格（实际 %s）" % str(_home))
	var _homeAdjacent := false
	for _rawPart in _parts.keys():
		var _part: Vector2i = _rawPart
		if maxi(absi(_home.x - _part.x), absi(_home.y - _part.y)) <= 1:
			_homeAdjacent = true
			break
	Check(_homeAdjacent, "家格紧贴建筑占地（切比雪夫距离 ≤ 1）")
	Check(not _parts.has(_home) and not _grid.is_point_solid(_home),
		"家格本身不在建筑占地里且可站")
	Check(not _store.Has(_home), "家格没被别的物件占着")
	# 门格可站时直接用门格：shrine 门格 (0,1) 在通道里不在红格。
	var _shrine := {"id": "probeShrine", "type": "prop", "variant": "shrine", "x": 12, "y": 4,
		"block": true}
	_store.LoadFrom([_building, _shrine])
	_store.SetFootprint(Vector2i(12, 4), GEN.ShapeOffsets("prop:shrine", _shapes))
	var _shrineNpc := {"id": "probeNpcS", "type": "npc", "x": 1, "y": 1, "variant": "3",
		"homeBuilding": [12, 4]}
	Check(_view.NpcHomeCell(_shrineNpc, Vector2i(1, 1)) == Vector2i(12, 5),
		"门格可站时家格 = 门格（shrine 门偏移 (0,1)）")
	# 没画门的建筑（watchtower）回退旧的贴建筑找格逻辑。
	var _tower := {"id": "probeTower", "type": "prop", "variant": "watchtower", "x": 4, "y": 14,
		"block": true}
	_store.LoadFrom([_building, _shrine, _tower])
	_store.SetFootprint(Vector2i(4, 14), GEN.ShapeOffsets("prop:watchtower", _shapes))
	var _towerNpc := {"id": "probeNpcT", "type": "npc", "x": 1, "y": 1, "variant": "3",
		"homeBuilding": [4, 14]}
	var _towerHome: Vector2i = _view.NpcHomeCell(_towerNpc, Vector2i(1, 1))
	var _towerParts := {}
	for _rawOffT in GEN.ShapeOffsets("prop:watchtower", _shapes):
		_towerParts[Vector2i(4, 14) + (_rawOffT as Vector2i)] = true
	var _towerNear := false
	for _rawPartT in _towerParts.keys():
		var _partT: Vector2i = _rawPartT
		if maxi(absi(_towerHome.x - _partT.x), absi(_towerHome.y - _partT.y)) <= 1:
			_towerNear = true
			break
	Check(_towerHome != Vector2i(1, 1) and _towerNear and not _towerParts.has(_towerHome),
		"没画门的建筑回退贴建筑找可站格（实际 %s）" % str(_towerHome))
	# 出生格本来就贴着建筑且能站 → 没门建筑沿用出生格（旧数据行为不变）
	var _towerSpawn := Vector2i(4, 15)
	Check(_view.NpcHomeCell(_towerNpc, _towerSpawn) == _towerSpawn,
		"没画门的建筑：出生格贴着建筑且能站时沿用出生格")
	# 没记绑定建筑的独立 NPC → 家格就是出生格
	var _loose := {"id": "probeNpc2", "type": "npc", "x": 1, "y": 1, "variant": "3"}
	Check(_view.NpcHomeCell(_loose, Vector2i(1, 1)) == Vector2i(1, 1),
		"没记绑定建筑的 NPC 家格 = 出生格")
	# 记了建筑但建筑不在仓库里（旧数据 / 被拆）→ 回退出生格
	var _orphan := {"id": "probeNpc3", "type": "npc", "x": 1, "y": 1, "variant": "3",
		"homeBuilding": [15, 15]}
	Check(_view.NpcHomeCell(_orphan, Vector2i(1, 1)) == Vector2i(1, 1),
		"绑定建筑缺失时回退出生格")
	_view.queue_free()


# —— 9) 进屋/出屋：走到大门后隐藏，建筑在屋名单 ±1 并记名字，发进屋/出屋消息 ——

## 真 NpcBrain + 真 WorldNpcView.OnNpcEnterBuilding/OnNpcLeaveBuilding + Kernel 事件总线：
## 绑定 NPC 到家（home 分支）→ 隐藏人物、建筑 insideNpcs +1 记 id+名字、NPC_ENTERED_BUILDING 带 payload；
## 非绑定 NPC 不进名单；重复进屋幂等；切走 home 状态 → 名单 -1、显形、NPC_LEFT_BUILDING。
class ProbeAiStub extends RefCounted:
	func ChooseIntent(_actor: Dictionary, _ctx: Dictionary) -> Dictionary:
		return {"state": "walk", "action": {"action": "goto"}}


func CheckEnterBuilding() -> void:
	var _shapes := GEN.INTERACT_SHAPES.LoadShapes()
	var _building := {"id": "prop_probe1", "type": "prop", "variant": "cottage", "name": "茅屋",
		"x": 6, "y": 6, "block": true, "npcs": ["3"]}
	var _store = WORLD_STORE.new()
	_store.LoadFrom([_building])
	var _grid := AStarGrid2D.new()
	_grid.region = Rect2i(0, 0, 20, 20)
	_grid.cell_size = Vector2(1, 1)
	_grid.update()
	var _view = WORLD_NPC_VIEW.new()
	add_child(_view)
	_view.Setup({
		"refs": {},
		"get__map_w": func() -> Variant: return 20,
		"set__map_w": func(_value: Variant) -> void: pass,
		"get__map_h": func() -> Variant: return 20,
		"set__map_h": func(_value: Variant) -> void: pass,
		"get__object_store": func() -> Variant: return _store,
		"set__object_store": func(_value: Variant) -> void: pass,
		"get__grid": func() -> Variant: return _grid,
		"set__grid": func(_value: Variant) -> void: pass,
		"get__interact_shapes": func() -> Variant: return _shapes,
		"set__interact_shapes": func(_value: Variant) -> void: pass,
	})
	var _entered: Array = []
	var _left: Array = []
	Kernel.Events.Subscribe(Topics.NPC_ENTERED_BUILDING,
		func(p: Variant) -> void: _entered.append(p), 0, false, self)
	Kernel.Events.Subscribe(Topics.NPC_LEFT_BUILDING,
		func(p: Variant) -> void: _left.append(p), 0, false, self)
	var _world = NPC_WORLD.new()
	_world.rng = RandomNumberGenerator.new()
	_world.rng.seed = 3
	_world.ViewId = 1
	_world.HeroCell = func() -> Vector2i: return Vector2i(1, 1)
	_world.MapSize = func() -> Vector2i: return Vector2i(20, 20)
	_world.path = func(fromCell: Vector2i, toCell: Vector2i) -> Array: return [fromCell, toCell]
	_world.solid = func(_cell: Vector2i) -> bool: return false
	_world.occupied = func(_cell: Vector2i) -> bool: return false
	_world.NowHour = func() -> float: return 22.0
	_world.IsDay = func() -> bool: return false
	_world.items = func() -> Dictionary: return {}
	_world.quests = func() -> Dictionary: return {}
	_world.QuestIds = func() -> Array: return []
	_world.gold = func() -> int: return 0
	_world.NpcScan = func(_cell: Vector2i, _radius: float) -> Array: return []
	_world.PropScan = func(_cell: Vector2i, _radius: float) -> Array: return []
	_world.InRain = func(_cell: Vector2i) -> bool: return false
	_world.NpcEnterBuilding = func(unit: Dictionary, buildingCell: Vector2i) -> void:
		_view.OnNpcEnterBuilding(unit, buildingCell)
	_world.NpcLeaveBuilding = func(unit: Dictionary, buildingCell: Vector2i) -> void:
		_view.OnNpcLeaveBuilding(unit, buildingCell)
	var _brain = NPC_BRAIN.new()
	_brain.Setup(_world)
	var _token := Control.new()
	var _layer := Control.new()
	var _unit := {
		"obj": {"id": "npc_1", "name": "道人", "type": "npc", "variant": "3",
			"homeBuilding": [6, 6]},
		"row": {}, "token": _token, "sprite": null, "control": null, "xrayLayer": _layer,
		"cell": Vector2i(6, 7), "home": Vector2i(6, 7), "facing": -1,
		"timer": 0.0, "walking": false, "aiPaused": false, "ai": "",
		"aiState": "night", "aiKind": "home", "aiStateTime": 0.0,
		"aiIdle": 0.0, "aiRepath": 0.0, "aiActLeft": 0.0,
		"aiAction": {"action": "home"}, "gotoTarget": Vector2i(-1, -1),
		"aiPoints": [], "aiPatrolI": 0, "aiPoint": Vector2i(-1, -1),
		"aiRoll": 0.0, "talkFired": false, "actFired": false,
		# 锁定一拍不向 AI 要意图，直接走执行段的 home 分支（到家 → 进屋）。
		"aiHold": 1.0,
	}
	_brain.TickNpcAI(_unit, 0.1)
	var _inside: Variant = _building.get("insideNpcs", null)
	Check(bool(_unit.get("insideBuilding", false)) and bool(_unit.get("hidden", false)),
		"home 分支到家 → insideBuilding + hidden 标记")
	Check(not _token.visible and not _layer.visible, "进屋后人物贴图和黄环隐藏")
	Check(_inside is Array and (_inside as Array).size() == 1,
		"建筑 insideNpcs 在屋名单 +1（%s）" % str(_inside))
	if _inside is Array and (_inside as Array).size() == 1:
		var _entry: Dictionary = (_inside as Array)[0]
		Check(str(_entry.get("id", "")) == "npc_1" and str(_entry.get("name", "")) == "道人"
			and str(_entry.get("variant", "")) == "3",
			"在屋名单记了 id + 名字 + variant")
	Check(_entered.size() == 1, "进屋发一条 NPC_ENTERED_BUILDING（%d）" % _entered.size())
	if _entered.size() == 1:
		var _payload: Dictionary = _entered[0]
		Check(str(_payload.get("npcId", "")) == "npc_1"
			and str(_payload.get("npcName", "")) == "道人"
			and str(_payload.get("buildingId", "")) == "prop_probe1"
			and str(_payload.get("buildingName", "")) == "茅屋"
			and int(_payload.get("insideCount", 0)) == 1
			and (_payload.get("buildingCell", []) as Array) == [6, 6]
			and (_payload.get("inside", []) as Array).size() == 1,
			"进屋消息带 npcId/npcName/buildingId/buildingName/buildingCell/insideCount/inside")
	# 重复进屋幂等：不再加条、不再发消息。
	_brain.NpcEnterBuilding(_unit)
	Check((_building.get("insideNpcs", []) as Array).size() == 1 and _entered.size() == 1,
		"重复进屋幂等（名单仍 1 条，消息仍 1 条）")
	# 非绑定 NPC 不能进这栋楼（名单外 variant）。
	var _stranger := {"obj": {"id": "npc_9", "name": "商人", "type": "npc",
		"variant": "1", "homeBuilding": [6, 6]}}
	_view.OnNpcEnterBuilding(_stranger, Vector2i(6, 6))
	Check((_building.get("insideNpcs", []) as Array).size() == 1 and _entered.size() == 1,
		"不在建筑 npcs 名单里的 NPC 进不了屋")
	# 切走 home 状态（AI 给出新意图）→ 出屋：名单 -1、显形、发 NPC_LEFT_BUILDING。
	var _stub := ProbeAiStub.new()
	AIMgr.Bind(_stub)
	_unit["aiHold"] = 0.0
	_brain.TickNpcAI(_unit, 0.1)
	AIMgr.Unbind(_stub)
	Check((_building.get("insideNpcs", []) as Array).is_empty(),
		"切走 home 状态 → insideNpcs 名单 -1")
	Check(not bool(_unit.get("insideBuilding", false)) and not bool(_unit.get("hidden", false))
		and _token.visible and _layer.visible,
		"出屋后 insideBuilding 清掉、人物贴图和黄环显形")
	Check(_left.size() == 1, "出屋发一条 NPC_LEFT_BUILDING（%d）" % _left.size())
	if _left.size() == 1:
		var _leftPayload: Dictionary = _left[0]
		Check(str(_leftPayload.get("npcId", "")) == "npc_1"
			and str(_leftPayload.get("buildingName", "")) == "茅屋"
			and int(_leftPayload.get("insideCount", -1)) == 0
			and (_leftPayload.get("inside", [1]) as Array).is_empty(),
			"出屋消息带 npcId 与 buildingName / insideCount 0 / inside 空")
	# 不在屋时再出屋是空操作。
	_brain.NpcLeaveBuilding(_unit)
	Check(_left.size() == 1, "不在屋时再出屋不重复发消息")
	Kernel.Events.UnsubscribeOwner(self)
	_token.free()
	_layer.free()
	_view.queue_free()


# —— 10) 进屋/出屋消息写进底栏：WorldHudBridge 订阅两条事件，推 PushEvent 文案 ——

## 真 WorldHudBridge + fake 底栏：进屋推「XX进了XX」，出屋推「XX离开了XX」，退订后不再推。
class HudSpy extends RefCounted:
	var events: Array = []

	func PushEvent(text: String) -> void:
		events.append(text)


func CheckBuildingMessagesToHud() -> void:
	const WORLD_HUD_BRIDGE := preload("res://Assets/Scripts/Adventure/WorldHudBridge.gd")
	var _hud := HudSpy.new()
	var _bridge = WORLD_HUD_BRIDGE.new()
	add_child(_bridge)
	_bridge.Setup({})
	_bridge.hud = _hud
	Kernel.Events.Dispatch(Topics.NPC_ENTERED_BUILDING, {
		"npcId": "npc_1", "npcName": "道人", "buildingId": "prop_probe1",
		"buildingName": "茅屋", "buildingCell": [6, 6], "insideCount": 1, "inside": []})
	Check(_hud.events.size() == 1 and str(_hud.events[0]) == "道人进了茅屋",
		"进屋消息写进底栏（%s）" % str(_hud.events))
	Kernel.Events.Dispatch(Topics.NPC_LEFT_BUILDING, {
		"npcId": "npc_1", "npcName": "道人", "buildingId": "prop_probe1",
		"buildingName": "茅屋", "buildingCell": [6, 6], "insideCount": 0, "inside": []})
	Check(_hud.events.size() == 2 and str(_hud.events[1]) == "道人离开了茅屋",
		"出屋消息写进底栏（%s）" % str(_hud.events))
	_bridge.queue_free()
	_bridge._exit_tree()
	Kernel.Events.Dispatch(Topics.NPC_ENTERED_BUILDING, {
		"npcId": "npc_2", "npcName": "商人", "buildingId": "prop_probe1",
		"buildingName": "客栈", "buildingCell": [6, 6], "insideCount": 1, "inside": []})
	Check(_hud.events.size() == 2, "退订后不再写底栏（%d）" % _hud.events.size())


# —— 11) 地点库：装配开关 / 门面挂拔 / 落脚格 / 仓库变动清索引 ——

## 真 WorldNpcView.SetupNpcPlace + 真 PlaceService + Kernel.Assets 真实地点表 + 真物件仓库：
## 开关关保持空壳；开则挂上服务，Nearest 命中 prop 变体；落脚格客栈走大门，石灯贴锚点；
## 仓库新增物件经信号清索引；TeardownNpcPlace 摘掉回空壳。
func CheckPlaceLibrary() -> void:
	# 设置开关：真实配置默认开；临时配置关掉读成关；没写 libraries 段缺省开
	var _viewOn = WORLD_NPC_VIEW.new()
	var _on: Dictionary = _viewOn.AISettings()
	Check(bool((_on.get("libraries", {}) as Dictionary).get("place", false)),
		"真实 aiSettings.json 的 libraries.place = true")
	_viewOn.free()
	var _tmpOff := "user://npc_group_place_off.json"
	var _fileOff := FileAccess.open(_tmpOff, FileAccess.WRITE)
	_fileOff.store_string("{\"libraries\": {\"place\": false}}")
	_fileOff.close()
	var _viewOff = WORLD_NPC_VIEW.new()
	var _off: Dictionary = _viewOff.AISettings(_tmpOff)
	Check(not bool((_off.get("libraries", {}) as Dictionary).get("place", true)),
		"配置 libraries.place=false 读成关")
	_viewOff.free()
	var _tmpDef := "user://npc_group_place_def.json"
	var _fileDef := FileAccess.open(_tmpDef, FileAccess.WRITE)
	_fileDef.store_string("{\"enabled\": true}")
	_fileDef.close()
	var _viewDef = WORLD_NPC_VIEW.new()
	var _def: Dictionary = _viewDef.AISettings(_tmpDef)
	Check(bool((_def.get("libraries", {}) as Dictionary).get("place", false)),
		"配置缺 libraries 段时地点库默认开")
	_viewDef.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_tmpOff))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_tmpDef))
	# 宿主夹具：客栈 + 石灯，占地按真实建筑表红格
	var _shapes := GEN.INTERACT_SHAPES.LoadShapes()
	var _inn := {"id": "probeInn", "type": "prop", "variant": "inn", "name": "客栈", "x": 8, "y": 8,
		"block": true}
	var _lamp := {"id": "probeLamp", "type": "prop", "variant": "lantern", "name": "石灯",
		"x": 2, "y": 2, "block": true}
	var _store = WORLD_STORE.new()
	_store.LoadFrom([_inn, _lamp])
	var _innOffsets: Array = GEN.BlockedOffsets("prop:inn", _shapes)
	_store.SetFootprint(Vector2i(8, 8), _innOffsets)
	var _grid := AStarGrid2D.new()
	_grid.region = Rect2i(0, 0, 24, 24)
	_grid.cell_size = Vector2(1, 1)
	_grid.update()
	var _innParts := {}
	for _rawOffI in _innOffsets:
		_innParts[Vector2i(8, 8) + (_rawOffI as Vector2i)] = true
	for _rawPartI in _innParts.keys():
		_grid.set_point_solid(_rawPartI, true)
	var _view = WORLD_NPC_VIEW.new()
	add_child(_view)
	_view.Setup({
		"refs": {},
		"get__map_w": func() -> Variant: return 24,
		"set__map_w": func(_value: Variant) -> void: pass,
		"get__map_h": func() -> Variant: return 24,
		"set__map_h": func(_value: Variant) -> void: pass,
		"get__object_store": func() -> Variant: return _store,
		"set__object_store": func(_value: Variant) -> void: pass,
		"get__grid": func() -> Variant: return _grid,
		"set__grid": func(_value: Variant) -> void: pass,
		"get__interact_shapes": func() -> Variant: return _shapes,
		"set__interact_shapes": func(_value: Variant) -> void: pass,
	})
	# 开关关：预置 aiLod 为 libraries.place=false，SetupNpcPlace 不挂服务
	_view.set("aiLod", {"libraries": {"place": false}})
	_view.SetupNpcPlace()
	Check(not PLACE_MGR.IsLive() and _view.placeService == null, "开关关掉时地点库保持空壳")
	# 开关开：清掉预置缓存读真实 aiSettings.json，SetupNpcPlace 挂上真实服务
	_view.set("aiLod", {})
	_view.SetupNpcPlace()
	Check(PLACE_MGR.IsLive() and _view.placeService != null, "开关打开时 SetupNpcPlace 挂上真实地点服务")
	var _hit: Dictionary = PLACE_MGR.Instance.Nearest("inn", Vector2i(6, 8))
	Check(str(_hit.get("id", "")) == "probeInn" and _hit.get("cell", Vector2i(-1, -1)) == Vector2i(8, 8),
		"经门面 Nearest(inn) 命中仓库里的客栈（%s）" % str(_hit))
	Check(PLACE_MGR.Instance.Exists("lantern") and not PLACE_MGR.Instance.Exists("temple"),
		"lantern 命中石灯，仓库没有庙宇")
	# 客栈落脚格按大门算，和绑定 NPC 的家格一致
	var _stand: Vector2i = _view.PlaceStandCell(_hit, {})
	var _npcInn := {"id": "probeNpcInn", "type": "npc", "x": 1, "y": 1, "variant": "3",
		"homeBuilding": [8, 8]}
	Check(_stand == _view.NpcHomeCell(_npcInn, Vector2i(1, 1)),
		"客栈落脚格 = 绑定 NPC 家格（实际 %s）" % str(_stand))
	Check(_stand.x >= 0 and not _innParts.has(_stand) and not _grid.is_point_solid(_stand)
		and not _store.Has(_stand), "客栈落脚格可站且不在占地里")
	# 石灯没画红格：锚点被自己占着，落脚格退到紧贴锚点的可站格
	var _lampHit: Dictionary = PLACE_MGR.Instance.Nearest("lantern", Vector2i(2, 2))
	var _lampStand: Vector2i = _view.PlaceStandCell(_lampHit, {})
	var _lampAdjacent := maxi(absi(_lampStand.x - 2), absi(_lampStand.y - 2)) <= 1
	Check(_lampStand.x >= 0 and _lampStand != Vector2i(2, 2) and _lampAdjacent
		and not _store.Has(_lampStand) and not _grid.is_point_solid(_lampStand),
		"石灯落脚格紧贴锚点且可站（实际 %s）" % str(_lampStand))
	# 仓库新增物件 → 信号清索引，门面立刻看到新客栈
	Check(_store.Add({"id": "probeInn2", "type": "prop", "variant": "inn", "name": "客栈",
		"x": 20, "y": 20}), "仓库新增一件客栈 probeInn2")
	var _hit2: Dictionary = PLACE_MGR.Instance.Nearest("inn", Vector2i(20, 20))
	Check(str(_hit2.get("id", "")) == "probeInn2", "仓库变动后门面立刻看到新客栈（%s）" % str(_hit2))
	# 摘掉：门面回到空壳
	_view.TeardownNpcPlace()
	Check(not PLACE_MGR.IsLive() and _view.placeService == null, "TeardownNpcPlace 后门面回到空壳")
	Check(PLACE_MGR.Instance.Nearest("inn", Vector2i(20, 20)).is_empty(), "摘掉后 Nearest 返回空")
	_view.queue_free()
