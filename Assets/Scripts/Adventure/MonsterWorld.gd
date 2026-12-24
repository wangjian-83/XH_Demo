extends RefCounted

# 怪物世界执行器的世界侧门面,视图负责灌入 Callable,执行器不认识 WorldView 和节点以及地图 .

# 参数 cell 和 size 返回怪立绘左上角,和流式件摆放物件用同一套坐标 .
var PosOf: Callable = Callable()
# 无参数,返回英雄当前所在格 .
var HeroCell: Callable = Callable()
# 参数 obj 返回该怪当前要去的目标格 .
var TargetCell: Callable = Callable()
# 参数 obj 返回该怪在角色数据里配置的日常 AI 名，空串表示没配 .
var DailyAi: Callable = Callable()
# 参数 cell 返回这一格能不能站怪,要求在图内,不是红格,没有物件,也不是英雄所在格 .
var CellFree: Callable = Callable()
# 参数 from 和 to 返回八方向寻路结果,只认网格 .
var path: Callable = Callable()
# 参数 cell 返回这一格的怪物 token .
var TokenAt: Callable = Callable()
# 参数 obj 和 oldCell 以及 newCell 返回落账挪格是否成功,仓库和网格封格一起跟着变 .
var move: Callable = Callable()
# 参数 obj 判断当前目标是不是玩家,野怪默认是 .
var TargetIsPlayer: Callable = Callable()
# 参数 cell 和 radius 扫描附近四类角色范围快照（受控角色 / NPC / 怪 / 精英）, 与 NPC 同一份 .
var NpcScan: Callable = Callable()
# 参数 holder 和 target 取关系轴表（关系库拔掉时为空表） .
var RelationValues: Callable = Callable()
# 参数 obj 返回精英工作点 .
var WorkPoint: Callable = Callable()
# 参数 obj 判断是否消耗工作点旁资源,不向玩家发奖励 .
var ConsumeResource: Callable = Callable()
# 参数 cell 返回世界侧是否定身,比如雷击 .
var stunned: Callable = Callable()
# 参数 from 和 to 返回相邻两步的屏幕像素长度 .
var StepPixels: Callable = Callable()
# 无参数,返回战斗是否进行中,进行中世界侧让位,怪原地待着 .
var BattleActive: Callable = Callable()
# 无参数,返回背包物品计数,键是物品定义 id,值是数量,给物品类条件读 .
var items: Callable = Callable()
# 无参数,返回任务状态,键是任务 id,值是 0 或 1 或 2,给任务状态类条件读 .
var quests: Callable = Callable()
# 无参数,返回世界玩家金币,视图灌的是 DataMgr.Instance.GetCurrency("gold") .
var gold: Callable = Callable()
# 无参数,返回当前游戏小时,范围是 0.0 到 24.0,取顶部时钟的小数小时 .
var NowHour: Callable = Callable()
# 无参数,返回现在是不是白天,和顶部时钟用同一条昼夜判定 .
var IsDay: Callable = Callable()
# 参数 cell 返回这一格是否在雨区里 .
var InRain: Callable = Callable()
# 参数 cell 和 wasNear 返回 AI LOD 档位。0 是视野内近档，每帧决策；1 是视野外远档，按 far 间隔降频。
var ViewTier: Callable = Callable()
# 无参数,返回怪物视野半径,单位是格,按欧氏距离 .
var SightRadius: Callable = Callable()
# 参数 obj 和 entered 在英雄进出该怪视野时通知,无返回值 .
var SightChanged: Callable = Callable()
