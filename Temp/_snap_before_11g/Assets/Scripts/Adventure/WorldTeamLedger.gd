extends RefCounted

# 世界队伍账本,场景里会移动的单位按队伍聚合 .

# 常量: 类型怪物 .
const TYPE_MONSTER := "monster"
# 常量: 类型NPC .
const TYPE_NPC := "npc"
# 常量: kind敌人 .
const KIND_ENEMY := "enemy"
# 常量: kindneutral .
const KIND_NEUTRAL := "neutral"

# 仓库 .
var store = null
# team_id -> {id, kind, leader_id, members: {member_id: member}}, member = {id, type, enemy_id, level, name, cell, alive} .
var teams: Dictionary = {}
# member_id -> team_id .
var byMember: Dictionary = {}


# 灌仓库,先把现有单位全量登记，再挂增删挪信号 .
func Setup(store) -> void:
	self.store = store
	if self.store == null:
		return
	for _raw in self.store.All():
		if _raw is Dictionary:
			Register(_raw as Dictionary)
	if not self.store.ObjectAdded.is_connected(OnObjectAdded):
		self.store.ObjectAdded.connect(OnObjectAdded)
	if not self.store.ObjectRemoved.is_connected(OnObjectRemoved):
		self.store.ObjectRemoved.connect(OnObjectRemoved)
	if not self.store.ObjectMoved.is_connected(OnObjectMoved):
		self.store.ObjectMoved.connect(OnObjectMoved)


# 清空 .
func Clear() -> void:
	teams.clear()
	byMember.clear()
	store = null


# 成员 id 所属队伍 .
func TeamOf(memberId: String) -> String:
	return str(byMember.get(memberId, ""))


# 队伍快照（深拷贝，调用方改不到账本） .
func Team(teamId: String) -> Dictionary:
	var _row: Variant = teams.get(teamId, null)
	return (_row as Dictionary).duplicate(true) if _row is Dictionary else {}


# 队伍ids .
func TeamIds() -> Array:
	return teams.keys()


# memberids .
func MemberIds(teamId: String) -> Array:
	var _row: Variant = teams.get(teamId, null)
	if not (_row is Dictionary):
		return []
	var _members: Variant = (_row as Dictionary).get("members", {})
	return (_members as Dictionary).keys() if _members is Dictionary else []


# member数量 .
func MemberCount(teamId: String) -> int:
	return MemberIds(teamId).size()


# 战斗请求用的稳定单位规格,世界成员 id 直接进 uid，结算可原样回查 .
func BattleUnits(teamId: String) -> Array:
	var _units: Array = []
	var _row := Team(teamId)
	if _row.is_empty():
		return _units
	var _members: Dictionary = _row.get("members", {})
	for _rawId in _members.keys():
		var _member: Dictionary = _members[_rawId]
		var _enemyId := str(_member.get("enemyId", "")).strip_edges()
		if _enemyId.is_empty():
			continue
		var _memberId := str(_member.get("id", ""))
		_units.append({
			"uid": "world:%s" % _memberId,
			"worldMemberId": _memberId,
			"enemyId": _enemyId,
			"level": maxi(1, int(_member.get("level", 1))),
			"name": str(_member.get("name", "")),
		})
	return _units


# 队伍当前代表格,队长格 .
func LeaderCell(teamId: String) -> Vector2i:
	var _row: Variant = teams.get(teamId, null)
	if not (_row is Dictionary):
		return Vector2i(-1, -1)
	var _members: Variant = (_row as Dictionary).get("members", {})
	if not (_members is Dictionary) or (_members as Dictionary).is_empty():
		return Vector2i(-1, -1)
	var _leaderId := str((_row as Dictionary).get("leaderId", ""))
	var _leader: Variant = (_members as Dictionary).get(_leaderId, null)
	if _leader is Dictionary:
		var _cell: Variant = (_leader as Dictionary).get("cell", Vector2i(-1, -1))
		if _cell is Vector2i:
			return _cell
	for _raw in (_members as Dictionary).values():
		if _raw is Dictionary:
			var _cell: Variant = (_raw as Dictionary).get("cell", Vector2i(-1, -1))
			if _cell is Vector2i:
				return _cell
	return Vector2i(-1, -1)


# 是否alive .
func IsAlive(teamId: String) -> bool:
	return not MemberIds(teamId).is_empty()


# 离查询格最近的存活敌对队伍 .
func NearestHostileTeam(fromCell: Vector2i, exceptTeamId: String = "") -> String:
	var _bestId := ""
	var _bestDistance := INF
	for _rawId in teams.keys():
		var _teamId := str(_rawId)
		if _teamId == exceptTeamId:
			continue
		var _row: Dictionary = teams[_rawId]
		if not str(_row.get("kind", "")) in [KIND_ENEMY, "elite"]:
			continue
		if BattleUnits(_teamId).is_empty():
			continue
		var _cell := LeaderCell(_teamId)
		if _cell.x < 0:
			continue
		var _distance := Vector2(_cell - fromCell).length_squared()
		if _distance < _bestDistance or (is_equal_approx(_distance, _bestDistance)
				and (_bestId.is_empty() or _teamId < _bestId)):
			_bestId = _teamId
			_bestDistance = _distance
	return _bestId


