extends RefCounted

# NPC 日常执行器的世界侧门面, 由视图注入 Callable, 执行器不直接依赖 WorldView 和节点

# 投递对话事件, 参数为目标角色/事件编号/来源角色/是否期待回应, 返回是否投递成功
var DeliverEvent: Callable = Callable()
# 让指定说话人对目标说一句台词, 返回包含是否期待回应与台词编号的结果
var SayLine: Callable = Callable()
# 按住对话中的听话人, 参数为 NPC 编号/秒数/说话人编号, 让双方等上一句念完再继续
var HoldDialogue: Callable = Callable()
# 按 NPC 表编号找到对应的 actor 字典, uid 与该 NPC 自己的黑板一致
var ActorOfNpc: Callable = Callable()
# 把 actor 的 uid 还原成 NPC 表编号, uid 格式为 npc 加视图编号加对象编号
var NpcIdOfUid: Callable = Callable()

# 读取英雄当前所在格子坐标
var HeroCell: Callable = Callable()
# 读取当前受控角色的角色编号（角色表 id），关系库按角色记录事件来源
var ControlledRoleId: Callable = Callable()
# 世界寻路, 从起点格到终点格返回格子数组, 含两端点且首格是脚下格
var path: Callable = Callable()
# 判断一格是不是地形阻挡格, 走路和生成共用同一份阻挡表
var solid: Callable = Callable()
# 判断这一格的仓库里有没有物件, NPC 与建筑和资源都算占用
var occupied: Callable = Callable()
# 读取当前地图尺寸, 返回横向格数与纵向格数
var MapSize: Callable = Callable()
# 读取当前游戏小时, 取值 0.0 到 24.0, 来自顶部时钟的小数小时
var NowHour: Callable = Callable()
# 读取顶部时钟的昼夜判定, 是否处于白天
var IsDay: Callable = Callable()
# 读取进游戏第几个游戏日, 行为树按它取 NPC 当天随机数, 未注入时按第 0 天
var DayIndex: Callable = Callable()
# 判断这一格是否落在雨区里
var InRain: Callable = Callable()
# 读取世界侧每秒缓存的背包计数, 字典键为物品定义编号, 值为数量
var items: Callable = Callable()
# 读取世界侧每秒缓存的任务状态, 字典键为任务编号, 值为 0 未接 1 可接 2 已完成
var quests: Callable = Callable()
# 发布交谈请求, 由视图注入事件派发回调
var talk: Callable = Callable()
# 读取世界玩家的金币数量, 由视图注入数据模块查询回调
var gold: Callable = Callable()
# 扫描指定格周围半径内的社交近邻快照, 每项包含编号/格子/距离/是否愤怒/名字, 是否愤怒由视图按情绪层当前情绪判定, 隐藏中的 NPC 不返回
var NpcScan: Callable = Callable()
# 扫描指定格周围半径内的可破坏物近邻快照, 每项包含编号/格子/距离/变体
var PropScan: Callable = Callable()
# 发布跨 NPC 的情绪事件, 安抚/辱骂/被攻击/嘲讽等事件统一走情绪事件主题, 执行器不直接调用情绪层
var EmotionEvent: Callable = Callable()
# 判定 AI 的细节档位, 返回 0 表示视野内按近档每拍决策, 返回 1 表示视野外按远档间隔降频
var ViewTier: Callable = Callable()
# 读取任务编号表, 由视图懒加载缓存, 读不到时返回空表, 任务状态自然为空
var QuestIds: Callable = Callable()
# 设置 NPC 朝向, 翻转立绘贴图并同步黄色透视环
var SetFacing: Callable = Callable()
# 对话事件单槽的存活时长, 单位秒
var DialogueEventTtl: float = 5.0
# 取物件层扁平子件列表, 作为 NPC 遮挡判定的候选框
var ObjectChildren: Callable = Callable()
# 判断遮挡物是否画在 NPC 棋子前面, 下沿同高时横向中心更小者在前
var DrawsInFront: Callable = Callable()
# 采样物件贴图指定位置的透明度
var AlphaAt: Callable = Callable()
# 进屋：在绑定建筑的在屋名单里记一条（id + 名字）并发进屋消息，由视图注入
var NpcEnterBuilding: Callable = Callable()
# 出屋：从绑定建筑的在屋名单里移除并发出门消息，由视图注入
var NpcLeaveBuilding: Callable = Callable()
# 地点库：按地点种类找最近物件实例，返回 {kind, id, variant, name, cell, dist}，找不到返回空字典
var PlaceNearest: Callable = Callable()
# 地点库：求地点实例的可站落脚格，参数为实例字典与自己的物件字典，找不到返回负一格
var PlaceStandCell: Callable = Callable()
# 地点库：按当前格取各地点种类最近距离表 {kind -> dist}，地点库拔掉时返回空表
var PlaceDistances: Callable = Callable()
# 关系库：按角色 id 取关系轴表 {轴名: 数值}，关系库拔掉时返回空表
var RelationValues: Callable = Callable()
# 知识库：按 NPC 表 int id、知识类别 int id 与当前分值表取可念出的内容，拔库时返回空串
var KnowledgeText: Callable = Callable()
# 念知识：把一段现成文本走对白层出气泡/聊天，返回 {seconds}
var SayText: Callable = Callable()
# 世界视图节点的实例编号, 用作 NPC actor 的 uid 前缀, AI 行为树进度按 uid 记录, 必须与拆件前保持一致
var ViewId := 0
# NPC 棋子的逻辑尺寸, 用作头顶动作文字的定位基准
var HeroSize := Vector2.ZERO
# 随机数生成器, 与视图共用同一个实例, 保证随机序列和拆件前一致, 不能另外新建
var rng := RandomNumberGenerator.new()
