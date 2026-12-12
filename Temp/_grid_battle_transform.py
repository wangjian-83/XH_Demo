import re, subprocess

RAW = subprocess.run(["git","show","HEAD:Assets/Scripts/Battle/core/grid_battle.gd"],capture_output=True,text=True,encoding="utf-8").stdout
text = RAW.replace("\r\n","\n")

func_map = {
"set_ai_service":"SetAiService","setup":"Setup","set_max_rounds":"SetMaxRounds",
"_setup_items":"SetupItems","battle_items_of":"BattleItemsOf","restore_empty_battle_items":"RestoreEmptyBattleItems",
"item_def":"ItemDef","item_target_cells":"ItemTargetCells","items_used":"ItemsUsed","start":"Start",
"is_finished":"IsFinished","get_result":"GetResult","current_unit":"CurrentUnit","skill_by_id":"SkillById",
"unit_at":"UnitAt","unit_size":"UnitSize","unit_cells":"UnitCells","block_cells":"BlockCells","get_state":"GetState",
"reachable_cells":"ReachableCells","path_to":"PathTo","_resolve_move_anchor":"ResolveMoveAnchor",
"unit_by_uid":"UnitByUid","has_acted":"HasActed","has_moved":"HasMoved","cooldown_left":"CooldownLeft",
"can_use_skill":"CanUseSkill","_has_skill":"HasSkill","status_name":"StatusName","_next_status_seq":"NextStatusSeq",
"status_def":"StatusDef","usable_skills":"UsableSkills","skill_range":"SkillRange","targets_for":"TargetsFor",
"_targets_in_reach":"TargetsInReach","shape_offsets":"ShapeOffsets","shape_cells":"ShapeCells",
"_units_in_shape":"UnitsInShape","_resolve_origin_cell":"ResolveOriginCell","_nearest_reachable_cell":"NearestReachableCell",
"_cell_in_reach":"CellInReach","_caster_cells":"CasterCells","_plan_chain":"PlanChain","_diamond_distance":"DiamondDistance",
"_cast_options":"CastOptions","is_valid_target":"IsValidTarget","move_current":"MoveCurrent","skill_range_cells":"SkillRangeCells",
"use_skill":"UseSkill","end_turn":"EndTurn","use_item":"UseItem","_resolve_item_use":"ResolveItemUse",
"_apply_item_effects":"ApplyItemEffects","_item_ai_plan":"ItemAiPlan","_tree_ai_plan":"TreeAiPlan","ai_plan":"AiPlan",
"_begin_round":"BeginRound","_compare_speed":"CompareSpeed","_advance":"Advance","_tick_turn_start":"TickTurnStart",
"_apply_skill_effects":"ApplySkillEffects","_apply_enchant_triggers":"ApplyEnchantTriggers","_enchant_true_damage":"EnchantTrueDamage",
"_hit_skill":"HitSkill","_maybe_counter":"MaybeCounter","_basic_attack_for":"BasicAttackFor","_can_pay":"CanPay",
"_pay_costs":"PayCosts","_add_unit":"AddUnit","_place_units":"PlaceUnits","_place_side":"PlaceSide","_find_place":"FindPlace",
"_find_place_any":"FindPlaceAny","_row_order":"RowOrder","_can_place":"CanPlace","_occupy":"Occupy","_release":"Release",
"_medium_for":"MediumFor","_model_for":"ModelFor","_can_unit_move":"CanUnitMove","_bfs":"Bfs","_apply_damage":"ApplyDamage",
"_on_death":"OnDeath","_check_end":"CheckEnd","_finish":"Finish","_timeout_winner":"TimeoutWinner",
"_side_hp_ratio":"SideHpRatio","_progress_signature":"ProgressSignature","_count_alive":"CountAlive","_living_side":"LivingSide",
"_side_has_boss":"SideHasBoss","_retreat_cell":"RetreatCell","_side_status_ids":"SideStatusIds",
"_side_has_skill_kind":"SideHasSkillKind","_alive":"Alive","_in_bounds":"InBounds","_distance":"Distance",
"_skill_distance":"SkillDistance","_unit_distance":"UnitDistance","_distance_from_anchor":"DistanceFromAnchor",
"_opposite":"Opposite","_side_matches":"SideMatches","_effective_speed":"EffectiveSpeed","_skill_has_damage":"SkillHasDamage",
"_skill_has_heal":"SkillHasHeal","_damage_score":"DamageScore","_best_skill_plan":"BestSkillPlan",
"_weakest_hp_ratio":"WeakestHpRatio","_heal_score":"HealScore","_ones":"Ones","_lowest_hp":"LowestHp","_nearest":"Nearest",
"_status_name":"StatusText","_log_line":"LogLine","_emit":"Emit",
}
field_map = {
"units":"Units","by_uid":"ByUid","occupied":"Occupied","round":"Round","order":"Order","order_index":"OrderIndex",
"current_uid":"CurrentUid","winner":"Winner",
"_max_rounds":"maxRounds","_round_signature":"roundSignature","_finished":"finished","_result":"battleResult",
"_log":"battleLog","_skills":"skillBook","_statuses":"statusBook","_status_seq":"statusSeq","_rules":"combatRules",
"_rng":"rng","_moved":"movedSet","_acted":"actedSet","_cooldowns":"cooldownTable","_ai_service":"aiService",
"_item_defs":"itemDefs","_side_items":"sideItems","_items_used":"itemsUsed","_damage_dealt":"damageDealt",
"_healing_done":"healingDone","_action_damage":"actionDamage","_locomotion_models":"locomotionModels","_ground_medium":"groundMedium",
}
sig_map = {"changed":"Changed"}
alias_map = {"FormulaScript":"FORMULA","StatusScript":"STATUS","ItemRules":"ITEM_RULES","LocomotionModel":"LOCOMOTION_MODEL","MediumGround":"MEDIUM_GROUND"}
alias_calls = {
 "FORMULA.damage(":"FORMULA.Damage(","FORMULA.heal(":"FORMULA.Heal(","FORMULA.reflect(":"FORMULA.Reflect(",
 "FORMULA.status_chance(":"FORMULA.StatusChance(","FORMULA.skill_bonus(":"FORMULA.SkillBonus(",
 "STATUS.has_any(":"STATUS.HasAny(","STATUS.blocks_skill(":"STATUS.BlocksSkill(","STATUS.status_def(":"STATUS.StatusDef(",
 "STATUS.apply(":"STATUS.Apply(","STATUS.can_receive_effect(":"STATUS.CanReceiveEffect(",
 "STATUS.blocks_action(":"STATUS.BlocksAction(","STATUS.consume_action_locks(":"STATUS.ConsumeActionLocks(",
 "STATUS.tick_round(":"STATUS.TickRound(","STATUS.speed_multiplier(":"STATUS.SpeedMultiplier(",
 "ITEM_RULES.is_battle_item(":"ITEM_RULES.IsBattleItem(","ITEM_RULES.config_of(":"ITEM_RULES.ConfigOf(",
}

