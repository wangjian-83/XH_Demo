# -*- coding: utf-8 -*-
# 18B 命名重置：tests/ 36 文件（声明 + 局部 + 参数 + 点号 + 字符串 + 文件/场景/uid 改名）
import io, re, os, sys, time, json, glob

ROOT = 'E:/GodotProject/WebGameGD/XunHuanGD/'
BS = chr(92)
FILES = ['tests/_b11_shot_probe.gd', 'tests/_bag_tools_shot.gd', 'tests/_battle_items_visual_probe.gd', 'tests/_battle_preview.gd', 'tests/_big_map_shot_probe.gd', 'tests/_bird_shot_probe.gd', 'tests/_cleanup_gen_count_20261203.gd', 'tests/_cleanup_old_synth_20261203.gd', 'tests/_cleanup_synth_blueprints_20261203.gd', 'tests/_dig_seed_probe.gd', 'tests/_fog_walk_shot.gd', 'tests/_grant_runes_to_real_save.gd', 'tests/_inn_door_shot_probe.gd', 'tests/_item_dialog_shot.gd', 'tests/_keybind_shot.gd', 'tests/_path_window_shot.gd', 'tests/_seed_elite_drop.gd', 'tests/_seed_elite_table.gd', 'tests/_seed_enchant_content.gd', 'tests/_seed_generated_output_20261203.gd', 'tests/_seed_resource_rewards_20261203.gd', 'tests/_seed_rune_cube_20261203.gd', 'tests/_seed_talisman_buff.gd', 'tests/_team_bar_shot.gd', 'tests/_team_ui_round_shot.gd', 'tests/_typhoon_shot.gd', 'tests/_webp_all_probe.gd', 'tests/_world_tex_list.gd', 'tests/hero_glow_shot.gd', 'tests/hero_walk_shot.gd', 'tests/npc_size_preview.gd', 'tests/status_battle_shot.gd', 'tests/status_visual.gd', 'tests/stone_blend_probe.gd', 'tests/stone_region_shot.gd']

SPECIAL = set('''remove_at to_int to_float get_slice strip_edges begins_with ends_with is_valid_int is_valid_float
is_valid_hex_number is_valid_ip_address is_valid_html_color is_valid_filename is_valid_identifier
distance_to distance_squared_to direction_to angle_to angle_to_point to_byte_array to_ascii_buffer
to_utf8_buffer to_utf16_buffer to_utf32_buffer get_basename get_extension get_file trim_prefix trim_suffix
trim_left trim_right uri_decode uri_encode xml_escape xml_unescape c_escape c_unescape json_escape
json_unescape to_camel_case to_pascal_case to_snake_case pad_zeros pad_decimals sort_custom is_absolute_path
simplify_path is_instance_valid is_instance_of get_node get_tree get_parent get_children add_child
remove_child queue_free set_deferred call_deferred get_meta set_meta has_meta has_method has_signal
is_connected push_error push_warning get_viewport get_node_or_null create_tween create_timer
get_ticks_msec get_ticks_usec array_from_js dictionary_from_js create_fake_javascript_object
emit_signal_from_js_callback get_video_size godot2js_args invoke_js invoke_js_argv is_run_in_tt on_hide
on_close on_error on_load is_ended err_code err_msg login_async anonymous_code create_rewarded_ad
create_banner_ad shadowed_global_identifier integer_division shadowed_variable_base_class get__hero_cell set__hero_cell get_save put_save sway_phase sway_px sway_strength wind_dir wind_fast area_center area_on area_radius swordsmanMale get__fog_layer set__fog_layer base_map cloud_atlas explored_map fall_speed map_screen_origin origin_screen prop_mask rect_px tex_ruin wind_time world_center world_radius world_soft world_zoom'''.split())
SKIP = {'world_cache'}
ENGINE_CB = {'_ready','_process','_physics_process','_input','_unhandled_input','_gui_input',
    '_shortcut_input','_unhandled_key_input','_input_event','_notification','_init','_static_init',
    '_enter_tree','_exit_tree','_draw','_to_string','_get','_set','_get_property_list',
    '_validate_property','_get_configuration_warnings','_initialize','_finalize'}

MAPS = json.load(io.open(ROOT + 'Temp/_18a_maps.json', encoding='utf-8'))
LIVE = MAPS['live']
EDOT = set(MAPS['engineDot'])
ENG = set(x.strip() for x in io.open(ROOT+'Temp/EngineNames.txt',encoding='utf-8') if x.strip())

