import json, glob, os, shutil, re, sys
from collections import Counter, defaultdict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, "Assets", "Config", "data")
MAPDATA = os.path.join(ROOT, "Assets", "Resources", "MapData")
DRY = "--apply" not in sys.argv

# 1) 载入所有数组表
tables = {}
for f in sorted(glob.glob(os.path.join(DATA, "*.json"))):
    if ".bak" in os.path.basename(f):
        continue
    name = os.path.basename(f)[:-5]
    try:
        d = json.load(open(f, encoding="utf-8"))
    except Exception:
        continue
    if isinstance(d, list):
        tables[name] = d

# 2) 保留 tag 的表/行：
#    - skills：tag 是数字索引，被角色/装备/掉落大量引用（用户明确要求保留）
#    - 重名行：名称不唯一，按用户决定保留原 tag 作为区分
KEEP_TAG_TABLES = {"skills"}
KEEP_TAG_IDS = {
    "items": {"150", "158", "163", "181"},   # 强效法力药水 / 图纸（炼金、合成各一）
    "wood_nodes": {"wood_pine_large", "wood_pine_small"},
}

# 3) 建立 tag -> name 映射（表内），以及 name 校验
def row_key(r):
    return str(r.get("id", ""))

tag2name = {}
name2row = {}
dup_names = {}
for t, rows in tables.items():
    tm, nm = {}, {}
    cnt = Counter()
    for r in rows:
        if not isinstance(r, dict):
            continue
        nm_name = str(r.get("name", "")).strip()
        tag = str(r.get("tag", "")).strip()
        cnt[nm_name] += 1
        if tag:
            tm[tag] = nm_name
        if nm_name:
            nm.setdefault(nm_name, r)
    tag2name[t] = tm
    name2row[t] = nm
    dup_names[t] = {n for n, c in cnt.items() if c > 1}

# 4) 引用改写：旧值(可能 tag/名称/id) -> 目标表新值(名称，重名行除外)
def resolve(table, value):
    """把引用值解析成目标表的最终写法：优先 tag->name；已是名称则原样；数字 id 转名称。"""
    if value is None:
        return value
    s = str(value)
    if isinstance(value, float) and value.is_integer():
        s = str(int(value))
    s = s.strip()
    if not s:
        return value
    keep = KEEP_TAG_IDS.get(table, set())
    keep_table = table in KEEP_TAG_TABLES
    # 已经是名称
    if s in name2row.get(table, {}):
        r = name2row[table][s]
        if str(r.get("id", "")) in keep and str(r.get("tag", "")).strip():
            return str(r.get("tag", ""))  # 重名行保留 tag 作为引用值
        return s
    # 是 tag
    if s in tag2name.get(table, {}):
        if keep_table:
            return s  # 整表保留 tag，引用原样
        nm = tag2name[table][s]
        # 该 tag 对应的行若在保留名单，则保留 tag
        if s in {str(r.get("tag", "")).strip() for r in tables.get(table, []) if str(r.get("id", "")) in keep}:
            return s
        return nm if nm else s
    # 是 id
    for r in tables.get(table, []):
        if isinstance(r, dict) and row_key(r) == s:
            if keep_table:
                tg = str(r.get("tag", "")).strip()
                if tg:
                    return tg
            if s in keep and str(r.get("tag", "")).strip():
                return str(r.get("tag", "")).strip()
            return str(r.get("name", "")).strip() or s
    return value  # 解析不到，原样保留（稍后报告）


changes = []

def set_ref(container, key, table, ctx):
    if not isinstance(container, dict) or key not in container:
        return
    old = container[key]
    if isinstance(old, list):
        new = [resolve(table, v) for v in old]
    else:
        new = resolve(table, old)
    if new != old:
        changes.append((ctx, key, old, new))
        container[key] = new

def walk_nested(rows, path, table, ctx_base):
    """path 形如 'outputs[].item' 或 'effects[].status'"""
    m = re.match(r"^(\w+)\[\]\.(\w+)$", path)
    if m:
        head, sub = m.group(1), m.group(2)
        for i, r in enumerate(rows):
            if isinstance(r, dict) and isinstance(r.get(head), list):
                for j, e in enumerate(r[head]):
                    if isinstance(e, dict) and sub in e:
                        set_ref(e, sub, table, f"{ctx_base}[{i}].{head}[{j}]")
        return
    for i, r in enumerate(rows):
        set_ref(r, path, table, f"{ctx_base}[{i}]")

# ---- 逐表处理 ----

# enemies / elites: leader, members -> heroes
for t in ("enemies", "elites"):
    for i, r in enumerate(tables.get(t, [])):
        set_ref(r, "leader", "heroes", f"{t}[{i}]")
        set_ref(r, "members", "heroes", f"{t}[{i}]")

