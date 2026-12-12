class_name BattleService
extends RefCounted

# 战斗插座: 把队伍与敌人交给 GridBattle, 界面逐步驱动行动 .
# 技能表 data/skills.json, 数值规则 data/combatRules.json .

# 战斗结束信号 .
signal BattleFinished(result: Dictionary)

# 所属模块 .
var ModuleRef: Node
# 数据服务 .
var data = null
# 养成服务 .
var meta = null
# 界面服务 .
var ui = null
# 技能服务 .
var skills = null
# 战斗内核 .
var Runtime: Variant = null
# 战前请求 .
var request: Dictionary = {}
# 是否战斗中 .
var active := false
# 是否已结算 .
var prepared := false
# 是否已收尾 .
var completed := false
# 结算结果 .
var result: Dictionary = {}
# 敌方出战快照 .
var enemyRoster: Dictionary = {}
# 无头战斗队伍锁 .
static var headlessTeamLocks: Dictionary = {}

# 战斗内核脚本路径 .
const RUNTIME_PATH := "res://Assets/Scripts/Battle/core/GridBattle.gd"
# 无头驱动器路径 .
const HEADLESS_RUNNER_PATH := "res://Assets/Scripts/Battle/BattleHeadlessRunner.gd"
# 战斗物品规则 .
const ITEM_RULES := preload("res://Assets/Scripts/Battle/BattleItemRules.gd")
# 战后恢复比例 .
const POST_BATTLE_RECOVER_RATIO := 0.01
# 精英装备掉落默认概率 .
const ELITE_EQUIP_DROP_DEFAULT := 0.3


# 装配战斗服务 .
func Setup(module: Node) -> bool:
	ModuleRef = module
	data = DataMgr.Instance
	meta = MetaMgr.Instance
	ui = UIMgr.Instance
	skills = module.call("Svc", &"skills")
	return data != null and meta != null and ui != null


# 是否战斗中 .
func IsActive() -> bool:
	return active


# 取战斗内核 .
func GetRuntime() -> Variant:
	return Runtime


# 取战前请求 .
func GetRequest() -> Dictionary:
	return request


# 战斗标题 .
func GetTitle() -> String:
	return str(request.get("title", "战斗"))


# 锁两支无头战斗队伍 .
static func LockHeadlessTeams(attackerId: String, defenderId: String) -> bool:
	var _attacker := attackerId.strip_edges()
	var _defender := defenderId.strip_edges()
	if _attacker.is_empty() or _defender.is_empty() or _attacker == _defender:
		return false
	if headlessTeamLocks.has(_attacker) or headlessTeamLocks.has(_defender):
		return false
	headlessTeamLocks[_attacker] = true
	headlessTeamLocks[_defender] = true
	return true


# 解无头战斗队伍锁 .
static func UnlockHeadlessTeams(attackerId: String, defenderId: String) -> void:
	headlessTeamLocks.erase(attackerId.strip_edges())
	headlessTeamLocks.erase(defenderId.strip_edges())


# 是否有无头战斗在跑 .
static func HasHeadlessBattle() -> bool:
	return not headlessTeamLocks.is_empty()


# 敌方出战阵容到 enemy_id 数量 .
static func CountEnemyRoster(roster: Array) -> Dictionary:
	var _counts: Dictionary = {}
	for _raw in roster:
		if not (_raw is Dictionary):
			continue
		var _value: Variant = (_raw as Dictionary).get("enemyId", "")
		var _enemyId := ""
		if _value is float or _value is int:
			_enemyId = str(int(_value))
		else:
			_enemyId = str(_value).strip_edges()
		if _enemyId.is_empty():
			continue
		_counts[_enemyId] = int(_counts.get(_enemyId, 0)) + 1
	return _counts


# 解析请求队伍, 玩家方映射蓝方 .
func ResolveRequestTeams(request: Dictionary, metaRef) -> Dictionary:
	var _rawAttacker: Variant = request.get("attackerTeam", {})
	var _rawDefender: Variant = request.get("defenderTeam", {})
	var _attacker: Dictionary = _rawAttacker if _rawAttacker is Dictionary else {}
	var _defender: Dictionary = _rawDefender if _rawDefender is Dictionary else {}
	if _attacker.is_empty() or _defender.is_empty():
		var _party: Array = ResolveRequestParty(request)
		var _controlledId := str(request.get("ControlledId", "")).strip_edges()
		if _party.is_empty() and not _controlledId.is_empty() and metaRef.has_method("BuildPartyOf"):
			_party = metaRef.BuildPartyOf(_controlledId)
		if _party.is_empty() and _controlledId.is_empty():
			_party = metaRef.BuildWorldParty()
		for _unit in _party:
			_unit["side"] = "blue"
		return {
			"party": _party,
			"enemies": BuildEnemySpecs(request.get("enemies", []), int(request.get("level", 0)), metaRef),
		}
	var _playerTeam: Dictionary = {}
	var _enemyTeam: Dictionary = {}
	var _hasPlayer := false
	if str(_attacker.get("kind", "")) == "player":
		_playerTeam = _attacker
		_enemyTeam = _defender
		_hasPlayer = true
	elif str(_defender.get("kind", "")) == "player":
		_playerTeam = _defender
		_enemyTeam = _attacker
		_hasPlayer = true
	if _hasPlayer:
		var _rawPlayerUnits: Variant = _playerTeam.get("units", [])
		var _party: Array = []
		if _rawPlayerUnits is Array and not (_rawPlayerUnits as Array).is_empty():
			_party = ResolveRequestParty({"party": _rawPlayerUnits})
		# 只有老请求没带 units 键才回退整张世界队伍 .
		if _party.is_empty() and not _playerTeam.has("units"):
			_party = metaRef.BuildWorldParty()
		for _unit in _party:
			_unit["side"] = "blue"
		return {
			"party": _party,
			"enemies": BuildEnemySpecs(_enemyTeam.get("units", []), 0, metaRef),
		}
	var _party: Array = BuildEnemySpecs(_attacker.get("units", []), 0, metaRef)
	var _enemies: Array = BuildEnemySpecs(_defender.get("units", []), 0, metaRef)
	for _unit in _party:
		_unit["side"] = "blue"
	return {"party": _party, "enemies": _enemies}


