extends RefCounted

# 世界队伍账本,把场景里会移动的单位按队伍聚合起来.

# 物件类型,怪物.
const TYPE_MONSTER := "monster"
# 物件类型,NPC.
const TYPE_NPC := "npc"
# 队伍种类,敌人.
const KIND_ENEMY := "enemy"
# 队伍种类,中立.
const KIND_NEUTRAL := "neutral"

# 场景物件仓库,提供单位数据和增删挪信号.
var store = null
# 队伍表,键是队伍 id,值是含 id,kind,leaderId,members 的队伍字典,成员字典含 id,type,enemyId,level,name,cell,alive.
var teams: Dictionary = {}
# 成员到所属队伍 id 的反查表.
var byMember: Dictionary = {}


# 绑定仓库,先把现有单位全量登记,再挂上增删挪信号.
func Setup(store) -> void:
	self.store = store
	if self.store == null:
		return
	# 遍历仓库里已有的全部物件.
	for _raw in self.store.All():
		if _raw is Dictionary:
			Register(_raw as Dictionary)
	if not self.store.ObjectAdded.is_connected(OnObjectAdded):
		self.store.ObjectAdded.connect(OnObjectAdded)
	if not self.store.ObjectRemoved.is_connected(OnObjectRemoved):
		self.store.ObjectRemoved.connect(OnObjectRemoved)
	if not self.store.ObjectMoved.is_connected(OnObjectMoved):
		self.store.ObjectMoved.connect(OnObjectMoved)


# 清空账本并断开仓库引用.
func Clear() -> void:
	teams.clear()
	byMember.clear()
	store = null


# 查成员 id 所属的队伍 id,没登记时返回空串.
func TeamOf(memberId: String) -> String:
	return str(byMember.get(memberId, ""))


# 取队伍快照,深拷贝一份,调用方改不到账本.
func Team(teamId: String) -> Dictionary:
	# 队伍表里这一队的原始字典.
	var _row: Variant = teams.get(teamId, null)
	return (_row as Dictionary).duplicate(true) if _row is Dictionary else {}


# 取全部队伍 id 列表.
func TeamIds() -> Array:
	return teams.keys()


# 取队伍里全部成员的 id 列表.
func MemberIds(teamId: String) -> Array:
	# 队伍表里这一队的原始字典.
	var _row: Variant = teams.get(teamId, null)
	if not (_row is Dictionary):
		return []
	# 这一队的成员表.
	var _members: Variant = (_row as Dictionary).get("members", {})
	return (_members as Dictionary).keys() if _members is Dictionary else []


# 取队伍成员数量.
func MemberCount(teamId: String) -> int:
	return MemberIds(teamId).size()


# 生成战斗请求用的稳定单位规格,世界成员 id 直接进 uid,结算可原样回查.
func BattleUnits(teamId: String) -> Array:
	# 收集到的战斗单位列表.
	var _units: Array = []
	# 这一队的快照字典.
	var _row := Team(teamId)
	if _row.is_empty():
		return _units
	# 队伍快照里的成员表.
	var _members: Dictionary = _row.get("members", {})
	# 逐个把成员转成战斗单位.
	for _rawId in _members.keys():
		# 当前成员的字典.
		var _member: Dictionary = _members[_rawId]
		# 成员对应的敌人 id,没有就跳过.
		var _enemyId := str(_member.get("enemyId", "")).strip_edges()
		if _enemyId.is_empty():
			continue
		# 成员的世界 id.
		var _memberId := str(_member.get("id", ""))
		_units.append({
			"uid": "world:%s" % _memberId,
			"worldMemberId": _memberId,
			"enemyId": _enemyId,
			"level": maxi(1, int(_member.get("level", 1))),
			"name": str(_member.get("name", "")),
		})
	return _units


