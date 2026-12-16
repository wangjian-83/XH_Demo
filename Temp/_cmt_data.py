import sys

def check(text):
    allowed = set(' ,.!\"<>/;*()[]{}')
    t = text.lstrip('#').strip().replace('--', '').replace('==', '')
    bad = []
    for ch in t:
        if ord(ch) > 127 or ch.isspace():
            continue
        if ch.isalnum() or ch in allowed:
            continue
        bad.append(ch)
    if bad:
        raise SystemExit(f"bad punct {bad} in {text!r}")

def insert_comments(path, pairs):
    raw = open(path, 'rb').read()
    text = raw.decode('utf-8')
    lines = text.splitlines(keepends=True)
    idx = {}
    for i, ln in enumerate(lines):
        idx.setdefault(ln.rstrip('\r\n'), []).append(i)
    ins = []
    for anchor, comment in pairs:
        check(comment)
        hits = idx.get(anchor, [])
        if len(hits) != 1:
            raise SystemExit(f"anchor count {len(hits)} in {path}: {anchor!r}")
        i = hits[0]
        end = '\r\n' if lines[i].endswith('\r\n') else '\n'
        ins.append((i, comment + end))
    for i, line in sorted(ins, key=lambda x: x[0], reverse=True):
        lines.insert(i, line)
    open(path, 'wb').write(''.join(lines).encode('utf-8'))
    print(f"{path}: inserted {len(ins)} comment lines")

