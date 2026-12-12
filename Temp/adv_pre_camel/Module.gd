extends GameModule

# 冒险 .
var adventure: AdventureService

# 常量: NPCdialogue宿主 .
const NPC_DIALOGUE_HOST := preload("res://Assets/Scripts/Adventure/NpcDialogueHost.gd")


# 装配 .
func Setup() -> bool:
	adventure = AdventureService.new()
	RegisterService(ConstDefine.SERVICE_ADVENTURE, adventure)
	AdventureMgr.Bind(adventure)
	return true


# activate .
func Activate() -> bool:
	# 世界/营地/房间的切换统一由场景根 Main 控制器接消息；模块只保留服务入口。
	# NPC 对话/事件宿主（2026-11-23 重建）：交谈、选项事件、直接触发都归它。
	var _host := NPC_DIALOGUE_HOST.new()
	_host.name = "NpcDialogueHost"
	add_child(_host)
	_host.Setup()
	return true


# 拆除 .
func Teardown() -> void:
	AdventureMgr.Unbind(adventure)
	adventure = null
	super.Teardown()
