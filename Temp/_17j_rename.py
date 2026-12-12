# -*- coding: utf-8 -*-
# 17J 命名重置：tools/check_hard_metrics.gd -> CheckHardMetrics.gd
#              tools/probe_cdn_download.gd -> ProbeCdnDownload.gd
import io, re, os, sys, time

ROOT = 'E:/GodotProject/WebGameGD/XunHuanGD/'

FUNCS = {
 'check_hard_metrics.gd': {
  '_run':'Run','_collect_scripts':'CollectScripts','_walk_dir':'WalkDir','_read_lines':'ReadLines',
  '_check_scheme_literals':'CheckSchemeLiterals','_whitelisted_preload_count':'WhitelistedPreloadCount',
  '_check_class_decl':'CheckClassDecl','_check_kernel_refs':'CheckKernelRefs','_check_space_indent':'CheckSpaceIndent',
  '_check_const_drift':'CheckConstDrift','_parse_consts':'ParseConsts','_value_after_assign':'ValueAfterAssign',
  '_bracket_balance':'BracketBalance','_check_overlong':'CheckOverlong','_in_top_dirs':'InTopDirs',
  '_is_comment':'IsComment','_count_hits':'CountHits','_has_space_indent':'HasSpaceIndent','_clip':'Clip',
 },
 'probe_cdn_download.gd': {
  '_run':'Run','_log':'Log','_dump_dir':'DumpDir',
  'HotUpdateScript':'HOT_UPDATE_SCRIPT','HttpUtilScript':'HTTP_UTIL_SCRIPT',
 },
}
MEMBERS = {
 'check_hard_metrics.gd': {'_fail_total':'failTotal','_preload_regex':'preloadRegex','_const_decl_regex':'constDeclRegex'},
 'probe_cdn_download.gd': {'_host':'host','_done':'done'},
}
# 字符串精确替换（逐行整串匹配）
STRINGS = {
 'check_hard_metrics.gd': [
   ('tools/check_hard_metrics.gd','tools/CheckHardMetrics.gd'),
   ('"Core/define/const_define.gd"','"Core/define/ConstDefine.gd"'),
   ('"Adventure/adventure_model_define.gd"','"Adventure/AdventureModelDefine.gd"'),
   ('（world_view 瘦身验收线）','（WorldView 瘦身验收线）'),
   ('world_view 瘦身验收线','WorldView 瘦身验收线'),
 ],
 'probe_cdn_download.gd': [
   ('tools/probe_cdn_download.gd','tools/ProbeCdnDownload.gd'),
   ('user://probe_direct.bin','user://probeDirect.bin'),
   ('user://content/probe-ver/','user://content/probeVer/'),
 ],
}
WHITELIST = [
 ('adventure_model_define.gd','AdventureModelDefine.gd'),('ai_logic.gd','AILogic.gd'),
 ('battle_board_logic.gd','BattleBoardLogic.gd'),('battle_overlay.gd','BattleOverlay.gd'),
 ('battle_view_logic.gd','BattleViewLogic.gd'),('bird_brain.gd','BirdBrain.gd'),
 ('bird_fly_fx.gd','BirdFlyFx.gd'),('bird_layer.gd','BirdLayer.gd'),
 ('clock_logic.gd','ClockLogic.gd'),('clock_service.gd','ClockService.gd'),
 ('data_logic.gd','DataLogic.gd'),('disaster_layer.gd','DisasterLayer.gd'),
 ('fish_jump_fx.gd','FishJumpFx.gd'),('fish_layer.gd','FishLayer.gd'),
 ('fog_minimap_layer.gd','FogMinimapLayer.gd'),('formula.gd','Formula.gd'),
 ('hot_update_service.gd','HotUpdateService.gd'),('map_generator.gd','MapGenerator.gd'),
 ('meta_logic.gd','MetaLogic.gd'),('module_catalog.gd','ModuleCatalog.gd'),
 ('object_stream_layer.gd','ObjectStreamLayer.gd'),
 ('null_adventure_service.gd','NullAdventureService.gd'),('null_ai_service.gd','NullAIService.gd'),
 ('null_battle_service.gd','NullBattleService.gd'),('null_clock_service.gd','NullClockService.gd'),
 ('null_data_service.gd','NullDataService.gd'),('null_meta_service.gd','NullMetaService.gd'),
 ('null_pool_service.gd','NullPoolService.gd'),('null_ui_service.gd','NullUIService.gd'),
 ('null_util_service.gd','NullUtilService.gd'),('status_service.gd','StatusService.gd'),
 ('unit_token.gd','UnitToken.gd'),('util_mgr.gd','UtilMgr.gd'),
 ('util_service.gd','UtilService.gd'),('weather_layer.gd','WeatherLayer.gd'),
 ('world_logic.gd','WorldLogic.gd'),
]