def snake_of(n): return re.sub(r'([a-z0-9])([A-Z])', r'\1_\2', n).lower()
live_func=set(); live_sig=set()
for root in ('Assets','Addons'):
    for p in glob.glob(ROOT+root+'/**/*.gd', recursive=True):
        if '.bak' in p: continue
        try: t=io.open(p,encoding='utf-8',errors='ignore').read()
        except OSError: continue
        for m in re.finditer(r'^\s*(?:static\s+)?func\s+([A-Za-z_]\w*)',t,re.M): live_func.add(m.group(1))
        for m in re.finditer(r'\bsignal\s+([A-Za-z_]\w*)',t,re.M): live_sig.add(m.group(1))
func_by_snake={snake_of(n):n for n in live_func}
sig_by_snake={snake_of(n):n for n in live_sig}

def camel(n):
    p=[s for s in n.split('_') if s]
    if not p: return n
    out=p[0]
    for s in p[1:]:
        out += (s[:1].upper()+s[1:]) if s[:1].isalpha() else s
    return out

def pascal(n):
    return ''.join(s[:1].upper()+s[1:] for s in n.split('_') if s)

def upper(n): return re.sub(r'([a-z0-9])([A-Z])', r'\1_\2', n).upper()
def local_name(n):
    c=camel(n)
    return c if c.startswith('_') else '_'+c

def dot_map(name, nxt):
    if name in SKIP: return name
    if name in SPECIAL: return name
    low=name.lower()
    if nxt!='(' and (name in ENG or low in ENG): return low if low in ENG else name
    if name in LIVE: return LIVE[name]
    if name in ENG or low in ENG or name in EDOT or low in EDOT: return name
    return pascal(name) if nxt=='(' else camel(name)

def split_line(line):
    segs=[]; i=0; n=len(line); cur=''
    while i<n:
        c=line[i]
        if c=='#':
            if cur: segs.append(('code',cur)); cur=''
            segs.append(('comment',line[i:])); return segs
        if c=='"' or c=="'":
            if cur: segs.append(('code',cur)); cur=''
            j=i+1; s=c
            while j<n:
                if line[j]==BS and j+1<n:
                    s+=line[j:j+2]; j+=2; continue
                s+=line[j]
                if line[j]==c:
                    j+=1; break
                j+=1
            segs.append(('string',s)); i=j; continue
        cur+=c; i+=1
    if cur: segs.append(('code',cur))
    return segs

FUNC_RE=re.compile(r'^(\s*)(?:static\s+)?func\s+([A-Za-z_]\w*)')
VAR_RE =re.compile(r'^(\s*)(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?var\s+([A-Za-z_]\w*)')
CONST_RE=re.compile(r'^(\s*)const\s+([A-Za-z_]\w*)')
SIG_RE =re.compile(r'^(\s*)signal\s+([A-Za-z_]\w*)')
ENUM_RE=re.compile(r'^(\s*)enum\s+([A-Za-z_]\w*)')
def ind(s): return len(s)-len(s.lstrip(' \t'))

def build_maps(text):
    funcs={}; members={}; consts={}; signals={}; enums={}
    for line in text.split('\n'):
        m=FUNC_RE.match(line)
        if m:
            n=m.group(2)
            if n in ENGINE_CB: continue
            if '_' in n or not re.fullmatch(r'[A-Z][A-Za-z0-9]*',n):
                funcs[n]=pascal(n)
            continue
        m=CONST_RE.match(line)
        if m and ind(line)==0:
            n=m.group(2)
            if not re.fullmatch(r'[A-Z][A-Z0-9_]*$',n): consts[n]=upper(n)
            continue
        m=VAR_RE.match(line)
        if m and ind(line)==0:
            n=m.group(2)
            if n=='_pass': members[n]='passCount'
            elif n=='_fail': members[n]='fail'
            elif '_' in n or not re.fullmatch(r'[a-z][A-Za-z0-9]*',n): members[n]=camel(n.lstrip('_'))
            continue
        m=SIG_RE.match(line)
        if m:
            n=m.group(2)
            if '_' in n: signals[n]=camel(n)
            continue
        m=ENUM_RE.match(line)
        if m:
            n=m.group(2)
            if '_' in n: enums[n]=camel(n)
    return funcs,members,consts,signals,enums

def transform_string(content, funcs, members, consts):
    if content.startswith('get__') or content.startswith('set__'):
        return content
    if content.startswith('grp_'):
        return content
    if content in funcs: return funcs[content]
    if content in members: return members[content]
    if content in consts: return consts[content]
    if re.fullmatch(r'_?[a-z][a-z0-9]*(?:_[a-z0-9]+)+', content) or re.fullmatch(r'_[a-z][a-z0-9]*', content):
        if content in ENG or content in SPECIAL: return content
        if content in LIVE: return camel(LIVE[content]) if not LIVE[content].startswith('_') else LIVE[content]
        if content in EDOT: return content
        return content[1:] if re.fullmatch(r'_[a-z][a-z0-9]*', content) else camel(content)
    return content

