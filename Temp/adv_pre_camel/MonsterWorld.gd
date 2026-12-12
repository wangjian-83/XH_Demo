extends RefCounted

# 怪物世界执行器的世界侧门面,视图灌 Callable，执行器不认 world_view / 节点 / 地图 .

# (cell: Vector2i, size: Vector2) -> Vector2 怪立绘左上角（和流式件 object_pos 同口径） .
var posOf: Callable = Callable()
# () -> Vector2i 英雄当前格 .
var heroCell: Callable = Callable()
# (obj: Dictionary) -> Vector2i 该怪的当前目标格 .
var targetCell: Callable = Callable()
# (cell: Vector2i) -> bool 这一格能不能站怪,图内,非红格,无物件,不是英雄格 .
var cellFree: Callable = Callable()
# (from: Vector2i, to: Vector2i) -> Array 八方向 A*（只认网格 .
var path: Callable = Callable()
# (cell: Vector2i) -> Control 这格的怪物 token .
var tokenAt: Callable = Callable()
# (obj: Dictionary, old_cell: Vector2i, new_cell: Vector2i) -> bool 落账挪格（仓库+网格封格随动） .
var move: Callable = Callable()
# (obj: Dictionary) -> void 请求开战（顶上去才打） .
var battle: Callable = Callable()
# (obj: Dictionary) -> String 当前目标队伍 id .
var targetTeam: Callable = Callable()
# (obj: Dictionary) -> bool 当前目标是不是玩家,野怪默认是 .
var targetIsPlayer: Callable = Callable()
# (obj: Dictionary, target_team_id: String) -> void 请求无头战斗 .
var battleAuto: Callable = Callable()
# (obj: Dictionary) -> Vector2i 精英工作点 .
var workPoint: Callable = Callable()
# (obj: Dictionary) -> bool 消耗工作点旁资源，不发玩家奖励 .
var consumeResource: Callable = Callable()
# (cell: Vector2i) -> bool 世界侧定身（雷击等） .
var stunned: Callable = Callable()
# (from: Vector2i, to: Vector2i) -> float 相邻两步的屏幕像素长度 .
var stepPixels: Callable = Callable()
# () -> bool 战斗进行中,世界侧让位，怪原地待着 .
var battleActive: Callable = Callable()
# () -> Dictionary 背包物品计数（def_id -> qty），has_item 条件读 .
var items: Callable = Callable()
# () -> Dictionary 任务状态（quest_id -> 0/1/2），quest_state 条件读 .
var quests: Callable = Callable()
# () -> int 世界玩家金币（视图灌 DataMgr.Instance.GetCurrency("gold")） .
var gold: Callable = Callable()
# () -> float 当前游戏小时（0.0–24.0，顶部时钟的小数小时） .
var nowHour: Callable = Callable()
# () -> bool 现在是不是白天（顶部时钟同一条昼夜判定） .
var isDay: Callable = Callable()
# (cell: Vector2i) -> bool 这一格在雨区里 .
var inRain: Callable = Callable()
# (cell: Vector2i, was_near: bool) -> int AI LOD 档位（2026-11-14 定案）,, 0=视野内（近档每帧决策），1=视野外（远档按 far 间隔降频） .
var viewTier: Callable = Callable()
