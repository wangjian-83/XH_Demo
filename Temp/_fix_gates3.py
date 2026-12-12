# -*- coding: utf-8 -*-
# 第三批：非 GD 原生 / 非 TT 即改 —— 基线副本 + 现存代码 + 归档/插件文件改名
import io, os, re, sys
ROOT = 'E:/GodotProject/WebGameGD/XunHuanGD/'
APPLY = len(sys.argv) > 1 and sys.argv[1] == 'apply'

BASE_DIRS = ['_16k_orig','_16l_orig','_adv2_orig','_adv3_orig','_adv3_out','_ai8_orig',
             '_battle10_orig','_clock6_orig','_cmt_dry','_craft3_orig','_de_orig','_meta7_orig',
             '_pool4_orig','_util5_orig','adv_pre_camel']
GUARD = [  # 下划线开头的成员，避免误伤 get__/set__ 宿主键
    ('_ai_settings', 'AiSettings'), ('_request_monster_battle', 'RequestMonsterBattle'),
    ('_make_outline_rect', 'MakeOutlineRect'), ('_make_outline_material', 'MakeOutlineMaterial'),
    ('_soft_shadow_texture', 'SoftShadowTexture'), ('_make_hero_layer', 'MakeHeroLayer'),
    ('_push_chat', 'PushChat'), ('_npc_witness_battle', 'NpcWitnessBattle'),
    ('_controlled_id', 'ControlledId'), ('_object_footprint', 'ObjectFootprint'),
    ('_object_spec', 'ObjectSpec'), ('_hero_token', 'HeroToken'),
    ('_token_occlude_alpha', 'TokenOccludeAlpha'),
]
PLAIN = [
    ('onPoolAcquire', 'OnPoolAcquire'),
    ('monster_path_node_budget', 'monsterPathNodeBudget'),
    ('event._expires_at', 'event.expiresAt'),
    ('quality_min', 'qualityMin'),
    ('prop:rock_formation', 'prop:rockFormation'),
    ('prop:rocks_a', 'prop:rocksA'),
    ('prop:bush_rock', 'prop:bushRock'),
]
changed = {}
def edit(path, fn):
    try:
        t = io.open(path, encoding='utf-8').read()
    except OSError:
        return
    o = t
    t, n = fn(t)
    if t != o:
        changed[path] = n
        if APPLY:
            io.open(path, 'w', encoding='utf-8', newline='').write(t)

def replace_guarded(t):
    n = 0
    for a, b in GUARD:
        pat = r'(?<![A-Za-z0-9_])' + re.escape(a) + r'(?![A-Za-z0-9_])'
        t, k = re.subn(pat, b, t); n += k
    for a, b in PLAIN:
        k = t.count(a); n += k; t = t.replace(a, b)
    return t, n

# 基线副本
for d in BASE_DIRS:
    base = ROOT + 'Temp/' + d
    for dp, _, fs in os.walk(base):
        for f in fs:
            if f.endswith('.gd'):
                edit(os.path.join(dp, f), replace_guarded)

# 归档副本内容
for f in ['_17h_ConstDefine_noCN.gd','_17h_ModuleCatalog_noCN.gd','_17i_NullQuestService_noCN.gd',
          '_17i_QuestMgr_noCN.gd','_17i_QuestService_noCN.gd']:
    edit(ROOT + 'Temp/' + f, replace_guarded)

# 现存代码：DataSchema 属性 id 同步现数据
edit(ROOT + 'Addons/DataEditor/DataSchema.gd', replace_guarded)
# 现存代码：事件数据键
def fix_aise(t):
    a = 'event._expires_at'; b = 'event.expiresAt'
    return (t.replace(a, b), t.count(a))
edit(ROOT + 'Assets/Scripts/AI/AIService.gd', fix_aise)
edit(ROOT + 'tests/DialogueEventProbe.gd', fix_aise)
# 现存代码：注释里的旧数据键
edit(ROOT + 'Assets/Scripts/Adventure/WorldMonsterBridge.gd',
     lambda t: (t.replace('monster_path_node_budget', 'monsterPathNodeBudget'),
                t.count('monster_path_node_budget')))
