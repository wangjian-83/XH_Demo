# -*- coding: utf-8 -*-
# 修复 18A-20 复扫四类遗漏：规范门字符串 / call_deferred(run) / tscn 脚本路径 / 点号残留
# 用法：python _fix_gates.py        # 干跑
#       python _fix_gates.py apply  # 落盘
import io, os, sys, re

ROOT = 'E:/GodotProject/WebGameGD/XunHuanGD/'
APPLY = len(sys.argv) > 1 and sys.argv[1] == 'apply'

TARGETS = {
    'markDirty': 'MarkDirty',
    'refreshRowList': 'RefreshRowList',
    'rebuildForm': 'RebuildForm',
    'onValidatePressed': 'OnValidatePressed',
    'debugErrorCount': 'DebugErrorCount',
    'onSavePressed': 'OnSavePressed',
    'sendChat': 'SendChat',
    'heroCellNow': 'HeroCellNow',
    'onOption': 'OnOption',
    'refreshTargetOutline': 'RefreshTargetOutline',
    'interactionCellWalkable': 'InteractionCellWalkable',
    'step': 'Step',
    'selectKey': 'SelectKey',
    'onApplyNode': 'OnApplyNode',
    'setNpcFacing': 'SetNpcFacing',
    'createBattleRuntime': 'CreateBattleRuntime',
    'useBuffItem': 'UseBuffItem',
    'dollDragData': 'DollDragData',
    'looseEquipment': 'LooseEquipment',
    'onWorldEventText': 'OnWorldEventText',
    'stats': 'Stats',
    'matchSynthRecipe': 'MatchSynthRecipe',
    'debugAddNode': 'DebugAddNode',
    'debugMinimapNodeStyle': 'DebugMinimapNodeStyle',
    'blockCenter': 'BlockCenter',
    'buildIndexes': 'BuildIndexes',
    'startCraft': 'StartCraft',
    'markGroupsDirty': 'MarkGroupsDirty',
}
SKIP_SEG = ('_orig', '_out', 'pre_camel', '_cmt_dry', 'tt_probe', '_17h_', '_17i_')

def skip(p):
    return any(s in p for s in SKIP_SEG)

changed = {}
for d in ['tests/', 'Temp/', 'Addons/']:
    base = ROOT + d
    for dp, _, fs in os.walk(base):
        for f in fs:
            if not f.endswith('.gd'):
                continue
            fp = os.path.join(dp, f)
            p = os.path.relpath(fp, ROOT).replace(chr(92), '/')
            if skip(p):
                continue
            try:
                txt = io.open(fp, encoding='utf-8').read()
            except OSError:
                continue
            orig = txt
            n = 0
            for old, new in TARGETS.items():
                pat = r'(\.call\(")' + re.escape(old) + r'(")'
                txt, k = re.subn(pat, lambda m: m.group(1) + new + m.group(2), txt)
                n += k
            txt, k = re.subn(r'(call_deferred\(")run(")', lambda m: m.group(1) + 'Run' + m.group(2), txt)
            n += k
            if p == 'Temp/Probe1024FixedGroup.gd':
                txt, k = re.subn(r'GEN\._place_fixed_group\(', 'GEN.PlaceFixedGroup(', txt)
                n += k
            if txt != orig:
                changed[p] = n
                if APPLY:
                    io.open(fp, 'w', encoding='utf-8', newline='').write(txt)

# tscn 5 个旧脚本路径
TSCN_FIX = {
    'tests/B11CrashshotProbe.tscn': ('res://Temp/_b11_crashshot_probe.gd', 'res://Temp/B11CrashshotProbe.gd'),
    'tests/B11RestoreProbe.tscn': ('res://Temp/_b11_restore_probe.gd', 'res://Temp/B11RestoreProbe.gd'),
    'tests/ProbeNpcArtfaceFacing.tscn': ('res://Temp/probe_npc_artface_facing.gd', 'res://Temp/ProbeNpcArtfaceFacing.gd'),
    'tests/ProbeNpcDialoguePause.tscn': ('res://Temp/probe_npc_dialogue_pause.gd', 'res://Temp/ProbeNpcDialoguePause.gd'),
    'tests/ProbeWorldSceneEntry.tscn': ('res://Temp/probe_world_scene_entry.gd', 'res://Temp/ProbeWorldSceneEntry.gd'),
}
for p, (old, new) in TSCN_FIX.items():
    fp = ROOT + p
    txt = io.open(fp, encoding='utf-8').read()
    if old in txt:
        changed[p] = txt.count(old)
        if APPLY:
            io.open(fp, 'w', encoding='utf-8', newline='').write(txt.replace(old, new))

print(('APPLIED' if APPLY else 'DRY-RUN'), 'files:', len(changed), 'edits:', sum(changed.values()))
for p in sorted(changed):
    print('  %3d  %s' % (changed[p], p))