def camel(n):
    p=[s for s in n.split('_') if s]
    return p[0]+''.join(s[:1].upper()+s[1:] for s in p[1:])

def localName(n):
    c=camel(n)
    return c if c.startswith('_') else '_'+c

def splitSegs(line):
    segs, i, n, buf, inq = [], 0, len(line), '', None
    while i < n:
        ch = line[i]
        if inq:
            s=''; j=i
            while j < n:
                if line[j] == '\\' and j+1 < n:
                    s += line[j:j+2]; j += 2; continue
                s += line[j]
                if line[j] == inq:
                    j += 1; inq = None; break
                j += 1
            segs.append(('string', s)); i = j; continue
        if ch == '#':
            segs.append(('comment', line[i:])); break
        if ch == '"' or ch == "'":
            inq = ch; segs.append(('code', buf)); buf=''
            continue
        buf += ch; i += 1
    else:
        segs.append(('code', buf))
        return segs
    if buf: segs.append(('code', buf))
    return segs

def indentLen(s): return len(s)-len(s.lstrip(' \t'))

def process(fname, text):
    funcs = FUNCS.get(fname, {})
    members = MEMBERS.get(fname, {})
    lines = text.split('\n')
    n = len(lines)
    globalMap = {}
    globalMap.update(members); globalMap.update(funcs)
    # 收集方法/成员（已声明的名字即映射源）
    out = []
    i = 0
    while i < n:
        m = re.match(r'^\s*(?:static\s+)?func\s+([A-Za-z_]\w*)', lines[i])
        if not m:
            out.append(render(lines[i], lambda x: globalMap.get(x, x)))
            i += 1
            continue
        fIndent = indentLen(lines[i])
        sig = lines[i]; k = i
        while sig.count('(') - sig.count(')') > 0 and k+1 < n:
            k += 1; sig += lines[k]
        ps, pe = sig.find('('), sig.rfind(')')
        params = []
        if ps >= 0 and pe > ps:
            for p in sig[ps+1:pe].split(','):
                pm = re.match(r'\s*([A-Za-z_]\w*)', p)
                if pm: params.append(pm.group(1))
        j = k + 1
        while j < n:
            if lines[j].strip() == '': j += 1; continue
            if indentLen(lines[j]) <= fIndent: break
            j += 1
        localMap = {}
        for p in params:
            localMap[p] = p  # 参数保持 camel
        for off in range(k-i+1, j-i):
            mm = re.match(r'^\s*(?:var|for)\s+([A-Za-z_]\w*)', lines[i+off])
            if mm:
                nm = mm.group(1)
                if nm not in localMap:
                    localMap[nm] = localName(nm)
        def lookup(x, lm=localMap):
            if x in lm: return lm[x]
            return globalMap.get(x, x)
        for off in range(j-i):
            out.append(render(lines[i+off], lookup))
        i = j
    return '\n'.join(out)

def render(line, lookup):
    res = []
    for kind, seg in splitSegs(line):
        if kind == 'code':
            res.append(re.sub(r'[A-Za-z_]\w*', lambda m: lookup(m.group(0)), seg))
        else:
            res.append(seg)
    return ''.join(res)

def writeRetry(path, content):
    for _ in range(6):
        try:
            with io.open(path,'w',encoding='utf-8',newline='') as f: f.write(content)
            return
        except OSError: time.sleep(0.4)
    raise OSError(path)

apply = '--apply' in sys.argv
for fname in ('check_hard_metrics.gd','probe_cdn_download.gd'):
    p = ROOT+'tools/'+fname
    t = io.open(p, encoding='utf-8').read()
    t2 = process(fname, t)
    for a,b in STRINGS.get(fname, []):
        if a not in t2:
            print('WARN string miss', fname, a)
        t2 = t2.replace(a,b)
    if fname == 'check_hard_metrics.gd':
        for a,b in WHITELIST:
            if '"'+a+'"' not in t2:
                print('WARN whitelist miss', a)
            t2 = t2.replace('"'+a+'"','"'+b+'"')
    print(fname, 'changed' if t2!=t else 'UNCHANGED')
    if apply and t2 != t:
        writeRetry(p, t2)
        newname = 'CheckHardMetrics.gd' if fname.startswith('check') else 'ProbeCdnDownload.gd'
        for suf in ('', '.uid'):
            src = ROOT+'tools/'+fname+suf
            dst = ROOT+'tools/'+newname+suf
            if os.path.exists(src):
                os.replace(src, dst)
        print('renamed to', newname)
print('dry-run' if not apply else 'applied')