# maps: enemy_pool/elite_pool/boss_pool/roster -> enemies 队伍（队伍 tag）；loot 是掉落池键，不迁移
for i, r in enumerate(tables.get("maps", [])):
    for k in ("enemy_pool", "elite_pool", "boss_pool", "roster"):
        set_ref(r, k, "enemies", f"maps[{i}]")

# heroes: skills -> skills ; loot[].id -> items
for i, r in enumerate(tables.get("heroes", [])):
    set_ref(r, "skills", "skills", f"heroes[{i}]")
    if isinstance(r.get("loot"), list):
        for j, e in enumerate(r["loot"]):
            if isinstance(e, dict):
                set_ref(e, "id", "items", f"heroes[{i}].loot[{j}]")

# skills: effects[].status -> statuses （skills 表自身保留 tag）
walk_nested(tables.get("skills", []), "effects[].status", "statuses", "skills")

# dig_levels: type -> dig_types（清 tag 后按名称）
for i, r in enumerate(tables.get("dig_levels", [])):
    set_ref(r, "type", "dig_types", f"dig_levels[{i}]")

# items: next -> items; grant.* ; battle_use.status
for i, r in enumerate(tables.get("items", [])):
    set_ref(r, "next", "items", f"items[{i}]")
    g = r.get("grant")
    if isinstance(g, dict):
        for k, tbl in (("hero_id", "heroes"), ("skill_id", "skills"),
                       ("skill_ids", "skills"), ("artifact_id", "artifacts"),
                       ("talent_id", "talents"), ("heart_id", "heart_methods"),
                       ("affix_pool", "affixes")):
            set_ref(g, k, tbl, f"items[{i}].grant")
    bu = r.get("battle_use")
    if isinstance(bu, dict):
        set_ref(bu, "status", "statuses", f"items[{i}].battle_use")
    for k, tbl in (("skills", "skills"), ("heart_methods", "heart_methods"),
                   ("talents", "talents"), ("equipment", "items")):
        v = r.get(k)
        if isinstance(v, dict) and v:
            new = {resolve(tbl, kk): vv for kk, vv in v.items()}
            if new != v:
                changes.append((f"items[{i}].{k}", k, list(v.keys()), list(new.keys())))
                r[k] = new

# 配方表: door 走 id（不动）；output/materials/blueprint -> items；enchant_recipes.output -> enchantments
recipe_tables = ["alchemy_recipes", "forge_recipes", "tailor_recipes",
                 "talisman_recipes", "synth_recipes", "enchant_recipes", "craft_recipes"]
for t in recipe_tables:
    for i, r in enumerate(tables.get(t, [])):
        tgt = "enchantments" if (t == "enchant_recipes" and "output" in r) else "items"
        set_ref(r, "blueprint", "items", f"{t}[{i}]")
        for k in ("output", "materials"):
            v = r.get(k)
            if isinstance(v, dict) and v:
                new = {resolve(tgt, kk): vv for kk, vv in v.items()}
                if new != v:
                    changes.append((f"{t}[{i}].{k}", k, list(v.keys()), list(new.keys())))
                    r[k] = new
        if t == "enchant_recipes":
            set_ref(r, "output", "enchantments", f"{t}[{i}]")

# quests: objectives[].target (kill->enemies, collect->items), conditions[].target, rewards[].id
for i, r in enumerate(tables.get("quests", [])):
    for k in ("objectives", "conditions", "rewards"):
        arr = r.get(k)
        if not isinstance(arr, list):
            continue
        for j, e in enumerate(arr):
            if not isinstance(e, dict):
                continue
            typ = str(e.get("type", ""))
            if k == "objectives":
                tbl = "enemies" if typ == "kill" else "items"
                set_ref(e, "target", tbl, f"quests[{i}].{k}[{j}]")
            elif k == "conditions":
                tbl = {"character": "heroes", "manual": "heart_methods",
                       "skill": "skills", "item": "items", "talent": "talents"}.get(typ)
                if tbl:
                    set_ref(e, "target", tbl, f"quests[{i}].{k}[{j}]")
            elif k == "rewards":
                tbl = {"item": "items", "hero": "heroes", "skill": "skills",
                       "talent": "talents", "heart_method": "heart_methods",
                       "artifact": "artifacts"}.get(typ)
                if tbl:
                    set_ref(e, "id", tbl, f"quests[{i}].{k}[{j}]")

# 采集节点 outputs[].item -> items
for t in ("herb_nodes", "wood_nodes"):
    walk_nested(tables.get(t, []), "outputs[].item", "items", t)

# dig_levels: outputs[].item -> items（当前空）
walk_nested(tables.get("dig_levels", []), "outputs[].item", "items", "dig_levels")