# 只登记会动的单位,怪 / NPC / 显式带 team_id 的物件 .
func IsUnit(obj: Dictionary) -> bool:
	var _type := str(obj.get("type", ""))
	return _type == TYPE_MONSTER or _type == TYPE_NPC or obj.has("teamId")


# register .
func Register(obj: Dictionary) -> void:
	if not IsUnit(obj):
		return
	var _memberId := str(obj.get("id", "")).strip_edges()
	if _memberId.is_empty():
		return
	var _cell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	var _oldTeam := str(byMember.get(_memberId, ""))
	if not _oldTeam.is_empty():
		# 已在账：只更新当前格（重复 added / 挪格兜底）。
		var _oldRow: Variant = teams.get(_oldTeam, null)
		if _oldRow is Dictionary:
			var _oldMembers: Variant = (_oldRow as Dictionary).get("members", {})
			if _oldMembers is Dictionary:
				var _oldMember: Variant = (_oldMembers as Dictionary).get(_memberId, null)
				if _oldMember is Dictionary:
					var _memberData: Dictionary = _oldMember as Dictionary
					_memberData["cell"] = _cell
					_memberData["enemyId"] = str(obj.get("enemyId", ""))
					_memberData["level"] = maxi(1, int(obj.get("level", 1)))
					_memberData["name"] = str(obj.get("name", ""))
		return
	var _teamId := str(obj.get("teamId", "")).strip_edges()
	if _teamId.is_empty():
		_teamId = _memberId
	var _row: Variant = teams.get(_teamId, null)
	var _team: Dictionary
	if _row is Dictionary:
		_team = _row as Dictionary
	else:
		_team = {
			"id": _teamId,
			"kind": KindOf(obj),
			"leaderId": "",
			"members": {},
		}
		teams[_teamId] = _team
	var _member := {
		"id": _memberId,
		"type": str(obj.get("type", "")),
		"enemyId": str(obj.get("enemyId", "")),
		"level": maxi(1, int(obj.get("level", 1))),
		"name": str(obj.get("name", "")),
		"cell": _cell,
		"alive": true,
	}
	(_team["members"] as Dictionary)[_memberId] = _member
	byMember[_memberId] = _teamId
	if str(_team.get("leaderId", "")).is_empty() or bool(obj.get("teamLeader", false)):
		_team["leaderId"] = _memberId


# kind的 .
func KindOf(obj: Dictionary) -> String:
	var _kind := str(obj.get("teamKind", "")).strip_edges()
	if not _kind.is_empty():
		return _kind
	return KIND_ENEMY if str(obj.get("type", "")) == TYPE_MONSTER else KIND_NEUTRAL


# 当物件added .
func OnObjectAdded(obj: Dictionary, _cell: Vector2i) -> void:
	Register(obj)


# 当物件removed .
func OnObjectRemoved(obj: Dictionary, _cell: Vector2i, _footprint: Array) -> void:
	var _memberId := str(obj.get("id", "")).strip_edges()
	var _teamId := str(byMember.get(_memberId, ""))
	if _memberId.is_empty() or _teamId.is_empty():
		return
	byMember.erase(_memberId)
	var _row: Variant = teams.get(_teamId, null)
	if not (_row is Dictionary):
		return
	var _team: Dictionary = _row as Dictionary
	var _members: Variant = _team.get("members", {})
	if not (_members is Dictionary):
		teams.erase(_teamId)
		return
	(_members as Dictionary).erase(_memberId)
	if str(_team.get("leaderId", "")) == _memberId:
		var _left: Array = (_members as Dictionary).keys()
		_team["leaderId"] = str(_left[0]) if not _left.is_empty() else ""
	if (_members as Dictionary).is_empty():
		teams.erase(_teamId)


# 当物件moved .
func OnObjectMoved(obj: Dictionary, _oldCell: Vector2i, newCell: Vector2i) -> void:
	var _memberId := str(obj.get("id", "")).strip_edges()
	var _teamId := str(byMember.get(_memberId, ""))
	if _teamId.is_empty():
		return
	var _row: Variant = teams.get(_teamId, null)
	if not (_row is Dictionary):
		return
	var _members: Variant = (_row as Dictionary).get("members", {})
	if not (_members is Dictionary):
		return
	var _member: Variant = (_members as Dictionary).get(_memberId, null)
	if _member is Dictionary:
		(_member as Dictionary)["cell"] = newCell