def split_line(line):
    # returns list of (is_code, chunk)
    parts=[]; i=0; n=len(line); buf=""; in_str=None
    while i<n:
        ch=line[i]
        if in_str:
            buf+=ch
            if ch=="\\":
                if i+1<n: buf+=line[i+1]; i+=2; continue
            elif ch==in_str:
                parts.append((False,buf)); buf=""; in_str=None
            i+=1; continue
        if ch=='#' :
            parts.append((True,buf)); buf=line[i:]; parts.append((False,buf)); buf=""; i=n; break
        if ch=='"':
            parts.append((True,buf)); buf='"'; in_str='"'; i+=1; continue
        buf+=ch; i+=1
    if buf!="": parts.append((True,buf) if in_str is None else (False,buf))
    if in_str:  # unterminated single-line string; treat rest as string
        pass
    return parts

def sub_code_line(line, table):
    parts=split_line(line)
    out=[]
    for is_code,ch in parts:
        if is_code:
            for a,b in table:
                if a.startswith("."):
                    ch=ch.replace(a,b)
                else:
                    ch=re.sub(r'(?<![\w.])'+re.escape(a)+r'(?![\w])', b, ch)
        out.append(ch)
    return "".join(out)

lines = text.split("\n")

# Pass A: aliases and alias calls (code only)
for i,ln in enumerate(lines):
    if ln.strip().startswith("#"): continue
    parts=split_line(ln)
    out=[]
    for is_code,ch in parts:
        if is_code:
            for a,b in alias_map.items(): ch=ch.replace(a+".", b+".")
            for a,b in alias_calls.items(): ch=ch.replace(a,b)
        out.append(ch)
    lines[i]="".join(out)

