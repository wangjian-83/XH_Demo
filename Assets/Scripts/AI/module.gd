extends GameModule

# AI 模块：向战斗层暴露 AIService，运行时只读取 Assets/Config/ai 下的 JSON 图。

# 关系库入口 .
const RELATION_MGR := preload("res://Assets/Scripts/AI/libraries/relation/RelationMgr.gd")
# 关系库实现 .
const RELATION_SERVICE := preload("res://Assets/Scripts/AI/libraries/relation/RelationService.gd")
# 知识库入口 .
const KNOWLEDGE_MGR := preload("res://Assets/Scripts/AI/libraries/knowledge/KnowledgeMgr.gd")
# 知识库实现 .
const KNOWLEDGE_SERVICE := preload("res://Assets/Scripts/AI/libraries/knowledge/KnowledgeService.gd")

# 开关配置路径 .
const SETTINGS_PATH := "data/aiSettings.json"

# AI 服务实例 .
var Service: AIService
# 关系库实例 .
var Relation = null
# 知识库实例 .
var Knowledge = null
# 扩展库开关（aiSettings.json 的 libraries 段） .
var libraries: Dictionary = {}


# 初始化 AI 服务与各库。
func Setup() -> bool:
	Service = AIService.new()
	if not Service.Setup(self):
		push_error("AIService 初始化失败")
		return false
	RegisterService(ConstDefine.SERVICE_AI, Service)
	AIMgr.Bind(Service)
	# 读取扩展库开关, 缺省全开
	libraries = {"relation": true, "knowledge": true}
	var _raw: Variant = Assets().LoadJson(SETTINGS_PATH, {})
	if _raw is Dictionary and (_raw as Dictionary).get("libraries", null) is Dictionary:
		var _libs: Dictionary = (_raw as Dictionary)["libraries"]
		for _key in libraries.keys():
			if _libs.has(_key) and (_libs[_key] is bool):
				libraries[_key] = _libs[_key]
	# 关系库：独立可拔；拔出时取值恒 0，行为树条件自然落空
	if bool(libraries.get("relation", true)):
		Relation = RELATION_SERVICE.new()
		if Relation.Setup(Assets()):
			RELATION_MGR.Bind(Relation)
		else:
			push_warning("RelationService 初始化失败，关系库保持拔出（AI 行为不变）")
			Relation = null
	# 知识库：独立可拔；拔出时谁都不掌握知识, 占位符原样保留
	if bool(libraries.get("knowledge", true)):
		Knowledge = KNOWLEDGE_SERVICE.new()
		if Knowledge.Setup(Assets()):
			KNOWLEDGE_MGR.Bind(Knowledge)
		else:
			push_warning("KnowledgeService 初始化失败，知识库保持拔出（AI 行为不变）")
			Knowledge = null
	return true


# 摘掉 AI 与各扩展库 .
func Teardown() -> void:
	KNOWLEDGE_MGR.Unbind(Knowledge)
	Knowledge = null
	RELATION_MGR.Unbind(Relation)
	Relation = null
	AIMgr.Unbind(Service)
	Service = null
	super.Teardown()