pairs = [
("class_name DataService", "# 数据服务 , 管内容表读取与索引、背包与合成盒、掉落发放、货币和统计 ."),
("const DATA_LOGIC := preload(\"res://Assets/Scripts/Data/DataLogic.gd\")", "# 纯数据规则 , 负责槽位换算、堆叠合并与配方匹配 ."),
("const LOCAL_AUTHORITY := preload(\"res://Assets/Scripts/Core/authority/LocalDataAuthority.gd\")", "# 本地数据权威 ."),
("const REMOTE_AUTHORITY := preload(\"res://Assets/Scripts/Core/authority/RemoteDataAuthority.gd\")", "# 远端数据权威 ."),
("const AUTHORITY_MODEL := preload(\"res://Assets/Scripts/Core/authority/AuthorityModel.gd\")", "# 权威模式定义 ."),
("const TASK_LOOT_DECORATOR := preload(\"res://Assets/Scripts/Data/TaskLootDecorator.gd\")", "# 任务掉落加成装饰器 ."),
("var Saves: SaveStore", "# 存档仓库 ."),
("var Assets: AssetGateway", "# 配置资源网关 ."),
("var ModuleRef: Node", "# 所属模块节点 , 用于取事件总线与模块服务 ."),
("var authority: RefCounted = null", "# 数据权威实现 , 决定发物与货币走本地还是远端 ."),
("var tables: Dictionary = {}", "# 表名到原始内容表 ."),
("var items: Dictionary = {}", "# 物品键到物品定义 ."),
("var itemsById: Dictionary = {}", "# 数字 id 文本到物品定义 ."),
("var indexes: Dictionary = {}", "# 各表按 id 建好的索引 ."),
("var uidCounter := 0", "# 物品实例 uid 的自增序号 ."),
("var taskLoot = TASK_LOOT_DECORATOR.new()", "# 任务掉落加成装饰器实例 ."),
("var newItemUids: Array = []", "# 新获得物品的 uid 列表 , 供界面红点提示 ."),
("const CRAFT_TEST_GRANTS := {", "# 制作测试与调试发档用的固定发放表 , 由 craftTestSeed 开关驱动 ."),
("static func IdText(value: Variant) -> String:", "# 统一内容 id 文本 ."),
("func Setup(module: Node) -> bool:", "# 注入模块依赖 , 读满必需内容表并建索引 ."),
("func SeedCraftTestIfNeeded() -> void:", "# debug.craftTestSeed 开启时 , 按各个一次性标记补发制作与调试物资 ."),
("func MakeAuthority() -> RefCounted:", "# 按数据特性开关选本地或远端数据权威 ."),
("func AuthorityMode() -> String:", "# 当前数据权威模式 ."),
("func SeedStarterIfNeeded() -> void:", "# 首次拉档后按 starter 掉落表发新手物资 ."),
("func OnPlayerLoaded() -> void:", "# 拉档后整理背包与合成盒 , 补新手物资和测试发档 ."),
("func BuildIndexes() -> void:", "# 重建各表索引与物品双键表 ."),
("func Table(tableName: String) -> Variant:", "# 按表名取原始内容表 ."),
("func CraftTable(tableName: String) -> Variant:", "# 取制作副表 , 缺失时按需读文件并缓存 ."),
("func Item(defId: String) -> Dictionary:", "# 按 id 或文本键取物品定义 ."),
("func Hero(heroId: String) -> Dictionary:", "# 取角色定义 ."),
("func Skill(skillId: String) -> Dictionary:", "# 取技能定义 ."),
("func Status(statusId: String) -> Dictionary:", "# 取状态定义 ."),
("func Enemy(enemyId: String) -> Dictionary:", "# 取敌人定义 , 先查角色表再查敌人表 ."),
("func Artifact(artifactId: String) -> Dictionary:", "# 取法宝定义 ."),
("func Talent(talentId: String) -> Dictionary:", "# 取天赋定义 ."),
("func TalentTree(talentTreeId: String) -> Dictionary:", "# 取天赋树定义 ."),
("func TalentNode(talentNodeId: String) -> Dictionary:", "# 取天赋节点定义 ."),
("func HeartMethod(heartId: String) -> Dictionary:", "# 取心法定义 ."),
("func Affix(affixId: String) -> Dictionary:", "# 取词条定义 ."),
("func EnchantRecipe(recipeId: String) -> Dictionary:", "# 取附魔配方定义 ."),
("func NpcShop(shopTag: String) -> Dictionary:", "# 取 NPC 商店定义 ."),
("func NpcTeach(teachTag: String) -> Dictionary:", "# 取 NPC 传授定义 ."),
("func CraftLearned() -> Array:", "# 取已学会的配方标签列表 ."),
("func IsRecipeLearned(blueprintTag: String) -> bool:", "# 是否已学会该配方 ."),
("func LearnRecipe(blueprintTag: String) -> bool:", "# 学会配方 , 已会或空标签时返回 false ."),
("func MapDef(mapId: String) -> Dictionary:", "# 取地图定义 ."),
("func AllMaps() -> Array:", "# 取全部地图表 ."),
("func GraphMaps() -> Array:", "# 取路线图地图表 ."),
("func GraphMapDef(mapId: String) -> Dictionary:", "# 取路线图地图定义 ."),
("func NodeTypes() -> Array:", "# 取节点类型表 ."),
("func NodeType(typeId: String) -> Dictionary:", "# 取节点类型定义 ."),
("func ItemsInCategory(category: String) -> Array:", "# 取某分类下的全部物品定义 ."),
("func GetLootTable(poolKey: String) -> Array:", "# 按池键取掉落表 ."),
("func Board() -> Array:", "# 取背包棋盘数组 , 缺失时补空数组 ."),
("func BagOf(slot: int) -> int:", "# 由槽位算所属背包号 , 越界返回负一 ."),
("func BagSlots(bag: int) -> Array:", "# 取某背包的槽位映射表 ."),
("func BagStacks(bag: int) -> Array:", "# 取某背包里的全部堆叠 ."),
("func FreeSlotInBag(bag: int) -> int:", "# 找某背包里的第一个空槽 ."),
("func StackAt(slot: int) -> Dictionary:", "# 取指定槽位的堆叠 ."),
("func FreeBagSlotCount() -> int:", "# 统计剩余空槽数 ."),
("func CanAcceptItem(defId: String, qty: int = 1) -> bool:", "# 判断背包能否放下指定数量物品 , 先看已有堆叠余量 ."),
("func StackByUid(uid: String) -> Dictionary:", "# 按 uid 找堆叠 , 含溢出背包 ."),
("func AllStacks() -> Array:", "# 取棋盘与溢出背包的全部堆叠 ."),
("func BoardCount() -> int:", "# 棋盘上的堆叠数 ."),
("func TotalItemCount() -> int:", "# 棋盘与溢出背包的物品总数 ."),
("func Cube() -> Array:", "# 取合成盒数组 , 缺失时补空数组 ."),
("func CubeSlots() -> Array:", "# 取合成盒槽位映射表 ."),
("func CubeStackAt(slot: int) -> Dictionary:", "# 取合成盒指定槽位的堆叠 ."),
("func FindFreeCubeSlot() -> int:", "# 找合成盒的第一个空槽 ."),
("func MoveBoardToCube(fromSlot: int, toCubeSlot: int) -> Dictionary:", "# 把背包槽的堆叠移进合成盒空槽 ."),
("func MoveCubeToBoard(cubeSlot: int, toBoardSlot: int) -> Dictionary:", "# 把合成盒槽的堆叠移回背包空槽 ."),
("func EmptyCubeToBag() -> Dictionary:", "# 把合成盒里的东西全部倒回背包 , 空位不够时整体不动 ."),
("func MoveCubeSlots(fromSlot: int, toSlot: int) -> Dictionary:", "# 合成盒内移动 , 目标有物件时互换 ."),
("func RearrangeBoardSlots(fromSlot: int, toSlot: int) -> Dictionary:", "# 背包槽之间整理 , 按规则移动、叠堆或互换 ."),
("func SortBag(bag: int) -> Dictionary:", "# 整理某背包 , 按分类、阶位、名称排序 ."),
("func CubeTotalQty() -> int:", "# 合成盒内物品总件数 ."),
("func CubeHint() -> String:", "# 生成合成盒当前状态提示文案 ."),
("func CubeTransmute() -> Dictionary:", "# 按配方把合成盒里的三件材料合成目标物品 ."),
("func AddItem(defId: String, qty: int = 1, targetSlot: int = -1) -> Dictionary:", "# 经数据权威发普通物品 ."),
("func AddInstanceItem(instance: Dictionary, targetSlot: int = -1) -> Dictionary:", "# 经数据权威发带实例数据的物品 ."),
("func MarkNewItems(uids: Array) -> void:", "# 标记一批新获得物品的 uid ."),
("func IsNewItem(uid: String) -> bool:", "# 是否是新获得物品 ."),
("func ClearNewItem(uid: String) -> void:", "# 清掉一个物品的新标记 ."),
("func NewItemUids() -> Array:", "# 取新物品标记副本 ."),
("func ApplyGrantItem(defId: String, qty: int = 1, targetSlot: int = -1) -> Dictionary:", "# 本地发普通物品 , 优先补目标槽与已有堆叠 , 放不下进溢出背包 ."),
("func ApplyGrantInstance(instance: Dictionary, targetSlot: int = -1) -> Dictionary:", "# 本地发带装备实例的物品 , 占一个独立槽位 ."),
("func RemoveUid(uid: String, qty: int = 1) -> bool:", "# 经数据权威按 uid 删物品 ."),
("func ApplyRemoveItem(uid: String, qty: int = 1) -> bool:", "# 本地按 uid 扣物品 , 棋盘与溢出背包都认 ."),
("func RemoveSlot(slot: int, qty: int = 1) -> bool:", "# 按槽位扣物品 ."),
("func CountItem(defId: String) -> int:", "# 统计某物品或特殊标签的总数量 ."),
("func StackSpecialTag(stack: Dictionary) -> String:", "# 取堆叠上装备实例的特殊标签 ."),
("func TakeItem(defId: String, qty: int) -> bool:", "# 按物品键从棋盘与溢出背包扣足数量 ."),
("func ItemStackKey(defId: String) -> String:", "# 取堆叠归一键 , 优先 tag , 再名称 , 最后 id ."),
("func DecreaseStack(stack: Dictionary, qty: int) -> bool:", "# 扣减堆叠数量 , 扣空时移除该堆叠 ."),
("func SplitStack(uid: String, qty: int, bag: int = -1) -> Dictionary:", "# 把堆叠分出一份放到指定背包或任意空槽 ."),
("func CombineSlots(fromSlot: int, toSlot: int) -> Dictionary:", "# 背包槽之间拖放 , 处理移动、叠堆、进阶合成与互换 ."),
("func CanMergeSlots(fromSlot: int, toSlot: int) -> bool:", "# 判断两个槽位能否进阶合成 ."),
("func MergeHint(slot: int) -> String:", "# 生成进阶合成提示文案 ."),
("func GrantLoot(poolKey: String, count: int = 1, rng: RandomNumberGenerator = null) -> Array:", "# 按掉落池键抽奖并发放 ."),
("func SetLootBonus(bonus: Dictionary) -> void:", "# 设置任务掉落倍率 , 归一物品键并过滤无效倍率 ."),
("func ClearLootBonus() -> void:", "# 清空任务掉落加成 ."),
("func LootBonusFor(defId: String) -> float:", "# 取某物品的任务掉落倍率 ."),
("func LootBonusMap() -> Dictionary:", "# 取当前任务掉落倍率表 ."),
("func TaskLootChance(itemId: String, baseChance: float) -> float:", "# 按任务掉落加成放大掉率 ."),
("func GrantLootEntries(entries: Array, count: int = 1, rng: RandomNumberGenerator = null) -> Array:", "# 按权重从掉落条目抽 count 次并发放 , 额外发任务加成奖励 ."),
("func GrantItems(entries: Array) -> Array:", "# 按字符串或字典条目批量发物品 ."),
("func MakeStack(defId: String, qty: int, slot: int) -> Dictionary:", "# 生成一个新堆叠 , 分配唯一 uid ."),
("func FindFreeSlot() -> int:", "# 找背包棋盘第一个空槽 ."),
("func NormalizeBoard() -> void:", "# 清理棋盘脏数据 , 丢弃未知物品与非法槽位 , 补 uid 并钳数量 ."),
("func NormalizeCube() -> void:", "# 清理合成盒脏数据 , 规则同背包整理 ."),
("func AfterChange(_action: String, _payload: Variant) -> void:", "# 背包或合成盒变更后的统一收尾 , 当前只标脏 ."),
("func GetCurrency(key: String) -> int:", "# 取某货币余额 ."),
("func AddCurrency(key: String, amount: int) -> void:", "# 经数据权威加货币 ."),
("func ApplyCurrencyDelta(key: String, amount: int) -> void:", "# 本地改货币余额 , 不低于 0 , 标脏并广播货币变化 ."),
("func SpendCurrency(key: String, amount: int) -> bool:", "# 经数据权威扣货币 ."),
("func AddStat(key: String, amount: int = 1) -> void:", "# 累加一项统计值 ."),
("func Statistics() -> Dictionary:", "# 取统计数据字典 ."),
("func Profile() -> Dictionary:", "# 取角色档案字典 ."),
]

if __name__ == '__main__':
    insert_comments("Assets/Scripts/Data/DataService.gd", pairs)