# npc_shops: goods[].item -> items
for i, r in enumerate(tables.get("npc_shops", [])):
    if isinstance(r.get("goods"), list):
        for j, e in enumerate(r["goods"]):
            if isinstance(e, dict):
                set_ref(e, "item", "items", f"npc_shops[{i}].goods[{j}]")

# npc_teach: offers[].recipe -> 配方表（跨表按 tag/id 查）
all_recipe_rows = []
for t in recipe_tables:
    for r in tables.get(t, []):
        if isinstance(r, dict):
            all_recipe_rows.append((t, r))
recipe_by_tag = {}
recipe_by_name = {}
for t, r in all_recipe_rows:
    tg = str(r.get("tag", "")).strip()
    nm = str(r.get("name", "")).strip()
    if tg:
        recipe_by_tag[tg] = (t, r)
    if nm:
        recipe_by_name[nm] = (t, r)

def resolve_recipe(v):
    s = str(v).strip()
    if s in recipe_by_name:
        return s
    if s in recipe_by_tag:
        t, r = recipe_by_tag[s]
        keep = KEEP_TAG_IDS.get(t, set())
        if str(r.get("id", "")) in keep:
            return s
        return str(r.get("name", "")).strip() or s
    return v

for i, r in enumerate(tables.get("npc_teach", [])):
    if isinstance(r.get("offers"), list):
        for j, e in enumerate(r["offers"]):
            if isinstance(e, dict) and "recipe" in e:
                old = e["recipe"]
                new = resolve_recipe(old)
                if new != old:
                    changes.append((f"npc_teach[{i}].offers[{j}]", "recipe", old, new))
                    e["recipe"] = new

# 4b) 对话 JSON：QuestId/ReqItems/Rewards.Enemies/PanelArgs 里指向各表的引用一并改名
DIALOGUE_DIR = os.path.join(DATA, "dialogues")
dialogue_changes = []

def _res_name(table, v):
    """对话里引用改名称（跳过重名行与 skills 这类保留 tag 的表）。"""
    if v in (None, ""):
        return v
    return resolve(table, v)

def migrate_dialogue(node):
    if not isinstance(node, dict):
        return
    for k, v in list(node.items()):
        if k == "QuestId" and isinstance(v, str) and v.strip():
            # 任务是字符串主键表，引用按 id；tag 清空后 id 不变，原样保留
            continue
        if k == "Enemies" and isinstance(v, list):
            new = [_res_name("heroes", x) for x in v]
            if new != v:
                dialogue_changes.append((k, v, new)); node[k] = new
        elif k == "ReqItems" and isinstance(v, list):
            for e in v:
                if isinstance(e, dict) and "Id" in e:
                    nv = _res_name("items", e["Id"])
                    if nv != e["Id"]:
                        dialogue_changes.append(("ReqItems.Id", e["Id"], nv)); e["Id"] = nv
        elif k == "Rewards" and isinstance(v, list):
            for e in v:
                if not isinstance(e, dict):
                    continue
                typ = str(e.get("Type", "")).lower()
                tb = {"item": "items", "skill": "skills", "hero": "heroes",
                      "talent": "talents", "heart_method": "heart_methods",
                      "artifact": "artifacts"}.get(typ)
                if tb and "Id" in e:
                    nv = _res_name(tb, e["Id"])
                    if nv != e["Id"]:
                        dialogue_changes.append(("Rewards.Id", e["Id"], nv)); e["Id"] = nv
        elif k == "PanelArgs" and isinstance(v, dict):
            if isinstance(v.get("teach"), str) and v["teach"].strip():
                nv = _res_name("npc_teach", v["teach"])
                if nv != v["teach"]:
                    dialogue_changes.append(("PanelArgs.teach", v["teach"], nv)); v["teach"] = nv
            if isinstance(v.get("shop"), str) and v["shop"].strip():
                nv = _res_name("npc_shops", v["shop"])
                if nv != v["shop"]:
                    dialogue_changes.append(("PanelArgs.shop", v["shop"], nv)); v["shop"] = nv
        migrate_dialogue(v)

dialogue_files = {}
if os.path.isdir(DIALOGUE_DIR):
    for f in sorted(glob.glob(os.path.join(DIALOGUE_DIR, "*.json"))):
        if ".bak" in os.path.basename(f):
            continue
        try:
            dlg = json.load(open(f, encoding="utf-8"))
        except Exception:
            continue
        migrate_dialogue(dlg)
        dialogue_files[f] = dlg