def process(text):
    funcs,members,consts,signals,enums = build_maps(text)
    gmap={}
    gmap.update(funcs); gmap.update(members); gmap.update(consts); gmap.update(signals); gmap.update(enums)
    lines=text.split('\n'); n=len(lines); out=[]; i=0
    while i<n:
        m=FUNC_RE.match(lines[i])
        if not m:
            out.append(render(lines[i], lambda x: gmap.get(x,x), funcs, members, consts)); i+=1; continue
        f_ind=ind(lines[i]); sig=lines[i]; k=i
        while sig.count('(')-sig.count(')')>0 and k+1<n:
            k+=1; sig+=lines[k]
        ps,pe=sig.find('('),sig.rfind(')')
        params=[]
        if ps>=0 and pe>ps:
            for pp in sig[ps+1:pe].split(','):
                pm=re.match(r'\s*([A-Za-z_]\w*)',pp)
                if pm: params.append(pm.group(1))
        j=k+1
        while j<n:
            if lines[j].strip()=='': j+=1; continue
            if ind(lines[j])<=f_ind: break
            j+=1
        body='\n'.join(lines[k+1:j])
        lmap={}
        for pp in params:
            if pp in ENGINE_CB: continue
            used=re.search(r'\b'+re.escape(pp)+r'\b',body) is not None
            if '_' in pp:
                lmap[pp]=camel(pp) if used else local_name(pp)
        for off in range(k-i+1, j-i):
            mm=re.match(r'^\s*(?:var|for)\s+([A-Za-z_]\w*)',lines[i+off])
            if mm and mm.group(1) not in lmap:
                lmap[mm.group(1)]=local_name(mm.group(1))
        def look(x, lm=lmap):
            if x in lm: return lm[x]
            return gmap.get(x,x)
        for off in range(j-i):
            out.append(render(lines[i+off], look, funcs, members, consts))
        i=j
    return '\n'.join(out)

def render(line, lookup, funcs, members, consts):
    res=[]
    for kind, seg in split_line(line):
        if kind=='code':
            def _d(mm,_s=seg):
                return dot_map(mm.group(1), _s[mm.end():mm.end()+1])
            seg=re.sub(r'(?<=\.)([a-z][a-z0-9]*(?:_[a-z0-9]+)+)\b', _d, seg)
            res.append(re.sub(r'[A-Za-z_]\w*', lambda m: lookup(m.group(0)), seg))
        elif kind=='string':
            q=seg[0]
            closed=len(seg)>=2 and seg[-1]==q
            inner=seg[1:-1] if closed else seg[1:]
            res.append(q+transform_string(inner, funcs, members, consts)+(q if closed else ''))
        else:
            res.append(seg)
    out=''.join(res)
    out=re.sub(r'has_signal\("([^"]*)"\)',
        lambda m:'has_signal("%s")'%sig_by_snake.get(snake_of(m.group(1)),m.group(1)), out)
    out=re.sub(r'has_method\("([^"]*)"\)',
        lambda m:'has_method("%s")'%func_by_snake.get(snake_of(m.group(1)),m.group(1)), out)
    return out

def new_stem(old_stem):
    return ''.join(p[:1].upper()+p[1:] for p in old_stem.split('_') if p)

def read(p):
    for _ in range(4):
        try: return io.open(p,encoding='utf-8').read()
        except OSError: time.sleep(0.3)
    raise OSError(p)

def write(p, t):
    for _ in range(6):
        try:
            io.open(p,'w',encoding='utf-8',newline='').write(t); return
        except OSError: time.sleep(0.4)
    raise OSError(p)


STEMS = {}
for f in FILES:
    on=os.path.basename(f)[:-3]
    STEMS[on]=new_stem(on)
