extends RefCounted

# NPC 日常执行器的世界侧门面,视图灌 Callable，执行器不认 world_view / 节点 / 地图 .

# 对话事件投递,(target_actor, event_id, source_actor, expects_response, ttl) -> bool .
var deliverEvent: Callable = Callable()
# 说一句,(speaker_id, line_id, target_id) -> Dictionary .
var sayLine: Callable = Callable()
# (npc_id: String) -> Dictionary 按 NPC 表 id 找它的真实 actor（uid 与它自己的黑板一致） .
var actorOfNpc: Callable = Callable()
# (uid: String) -> String 把 actor uid（npc:<view_id>:<id>）还原成 NPC 表 id .
var npcIdOfUid: Callable = Callable()

# () -> Vector2i 英雄当前格 .
var heroCell: Callable = Callable()
# (from: Vector2i, to: Vector2i) -> Array 世界寻路（含端点，首格是脚下格） .
var path: Callable = Callable()
# (cell: Vector2i) -> bool 这一格是不是地形红格（走路/生成同一份封格账） .
var solid: Callable = Callable()
# (cell: Vector2i) -> bool 这一格仓库里有没有物件（NPC/建筑/资源都算占） .
var occupied: Callable = Callable()
# () -> Vector2i 当前地图尺寸 (W,H) .
var mapSize: Callable = Callable()
# () -> float 当前游戏小时（0.0–24.0，顶部时钟的小数小时） .
var nowHour: Callable = Callable()
# () -> bool 顶部时钟同一条昼夜判定 .
var isDay: Callable = Callable()
# (cell: Vector2i) -> bool 这一格在雨区里 .
var inRain: Callable = Callable()
# () -> Dictionary 世界侧每秒缓存的背包计数（def_id -> qty） .
var items: Callable = Callable()
# () -> Dictionary 世界侧每秒缓存的任务状态（quest_id -> 0/1/2） .
var quests: Callable = Callable()
# (payload: Dictionary) -> void 交谈请求发布（视图灌 Kernel.Events.Dispatch） .
var talk: Callable = Callable()
# () -> int 世界玩家金币（视图灌 DataMgr.Instance.GetCurrency("gold")） .
var gold: Callable = Callable()
# (cell: Vector2i, radius: float) -> Array 社交近邻快照（2026-11-15 社交动作定案）,, 每项 {id, cell, dist, angry, name}，angry 由视图按情绪层当前情绪判定，隐藏中的 NPC 不返回 .
var npcScan: Callable = Callable()
# (cell: Vector2i, radius: float) -> Array 可破坏物近邻快照,每项 {id, cell, dist, variant} .
var propScan: Callable = Callable()
# (payload: Dictionary) -> void 情绪事件发布（视图灌 Kernel.Events.Dispatch）,, 跨 NPC 的 insult / soothe / attacked / taunt 全走 EMOTION_EVENT 主题，执行器不直调情绪层 .
var emotionEvent: Callable = Callable()
# (cell: Vector2i, was_near: bool) -> int AI LOD 档位（2026-11-14 定案）,, 0=视野内（近档每拍决策），1=视野外（远档按 far 间隔降频） .
var viewTier: Callable = Callable()
# () -> Array 任务 ID 表（视图懒加载缓存，读不到给空表，quest_state 自然落空） .
var questIds: Callable = Callable()
# (unit: Dictionary, direction: int) -> void 世界侧转向（翻贴图 + 同步黄环） .
var setFacing: Callable = Callable()
# () -> float 对话事件单槽 TTL（秒） .
var dialogueEventTtl: float = 5.0
# () -> Array 物件层扁平子件列表（NPC 遮挡判定的候选框） .
var objectChildren: Callable = Callable()
# (occ: Control, token: Control) -> bool "谁画在谁前面"（下沿同高时 X 小者在前） .
var drawsInFront: Callable = Callable()
# (texture: Texture2D, drawn: Rect2, local: Vector2) -> float 物件贴图 alpha 采样 .
var alphaAt: Callable = Callable()
# 世界视图节点 instance id,NPC actor 的 uid 前缀（"npc:<view_id>:<obj id>"），, AI 行为树进度按 uid 记账，必须和拆件前同一个值（视图实例 id 不随拆件变） .
var viewId := 0
# NPC token 的逻辑尺寸（HERO_SIZE）,头顶动作字的定位基准 .
var heroSize := Vector2.ZERO
# 随机源,与视图共用同一个实例（拆件前全体走视图的 _npc_rng 一条序列，不许另开） .
var rng := RandomNumberGenerator.new()