# 取队伍的代表格,优先用队长的格子,队长无效时退回任意成员的格子.
func LeaderCell(teamId: String) -> Vector2i:
	# 队伍表里这一队的原始字典.
	var _row: Variant = teams.get(teamId, null)
	if not (_row is Dictionary):
		return Vector2i(-1, -1)
	# 这一队的成员表.
	var _members: Variant = (_row as Dictionary).get("members", {})
	if not (_members is Dictionary) or (_members as Dictionary).is_empty():
		return Vector2i(-1, -1)
	# 这一队记录的队长 id.
	var _leaderId := str((_row as Dictionary).get("leaderId", ""))
	# 队长对应的成员字典.
	var _leader: Variant = (_members as Dictionary).get(_leaderId, null)
	if _leader is Dictionary:
		# 队长所处的格子.
		var _cell: Variant = (_leader as Dictionary).get("cell", Vector2i(-1, -1))
		if _cell is Vector2i:
			return _cell
	# 队长没有有效格子时,随便取一个成员的格子兜底.
	for _raw in (_members as Dictionary).values():
		if _raw is Dictionary:
			# 当前成员的格子.
			var _cell: Variant = (_raw as Dictionary).get("cell", Vector2i(-1, -1))
			if _cell is Vector2i:
				return _cell
	return Vector2i(-1, -1)


# 判断队伍是否还存活,有成员就算存活.
func IsAlive(teamId: String) -> bool:
	return not MemberIds(teamId).is_empty()


# 找离查询格最近的存活敌对队伍,返回队伍 id.
func NearestHostileTeam(fromCell: Vector2i, exceptTeamId: String = "") -> String:
	# 目前找到的最近敌对队伍 id.
	var _bestId := ""
	# 目前找到的最短距离平方.
	var _bestDistance := INF
	# 逐队比较距离.
	for _rawId in teams.keys():
		# 当前比较的队伍 id.
		var _teamId := str(_rawId)
		if _teamId == exceptTeamId:
			continue
		# 当前队伍的原始字典.
		var _row: Dictionary = teams[_rawId]
		if not str(_row.get("kind", "")) in [KIND_ENEMY, "elite"]:
			continue
		if BattleUnits(_teamId).is_empty():
			continue
		# 当前队伍的代表格.
		var _cell := LeaderCell(_teamId)
		if _cell.x < 0:
			continue
		# 当前队伍到查询格的距离平方.
		var _distance := Vector2(_cell - fromCell).length_squared()
		if _distance < _bestDistance or (is_equal_approx(_distance, _bestDistance)
				and (_bestId.is_empty() or _teamId < _bestId)):
			_bestId = _teamId
			_bestDistance = _distance
	return _bestId


# 判断物件是不是会动的单位,怪物,NPC 或显式带 teamId 的物件都算.
func IsUnit(obj: Dictionary) -> bool:
	# 物件类型.
	var _type := str(obj.get("type", ""))
	return _type == TYPE_MONSTER or _type == TYPE_NPC or obj.has("teamId")