ART = {
 '"res://Temp/_b11_shot.png"': '"res://Temp/b11Shot.png"',
 '"user://bag_tools_preview.png"': '"user://bagToolsPreview.png"',
 '"user://bag_tools_held.png"': '"user://bagToolsHeld.png"',
 '"user://bag_tools_placed.png"': '"user://bagToolsPlaced.png"',
 '"user://bag_tools_swap.png"': '"user://bagToolsSwap.png"',
 '"user://bag_tools_sorted.png"': '"user://bagToolsSorted.png"',
 '"user://saves/_bag_tools_shot.json"': '"user://saves/bagToolsShot.json"',
 '"user://battle_items_visual_probe.png"': '"user://battleItemsVisualProbe.png"',
 '"user://battle_items_visual_probe_battle_tab.png"': '"user://battleItemsVisualProbeBattleTab.png"',
 '"user://battle_token_preview.png"': '"user://battleTokenPreview.png"',
 '"user://saves/world_slot.json"': '"user://saves/worldSlot.json"',
 '"res://tests/bigMapShotStart.png"': '"res://tests/bigMapShotStart.png"',
 '"res://tests/bigMapShotMinimapExplored.png"': '"res://tests/bigMapShotMinimapExplored.png"',
 '"res://tests/bigMapShotMinimap.png"': '"res://tests/bigMapShotMinimap.png"',
 '"res://tests/bigMapShotExplored.png"': '"res://tests/bigMapShotExplored.png"',
 '"res://tests/bigMapShotFull.png"': '"res://tests/bigMapShotFull.png"',
 '"res://tests/_bird_shot_%d.png"': '"res://tests/birdShot_%d.png"',
 '"res://tests/innDoorStand.png"': '"res://tests/innDoorStand.png"',
 '"user://item_split_dialog.png"': '"user://itemSplitDialog.png"',
 '"res://tests/settingsShot.png"': '"res://tests/settingsShot.png"',
 '"res://tests/keybindShot.png"': '"res://tests/keybindShot.png"',
 '"res://tests/pathWindowShot2.png"': '"res://tests/pathWindowShot2.png"',
 '"res://tests/pathWindowShot.png"': '"res://tests/pathWindowShot.png"',
 '"res://tests/teamBarBefore.png"': '"res://tests/teamBarBefore.png"',
 '"res://tests/teamWeather.png"': '"res://tests/teamWeather.png"',
 '"res://tests/teamEditOpen.png"': '"res://tests/teamEditOpen.png"',
 '"res://tests/teamBarAfter.png"': '"res://tests/teamBarAfter.png"',
 '"res://tests/typhoonAir2.png"': '"res://tests/typhoonAir2.png"',
 '"res://tests/typhoonAir.png"': '"res://tests/typhoonAir.png"',
 '"res://tests/typhoonDebris.png"': '"res://tests/typhoonDebris.png"',
 '"user://saves/hero_glow_slot.json"': '"user://saves/heroGlowSlot.json"',
 '"res://tests/_hero_glow.png"': '"res://tests/heroGlow.png"',
 '"user://saves/hero_walk_slot.json"': '"user://saves/heroWalkSlot.json"',
 '"res://tests/_hero_walk_%02d.png"': '"res://tests/heroWalk_%02d.png"',
 '"res://tests/_npc_size_compare.png"': '"res://tests/npcSizeCompare.png"',
 '"res://tests/_status_battle.png"': '"res://tests/statusBattle.png"',
 '"res://tests/_status_visual.png"': '"res://tests/statusVisual.png"',
 '"res://tests/_stone_blend.png"': '"res://tests/stoneBlend.png"',
 '"user://saves/stone_region_slot.json"': '"user://saves/stoneRegionSlot.json"',
 '"res://tests/_stone_seed_a.png"': '"res://tests/stoneSeedA.png"',
 '"res://tests/_stone_seed_b.png"': '"res://tests/stoneSeedB.png"',
}














apply = '--apply' in sys.argv
for f in FILES:
    p=ROOT+f
    old_stem=os.path.basename(f)[:-3]
    new=new_stem(old_stem)
    t=read(p)
    t2=process(t)
    for _o,_n in STEMS.items():
        if _o==old_stem and _n==new: continue
        t2=t2.replace('tests/'+_o+'.gd','tests/'+_n+'.gd').replace('tests/'+_o+'.tscn','tests/'+_n+'.tscn')
    t2=t2.replace('tests/'+old_stem+'.tscn','tests/'+new+'.tscn')
    t2=t2.replace('tests/'+old_stem+'.gd','tests/'+new+'.gd')
    for _a,_b in ART.items(): t2=t2.replace(_a,_b)
    # tscn：先读后写
    scen=p[:-3]+'.tscn'
    if os.path.exists(scen):
        st=read(scen).replace('tests/'+old_stem+'.gd','tests/'+new+'.gd')
    else: st=None
    print('%-40s -> %-28s %s'%(f,new,'changed' if (t2!=t or st is not None) else 'UNCHANGED'))
    if apply:
        write(p,t2)
        if st is not None: write(scen,st)
        os.replace(p, ROOT+'tests/'+new+'.gd')
        if os.path.exists(p+'.uid'): os.replace(p+'.uid', ROOT+'tests/'+new+'.gd.uid')
        if os.path.exists(scen): os.replace(scen, ROOT+'tests/'+new+'.tscn')
print('applied' if apply else 'dry-run')