# 敌人规格转单位 .
func BuildEnemySpecs(rawSpecs: Variant, defaultLevel: int, metaRef) -> Array:
	var _units: Array = []
	if not (rawSpecs is Array):
		return _units
	for _raw in rawSpecs:
		var _spec: Dictionary = {}
		if _raw is String:
			_spec = {"enemyId": _raw}
		elif _raw is Dictionary:
			_spec = _raw
		else:
			continue
		var _enemyId := str(_spec.get("enemyId", "")).strip_edges()
		if _enemyId.is_empty():
			continue
		var _level := int(_spec.get("level", defaultLevel))
		var _uid := str(_spec.get("uid", ""))
		var _equipped: Array = _spec.get("equipped", []) if _spec.get("equipped") is Array else []
		var _unit: Dictionary = metaRef.BuildEnemy(_enemyId, _level, _uid, _equipped)
		if _unit.is_empty():
			continue
		_unit["side"] = "red"
		var _memberId := str(_spec.get("worldMemberId", ""))
		if not _memberId.is_empty():
			_unit["worldMemberId"] = _memberId
		_units.append(_unit)
	return _units


# 开战, 无头请求转无头路径 .
func StartBattle(request: Dictionary) -> Dictionary:
	if bool(request.get("headless", false)):
		return await StartHeadlessBattle(request)
	if active:
		return {"ok": false, "error": "battleBusy", "message": "另一场战斗尚未结束"}
	if HasHeadlessBattle():
		return {"ok": false, "error": "worldBattleActive", "message": "世界中还有其他战斗正在进行"}
	var _built := CreateBattleRuntime(request, false)
	if not bool(_built.get("ok", false)):
		return _built
	Runtime = _built.get("runtime")
	self.request = request.duplicate(true)
	active = true
	prepared = false
	completed = false
	result = {}
	# 玩家参战: 先关已开面板, 战斗界面独占画面 .
	ui.CloseAll()
	var _battleView = ui.OpenScreen(&"battle", {"service": self})
	if _battleView == null or not is_instance_valid(_battleView) or _battleView.is_queued_for_deletion():
		active = false
		Runtime = null
		self.request = {}
		prepared = false
		completed = false
		result = {}
		push_error("战斗界面打开失败，已取消本次战斗")
		return {"ok": false, "error": "battleViewFailed", "message": "战斗界面未能打开，请重试"}
	ModuleRef.Events().Dispatch(Topics.BATTLE_STARTED, self.request)
	var _result: Dictionary = await BattleFinished
	return _result


# 无头战斗, 不占玩家战斗锁 .
func StartHeadlessBattle(request: Dictionary) -> Dictionary:
	var _attackerId := ""
	var _defenderId := ""
	var _rawAttacker: Variant = request.get("attackerTeam", {})
	var _rawDefender: Variant = request.get("defenderTeam", {})
	if _rawAttacker is Dictionary:
		_attackerId = str((_rawAttacker as Dictionary).get("id", ""))
	if _rawDefender is Dictionary:
		_defenderId = str((_rawDefender as Dictionary).get("id", ""))
	if not LockHeadlessTeams(_attackerId, _defenderId):
		return {"ok": false, "error": "headlessBattleBusy", "message": "这些队伍已经在战斗中"}
	var _result: Dictionary = await RunHeadlessBattle(request)
	UnlockHeadlessTeams(_attackerId, _defenderId)
	return _result


# 跑一场无头战斗并结算 .
func RunHeadlessBattle(request: Dictionary) -> Dictionary:
	var _built := CreateBattleRuntime(request, true)
	if not bool(_built.get("ok", false)):
		return _built
	var _tree := Engine.get_main_loop() as SceneTree
	if _tree == null:
		return {"ok": false, "error": "headlessNoTree", "message": "无头战斗缺少场景树"}
	var _runnerScript := load(HEADLESS_RUNNER_PATH)
	if _runnerScript == null:
		return {"ok": false, "error": "headlessRunnerMissing", "message": "无头战斗驱动器未装载"}
	var _headlessRuntime = _built.get("runtime")
	var _runner = _runnerScript.new()
	var _coreResult: Dictionary = await _runner.Run(_headlessRuntime, _tree)
	if _coreResult.has("error"):
		return {"ok": false, "error": str(_coreResult.get("error", "headlessFailed")),
			"message": str(_coreResult.get("message", "无头战斗失败"))}
	var _result := PrepareHeadlessResult(request, _headlessRuntime)
	var _callback: Variant = request.get("resultCallback", null)
	if _callback is Callable and (_callback as Callable).is_valid():
		(_callback as Callable).call(_result)
	return _result


