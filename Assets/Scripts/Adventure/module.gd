extends GameModule

# 冒险服务实例 .
var adventure: AdventureService

# NPC 对话宿主脚本 .
const NPC_DIALOGUE_HOST := preload("res://Assets/Scripts/Adventure/NpcDialogueHost.gd")


# 装配冒险服务并登记到服务注册表 .
func Setup() -> bool:
	adventure = AdventureService.new()
	adventure.BindEvents(Events())
	RegisterService(ConstDefine.SERVICE_ADVENTURE, adventure)
	AdventureMgr.Bind(adventure)
	return true


# 激活时创建 NPC 对话宿主 .
func Activate() -> bool:
	# 世界 , 营地和房间之间的切换由场景根 Main 控制器统一接收消息 , 模块只保留服务入口 .
	# NPC 对话与事件宿主 , 负责交谈，选项事件和直接触发 .
	var _host := NPC_DIALOGUE_HOST.new()
	_host.name = "NpcDialogueHost"
	add_child(_host)
	_host.Setup()
	return true


# 卸载时解绑冒险服务 .
func Teardown() -> void:
	if adventure != null:
		adventure.BindEvents(null)
	AdventureMgr.Unbind(adventure)
	adventure = null
	super.Teardown()