# 探针门字符串
edit(ROOT + 'tests/UiSkill.gd', lambda t: (t.replace('.call("GuiInput"', '.call("_gui_input"'),
                                             t.count('.call("GuiInput"')))
edit(ROOT + 'tests/UiEnemyClick.gd', lambda t: (t.replace('.call("GuiInput"', '.call("_gui_input"'),
                                                   t.count('.call("GuiInput"')))
edit(ROOT + 'tests/FogWindProbe.gd', lambda t: (t.replace('.call("windMaterial")', '.get("windMaterial")'),
                                                t.count('.call("windMaterial")')))
edit(ROOT + 'tests/SocketProbe.gd', lambda t: (
    t.replace('AdventureMgr.Instance.has_method("openWorld") and AdventureMgr.Instance.has_method("openCamp")',
              'AdventureMgr.Instance.has_method("BindWorldSim")'),
    t.count('has_method("openWorld")')))
edit(ROOT + 'tests/sim/NetEWorldAiProbe.gd', lambda t: (
    t.replace('"attachAi"', '"AttachWorld"').replace('"npcPause"', '"NpcAIFallback"')
     .replace('attach_ai/tick_monster_ai/tick_npc_ai/npc_pause',
              'AttachWorld/TickMonsterAI/TickNpcAI/NpcAIFallback'),
    t.count('"attachAi"') + t.count('"npcPause"')))

# TuningProbe：删除已不存在的 stepTime 死测段
def fix_tuning(t):
    lines = t.split('\n')
    out = []
    i = 0; n = 0
    while i < len(lines):
        if lines[i].strip().startswith('# 移速真的落到'):
            j = i
            while j < len(lines) and 'c6StepTimeUsesSpeed' not in lines[j]:
                j += 1
            j += 1  # 含 Check 收尾行
            if j <= len(lines):
                n += 1
                i = j
                continue
        out.append(lines[i]); i += 1
    return '\n'.join(out), n
edit(ROOT + 'tests/TuningProbe.gd', fix_tuning)

print(('APPLIED' if APPLY else 'DRY-RUN'), 'content files:', len(changed), 'edits:', sum(changed.values()))
for p in sorted(changed):
    print('  %3d  %s' % (changed[p], os.path.relpath(p, ROOT).replace(chr(92), '/')))

# 文件改名
RENAMES = [
    ('Temp/_17h_ConstDefine_noCN.gd', 'Temp/ConstDefineNoCn.gd'),
    ('Temp/_17h_ModuleCatalog_noCN.gd', 'Temp/ModuleCatalogNoCn.gd'),
    ('Temp/_17i_NullQuestService_noCN.gd', 'Temp/NullQuestServiceNoCn.gd'),
    ('Temp/_17i_QuestMgr_noCN.gd', 'Temp/QuestMgrNoCn.gd'),
    ('Temp/_17i_QuestService_noCN.gd', 'Temp/QuestServiceNoCn.gd'),
    ('Addons/EventEditor/plugin.gd', 'Addons/EventEditor/Plugin.gd'),
    ('Addons/RandomMapEditor/plugin.gd', 'Addons/RandomMapEditor/Plugin.gd'),
]
for a, b in RENAMES:
    src, dst = ROOT + a, ROOT + b
    print(('RENAME ' if APPLY else 'DRY-RENAME ') + a + ' -> ' + b)
    if APPLY and os.path.exists(src):
        os.replace(src, dst)
        uid = src + '.uid'
        if os.path.exists(uid):
            os.replace(uid, dst + '.uid')
for cfg in ['Addons/EventEditor/plugin.cfg', 'Addons/RandomMapEditor/plugin.cfg']:
    p = ROOT + cfg
    t = io.open(p, encoding='utf-8').read()
    if 'script="plugin.gd"' in t:
        print(('CFG ' if APPLY else 'DRY-CFG ') + cfg)
        if APPLY:
            io.open(p, 'w', encoding='utf-8', newline='').write(t.replace('script="plugin.gd"', 'script="Plugin.gd"'))