# 无头战斗结算 .
func PrepareHeadlessResult(request: Dictionary, headlessRuntime) -> Dictionary:
	var _coreResult: Dictionary = headlessRuntime.GetResult() if headlessRuntime != null else {}
	var _winner := str(_coreResult.get("winner", "none"))
	var _reason := str(_coreResult.get("reason", ""))
	var _ownerTeam := OwnerTeamId(request)
	var _ownerWon := OwnerWon(request, _winner, _reason)
	var _state: Dictionary = headlessRuntime.GetState() if headlessRuntime != null else {}
	var _ownerRewards: Dictionary = {}
	if _ownerWon:
		_ownerRewards = RewardPlan(request)
		if bool(request.get("EnemyExpEnabled", true)):
			var _expRows: Array = HeadlessExpRewards(request, _state)
			if not _expRows.is_empty():
				_ownerRewards["expRewards"] = _expRows
	SettleWorldDeaths(request, _state)
	return {
		"ok": true,
		"headless": true,
		"winner": _winner,
		"rounds": int(_coreResult.get("rounds", 0)),
		"reason": _reason,
		"log": _coreResult.get("log", []),
		"state": _state,
		"ownerTeam": _ownerTeam,
		"OwnerUnits": OwnerUnits(request),
		"OwnerWon": _ownerWon,
		"ownerRewards": _ownerRewards,
	}


# 归属方队伍单位快照 .
func OwnerUnits(request: Dictionary) -> Array:
	var _owner := OwnerTeamId(request)
	var _rawAttacker: Variant = request.get("attackerTeam", {})
	var _rawDefender: Variant = request.get("defenderTeam", {})
	var _team: Dictionary = {}
	if _rawAttacker is Dictionary and str((_rawAttacker as Dictionary).get("id", "")) == _owner:
		_team = _rawAttacker
	elif _rawDefender is Dictionary and str((_rawDefender as Dictionary).get("id", "")) == _owner:
		_team = _rawDefender
	var _result: Array = []
	var _units: Variant = _team.get("units", [])
	if _units is Array:
		for _raw in _units:
			if not (_raw is Dictionary):
				continue
			_result.append({
				"worldMemberId": str((_raw as Dictionary).get("worldMemberId", "")),
				"level": maxi(1, int((_raw as Dictionary).get("level", 1))),
			})
	return _result


# 建战斗内核并喂内容 .
func CreateBattleRuntime(request: Dictionary, headless: bool) -> Dictionary:
	var _runtimeScript := load(RUNTIME_PATH)
	if _runtimeScript == null:
		return {"ok": false, "error": "runtimeMissing", "message": "战斗链核心未装载"}
	var _resolved := ResolveRequestTeams(request, meta)
	var _party: Array = _resolved.get("party", [])
	var _enemies: Array = _resolved.get("enemies", [])
	enemyRoster = CountEnemyRoster(_enemies)
	if _party.is_empty():
		return {"ok": false, "error": "noParty", "message": "没有可上场的队伍"}
	if _enemies.is_empty():
		return {"ok": false, "error": "noEnemies", "message": "敌人数据缺失"}
	var _itemDefs := {}
	var _battleItems := {}
	for _row in data.Table("items"):
		if not (_row is Dictionary):
			continue
		if not ITEM_RULES.IsBattleItem(_row as Dictionary):
			continue
		var _key := str((_row as Dictionary).get("tag", "")).strip_edges()
		if _key.is_empty():
			_key = str((_row as Dictionary).get("name", "")).strip_edges()
		if _key.is_empty():
			_key = str((_row as Dictionary).get("id", ""))
		if _key.is_empty():
			continue
		_itemDefs[_key] = _row
		if not headless:
			var _qty: int = data.CountItem(_key)
			if _qty > 0:
				_battleItems[_key] = _qty
	var _content := {
		"skills": skills.All() if skills != null else IndexTable("skills"),
		"statuses": IndexTable("statuses"),
		"combatRules": ModuleRef.Assets().LoadJson("data/combatRules.json", {}),
		"items": _itemDefs,
		"battleItems": _battleItems,
	}
	var _battleRuntime = _runtimeScript.new()
	_battleRuntime.Setup(_party, _enemies, _content, int(request.get("seed", Time.get_ticks_usec())))
	if int(request.get("maxRounds", 0)) > 0:
		_battleRuntime.SetMaxRounds(int(request.get("maxRounds", 0)))
	_battleRuntime.SetAiService(AIMgr.Instance)
	return {"ok": true, "runtime": _battleRuntime}


