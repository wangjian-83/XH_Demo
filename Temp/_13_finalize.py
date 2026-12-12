import io, sys, re

DRY = "--dry" in sys.argv
BASE = "Assets/Scripts/Audio/"
FILES = ["AudioMgr.gd", "AudioPrefs.gd", "AudioService.gd", "Module.gd", "NullAudioService.gd"]

CONST = {"NullService": "NULL_SERVICE", "AudioServiceScript": "AUDIO_SERVICE_SCRIPT",
         "AudioMgrScript": "AUDIO_MGR_SCRIPT"}
LOCAL_RENAME = {"_from_db": "_fromDb", "_target_db": "_targetDb"}
PARAM_RENAME = {"from_db": "fromDb", "to_db": "toDb", "bus_name": "busName"}


def read(p):
    for _ in range(4):
        try:
            with io.open(p, "r", encoding="utf-8", newline="") as f:
                return f.read()
        except OSError:
            pass
    raise RuntimeError("read " + p)


def write(p, s):
    for _ in range(4):
        try:
            with io.open(p, "w", encoding="utf-8", newline="") as f:
                f.write(s)
            return
        except OSError:
            pass
    raise RuntimeError("write " + p)


for fn in FILES:
    p = BASE + fn
    s = read(p)
    orig = s
    for a, b in CONST.items():
        s = re.sub(r'\b' + a + r'\b', b, s)
    s = re.sub(r'(\bfor\s+)([A-Za-z][A-Za-z0-9]*)(\s+in\b)',
               lambda m: m.group(1) + '_' + m.group(2) + m.group(3), s)
    for a, b in LOCAL_RENAME.items():
        s = re.sub(r'\b' + a + r'\b', b, s)
    # 参数 snake（在 AudioService 里出现，全局词边界替换安全）
    s = re.sub(r'\bfrom_db\b', 'fromDb', s)
    s = re.sub(r'\bto_db\b', 'toDb', s)
    s = re.sub(r'\bbus_name\b', 'busName', s)
    s = re.sub(r'\b_listener\b', 'listener', s)
    if s != orig:
        print("CHANGED", fn)
        if not DRY:
            write(p, s)

# 未使用参数：NullAudioService 空实现，签名参数加下划线；Module._process 的 delta 保留下划线
UNUSED_FN = {
    "Setup": ["host"], "PlaySfx": ["key", "options"], "PlaySfx3d": ["key", "pos", "options"],
    "PlaySfx3dWorld": ["key", "pos", "options"], "Stop": ["handle"], "StopSfx": ["handle"],
    "StopFade": ["handle", "seconds"], "SetHandlePosition": ["handle", "pos"],
    "SetHandleVolumeDb": ["handle", "db"], "Pause": ["handle"], "Resume": ["handle"],
    "IsHandlePaused": ["handle"], "IsHandlePlaying": ["handle"],
    "SetListener": ["pos"], "SetListenerWorld": ["pos"], "FollowListener": ["source"],
    "PlayMusic": ["key", "options"], "StopMusic": ["fade"],
    "PlayVoice": ["key", "options"], "PlayVideo": ["key", "options"],
    "EnterZone": ["id"], "DisposeZone": ["id"], "SetVolume": ["kind", "value"],
    "GetVolume": ["kind"], "SetMute": ["kind", "muted"], "IsMuted": ["kind"],
    "ToggleMute": ["kind"], "AdvanceKillCounts": ["kills"],
}
p = BASE + "NullAudioService.gd"
s = read(p)
orig = s
lines = s.split("\n")
for i, line in enumerate(lines):
    m = re.match(r'(\s*func\s+(\w+)\s*\()(.*)(\)\s*.*)', line)
    if not m:
        continue
    fname = m.group(2)
    if fname not in UNUSED_FN:
        continue
    args = m.group(3)
    for a in UNUSED_FN[fname]:
        args = re.sub(r'\b' + a + r'\b', '_' + a, args)
    lines[i] = m.group(1) + args + m.group(4)
s = "\n".join(lines)
if s != orig:
    print("UNUSED-PARAMS NullAudioService.gd")
    if not DRY:
        write(p, s)

# Module._process(_delta) 引擎回调：delta 加下划线
p = BASE + "Module.gd"
s = read(p)
if "func _process(delta:" in s:
    s = s.replace("func _process(delta:", "func _process(_delta:")
    print("CALLBACK Module.gd")
    if not DRY:
        write(p, s)
print("DONE", "DRY" if DRY else "APPLIED")
