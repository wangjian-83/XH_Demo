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

meta_pairs = [
("class_name MetaService", "# 养成服务 , 管队伍、英雄等级、装备与附魔、心法、天赋、法器、增益、出战单位构建和复活状态 ."),
("const META_LOGIC := preload(\"res://Assets/Scripts/Meta/MetaLogic.gd\")", "# 养成纯规则 , 负责清理队伍、装备模板与单位组装 ."),
("const HEART_DEFINE := preload(\"res://Assets/Scripts/Data/HeartMethodDefine.gd\")", "# 心法节点定义表 ."),
("const LANDING_ENCHANT := preload(\"res://Assets/Scripts/Craft/LandingEnchant.gd\")", "# 附魔落点规则 ."),
("const MAX_TEAM := 6", "# 主队上限 ."),
("const MAX_SPLIT_TEAM := 6", "# 分队上限 ."),
("const MAX_TALENTS := 3", "# 同时生效的全局天赋上限 ."),
("const MAX_HEART_METHODS := 10", "# 单角色可掌握的心法上限 ."),
("var Data = null", "# 数据服务 ."),
("var Saves: SaveStore", "# 存档仓库 ."),
("var ModuleRef: Node", "# 所属模块节点 ."),
("var rng := RandomNumberGenerator.new()", "# 装备与心法随机用的随机数发生器 ."),
("var instanceCounter := 0", "# 装备与心法实例 uid 的自增序号 ."),
("var buffFlushLeft := 0.0", "# 增益剩余时间落盘倒计时 ."),
("const BUFF_FLUSH_SECONDS := 5.0", "# 增益时间定期落盘间隔秒数 ."),
("func Setup(module: Node) -> bool:", "# 注入模块依赖 , 补齐养成存档结构并处理离线复活衰减 ."),
("func Meta() -> Dictionary:", "# 取养成存档根字典 ."),
("func EnsureStructure() -> void:", "# 补齐养成存档各字段 , 清理队伍并修正旧心法进度 ."),
("func OnPlayerLoaded() -> void:", "# 拉档后整理养成结构 , 处理离线衰减并补剑客初始装备 ."),
("func Team() -> Array:", "# 取主队角色 id 列表 ."),
("func SplitTeam() -> Array:", "# 取分队角色 id 列表 ."),
("func OwnsHero(heroId: String) -> bool:", "# 是否拥有该角色 ."),
("func OwnedHeroIds() -> Array:", "# 取已拥有角色 id 列表 ."),
("func SetTeam(heroIds: Array) -> void:", "# 设置主队 , 分队保持不变 ."),
("func SetTeams(teamIds: Array, splitIds: Array) -> void:", "# 同时设置主队与分队 , 清理非法成员后落盘 ."),
("var HeroLevelCap := 0", "# 英雄等级上限 , 0 表示不限 ."),
("func SetHeroLevelCap(cap: int) -> void:", "# 设置英雄等级上限 ."),
("func HeroLevel(heroId: String) -> int:", "# 取角色等级 ."),
("func HeroExp(heroId: String) -> int:", "# 取角色经验 ."),
("func AddHeroExp(heroId: String, amount: int) -> void:", "# 给已拥有角色加经验并处理升级 ."),
("func UseFinalItem(uid: String) -> Dictionary:", "# 使用背包里的完整形态物品 , 发奖后扣掉该物件 ."),
("func GrantFinalItem(defId: String, affixPoolOverride: Array = []) -> Dictionary:", "# 按完整形态物品定义直接发产物 ."),
("func BuildEquipmentItem(defId: String, affixPoolOverride: Array = []) -> Dictionary:", "# 生成一件带随机词条的装备实例 , 不落盘 ."),
("func ApplyFinalGrant(def: Dictionary, affixPoolOverride: Array = []) -> Dictionary:", "# 按产物类型发角色、装备、技能、法器、天赋、心法或增益 ."),
("func BuildGeneratedEquipment(spec: Dictionary) -> Dictionary:", "# 按规格自动生成装备实例 , 缺省从词条表抽无部位词条 ."),
("func EquipBaseStats(equipType: String, quality: int) -> Dictionary:", "# 取某装备类型与品质的基础属性模板 ."),
("## 剑客初始全套装备：空部位补测试装备，每件补一个附魔（攻击/受击/属性分开）。", None),
("func FirstStackUid(defId: String) -> String:", "# 找某物品定义的第一条堆叠 uid ."),
("func ApplyEnchant(equipmentUid: String, enchantId: String) -> Dictionary:", "# 给装备实例写附魔 , 校验部位匹配 ."),
("func EnchantSlotMatches(instance: Dictionary, enchantDef: Dictionary) -> bool:", "# 附魔部位是否与装备匹配 ."),
("func ImportEquipmentInstance(instance: Dictionary) -> Dictionary:", "# 把外部装备实例导入养成装备表 , 换新 uid ."),
("func CreateEquipment(def: Dictionary, grant: Dictionary, affixPoolOverride: Array = []) -> Dictionary:", "# 按定义与发放配置生成装备实例 ."),
("func CreateHeartMethod(def: Dictionary, heartId: String) -> Dictionary:", "# 按心法定义生成心法实例 ."),
("func OwnedEquipment() -> Array:", "# 取全部装备实例 , 按部位排序 ."),
("func OwnedHeartMethods() -> Array:", "# 取全部心法实例 ."),
("func OwnedArtifactIds() -> Array:", "# 取已拥有法器 id 列表 ."),
("func OwnedTalentIds() -> Array:", "# 取已拥有天赋 id 列表 ."),
("func ActiveArtifactId() -> String:", "# 取当前佩戴的法器 id ."),
("func ActiveTalentIds() -> Array:", "# 取当前生效的全局天赋 id 列表 ."),
("func HeroTalentPicks(heroId: String) -> Dictionary:", "# 取某角色的天赋层选择 ."),
("func SetHeroTalentPick(heroId: String, tierLevel: int, nodeId: String) -> void:", "# 记某角色某层的天赋选择 ."),
("func ClearHeroTalentPick(heroId: String, tierLevel: int) -> void:", "# 清某角色某层的天赋选择 ."),
("func AddBuff(buff: Dictionary, durationSeconds: float) -> Dictionary:", "# 添加或刷新一个限时增益 ."),
("func TickBuffs(delta: float) -> void:", "# 推进增益剩余时间 , 过期移除 , 并按间隔落盘 ."),
("func ClearBuffs() -> void:", "# 清空全部增益 ."),
("func BuffRemain(buffId: String) -> float:", "# 取某增益剩余秒数 ."),
("func ActiveBuffs() -> Array:", "# 取未过期的增益副本 ."),
("func HasBuff(buffId: String) -> bool:", "# 某增益是否还在生效 ."),
("func BuffMods() -> Dictionary:", "# 汇总全部生效增益的属性修正 ."),
("func Equipped(heroId: String) -> Dictionary:", "# 取某角色穿戴表 ."),
("func EquipmentInstance(uid: String) -> Dictionary:", "# 按 uid 取装备实例 ."),
("func EquipmentOwner(uid: String) -> String:", "# 找装备实例的穿着者 ."),
("func HeartOwner(uid: String) -> String:", "# 找心法实例的佩戴者 ."),
("func HeartInstance(uid: String) -> Dictionary:", "# 按 uid 取心法实例 ."),
("func ConsumeEquipmentInstance(uid: String) -> bool:", "# 消耗一件未穿戴的装备实例 ."),
("func RestoreEquipmentInstance(instance: Dictionary) -> void:", "# 把装备实例放回装备表 , 用于回滚 ."),
("func EquipFromStack(heroId: String, stackUid: String) -> Dictionary:", "# 从背包堆叠生成装备实例并穿上 , 失败时回滚 ."),
("func EquipEquipment(heroId: String, equipmentUid: String) -> Dictionary:", "# 把装备实例穿到角色对应槽位 , 先清掉同件装备的旧占用 ."),
("func Unequip(heroId: String, slot: String) -> void:", "# 清掉角色某装备槽 ."),
("func HeartSlots(heroId: String) -> int:", "# 按角色等级算心法槽位数 ."),
("func EquipHeart(heroId: String, heartUid: String, slotIndex: int = -1) -> Dictionary:", "# 把心法实例挂到角色心法槽 , 自动找空槽 ."),
("func UnequipHeart(heroId: String, slotIndex: int) -> void:", "# 清掉角色某个心法槽 ."),
("func EquipArtifact(artifactId: String) -> void:", "# 佩戴已拥有的法器 ."),
("func UnequipArtifact() -> void:", "# 卸下当前法器 ."),
("func ToggleTalent(talentId: String) -> void:", "# 勾选或取消已拥有天赋 , 受生效上限约束 ."),
("func LearnSkill(skillId: String) -> Dictionary:", "# 学会一个技能 , 已有时返回重复错误 ."),
("func CraftEnchant(equipmentUid: String, recipeId: String) -> Dictionary:", "# 按附魔配方给装备附魔 ."),
("func BuildParty() -> Array:", "# 组装主队出战单位 , 队伍为空时给兜底单位 ."),
("func CaptainId() -> String:", "# 取队长 id , 主队空时取第一个已拥有角色 ."),
("func DeployedMaxLevel() -> int:", "# 取主队与分队里的最高等级 ."),
("func WorldRoster() -> Array:", "# 取大世界出场名单 , 队长加一名分队员 ."),
("func BattleRoster() -> Array:", "# 取战斗上场名单 , 主队加分队去重 ."),
("func TeamIdsOf(heroId: String) -> Array:", "# 取角色所属队伍 id 列表 ."),
("func BuildPartyOf(heroId: String) -> Array:", "# 按角色所属队伍组装出战单位 , 跳过倒下角色 ."),
("func BuildWorldParty() -> Array:", "# 组装大世界出战单位 , 跳过倒下角色 ."),
("func BuildHeroUnit(heroId: String) -> Dictionary:", "# 汇总角色基础属性、等级、装备、词条、附魔、心法、天赋、增益与法器 , 生成战斗单位 ."),
("func BuildEnemy(enemyId: String, levelOverride: int = 0, uid: String = \"\",", "# 按敌人定义与等级生成敌方单位 ."),
("func BuildBattleGlobals() -> Dictionary:", "# 打包战斗全局加成 , 含法器效果与天赋修正 ."),
("func HeroHp(heroId: String) -> int:", "# 取角色当前生命 , 越界时钳回上限 ."),
("func HeroMp(heroId: String) -> int:", "# 取角色当前法力 , 越界时钳回上限 ."),
("func SetHeroBattleState(heroId: String, hp: float, mp: float) -> void:", "# 写角色战斗后的生命与法力 ."),
("func RestoreAllHeroesFull() -> void:", "# 把全部已拥有角色回满 ."),
("func ReviveCost() -> int:", "# 取当前复活费用档 , 范围 1 到 3 ."),
("func MarkReviveSkipped() -> void:", "# 记下跳过复活的时间 , 已有待处理记录时不覆盖 ."),
("func MarkRevive() -> void:", "# 执行复活并记录时间 , 窗口内连续复活会涨费用 ."),
("func ApplyOfflineReviveDecay() -> bool:", "# 离线超过窗口后退一档复活费用 ."),
("func HasPendingDefeat() -> bool:", "# 是否有待处理的战败状态 ."),
("func SetPendingDefeat(flag: bool) -> void:", "# 写待处理战败标记 ."),
("func ReturnSplitToPool() -> Array:", "# 清空分队并返回被释放的角色 id ."),
("func ReturnDefeatedSplitToPool() -> Array:", "# 清空分队并把分队员生命法力设为 1 ."),
("func DamageHero(heroId: String, amount: float) -> void:", "# 直接扣角色生命 , 扣到 0 为止 ."),
("func UseConsumableOnHero(heroId: String, itemId: String, qty: int = 1) -> Dictionary:", "# 对角色使用回血回蓝消耗品 ."),
("func HeroSummary(heroId: String) -> Dictionary:", "# 组装角色展示摘要 , 含当前生命法力 ."),
("func After(action: String, payload: Dictionary) -> void:", "# 养成数据变更后的统一收尾 , 标脏并广播档案变化 ."),
]
meta_pairs = [(a, c) for a, c in meta_pairs if c is not None]