# 空战斗物品恢复 .
func RestoreEmptyBattleItems() -> bool:
	if Runtime == null:
		return false
	var _itemDefs := {}
	var _battleItems := {}
	for _row in data.Table("items"):
		if not (_row is Dictionary) or not ITEM_RULES.IsBattleItem(_row as Dictionary):
			continue
		var _key := str((_row as Dictionary).get("tag", "")).strip_edges()
		if _key.is_empty():
			_key = str((_row as Dictionary).get("name", "")).strip_edges()
		if _key.is_empty():
			_key = str((_row as Dictionary).get("id", ""))
		if _key.is_empty():
			continue
		_itemDefs[_key] = _row
		var _qty: int = data.CountItem(_key)
		if _qty > 0:
			_battleItems[_key] = _qty
	return bool(Runtime.RestoreEmptyBattleItems("blue", _itemDefs, _battleItems))


# 结算预览与落账 .
func PrepareResult() -> Dictionary:
	if prepared:
		return result
	prepared = true
	var _coreResult: Dictionary = Runtime.GetResult() if Runtime != null else {}
	var _winner := str(_coreResult.get("winner", "none"))
	var _reason := str(_coreResult.get("reason", ""))
	# 统一三值结局: 胜利/失败/超时, 超时不算胜利 .
	var _outcome := "timeout"
	if _reason != "timeout" and _winner == "blue":
		_outcome = "victory"
	elif _reason != "timeout" and _winner == "red":
		_outcome = "defeat"
	var _victory := _outcome == "victory"
	var _rewards: Array = []
	var _currencyRewards := {}
	var _expRewards: Array = []
	var _ownerTeam := OwnerTeamId(request)
	var _ownerWon := OwnerWon(request, _winner, _reason)
	var _state: Dictionary = Runtime.GetState() if Runtime != null else {}
	var _partyAfter: Array = BuildPartyAfter(_state)
	var _partyWiped := IsPartyWiped(_partyAfter)
	var _eliteTaken: Dictionary = {}
	# 蓝方赢就按玩家发奖, owner_team 只表示发起方 .
	if HasPlayerTeam(request) and _victory:
		var _rewardPlan := RewardPlan(request)
		var _lootLists: Array = _rewardPlan.get("lootLists", [])
		if not _lootLists.is_empty() and data.has_method("GrantLootEntries"):
			for _rawList in _lootLists:
				if _rawList is Array:
					_rewards.append_array(data.GrantLootEntries(_rawList, 1))
		else:
			_rewards = data.GrantLoot(str(_rewardPlan.get("loot", "battleCommon")),
				int(_rewardPlan.get("lootCount", 1)))
		var _gold := int(_rewardPlan.get("gold", 0))
		var _dust := int(_rewardPlan.get("enchantDust", 0))
		data.AddCurrency("gold", _gold)
		data.AddCurrency("enchantDust", _dust)
		_currencyRewards = {"gold": _gold, "enchantDust": _dust}
		var _eliteDrop: Dictionary = GrantEliteEquipmentDrop(request)
		_rewards.append_array(_eliteDrop.get("rewards", []))
		_eliteTaken = _eliteDrop.get("taken", {})
		data.AddStat("wins", 1)
		_expRewards = GrantHeroExp(_partyAfter, _state)
	if HasPlayerTeam(request) and not _partyWiped:
		ApplyPostBattleRecover(_partyAfter)
	EnrichPartyAfter(_partyAfter)
	if HasPlayerTeam(request) and meta != null and meta.has_method("SetHeroBattleState"):
		for _row in _partyAfter:
			if _row is Dictionary:
				var _heroId := str((_row as Dictionary).get("heroId", ""))
				if not _heroId.is_empty():
					meta.SetHeroBattleState(_heroId, float(_row["hp"]), float(_row.get("mp", 0.0)))
	# 分裂队伍战败: 参战队伍没有主角则整队回池 .
	if HasPlayerTeam(request) and _partyWiped and meta != null:
		var _captain := ""
		if meta.has_method("CaptainId"):
			_captain = str(meta.CaptainId())
		var _partyIds: Array = []
		for _row in _partyAfter:
			if _row is Dictionary:
				var _memberId := str((_row as Dictionary).get("heroId", ""))
				if not _memberId.is_empty():
					_partyIds.append(_memberId)
		if not _captain.is_empty() and not _partyIds.has(_captain):
			if meta.has_method("ReturnDefeatedSplitToPool"):
				meta.ReturnDefeatedSplitToPool()
	if HasPlayerTeam(request):
		data.AddStat("battles", 1)
	# 棋战道具战后扣账, 用掉就没了 .
	var _usedItems: Dictionary = Runtime.ItemsUsed() if Runtime != null else {}
	for _itemKey in _usedItems.keys():
		var _spent := maxi(0, int(_usedItems[_itemKey]))
		if _spent > 0:
			data.TakeItem(str(_itemKey), _spent)
	# 战后蓝方状态快照, 回血与倒地由探索服务处理 .
	SettleWorldDeaths(request, _state)
	result = {
		"ok": true,
		"outcome": _outcome,
		"reason": _reason,
		"victory": _victory,
		"playerBattle": HasPlayerTeam(request),
		"playerVictory": HasPlayerTeam(request) and _victory,
		"enemyRoster": enemyRoster.duplicate(),
		"winner": _winner,
		"ownerTeam": _ownerTeam,
		"OwnerWon": _ownerWon,
		"rounds": int(_coreResult.get("rounds", 0)),
		"rewards": _rewards,
		"currencyRewards": _currencyRewards,
		"eliteEquipTaken": _eliteTaken,
		"expRewards": _expRewards,
		"log": _coreResult.get("log", []),
		"source": str(request.get("source", "")),
		"context": request.get("context", {}),
		"title": GetTitle(),
		"partyAfter": _partyAfter,
		"partyWiped": _partyWiped,
		# 战败处置交给战败结算画面 .
		"defeatChoice": bool(request.get("defeatChoice", false)),
	}
	ModuleRef.Events().Dispatch(Topics.BATTLE_FINISHED, result)
	return result


