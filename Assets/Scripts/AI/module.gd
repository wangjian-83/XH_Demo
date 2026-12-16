extends GameModule

# AI 模块：向战斗层暴露 AIService，运行时只读取 Assets/Config/ai 下的 JSON 图。

# 预先加载记忆服务入口，避免依赖编辑器里的全局类缓存。
@warning_ignore("shadowed_global_identifier")
# 记忆入口 .
const MEMORY_MGR := preload("res://Assets/Scripts/AI/MemoryMgr.gd")
# 记忆服务（现在是空实现）：记忆是 AI 之上的独立分支，setup 失败就保持关闭，不影响整个模块。
@warning_ignore("shadowed_global_identifier")
# 记忆服务 .
const MEMORY_SERVICE := preload("res://Assets/Scripts/AI/MemoryService.gd")

# AI 服务实例 .
var Service: AIService
# 记忆服务实例 .
var Memory = null


# 初始化 AI 服务和记忆服务。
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
