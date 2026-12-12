import io, os, sys, json, shutil

DRY = "--dry" in sys.argv
BS = chr(92)

# 11G 自有字符串契约，含消费方被迫同步。跨块共享键 request_id / out_of_range 不在表内。
STR_MAP = {
    # 交互请求 / 结果
    "actor_cell": "actorCell",
    "object_id": "objectId",
    "target_cell": "targetCell",
    # 网关错误码（自有）
    "no_resolver": "noResolver",
    "no_provider": "noProvider",
    "no_ground_provider": "noGroundProvider",
    "ground_out_of_range": "groundOutOfRange",
    # 交互点信息字典
    "outer_world": "outerWorld",
    "inner_world": "innerWorld",
    "door_world": "doorWorld",
    "inner_ground": "innerGround",
    "outer_ground": "outerGround",
    "outer_px": "outerPx",
    "inner_px": "innerPx",
    "door_cell": "doorCell",
    # 进房间事件载荷
    "scene_path": "scenePath",
    "world_map": "worldMap",
    # 挖掘账本行内状态键
    "hits_done": "hitsDone",
    "empty_day": "emptyDay",
    # 路径规格键（默认值与实际数据里已是 randomLeg）
    "max_bow": "maxBow",
    "random_leg": "randomLeg",
    "turn_back": "turnBack",
    # NPC 内容 id（同族 snake 一并 camel）
    "npc_xingjiao": "npcXingjiao",
    "npc_daoren": "npcDaoren",
    "npc_huxiaocui": "npcHuxiaocui",
    "npc_medicine_merchant": "npcMedicineMerchant",
    "npc_herb_master": "npcHerbMaster",
    "npc_scholar": "npcScholar",
    "npc_test_triggers": "npcTestTriggers",
    # 注释残留
    "gather_id": "gatherId",
}

# 只在允许的文件集合内改；探针按"被迫同步"例外，只改必要的键/夹具。
OWN = [
    "Assets/Scripts/Adventure/InteractionService.gd",
    "Assets/Scripts/Adventure/WorldDigView.gd",
    "Assets/Scripts/Adventure/WorldDigLedger.gd",
    "Assets/Scripts/Adventure/GatherNodeStore.gd",
    "Assets/Scripts/Adventure/WalkLogic.gd",
    "Assets/Scripts/Adventure/PathTask.gd",
    "Assets/Scripts/Adventure/interactions/CallableProvider.gd",
    "Assets/Scripts/Adventure/interactions/ChestProvider.gd",
    "Assets/Scripts/Adventure/interactions/DigProvider.gd",
    "Assets/Scripts/Adventure/interactions/EnterProvider.gd",
    "Assets/Scripts/Adventure/interactions/ForestTreeProvider.gd",
    "Assets/Scripts/Adventure/interactions/GatherProvider.gd",
    "Assets/Scripts/Adventure/interactions/InteractionGateway.gd",
    "Assets/Scripts/Adventure/interactions/InteractionProvider.gd",
    "Assets/Scripts/Adventure/interactions/NpcTalkProvider.gd",
]
EXTRA_GD = [
    "Assets/Scripts/Adventure/BirdBrain.gd",
    "Assets/Scripts/Adventure/sim/WorldSimModelDefine.gd",
]
DATA = [
    "Assets/Config/data/npcs.json",
    "Assets/Resources/MapData/groups.json",
    "Assets/Resources/MapData/world.json",
]
PROBES = [
    "tests/_interaction_provider_probe.gd",
    "tests/_world_interaction_probe.gd",
    "tests/_npc_group_probe.gd",
    "tests/_npc_request_probe.gd",
    "tests/_npc_daily_probe.gd",
    "tests/_npc_craft_feature_probe.gd",
    "tests/_npc_test_rewards_probe.gd",
    "tests/_event_panel_roundtrip_probe.gd",
    "tests/_dig_world_probe.gd",
    "tests/_visible_probe.gd",
    "tests/_path_task_probe.gd",
    "tests/_gather_provider_config_probe.gd",
    "tests/_point_chain_probe.gd",
    "tests/_shrine_walk_probe.gd",
    "tests/_inn_interact_debug_probe.gd",
    "tests/_inn_door_shot_probe.gd",
    "tests/_dig_glow_refresh_probe.gd",
    "tests/_camera_edges_probe.gd",
    "tests/_visible_probe.gd",
    "tests/test_dig_ledger.gd",
]

