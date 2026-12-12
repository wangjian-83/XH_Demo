import io, os, sys, json, re

DRY = "--dry" in sys.argv

FILES = [
 "Assets/Scripts/Quest/NullQuestService.gd",
 "Assets/Scripts/Quest/QuestMgr.gd",
 "Assets/Scripts/Quest/QuestService.gd",
 "Assets/Scripts/Quest/QuestStore.gd",
]

# === 声明层：每个文件内的标识符映射（限定文件，避免全局裸替换） ===
# 参数（被使用，转 lowerCamel 不带下划线）；局部（_ 前缀 + lowerCamel）；for 同理
DECL = {
 "Assets/Scripts/Quest/NullQuestService.gd": [
   ("_quest_id", "questId"), ("_loot_bonus", "lootBonus"), ("_item_id", "itemId"), ("_qty", "qty"),
 ],
 "Assets/Scripts/Quest/QuestMgr.gd": [
   ("quest_id", "questId"), ("loot_bonus", "lootBonus"), ("item_id", "itemId"), ("result", "_result"),
 ],
 "Assets/Scripts/Quest/QuestService.gd": [
   ("tracker_anchor", "trackerAnchor"), ("detail_anchor", "detailAnchor"),
   ("quest_id", "questId"), ("loot_bonus", "lootBonus"), ("item_id", "itemId"),
   ("_quest_id", "_questId"), ("_objective_lines", "_objectiveLines"),
   ("_condition_lines", "_conditionLines"), ("_numeric_sums", "_numericSums"),
   ("_numeric_order", "_numericOrder"), ("_item_groups", "_itemGroups"),
   ("_item_order", "_itemOrder"), ("_numeric_key", "_numericKey"),
   ("_numeric_group", "_numericGroup"), ("_numeric_texts", "_numericTexts"),
   ("_numeric_text", "_numericText"), ("_reward_view", "_rewardView"),
   ("_tier_name", "_tierName"), ("_category_name", "_categoryName"),
   ("_roll_rng", "_rollRng"), ("QuestStoreScript", "QUEST_STORE_SCRIPT"),
 ],
 "Assets/Scripts/Quest/QuestStore.gd": [
   ("quest_id", "questId"), ("loot_bonus", "lootBonus"), ("reset_progress", "resetProgress"),
   ("item_id", "itemId"), ("enemy_id", "enemyId"), ("file_name", "fileName"),
   ("_quest_id", "_questId"), ("_raw_id", "_rawId"), ("_accepted_raw", "_acceptedRaw"),
   ("_is_kill", "_isKill"), ("_raw_objective", "_rawObjective"),
   ("_raw_condition", "_rawCondition"), ("_raw_reward", "_rawReward"),
 ],
}

# === 字符串层：全库同批 ===
STR = {
 "loot_bonus": "lootBonus",           # AcceptQuest 返回键（无外部消费）
 "loot_multiplier": "lootMultiplier", # 归一化任务行键（探针消费）
}
STR_DATA = {
 "Assets/Config/data/quests.json": {},  # lootChanceMultiplier 已 camel，不改
}
PROBES = {
 "tests/_quest_loot_editor_probe.gd": ["loot_multiplier"],
}

def read(p):
    for _ in range(4):
        try:
            with io.open(p, "r", encoding="utf-8", newline="") as f:
                return f.read()
        except OSError:
            pass
    raise RuntimeError("read failed: " + p)

def write(p, s):
    for _ in range(4):
        try:
            with io.open(p, "w", encoding="utf-8", newline="") as f:
                f.write(s)
            return
        except OSError:
            pass
    raise RuntimeError("write failed: " + p)

def word_replace(s, old, new):
    import re
    return re.sub(r'\b' + re.escape(old) + r'\b', new, s)

total = 0
print("=== DECL per file ===")
for p, pairs in DECL.items():
    s = read(p)
    orig = s
    counts = {}
    for old, new in pairs:
        n = len(__import__('re').findall(r'\b' + re.escape(old) + r'\b', s))
        if n:
            counts[old] = n
            s = word_replace(s, old, new)
    # 字符串键（本文件内）
    for old, new in STR.items():
        needle = '"' + old + '"'
        c = s.count(needle)
        if c:
            counts[needle] = c
            s = s.replace(needle, '"' + new + '"')
    if s != orig:
        total += 1
        print(p, counts)
        if not DRY:
            write(p, s)

print("=== PROBES ===")
for p, keys in PROBES.items():
    if not os.path.exists(p): continue
    s = read(p)
    orig = s
    counts = {}
    for k in keys:
        needle = '"' + k + '"'
        c = s.count(needle)
        if c:
            counts[k] = c
            s = s.replace(needle, '"' + STR[k] + '"')
    if s != orig:
        total += 1
        print(p, counts)
        if not DRY:
            write(p, s)
print("TOTAL files changed:", total, "DRY" if DRY else "APPLIED")