# Pass B: top-level renames in code only
tables=[]
for old,new in func_map.items(): tables.append((old,new))
for old,new in field_map.items(): tables.append((old,new))
for old,new in sig_map.items(): tables.append((old,new))
for i,ln in enumerate(lines):
    if ln.strip().startswith("#"): continue
    lines[i]=sub_code_line(ln, tables)

# Pass C: locals per function
func_starts=[i for i,ln in enumerate(lines) if re.match(r'^(static )?func ', ln)]
bounds=func_starts+[len(lines)]
for k in range(len(func_starts)):
    s,e=bounds[k],bounds[k+1]
    body="\n".join(lines[s:e])
    names=set()
    for m in re.finditer(r'\bvar\s+([A-Za-z_]\w*)', body):
        n=m.group(1)
        if not n.startswith("_"): names.add(n)
    # for loops / lambda params are in code text; refine using line scan
    for ln in lines[s:e]:
        mm=re.match(r'^\s*for\s+([A-Za-z_]\w*)\s+in\b', ln)
        if mm and not mm.group(1).startswith("_"): names.add(mm.group(1))
        for lm in re.finditer(r'func\s*\(([^)]*)\)', ln):
            for part in lm.group(1).split(","):
                p=part.strip().split(":")[0].strip()
                if p and re.match(r'^[A-Za-z_]\w*$', p) and not p.startswith("_"): names.add(p)
    if not names: continue
    for n in sorted(names,key=len,reverse=True):
        for i in range(s,e):
            if lines[i].strip().startswith("#"): continue
            parts=split_line(lines[i]); out=[]
            for is_code,ch in parts:
                if is_code:
                    ch=re.sub(r'(?<![\w.])'+re.escape(n)+r'(?![\w])', "_"+n, ch)
                out.append(ch)
            lines[i]="".join(out)

text="\n".join(lines)