# 收尾并广播战斗结束 .
func CompleteBattle() -> void:
	if completed:
		return
	if not prepared:
		PrepareResult()
	completed = true
	active = false
	BattleFinished.emit(result)
	# 结算面板已关后再算战斗场景离开, 音频据此切场 .
	ModuleRef.Events().Dispatch(Topics.BATTLE_CLOSED, result)


# 归属方队伍 id .
func OwnerTeamId(request: Dictionary) -> String:
	var _owner := str(request.get("ownerTeam", "")).strip_edges()
	if not _owner.is_empty():
		return _owner
	var _rawAttacker: Variant = request.get("attackerTeam", {})
	if _rawAttacker is Dictionary:
		return str((_rawAttacker as Dictionary).get("id", "player"))
	return "player"


# 归属方是否胜 .
func OwnerWon(request: Dictionary, winner: String, reason: String) -> bool:
	if reason == "timeout" or not winner in ["blue", "red"]:
		return false
	var _rawAttacker: Variant = request.get("attackerTeam", {})
	var _rawDefender: Variant = request.get("defenderTeam", {})
	var _attackerMissing := not (_rawAttacker is Dictionary) or (_rawAttacker as Dictionary).is_empty()
	var _defenderMissing := not (_rawDefender is Dictionary) or (_rawDefender as Dictionary).is_empty()
	if _attackerMissing or _defenderMissing:
		return winner == "blue"
	var _attacker: Dictionary = _rawAttacker
	var _defender: Dictionary = _rawDefender
	var _owner := OwnerTeamId(request)
	if _owner == str(_attacker.get("id", "")):
		return winner == ("red" if str(_defender.get("kind", "")) == "player" else "blue")
	if _owner == str(_defender.get("id", "")):
		return winner == ("blue" if str(_attacker.get("kind", "")) == "player" else "red")
	return false


# 奖励计划 .
func RewardPlan(request: Dictionary) -> Dictionary:
	return {
		"loot": str(request.get("loot", "")),
		"lootCount": int(request.get("lootCount", 1)),
		"lootLists": LootListsForRequest(request),
		"exp": maxi(0, int(request.get("expReward", 0))),
		"gold": 18 + int(request.get("level", 1)) * 5,
		"enchantDust": 2 if bool(request.get("isBoss", false)) else 1,
	}


# 掉落来源: 请求列表优先, 其次敌人内联, 再按敌人 id 查表 .
func LootListsForRequest(request: Dictionary) -> Array:
	var _lists: Array = []
	var _rawLists: Variant = request.get("lootLists", [])
	if _rawLists is Array:
		for _raw in _rawLists:
			if _raw is Array and not (_raw as Array).is_empty():
				_lists.append((_raw as Array).duplicate(true))
	if not _lists.is_empty():
		return _lists
	var _rawEnemies: Variant = request.get("enemies", [])
	if not (_rawEnemies is Array):
		return _lists
	for _raw in (_rawEnemies as Array):
		var _enemyId := ""
		var _inlineLoot: Variant = null
		if _raw is String:
			_enemyId = str(_raw)
		elif _raw is Dictionary:
			_enemyId = str((_raw as Dictionary).get("enemyId", ""))
			_inlineLoot = (_raw as Dictionary).get("lootList", null)
		if _inlineLoot is Array and not (_inlineLoot as Array).is_empty():
			_lists.append((_inlineLoot as Array).duplicate(true))
			continue
		if _enemyId.is_empty() or data == null or not data.has_method("Enemy"):
			continue
		var _def: Dictionary = data.Enemy(_enemyId)
		var _loot: Variant = _def.get("loot", [])
		if _loot is Array and not (_loot as Array).is_empty():
			_lists.append((_loot as Array).duplicate(true))
	return _lists