# 探针白名单：每个探针只同步与 11G 契约有关的键，避免误改探针自有命名。
PROBE_KEYS = {
    "tests/_interaction_provider_probe.gd": ["requestId"],  # 仅注释词，键本身跨块保留
    "tests/_world_interaction_probe.gd": ["scene_path"],
    "tests/_npc_group_probe.gd": ["npc_xingjiao", "npc_daoren", "npc_huxiaocui", "scene_path"],
    "tests/_npc_request_probe.gd": ["npc_xingjiao", "npc_daoren", "npc_huxiaocui", "npc_test_triggers"],
    "tests/_npc_daily_probe.gd": ["npc_huxiaocui"],
    "tests/_npc_craft_feature_probe.gd": ["npc_herb_master"],
    "tests/_npc_test_rewards_probe.gd": ["npc_herb_master"],
    "tests/_event_panel_roundtrip_probe.gd": ["npc_herb_master"],
    "tests/_dig_world_probe.gd": ["hits_done"],
    "tests/_visible_probe.gd": ["hits_done"],
    "tests/_path_task_probe.gd": ["max_bow"],  # 注释词
    "tests/_gather_provider_config_probe.gd": ["gather_id"],
    "tests/_point_chain_probe.gd": ["outer_world", "inner_world", "door_world"],
    "tests/_shrine_walk_probe.gd": ["outer_world", "inner_world", "door_world", "door_cell"],
    "tests/_inn_interact_debug_probe.gd": ["inner_world", "door_world", "inner_ground", "outer_ground", "inner_px", "door_cell"],
    "tests/_inn_door_shot_probe.gd": ["door_cell"],
    "tests/_dig_glow_refresh_probe.gd": [],
    "tests/_camera_edges_probe.gd": [],
    "tests/test_dig_ledger.gd": [],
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

def valid_json(s):
    try:
        json.loads(s)
        return True
    except Exception:
        return False

def apply(path, keys, check_json=False):
    old = read(path)
    new = old
    counts = {}
    for k in keys:
        c = new.count(k)
        if c:
            counts[k] = c
            new = new.replace(k, STR_MAP[k])
    if new == old:
        return counts
    if check_json and not valid_json(new):
        raise RuntimeError("invalid JSON after edit: " + path)
    if not DRY:
        write(path, new)
    return counts

allkeys = list(STR_MAP.keys())
total = 0
print("=== OWN (all keys) ===")
for p in OWN:
    c = apply(p, allkeys)
    n = sum(c.values())
    total += n
    if n: print("%4d %s %s" % (n, p, c))
print("=== EXTRA GD (scoped) ===")
extra_keys = ["max_bow", "hits_done", "empty_day", "npc_xingjiao"]
for p in EXTRA_GD:
    c = apply(p, extra_keys)
    n = sum(c.values()); total += n
    if n: print("%4d %s %s" % (n, p, c))
print("=== DATA (npc ids) ===")
data_keys = [k for k in allkeys if k.startswith("npc_")]
for p in DATA:
    c = apply(p, data_keys, check_json=True)
    n = sum(c.values()); total += n
    if n: print("%4d %s %s" % (n, p, c))
# 对话数据文件名与内部 Tag
for k in ["npc_herb_master", "npc_medicine_merchant", "npc_scholar", "npc_test_triggers"]:
    p = "Assets/Config/data/dialogues/%s.json" % k
    if os.path.exists(p):
        c = apply(p, data_keys, check_json=True)
        n = sum(c.values()); total += n
        if n: print("%4d %s %s" % (n, p, c))
print("=== PROBES (forced sync, scoped) ===")
for p, keys in PROBE_KEYS.items():
    if not os.path.exists(p): continue
    c = apply(p, keys)
    n = sum(c.values()); total += n
    if n: print("%4d %s %s" % (n, p, c))
print("TOTAL replacements:", total, "DRY" if DRY else "APPLIED")