define_pairs = [
("class_name MetaModelDefine", "# 养成模型常量 , 定义装备槽列表、槽位到装备类型映射与槽位显示名 ."),
("const EQUIP_SLOTS := [", "# 全身可穿戴装备槽 , 顺序即界面展示顺序 ."),
("const SLOT_EQUIP_TYPE := {", "# 装备槽到基础装备类型的映射 ."),
("static func EquipTypeForSlot(slot: String) -> String:", "# 取槽位对应的装备类型 , 未知槽位返回空 ."),
("const SLOT_NAMES := {", "# 装备槽到中文显示名 ."),
]

null_pairs = [
("func HeroTalentPicks(_heroId: String) -> Dictionary:", "# 承诺面：角色天赋层选择（空块给空字典） ."),
("func SetHeroTalentPick(_heroId: String, _tierLevel: int, _nodeId: String) -> void:", "# 承诺面：记天赋层选择（写类，空块什么也不做） ."),
("func ClearHeroTalentPick(_heroId: String, _tierLevel: int) -> void:", "# 承诺面：清天赋层选择（写类，空块什么也不做） ."),
]

if __name__ == '__main__':
    insert_comments("Assets/Scripts/Meta/MetaService.gd", meta_pairs)
    insert_comments("Assets/Scripts/Meta/MetaModelDefine.gd", define_pairs)
    insert_comments("Assets/Scripts/Meta/NullMetaService.gd", null_pairs)