# 胜利经验结算 .
func GrantHeroExp(partyAfter: Array, state: Dictionary) -> Array:
	if meta == null:
		return []
	var _enemyLevels: Array = []
	for _raw in state.get("units", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("side", "")) == "red":
			_enemyLevels.append(maxi(1, int((_raw as Dictionary).get("level", 1))))
	if _enemyLevels.is_empty():
		return []
	var _participants: Array = []
	var _seen: Dictionary = {}
	for _raw in partyAfter:
		if not (_raw is Dictionary):
			continue
		var _unit: Dictionary = _raw
		var _heroId := str(_unit.get("heroId", ""))
		if _heroId.is_empty() or _seen.has(_heroId) or not meta.OwnsHero(_heroId):
			continue
		_seen[_heroId] = true
		_participants.append({
			"id": _heroId,
			"level": meta.HeroLevel(_heroId),
			"contribution": maxi(0, int(_unit.get("contribution", 0))),
		})
	if _participants.is_empty():
		return []
	var _rows: Array = PlanExpRows(_participants, _enemyLevels, CombatRules())
	var _rewards: Array = []
	for _raw in _rows:
		var _row: Dictionary = _raw
		var _heroId := str(_row.get("id", ""))
		var _amount := maxi(1, int(_row.get("exp", 0)))
		var _levelBefore := int(_row.get("levelBefore", 1))
		meta.AddHeroExp(_heroId, _amount)
		var _levelAfter: int = meta.HeroLevel(_heroId)
		_rewards.append({
			"heroId": _heroId,
			"exp": _amount,
			"levelBefore": _levelBefore,
			"levelAfter": _levelAfter,
			"levelUp": _levelAfter > _levelBefore,
			"expAfter": meta.HeroExp(_heroId),
		})
	return _rewards


# 公共经验分配: 基础份额加按战功切附加池 .
func PlanExpRows(participants: Array, enemyLevels: Array, rules: Dictionary) -> Array:
	var _baseShare := clampf(float(rules.get("expBaseShare", 0.5)), 0.0, 1.0)
	var _rows: Array = []
	var _totalExtra := 0
	var _totalContribution := 0
	for _raw in participants:
		if not (_raw is Dictionary):
			continue
		var _entry: Dictionary = _raw
		var _level := maxi(1, int(_entry.get("level", 1)))
		var _pool := ExpPoolFor(_level, enemyLevels, rules)
		var _base := maxi(1, int(round(float(_pool) * _baseShare)))
		var _extra := maxi(0, _pool - _base)
		var _contribution := maxi(0, int(_entry.get("contribution", 0)))
		_rows.append({
			"id": str(_entry.get("id", "")),
			"levelBefore": _level,
			"exp": _base,
			"extra": _extra,
			"contribution": _contribution,
		})
		_totalExtra += _extra
		_totalContribution += _contribution
	if _rows.is_empty():
		return _rows
	if _totalExtra > 0:
		if _totalContribution > 0:
			var _assigned := 0
			for _row in _rows:
				var _share := int(floor(float(_totalExtra) * float(int((_row as Dictionary).get("contribution", 0))) / float(_totalContribution)))
				(_row as Dictionary)["exp"] = int((_row as Dictionary).get("exp", 0)) + _share
				_assigned += _share
			var _ranked := _rows.duplicate()
			_ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return int(a.get("contribution", 0)) > int(b.get("contribution", 0)))
			var _remainder := _totalExtra - _assigned
			for _i in range(_remainder):
				var _row: Dictionary = _ranked[_i % _ranked.size()]
				_row["exp"] = int(_row.get("exp", 0)) + 1
		else:
			var _each := int(floor(float(_totalExtra) / float(_rows.size())))
			for _row in _rows:
				(_row as Dictionary)["exp"] = int((_row as Dictionary).get("exp", 0)) + _each
			var _remainder := _totalExtra - _each * _rows.size()
			for _i in range(_remainder):
				var _row: Dictionary = _rows[_i]
				_row["exp"] = int(_row.get("exp", 0)) + 1
	return _rows


# 无头战斗归属方经验 .
func HeadlessExpRewards(request: Dictionary, state: Dictionary) -> Array:
	var _owner := OwnerTeamId(request)
	var _rawAttacker: Variant = request.get("attackerTeam", {})
	var _rawDefender: Variant = request.get("defenderTeam", {})
	var _ownerTeam: Dictionary = {}
	var _otherTeam: Dictionary = {}
	if _rawAttacker is Dictionary and str((_rawAttacker as Dictionary).get("id", "")) == _owner:
		_ownerTeam = _rawAttacker
		_otherTeam = _rawDefender if _rawDefender is Dictionary else {}
	elif _rawDefender is Dictionary and str((_rawDefender as Dictionary).get("id", "")) == _owner:
		_ownerTeam = _rawDefender
		_otherTeam = _rawAttacker if _rawAttacker is Dictionary else {}
	var _enemyLevels: Array = []
	for _raw in _otherTeam.get("units", []):
		if _raw is Dictionary:
			_enemyLevels.append(maxi(1, int((_raw as Dictionary).get("level", 1))))
	if _enemyLevels.is_empty():
		return []
	var _contributions: Dictionary = {}
	for _raw in state.get("units", []):
		if not (_raw is Dictionary):
			continue
		var _unit: Dictionary = _raw
		var _memberId := str(_unit.get("worldMemberId", ""))
		if _memberId.is_empty():
			continue
		_contributions[_memberId] = maxi(0, int(_unit.get("damageDealt", 0))) \
			+ maxi(0, int(_unit.get("healingDone", 0)))
	var _participants: Array = []
	for _raw in _ownerTeam.get("units", []):
		if not (_raw is Dictionary):
			continue
		var _unit: Dictionary = _raw
		var _memberId := str(_unit.get("worldMemberId", "")).strip_edges()
		if _memberId.is_empty():
			continue
		_participants.append({
			"id": _memberId,
			"level": maxi(1, int(_unit.get("level", 1))),
			"contribution": int(_contributions.get(_memberId, 0)),
		})
	if _participants.is_empty():
		return []
	return PlanExpRows(_participants, _enemyLevels, CombatRules())


