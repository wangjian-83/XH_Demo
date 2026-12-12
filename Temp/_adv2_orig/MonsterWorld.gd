extends RefCounted

## 怪物世界执行器的世界侧门面：视图灌 Callable，执行器不认 world_view / 节点 / 地图。
## 一只怪一个执行器（monster_brain.gd），同世界的怪共用这一份门面；测试用假实现直接替换。
## 每个 Callable 的签名都写在字段旁，缺一个就按"拿不到"处理，执行器退回原地站桩。

## (cell: Vector2i, size: Vector2) -> Vector2 怪立绘左上角（和流式件 object_pos 同口径）。
var posOf: Callable = Callable()
## () -> Vector2i 英雄当前格；未知给 (-1,-1)。
var heroCell: Callable = Callable()
## (obj: Dictionary) -> Vector2i 该怪的当前目标格；没接退回 hero_cell。
## 物件 target_kind / target_id 的解析在视图侧，执行器只认"目标格"。
var targetCell: Callable = Callable()
## (cell: Vector2i) -> bool 这一格能不能站怪：图内、非红格、无物件、不是英雄格。
var cellFree: Callable = Callable()
## (from: Vector2i, to: Vector2i) -> Array 八方向 A*（只认网格；占位格执行器自己再验）。
var path: Callable = Callable()
## (cell: Vector2i) -> Control 这格的怪物 token；出视野没挂出来给 null。
var tokenAt: Callable = Callable()
## (obj: Dictionary, old_cell: Vector2i, new_cell: Vector2i) -> bool 落账挪格（仓库+网格封格随动）。
var move: Callable = Callable()
## (obj: Dictionary) -> void 请求开战（顶上去才打）。
var battle: Callable = Callable()
## (obj: Dictionary) -> String 当前目标队伍 id；玩家目标给空串。
var targetTeam: Callable = Callable()
## (obj: Dictionary) -> bool 当前目标是不是玩家：野怪默认是；精英看 engage_mode
## （passive 只打敌队 = false；active = 玩家与敌队取近）。没接按旧口径兜底。
var targetIsPlayer: Callable = Callable()
## (obj: Dictionary, target_team_id: String) -> void 请求无头战斗。
var battleAuto: Callable = Callable()
## (obj: Dictionary) -> Vector2i 精英工作点；没有给 (-1,-1)。
var workPoint: Callable = Callable()
## (obj: Dictionary) -> bool 消耗工作点旁资源，不发玩家奖励。
var consumeResource: Callable = Callable()
## (cell: Vector2i) -> bool 世界侧定身（雷击等）。
var stunned: Callable = Callable()
## (from: Vector2i, to: Vector2i) -> float 相邻两步的屏幕像素长度。
var stepPixels: Callable = Callable()
## () -> bool 战斗进行中：世界侧让位，怪原地待着。
var battleActive: Callable = Callable()
## () -> Dictionary 背包物品计数（def_id -> qty），has_item 条件读。
var items: Callable = Callable()
## () -> Dictionary 任务状态（quest_id -> 0/1/2），quest_state 条件读。
var quests: Callable = Callable()
## () -> int 世界玩家金币（视图灌 DataMgr.Instance.GetCurrency("gold")）；没接给 0。
var gold: Callable = Callable()
## () -> float 当前游戏小时（0.0–24.0，顶部时钟的小数小时）；没接时执行器按正午兜底。
var nowHour: Callable = Callable()
## () -> bool 现在是不是白天（顶部时钟同一条昼夜判定）；没接时执行器按白天兜底。
var isDay: Callable = Callable()
## (cell: Vector2i) -> bool 这一格在雨区里；没接按 false。
var inRain: Callable = Callable()
## (cell: Vector2i, was_near: bool) -> int AI LOD 档位（2026-11-14 定案）：
## 0=视野内（近档每帧决策），1=视野外（远档按 far 间隔降频）。滞回在视图侧判
## （进入按视口矩形、离开按外扩 view_hysteresis_cells 矩形），执行器带上一拍档位进来。
## 没接（旧假世界/单元探针）执行器按近档处理，决策节拍与分级上线前一致；
## 第三档（渲染范围外）= 出活跃窗收执行器（回池，_sync_monster_brains 已有，不动）。
var viewTier: Callable = Callable()
