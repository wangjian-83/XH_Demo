# 块8 AI：词表/图 id 全链改名。用法: python Temp/_ai8_rename.py [--apply]
import re, glob, os, sys, subprocess

APPLY = '--apply' in sys.argv

VOCAB = {
 'actor_dist':'actorDist','actor_far':'actorFar','actor_near':'actorNear','ally_min_hp':'allyMinHp',
 'bb_key':'bbKey','behavior_tree':'behaviorTree','chase_dist':'chaseDist','chase_far':'chaseFar',
 'dialogue_active':'dialogueActive','enemy_boss':'enemyBoss','enemy_dist':'enemyDist','enemy_healer':'enemyHealer',
 'enemy_near':'enemyNear','enemy_type_boss':'enemyTypeBoss','enemy_type_healer':'enemyTypeHealer',
 'enemy_type_ranged':'enemyTypeRanged','force_fail':'forceFail','force_success':'forceSuccess',
 'guard_point':'guardPoint','home_dist':'homeDist','home_near':'homeNear','hp_ratio':'hpRatio',
 'in_rain':'inRain','is_day':'isDay','is_night':'isNight','mp_ratio':'mpRatio',
 'npc_angry_dist':'npcAngryDist','npc_angry_dists':'npcAngryDists','npc_angry_near':'npcAngryNear',
 'npc_dist':'npcDist','npc_dists':'npcDists','npc_near':'npcNear','patrol_route':'patrolRoute',
 'perch_near':'perchNear','point_dist':'pointDist','point_near':'pointNear','priority_selector':'prioritySelector',
 'prop_dist':'propDist','prop_near':'propNear','rain_far':'rainFar','random_ally':'randomAlly',
 'random_chance':'randomChance','random_enemy':'randomEnemy','random_selector':'randomSelector',
 'ready_skills':'readySkills','self_state':'selfState','state_time':'stateTime','status_count':'statusCount',
 'status_ids':'statusIds','target_status':'targetStatus','target_status_ids':'targetStatusIds',
 'target_uid':'targetUid','use_item':'useItem','use_object':'useObject',
 # 图 id
 'enemy_melee':'enemyMelee','enemy_ranged':'enemyRanged','bird_flight_bt':'birdFlightBt',
 'boss_aggressive':'bossAggressive','boss_control_bt':'bossControlBt','enemy_hero_bt':'enemyHeroBt',
 'monster_combat_bt':'monsterCombatBt','monster_guard_bt':'monsterGuardBt',
 'role_healer':'roleHealer','role_tank':'roleTank','role_warrior':'roleWarrior',
 '城镇日常_bt':'城镇日常Bt','商贩_bt':'商贩Bt','小翠_bt':'小翠Bt','泼皮_bt':'泼皮Bt',
 '泼皮选目标_bt':'泼皮选目标Bt','贤妻_bt':'贤妻Bt','贤妻平静_bt':'贤妻平静Bt','贤妻生气_bt':'贤妻生气Bt',
}

TARGET_DIRS = ['Assets/Scripts/AI', 'Assets/Scripts/Adventure', 'Assets/Scripts/Battle',
               'Assets/Scripts/Meta', 'Assets/Scripts/UI', 'Assets/Config/ai', 'Addons/AiGraph', 'tests']
EXTS = ('.gd', '.json')

key_pat = re.compile('|'.join('(?<![A-Za-z0-9_])'+re.escape(k)+'(?![A-Za-z0-9_])' for k in sorted(VOCAB, key=len, reverse=True)))

hits = {}
for d in TARGET_DIRS:
    for dirpath, dirs, files in os.walk(d):
        dirs[:] = [x for x in dirs if x not in ('.godot', '__pycache__')]
        for fn in files:
            if not fn.endswith(EXTS) or '.bak' in fn or 'backup' in dirpath:
                continue
            p = os.path.join(dirpath, fn)
            try:
                t = open(p, encoding='utf-8', errors='replace').read()
            except Exception:
                continue
            n = len(key_pat.findall(t))
            if n:
                hits[p] = n

for p, n in sorted(hits.items(), key=lambda x: -x[1]):
    print(n, p)
print('files', len(hits), 'occurrences', sum(hits.values()))

if APPLY:
    total = 0
    for p in hits:
        t = open(p, encoding='utf-8').read()
        t2 = key_pat.sub(lambda m: VOCAB[m.group(0)], t)
        if t2 != t:
            try:
                open(p, 'w', encoding='utf-8', newline='').write(t2)
                total += 1
            except OSError as e:
                print('WRITE_FAIL', p, e)
    print('written', total)