# 单个英雄经验池 .
func ExpPoolFor(heroLevel: int, enemyLevels: Array, rules: Dictionary) -> int:
	var _enemyBase := maxf(0.0, float(rules.get("expEnemyBase", 10.0)))
	var _enemyPerLevel := maxf(0.0, float(rules.get("expEnemyLevel", 4.0)))
	var _diffStep := maxf(0.0, float(rules.get("expLevelDiffStep", 0.08)))
	var _diffMin := clampf(float(rules.get("expLevelDiffMin", 0.2)), 0.01, 1.0)
	var _diffMax := maxf(_diffMin, float(rules.get("expLevelDiffMax", 3.0)))
	var _total := 0.0
	for _raw in enemyLevels:
		var _enemyLevel := maxi(1, int(_raw))
		var _baseExp := _enemyBase + _enemyPerLevel * float(_enemyLevel - 1)
		var _factor := clampf(1.0 + float(_enemyLevel - heroLevel) * _diffStep, _diffMin, _diffMax)
		_total += _baseExp * _factor
	return maxi(1, int(round(_total)))


# 战后 1% 恢复 .
static func ApplyPostBattleRecover(partyAfter: Array) -> void:
	for _raw in partyAfter:
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		var _maxHp := maxf(0.0, float(_row.get("maxHp", 0.0)))
		var _maxMp := maxf(0.0, float(_row.get("maxMp", 0.0)))
		var _maxRp := maxf(0.0, float(_row.get("maxRp", 0.0)))
		if _maxHp > 0.0:
			_row["hp"] = minf(_maxHp, float(_row.get("hp", 0.0)) + _maxHp * POST_BATTLE_RECOVER_RATIO)
		if _maxMp > 0.0:
			_row["mp"] = minf(_maxMp, float(_row.get("mp", 0.0)) + _maxMp * POST_BATTLE_RECOVER_RATIO)
		if _maxRp > 0.0:
			_row["rp"] = minf(_maxRp, float(_row.get("rp", 0.0)) + _maxRp * POST_BATTLE_RECOVER_RATIO)
		_row["alive"] = float(_row.get("hp", 0.0)) > 0.0


# 补充战后等级与经验 .
func EnrichPartyAfter(partyAfter: Array) -> void:
	if meta == null:
		return
	for _raw in partyAfter:
		if not (_raw is Dictionary):
			continue
		var _unit: Dictionary = _raw
		var _heroId := str(_unit.get("heroId", ""))
		if _heroId.is_empty() or not meta.OwnsHero(_heroId):
			continue
		_unit["level"] = meta.HeroLevel(_heroId)
		_unit["exp"] = meta.HeroExp(_heroId)


# 战斗数值规则 .
func CombatRules() -> Dictionary:
	if ModuleRef == null:
		return {}
	return ModuleRef.Assets().LoadJson("data/combatRules.json", {})


# 被击败的精英队伍 .
func DefeatedEliteTeam(request: Dictionary) -> Dictionary:
	for _key in ["defenderTeam", "attackerTeam"]:
		var _raw: Variant = request.get(_key, {})
		if not (_raw is Dictionary):
			continue
		var _team: Dictionary = _raw
		if str(_team.get("kind", "")) == "elite":
			return _team
	return {}


# 精英穿戴装备按概率掉给玩家 .
func GrantEliteEquipmentDrop(request: Dictionary) -> Dictionary:
	var _granted: Array = []
	var _taken := {"teamId": "", "uids": []}
	var _team := DefeatedEliteTeam(request)
	if _team.is_empty() or meta == null or not meta.has_method("ImportEquipmentInstance"):
		return {"rewards": _granted, "taken": _taken}
	_taken["teamId"] = str(_team.get("id", ""))
	var _chance := clampf(float(request.get("eliteEquipDropChance",
		CombatRules().get("eliteEquipDropChance", ELITE_EQUIP_DROP_DEFAULT))), 0.0, 1.0)
	if _chance <= 0.0:
		return {"rewards": _granted, "taken": _taken}
	var _rng := RandomNumberGenerator.new()
	_rng.randomize()
	for _rawUnit in _team.get("units", []):
		if not (_rawUnit is Dictionary):
			continue
		var _worn: Variant = (_rawUnit as Dictionary).get("equipped", [])
		if not (_worn is Array):
			continue
		for _rawItem in (_worn as Array):
			if not (_rawItem is Dictionary):
				continue
			if _rng.randf() >= _chance:
				continue
			var _item: Dictionary = _rawItem
			var _imported: Dictionary = meta.ImportEquipmentInstance(_item)
			if not bool(_imported.get("ok", false)):
				continue
			_granted.append({
				"id": str(_item.get("defId", "")),
				"qty": 1,
				"name": str(_item.get("name", "")),
			})
			var _sourceUid := str(_item.get("uid", ""))
			if not _sourceUid.is_empty():
				(_taken["uids"] as Array).append(_sourceUid)
	return {"rewards": _granted, "taken": _taken}