# 4d) 掉落池（loot.json，DICT 表）：池内条目是物品 id/tag 或 {id,weight}
LOOT_PATH = os.path.join(DATA, "loot.json")
loot_pools = {}
if os.path.isfile(LOOT_PATH):
    try:
        raw_loot = json.load(open(LOOT_PATH, encoding="utf-8"))
    except Exception:
        raw_loot = None
    if isinstance(raw_loot, dict):
        for pool, entries in raw_loot.items():
            if not isinstance(entries, list):
                continue
            new_entries = []
            for e in entries:
                if isinstance(e, str):
                    new_entries.append(resolve("items", e))
                elif isinstance(e, dict) and "id" in e:
                    e = dict(e)
                    nv = resolve("items", e["id"])
                    if nv != e["id"]:
                        dialogue_changes.append((f"loot.{pool}", e["id"], nv))
                    e["id"] = nv
                    new_entries.append(e)
                else:
                    new_entries.append(e)
            raw_loot[pool] = new_entries
        loot_pools[LOOT_PATH] = raw_loot

# 4e) 附魔触发 / 技能变体里的 status 引用（enchantments.trigger.status）
for i, r in enumerate(tables.get("enchantments", [])):
    trig = r.get("trigger")
    if isinstance(trig, dict):
        set_ref(trig, "status", "statuses", f"enchantments[{i}].trigger")
    mods = r.get("mods")
    if isinstance(mods, dict) and mods:
        # mods 是数值表，不做引用迁移
        pass

# 5) 清空 tag（skills 整表保留；重名行保留）
cleared = 0
for t, rows in tables.items():
    if t in KEEP_TAG_TABLES:
        continue
    keep = KEEP_TAG_IDS.get(t, set())
    for i, r in enumerate(rows):
        if not isinstance(r, dict) or "tag" not in r:
            continue
        if row_key(r) in keep:
            continue
        r.pop("tag", None)
        cleared += 1

print(f"[{'DRY' if DRY else 'APPLY'}] ref changes: {len(changes)}, tags cleared: {cleared}, dialogue refs: {len(dialogue_changes)}")

# 4c) 世界地图快照（Assets/Resources/MapData/*.json）：队伍/角色/精英引用一并改名
map_changes = []

def migrate_map_node(node):
    if isinstance(node, dict):
        # enemy_id：既可能是队伍 tag（team_* -> enemies），也可能是角色 tag（地图生成写队长）
        if "enemy_id" in node and isinstance(node["enemy_id"], str) and node["enemy_id"].strip():
            nv = resolve("enemies", node["enemy_id"])
            if nv == node["enemy_id"]:
                nv = resolve("heroes", node["enemy_id"])
            if nv != node["enemy_id"]:
                map_changes.append(("enemy_id", node["enemy_id"], nv)); node["enemy_id"] = nv
        if "enemy" in node and isinstance(node["enemy"], str) and node["enemy"].strip():
            nv = resolve("heroes", node["enemy"])
            if nv != node["enemy"]:
                map_changes.append(("enemy", node["enemy"], nv)); node["enemy"] = nv
        if "team_id" in node and isinstance(node["team_id"], str) and node["team_id"].strip():
            nv = resolve("elites", node["team_id"])
            if nv != node["team_id"]:
                map_changes.append(("team_id", node["team_id"], nv)); node["team_id"] = nv
        for v in node.values():
            migrate_map_node(v)
    elif isinstance(node, list):
        for v in node:
            migrate_map_node(v)

map_files = {}
if os.path.isdir(MAPDATA):
    for f in sorted(glob.glob(os.path.join(MAPDATA, "*.json"))):
        if ".bak" in os.path.basename(f):
            continue
        try:
            md = json.load(open(f, encoding="utf-8"))
        except Exception:
            continue
        migrate_map_node(md)
        map_files[f] = md

print(f"  map snapshot refs: {len(map_changes)}")

# 6) 写回
if not DRY:
    for t, rows in tables.items():
        path = os.path.join(DATA, f"{t}.json")
        with open(path, "w", encoding="utf-8", newline="\n") as fh:
            json.dump(rows, fh, ensure_ascii=False, indent=2)
            fh.write("\n")
    for f, dlg in dialogue_files.items():
        with open(f, "w", encoding="utf-8", newline="\n") as fh:
            json.dump(dlg, fh, ensure_ascii=False, indent=2)
            fh.write("\n")
    for f, md in map_files.items():
        with open(f, "w", encoding="utf-8", newline="\n") as fh:
            json.dump(md, fh, ensure_ascii=False, indent=2)
            fh.write("\n")
    for f, pool_data in loot_pools.items():
        with open(f, "w", encoding="utf-8", newline="\n") as fh:
            json.dump(pool_data, fh, ensure_ascii=False, indent=2)
            fh.write("\n")

print("\n--- 引用改写摘要（按表聚合）---")
agg = defaultdict(int)
for ctx, key, old, new in changes:
    agg[ctx.split("[")[0]] += 1
for k, v in sorted(agg.items()):
    print(f"  {k:20s} {v}")

print("\n--- 前 25 条明细 ---")
for c in changes[:25]:
    print("  ", c[0], c[1], "|", str(c[2])[:60], "->", str(c[3])[:60])
