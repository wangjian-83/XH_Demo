import io, os, sys

DRY = "--dry" in sys.argv

# 11J 自有协议键（命令码/事件码/错误码/状态键/配置键），全部 camel。
# 豁免（不改）：
#  - 已在 11C/11B camel 的值：triggerDisaster / objectAdded / objectRemoved / worldEvents /
#    craftCapabilities / noPath / notImplemented / respawned / notice / emotion / reveal / dig /
#    dialogue / snapshot / spawn / despawn / heroId / roster 等
#  - PROTOCOL.CMD_* 常量（块0 权威协议）：值由块0 定，本块不改
#  - WKEY_V/RUN 等值为单小写词或已 camel（v/run/config/map/party/...）：合规
#  - 引擎 API、warning 名
KEYS = [
 # 命令码
 "hero_step", "hero_settle", "hero_teleport", "control_switch", "member_ai", "member_step",
 "gather_cancel", "battle_finished", "query_move_range", "query_path", "load_checkpoint",
 "reveal_buildings", "clock_control", "craft_capability", "set_weather",
 # 事件码
 "object_moved", "footprint_changed", "hero_moved", "hero_path_started", "hero_path_finished",
 "hero_blocked", "member_moved", "hero_stun_start", "hero_stun_end", "unit_stunned",
 "monster_step", "npc_step", "npc_facing", "fog_revealed", "interaction_result",
 "interaction_timed_begin", "interaction_timed_end", "battle_request", "monster_died",
 "npc_talk", "resource_gathered", "world_event_text", "clock_day_changed",
 "clock_minute_changed", "clock_running_changed", "weather_changed", "disaster_started",
 "disaster_ended",
 # 错误码
 "bad_command", "not_loaded", "out_of_range", "no_target", "battle_busy", "stale_rev", "not_owner",
 # sim 内部字典键
 "base_rev", "battle_active", "battle_pause", "battle_paused", "clock_day", "clock_hours",
 "game_hours", "grid_rev", "hero_speed_px", "initial_hours", "kind_name", "monster_ai_default",
 "monster_ai_sync_seconds", "npc_walk_scale", "object_kind", "pending_monster_id",
 "reveal_every", "rng_seeds", "run_id", "run_local", "set_day_night", "spawn_kind",
 "step_t", "step_us", "stun_until_minute", "trees_removed", "weather_kind",
]

def camel(k):
    parts = k.split('_')
    return parts[0] + ''.join(p[:1].upper() + p[1:] for p in parts[1:])

STR_MAP = {k: camel(k) for k in KEYS}

OWN = [
 "Assets/Scripts/Adventure/sim/WorldSim.gd",
 "Assets/Scripts/Adventure/sim/WorldSimModelDefine.gd",
]
# 跨块被迫同步：11G InteractionService 的 out_of_range 错误码字面量
EXTRA = ["Assets/Scripts/Adventure/InteractionService.gd"]
# 探针按"被迫同步"：只同步字面量读键与 Setup 字典键，探针自有蛇形不动。
PROBES = {
 "tests/sim/_netE_world_ai_probe.gd": ["run_id"],
 "tests/sim/_netE_world_fogclock_probe.gd": ["run_id"],
 "tests/sim/_netE_world_hero_probe.gd": ["run_id"],
 "tests/sim/_netE_world_sim_probe.gd": ["run_id", "grid_rev"],
 "tests/_craft_capability_probe.gd": ["bad_command"],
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

def apply(p, keys):
    old = read(p)
    new = old
    counts = {}
    for k in keys:
        needle = '"' + k + '"'
        c = new.count(needle)
        if c:
            counts[k] = c
            new = new.replace(needle, '"' + STR_MAP[k] + '"')
    if new != old and not DRY:
        write(p, new)
    return counts

total = 0
print("=== OWN (literal values only) ===")
for p in OWN:
    c = apply(p, KEYS)
    n = sum(c.values()); total += n
    print("%4d %s" % (n, p))
    for k, v in sorted(c.items()):
        print("      %2d %-28s -> %s" % (v, k, STR_MAP[k]))
print("=== EXTRA (cross-block out_of_range) ===")
for p in EXTRA:
    c = apply(p, ["out_of_range"])
    n = sum(c.values()); total += n
    if n: print("%4d %s %s" % (n, p, c))
print("=== PROBES (forced sync) ===")
for p, keys in PROBES.items():
    if not os.path.exists(p): continue
    c = apply(p, keys)
    n = sum(c.values()); total += n
    if n: print("%4d %s %s" % (n, p, c))
print("TOTAL replacements:", total, "DRY" if DRY else "APPLIED")