# 请求里是否有玩家队伍 .
func HasPlayerTeam(request: Dictionary) -> bool:
	var _rawAttacker: Variant = request.get("attackerTeam", {})
	var _rawDefender: Variant = request.get("defenderTeam", {})
	if not (_rawAttacker is Dictionary) or not (_rawDefender is Dictionary):
		return true
	var _attacker: Dictionary = _rawAttacker
	var _defender: Dictionary = _rawDefender
	if _attacker.is_empty() and _defender.is_empty():
		return true
	return str(_attacker.get("kind", "")) == "player" \
		or str(_defender.get("kind", "")) == "player"


# 只判实际阵亡的世界成员 .
func SettleWorldDeaths(request: Dictionary, state: Dictionary) -> void:
	var _allowed: Dictionary = {}
	var _rawIds: Variant = request.get("worldMonsterIds", [])
	if _rawIds is Array:
		for _raw in _rawIds:
			_allowed[str(_raw)] = true
	var _legacyId := str(request.get("worldMonsterId", ""))
	if not _legacyId.is_empty():
		_allowed[_legacyId] = true
	if _allowed.is_empty():
		return
	var _sent := {}
	for _raw in state.get("units", []):
		if not (_raw is Dictionary):
			continue
		var _unit: Dictionary = _raw
		if float(_unit.get("hp", 1.0)) > 0.0:
			continue
		var _memberId := str(_unit.get("worldMemberId", ""))
		if _memberId.is_empty():
			var _uid := str(_unit.get("uid", ""))
			if _uid.begins_with("world:"):
				_memberId = _uid.substr(6)
		if _memberId.is_empty() or not _allowed.has(_memberId) or _sent.has(_memberId):
			continue
		_sent[_memberId] = true
		ModuleRef.Events().Dispatch(Topics.MONSTER_DIED, {"id": _memberId, "source": "worldBattle"})


# 取战斗状态 .
func GetState() -> Dictionary:
	if Runtime == null:
		return {}
	return Runtime.GetState()


# 解析请求 party 为蓝方队伍 .
static func ResolveRequestParty(request: Dictionary) -> Array:
	var _raw: Variant = request.get("party", [])
	if not (_raw is Array):
		return []
	var _party: Array = []
	for _rawUnit in (_raw as Array):
		if not (_rawUnit is Dictionary):
			continue
		var _unit: Dictionary = (_rawUnit as Dictionary).duplicate(true)
		_unit["side"] = "blue"
		_party.append(_unit)
	return _party


# 从状态生成 party_after .
static func BuildPartyAfter(state: Dictionary) -> Array:
	var _result: Array = []
	var _rawUnits: Variant = state.get("units", [])
	if not (_rawUnits is Array):
		return _result
	for _rawUnit in (_rawUnits as Array):
		if not (_rawUnit is Dictionary):
			continue
		var _unit: Dictionary = _rawUnit
		if str(_unit.get("side", "")) != "blue":
			continue
		var _hp := float(_unit.get("hp", 0.0))
		var _maxHp := float(_unit.get("maxHp", 0.0))
		var _rawSkills: Variant = _unit.get("skills", [])
		var _rawStatuses: Variant = _unit.get("statuses", {})
		var _size: Vector2i = _unit.get("size", Vector2i(1, 1))
		var _damageDealt := int(_unit.get("damageDealt", 0))
		var _healingDone := int(_unit.get("healingDone", 0))
		_result.append({
			"uid": str(_unit.get("uid", "")),
			"heroId": str(_unit.get("heroId", "")),
			"name": str(_unit.get("name", "")),
			"level": int(_unit.get("level", 1)),
			"sizeW": maxi(1, _size.x),
			"sizeH": maxi(1, _size.y),
			"hp": _hp,
			"maxHp": _maxHp,
			"mp": float(_unit.get("mp", 0.0)),
			"maxMp": float(_unit.get("maxMp", 0.0)),
			"rp": float(_unit.get("rp", 0.0)),
			"maxRp": float(_unit.get("maxRp", 0.0)),
			"alive": _hp > 0.0,
			"damageDealt": _damageDealt,
			"healingDone": _healingDone,
			"contribution": _damageDealt + _healingDone,
			"skills": (_rawSkills as Array).duplicate(true) if _rawSkills is Array else [],
			"statuses": (_rawStatuses as Dictionary).duplicate(true) if _rawStatuses is Dictionary else {},
		})
	return _result


# 全队是否全灭 .
static func IsPartyWiped(partyAfter: Array) -> bool:
	for _rawUnit in partyAfter:
		if _rawUnit is Dictionary and float((_rawUnit as Dictionary).get("hp", 0.0)) > 0.0:
			return false
	return true


# 表转索引字典 .
func IndexTable(tableName: String) -> Dictionary:
	var _rows: Array = data.Table(tableName)
	var _index: Dictionary = {}
	for _row in _rows:
		if _row is Dictionary:
			var _key := str(_row.get("tag", "")).strip_edges()
			if _key.is_empty():
				_key = str(_row.get("name", "")).strip_edges()
			if _key.is_empty():
				_key = str(_row.get("id", ""))
			_index[_key] = _row
	return _index
