extends GameModule

# 本地战斗权威脚本 .
const LOCAL_BATTLE_AUTHORITY_SCRIPT := preload("res://Assets/Scripts/Core/authority/LocalBattleAuthority.gd")

# 战斗模块: 装配技能与战斗服务, 订阅开战请求并预热资源 .

# 技能服务 .
var Skills: SkillService
# 战斗服务 .
var Battles: BattleService
# 战斗权威 .
var Authority: BattleAuthority = null
# 开战预热资产引用, 必须持住防缓存回收 .
var warmAssets: Array = []


# 装配技能与战斗服务 .
func Setup() -> bool:
	Skills = SkillService.new()
	# 技能服务初始化失败就中止 .
	if not Skills.Setup(self):
		push_error("SkillService 初始化失败")
		return false
	RegisterService(ConstDefine.SERVICE_SKILLS, Skills)
	Battles = BattleService.new()
	# 战斗服务初始化失败就中止 .
	if not Battles.Setup(self):
		push_error("BattleService 初始化失败")
		return false
	# 本地战斗权威并绑定战斗服务 .
	Authority = LOCAL_BATTLE_AUTHORITY_SCRIPT.new()
	Authority.Bind(Battles)
	Battles.SetAuthority(Authority)
	RegisterService(ConstDefine.SERVICE_BATTLE, Battles)
	BattleMgr.Bind(Battles)
	return true


# 登记战斗界面并订阅开战请求 .
func Activate() -> bool:
	# 界面管理器 .
	var _ui = UIMgr.Instance
	if _ui != null:
		_ui.RegisterView(&"battle", "res://Assets/Resources/UI/Battle/TacticsView.tscn")
	# 谁想开打都发 battle.requested, 界面按钮不必认识战斗模块 .
	Events().Subscribe(Topics.BATTLE_REQUESTED, OnBattleRequested, 0, false, self)
	WarmBattleAssets()
	return true


# 预热战斗核与界面场景, 避免首战卡顿 .
func WarmBattleAssets() -> void:
	warmAssets.append(load(BattleService.RUNTIME_PATH))
	# 战斗界面场景 .
	var _packed := load("res://Assets/Resources/UI/Battle/TacticsView.tscn") as PackedScene
	if _packed == null:
		return
	warmAssets.append(_packed)
	# 预热实例 .
	var _warm: Node = _packed.instantiate()
	if _warm != null:
		_warm.free()


# 收到开战请求就开战 .
func OnBattleRequested(payload: Variant) -> void:
	# 开战请求参数 .
	var _request: Dictionary = payload if payload is Dictionary else {}
	if _request.is_empty() or Battles == null:
		return
	if Authority != null:
		await Authority.StartAsync(_request)
	else:
		await Battles.StartBattle(_request)


# 摘掉战斗与技能服务 .
func Teardown() -> void:
	BattleMgr.Unbind(Battles)
	Authority = null
	Battles = null
	Skills = null
	warmAssets.clear()
	super.Teardown()