field_comments = {
 'const DIRS': '# 四方向移动常量 .',
 'const FALLBACK_ATTACK': '# 兜底普攻定义 .',
 'const FORMULA': '# 数值公式 .',
 'const STATUS': '# 状态服务 .',
 'const ITEM_RULES': '# 战斗物品规则 .',
 'const LOCOMOTION_MODEL': '# 移动模型 .',
 'const MEDIUM_GROUND': '# 地面介质 .',
 'signal Changed': '# 战斗事件有更新 .',
 'var Units': '# 全部单位 .',
 'var ByUid': '# uid 到单位 .',
 'var Occupied': '# 格子到 uid .',
 'var Round': '# 当前回合数 .',
 'var Order': '# 行动序 uid 表 .',
 'var OrderIndex': '# 当前行动序下标 .',
 'var CurrentUid': '# 当前行动单位 uid .',
 'var Winner': '# 胜方 .',
 'var maxRounds': '# 本场回合上限, 0 为不限 .',
 'var roundSignature': '# 上回合进度签名 .',
 'var finished': '# 是否已结束 .',
 'var battleResult': '# 战斗结果 .',
 'var battleLog': '# 战报 .',
 'var skillBook': '# 技能表 .',
 'var statusBook': '# 状态表 .',
 'var statusSeq': '# 状态序号 .',
 'var combatRules': '# 战斗规则 .',
 'var rng': '# 随机数发生器 .',
 'var movedSet': '# 已移动单位 .',
 'var actedSet': '# 已行动单位 .',
 'var cooldownTable': '# 冷却表 .',
 'var aiService': '# AI 服务 .',
 'var itemDefs': '# 道具定义表 .',
 'var sideItems': '# 阵营道具池 .',
 'var itemsUsed': '# 已用道具计数 .',
 'var damageDealt': '# 战功伤害 .',
 'var healingDone': '# 战功治疗 .',
 'var actionDamage': '# 本次出手真实伤害 .',
 'var locomotionModels': '# 移动模型缓存 .',
 'var groundMedium': '# 地面介质实例 .',
}
func_comments = {
 'func SetAiService(': '# 注入 AI 服务 .',
 'func Setup(': '# 装配队伍, 敌人与内容表 .',
 'func SetMaxRounds(': '# 按场覆盖回合上限 .',
 'func SetupItems(': '# 初始化道具定义与阵营池 .',
 'func BattleItemsOf(': '# 取某阵营道具池快照 .',
 'func RestoreEmptyBattleItems(': '# 池空时恢复道具定义与数量 .',
 'func ItemDef(': '# 按 id 取道具定义 .',
 'func ItemTargetCells(': '# 道具合法目标格 .',
 'func ItemsUsed(': '# 本场已用道具计数 .',
 'func Start(': '# 开战并进入首回合 .',
 'func IsFinished(': '# 是否已结束 .',
 'func GetResult(': '# 取战斗结果 .',
 'func CurrentUnit(': '# 当前行动单位 .',
 'func SkillById(': '# 按 id 取技能 .',
 'func UnitAt(': '# 格子上的活单位 .',
 'func UnitSize(': '# 单位占地尺寸 .',
 'func UnitCells(': '# 单位占的全部格子 .',
 'func BlockCells(': '# 锚点加尺寸展开的格子 .',
 'func GetState(': '# 对外状态快照 .',
 'func ReachableCells(': '# 可移动格 .',
 'func PathTo(': '# 到目标格的路径 .',
 'func ResolveMoveAnchor(': '# 落点归到可站立锚点 .',
 'func UnitByUid(': '# 按 uid 取单位 .',
 'func HasActed(': '# 是否已行动 .',
 'func HasMoved(': '# 是否已移动 .',
 'func CooldownLeft(': '# 技能剩余冷却 .',
 'func CanUseSkill(': '# 技能是否可用 .',
 'func HasSkill(': '# 单位是否拥有技能 .',
 'func StatusName(': '# 状态显示名 .',
 'func NextStatusSeq(': '# 取下一个状态序号 .',
 'func StatusDef(': '# 取状态定义 .',
 'func UsableSkills(': '# 当前可用技能列表 .',
 'func SkillRange(': '# 技能射程 .',
 'func TargetsFor(': '# 射程内合法目标 .',
 'func TargetsInReach(': '# 射程内目标, 可指定基点 .',
 'func ShapeOffsets(': '# 形状偏移规则 .',
 'func ShapeCells(': '# 形状覆盖的绝对格 .',
 'func UnitsInShape(': '# 形状覆盖的合法单位 .',
 'func ResolveOriginCell(': '# 解析施法基点 .',
 'func NearestReachableCell(': '# 目标占地中最近可达格 .',
 'func CellInReach(': '# 格子是否在射程内 .',
 'func CasterCells(': '# 施法者占地格 .',
 'func PlanChain(': '# 连锁施法计划 .',
 'func DiamondDistance(': '# 两单位菱形距离 .',
 'func CastOptions(': '# 候选施法方案 .',
 'func IsValidTarget(': '# 目标是否合法 .',
 'func MoveCurrent(': '# 当前单位移动 .',
 'func SkillRangeCells(': '# 技能可释放范围格 .',
 'func UseSkill(': '# 当前单位放技能 .',
 'func EndTurn(': '# 结束当前行动 .',
 'func UseItem(': '# 当前单位用道具 .',
 'func ResolveItemUse(': '# 解析道具使用三关 .',
 'func ApplyItemEffects(': '# 结算道具效果 .',
 'func ItemAiPlan(': '# AI 使用道具计划 .',
 'func TreeAiPlan(': '# 按行为树出招 .',
 'func AiPlan(': '# AI 计划入口 .',
 'func BeginRound(': '# 开新回合并排行动序 .',
 'func CompareSpeed(': '# 行动序按速度排序 .',
 'func Advance(': '# 推进到下一个可行动单位 .',
 'func TickTurnStart(': '# 回合开始结算冷却与持续伤害 .',
 'func ApplySkillEffects(': '# 结算技能效果 .',
 'func ApplyEnchantTriggers(': '# 结算附魔触发 .',
 'func EnchantTrueDamage(': '# 附魔追加真伤 .',
 'func HitSkill(': '# 按效果生成命中技能 .',
 'func MaybeCounter(': '# 概率反击 .',
 'func BasicAttackFor(': '# 取普攻定义 .',
 'func CanPay(': '# 资源是否够付 .',
 'func PayCosts(': '# 扣技能消耗 .',
 'func AddUnit(': '# 添加单位并补默认字段 .',
 'func PlaceUnits(': '# 双方布阵 .',
 'func PlaceSide(': '# 一侧布阵 .',
 'func FindPlace(': '# 从边缘找空位 .',
 'func FindPlaceAny(': '# 全盘找空位 .',
 'func RowOrder(': '# 行优先顺序 .',
 'func CanPlace(': '# 锚点能否放 .',
 'func Occupy(': '# 占用格子 .',
 'func Release(': '# 释放格子 .',
 'func MediumFor(': '# 取单位介质 .',
 'func ModelFor(': '# 取单位移动模型 .',
 'func CanUnitMove(': '# 单位能否移动 .',
 'func Bfs(': '# 移动范围广搜 .',
 'func ApplyDamage(': '# 结算伤害与反伤 .',
 'func OnDeath(': '# 单位死亡处理 .',
 'func CheckEnd(': '# 检查胜负 .',
 'func Finish(': '# 结束战斗 .',
 'func TimeoutWinner(': '# 超时按血量判胜方 .',
 'func SideHpRatio(': '# 阵营血量比例 .',
 'func ProgressSignature(': '# 全场进度签名 .',
 'func CountAlive(': '# 阵营存活数 .',
 'func LivingSide(': '# 阵营活单位 .',
 'func SideHasBoss(': '# 对面是否有首领 .',
 'func RetreatCell(': '# 撤退目标格 .',
 'func SideStatusIds(': '# 对面状态并集 .',
 'func SideHasSkillKind(': '# 对面是否有某类技能 .',
 'func Alive(': '# 是否存活 .',
 'func InBounds(': '# 是否界内 .',
 'func Distance(': '# 八方向距离 .',
 'func SkillDistance(': '# 菱形距离 .',
 'func UnitDistance(': '# 两占地最近距离 .',
 'func DistanceFromAnchor(': '# 假设落点的距离 .',
 'func Opposite(': '# 敌方阵营 .',
 'func SideMatches(': '# 目标阵营匹配 .',
 'func EffectiveSpeed(': '# 受状态影响的速度 .',
 'func SkillHasDamage(': '# 技能是否有伤害 .',
 'func SkillHasHeal(': '# 技能是否有治疗 .',
 'func DamageScore(': '# 伤害收益评估 .',
 'func BestSkillPlan(': '# 最佳就地技能 .',
 'func WeakestHpRatio(': '# 目标中最残血比例 .',
 'func HealScore(': '# 治疗收益评估 .',
 'func Ones(': '# 生成全 1 数组 .',
 'func LowestHp(': '# 最低血单位 .',
 'func Nearest(': '# 最近单位 .',
 'func StatusText(': '# 状态显示名 .',
 'func LogLine(': '# 追加战报行 .',
 'func Emit(': '# 广播事件 .',
}

out_lines = text.split("\n")
result=[]
for idx,ln in enumerate(out_lines):
    inserted=False
    for key,com in field_comments.items():
        if ln.startswith(key):
            prev = result[-1].strip() if result else ""
            if not (prev.startswith("#") or prev.startswith("##")):
                result.append(com)
            inserted=True; break
    if not inserted:
        for key,com in func_comments.items():
            if ln.startswith(key):
                prev = result[-1].strip() if result else ""
                if not (prev.startswith("#") or prev.startswith("##")):
                    result.append(com)
                break
    result.append(ln)

open("Assets/Scripts/Battle/core/GridBattle.gd","w",encoding="utf-8",newline="\n").write("\n".join(result))
print("written", len(result), "lines")
print("check tag string:", any('"_tag"' in l for l in result))
