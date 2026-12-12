extends GameModule

# AI 模块：向战斗层暴露 AIService，运行时只读取 Assets/Config/ai 下的 JSON 图。

# 记忆插座：预载同名入口，不依赖编辑器的 global class 缓存。
@warning_ignore("shadowed_global_identifier")
# 记忆入口 .
const MEMORY_MGR := preload("res://Assets/Scripts/AI/MemoryMgr.gd")
# 记忆分支真实现（空壳期）：记忆是 AI 之上的独立分支，setup 失败只保持拔出，不拖垮模块。
@warning_ignore("shadowed_global_identifier")
# 记忆服务 .
const MEMORY_SERVICE := preload("res://Assets/Scripts/AI/MemoryService.gd")

# AI 服务实例 .
var Service: AIService
# 记忆服务实例 .
var Memory = null


# 装配 AI 服务与记忆分支 .
func Setup() -> bool:
	Service = AIService.new()
	if not Service.Setup(self):
		push_error("AIService 初始化失败")
		return false
	RegisterService(ConstDefine.SERVICE_AI, Service)
	AIMgr.Bind(Service)
	# 记忆分支：独立可拔插件；拔出（未装 / setup 失败 / teardown）时 AI 与项目行为不变。
	Memory = MEMORY_SERVICE.new()
	if Memory.Setup(self):
		MEMORY_MGR.Bind(Memory)
	else:
		push_warning("MemoryService 初始化失败，记忆分支保持拔出（AI 行为不变）")
		Memory = null
	return true


# 摘掉 AI 与记忆服务 .
func Teardown() -> void:
	MEMORY_MGR.Unbind(Memory)
	Memory = null
	AIMgr.Unbind(Service)
	Service = null
	super.Teardown()