# 登记一个物件,已在账的只更新当前格和战斗数据.
func Register(obj: Dictionary) -> void:
	if not IsUnit(obj):
		return
	# 物件 id,去掉首尾空白.
	var _memberId := str(obj.get("id", "")).strip_edges()
	if _memberId.is_empty():
		return
	# 物件所在的格子坐标.
	var _cell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	# 成员原来所属的队伍 id.
	var _oldTeam := str(byMember.get(_memberId, ""))
	if not _oldTeam.is_empty():
		# 已在账,只更新当前格和战斗数据,兼顾重复 added 和挪格兜底.
		var _oldRow: Variant = teams.get(_oldTeam, null)
		if _oldRow is Dictionary:
			# 原队伍里的成员表.
			var _oldMembers: Variant = (_oldRow as Dictionary).get("members", {})
			if _oldMembers is Dictionary:
				# 原来的成员字典.
				var _oldMember: Variant = (_oldMembers as Dictionary).get(_memberId, null)
				if _oldMember is Dictionary:
					# 原成员字典的引用,直接改字段.
					var _memberData: Dictionary = _oldMember as Dictionary
					_memberData["cell"] = _cell
					_memberData["enemyId"] = str(obj.get("enemyId", ""))
					_memberData["level"] = maxi(1, int(obj.get("level", 1)))
					_memberData["name"] = str(obj.get("name", ""))
		return
	# 物件指定的队伍 id,没指定就自己单独成队.
	var _teamId := str(obj.get("teamId", "")).strip_edges()
	if _teamId.is_empty():
		_teamId = _memberId
	# 队伍表里这一队的原始字典.
	var _row: Variant = teams.get(_teamId, null)
	# 最终使用的队伍字典.
	var _team: Dictionary
	if _row is Dictionary:
		_team = _row as Dictionary
	else:
		# 新队伍先建一个空壳字典,队长等成员登记后再定.
		_team = {
			"id": _teamId,
			"kind": KindOf(obj),
			"leaderId": "",
			"members": {},
		}
		teams[_teamId] = _team
	# 新建的成员字典.
	var _member := {
		"id": _memberId,
		"type": str(obj.get("type", "")),
		"enemyId": str(obj.get("enemyId", "")),
		"level": maxi(1, int(obj.get("level", 1))),
		"name": str(obj.get("name", "")),
		"cell": _cell,
		"alive": true,
	}
	# 把成员写进队伍成员表,并更新成员到队伍的反查.
	(_team["members"] as Dictionary)[_memberId] = _member
	byMember[_memberId] = _teamId
	if str(_team.get("leaderId", "")).is_empty() or bool(obj.get("teamLeader", false)):
		_team["leaderId"] = _memberId


# 取物件的队伍种类,没显式指定时怪物算敌人,其余算中立.
func KindOf(obj: Dictionary) -> String:
	# 物件显式指定的队伍种类.
	var _kind := str(obj.get("teamKind", "")).strip_edges()
	if not _kind.is_empty():
		return _kind
	return KIND_ENEMY if str(obj.get("type", "")) == TYPE_MONSTER else KIND_NEUTRAL


# 仓库新增物件时回调,把物件登记进账本.
func OnObjectAdded(obj: Dictionary, _cell: Vector2i) -> void:
	Register(obj)


# 仓库移除物件时回调,把成员从账本里删掉.
func OnObjectRemoved(obj: Dictionary, _cell: Vector2i, _footprint: Array) -> void:
	# 被移除物件的 id.
	var _memberId := str(obj.get("id", "")).strip_edges()
	# 被移除成员所属的队伍 id.
	var _teamId := str(byMember.get(_memberId, ""))
	if _memberId.is_empty() or _teamId.is_empty():
		return
	byMember.erase(_memberId)
	# 所属队伍的原始字典.
	var _row: Variant = teams.get(_teamId, null)
	if not (_row is Dictionary):
		return
	# 所属队伍的字典.
	var _team: Dictionary = _row as Dictionary
	# 队伍里的成员表.
	var _members: Variant = _team.get("members", {})
	if not (_members is Dictionary):
		teams.erase(_teamId)
		return
	(_members as Dictionary).erase(_memberId)
	if str(_team.get("leaderId", "")) == _memberId:
		# 剩下的成员 id 列表.
		var _left: Array = (_members as Dictionary).keys()
		_team["leaderId"] = str(_left[0]) if not _left.is_empty() else ""
	if (_members as Dictionary).is_empty():
		teams.erase(_teamId)


# 仓库物件挪格时回调,更新成员记录的格子.
func OnObjectMoved(obj: Dictionary, _oldCell: Vector2i, newCell: Vector2i) -> void:
	# 被挪动物件的 id.
	var _memberId := str(obj.get("id", "")).strip_edges()
	# 成员所属的队伍 id.
	var _teamId := str(byMember.get(_memberId, ""))
	if _teamId.is_empty():
		return
	# 所属队伍的原始字典.
	var _row: Variant = teams.get(_teamId, null)
	if not (_row is Dictionary):
		return
	# 队伍里的成员表.
	var _members: Variant = (_row as Dictionary).get("members", {})
	if not (_members is Dictionary):
		return
	# 成员字典,挪格时只更新格子.
	var _member: Variant = (_members as Dictionary).get(_memberId, null)
	if _member is Dictionary:
		(_member as Dictionary)["cell"] = newCell
