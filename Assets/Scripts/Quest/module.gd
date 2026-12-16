extends GameModule

# 任务模块 , 独立读取任务表并挂载两块面板 , 外部统一通过 QuestMgr 调用 .
# 依赖 data, 面板热更只需替换 Quest 目录下的独立 tscn .

# 任务服务 .
var quest: QuestService


# 装配 .
func Setup() -> bool:
	quest = QuestService.new()
	if not quest.Setup(self):
		push_error("QuestService 初始化失败")
		return false
	RegisterService(ConstDefine.SERVICE_QUEST, quest)
	QuestMgr.Bind(quest)
	return true


# 拆除 .
func Teardown() -> void:
	QuestMgr.Unbind(quest)
	if quest != null:
		quest.DetachHud()
	quest = null
	super.Teardown()