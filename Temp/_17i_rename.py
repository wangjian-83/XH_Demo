import re, os, sys, time, difflib, glob

FILES = [
    ('tools/Backup20261112NpcMarkers/InteractionService.gd', 'InteractionService.gd'),
    ('tools/Backup20261112NpcMarkers/NpcTalkProvider.gd', 'NpcTalkProvider.gd'),
    ('tools/Backup20261112NpcMarkers/NullQuestService.gd', 'NullQuestService.gd'),
    ('tools/Backup20261112NpcMarkers/QuestMgr.gd', 'QuestMgr.gd'),
    ('tools/Backup20261112NpcMarkers/QuestService.gd', 'QuestService.gd'),
    ('tools/Backup20261112NpcMarkers/WorldView.gd', 'WorldView.gd'),
]

# 私有实现与公共同名方法并存：沿用块11 InteractionService 的 ...Impl 口径
METHOD_OVERRIDE = {
    '_on_action': 'OnActionImpl', '_on_cancel': 'OnCancelImpl', '_on_map': 'OnMapImpl',
    '_on_character': 'OnCharacterImpl', '_on_team_edit': 'OnTeamEditImpl',
    '_on_interact': 'OnInteractImpl', '_on_move_range': 'OnMoveRangeImpl',
    '_on_confirm': 'OnConfirmImpl',
}

ENGINE = {'_ready', '_process', '_physics_process', '_input', '_unhandled_input', '_gui_input',
          '_shortcut_input', '_notification', '_init', '_static_init', '_enter_tree', '_exit_tree',
          '_draw', '_to_string'}

def camel(name):
    parts = [p for p in name.split('_') if p]
    if not parts:
        return name
    out = parts[0]
    for p in parts[1:]:
        if p[:1].isalpha():
            out += p[:1].upper() + p[1:]
        else:
            out += p
    return out

def pascal(name):
    parts = [p for p in name.split('_') if p]
    return ''.join(p[:1].upper() + p[1:] for p in parts if p)

def upper_snake(name):
    return re.sub(r'([a-z0-9])([A-Z])', r'\1_\2', name).upper()

def localName(name):
    c = camel(name)
    return c if c.startswith('_') else '_' + c

def paramName(name):
    if name.startswith('_'):
        return '_' + camel(name.lstrip('_'))
    return camel(name)

# ---------------- 字符串映射 ----------------
PATH_MAP = {
    'res://Assets/Scripts/Adventure/adventure_model_define.gd': 'res://Assets/Scripts/Adventure/AdventureModelDefine.gd',
    'res://Assets/Scripts/Adventure/bird_layer.gd': 'res://Assets/Scripts/Adventure/BirdLayer.gd',
    'res://Assets/Scripts/Adventure/disaster_layer.gd': 'res://Assets/Scripts/Adventure/DisasterLayer.gd',
    'res://Assets/Scripts/Adventure/fish_layer.gd': 'res://Assets/Scripts/Adventure/FishLayer.gd',
    'res://Assets/Scripts/Adventure/fog_minimap_layer.gd': 'res://Assets/Scripts/Adventure/FogMinimapLayer.gd',
    'res://Assets/Scripts/Adventure/interact_shapes.gd': 'res://Assets/Scripts/Adventure/InteractShapes.gd',
    'res://Assets/Scripts/Adventure/interaction_service.gd': 'res://Assets/Scripts/Adventure/InteractionService.gd',
    'res://Assets/Scripts/Adventure/map_document.gd': 'res://Assets/Scripts/Adventure/MapDocument.gd',
    'res://Assets/Scripts/Adventure/map_generator.gd': 'res://Assets/Scripts/Adventure/MapGenerator.gd',
    'res://Assets/Scripts/Adventure/object_stream_layer.gd': 'res://Assets/Scripts/Adventure/ObjectStreamLayer.gd',
    'res://Assets/Scripts/Adventure/weather_layer.gd': 'res://Assets/Scripts/Adventure/WeatherLayer.gd',
    'res://Assets/Scripts/Adventure/world_input.gd': 'res://Assets/Scripts/Adventure/WorldInput.gd',
    'res://Assets/Scripts/Adventure/world_logic.gd': 'res://Assets/Scripts/Adventure/WorldLogic.gd',
    'res://Assets/Scripts/Adventure/world_object_store.gd': 'res://Assets/Scripts/Adventure/WorldObjectStore.gd',
    'res://Assets/Scripts/Adventure/world_spawner.gd': 'res://Assets/Scripts/Adventure/WorldSpawner.gd',
    'res://Assets/Scripts/Locomotion/hero_controller.gd': 'res://Assets/Scripts/Locomotion/HeroController.gd',
    'res://Assets/Scripts/Locomotion/locomotion_model.gd': 'res://Assets/Scripts/Locomotion/LocomotionModel.gd',
    'res://Assets/Scripts/Locomotion/medium_ground.gd': 'res://Assets/Scripts/Locomotion/MediumGround.gd',
    'res://Assets/Scripts/UI/hero_portrait.gd': 'res://Assets/Scripts/UI/HeroPortrait.gd',
    'res://Assets/Resources/Shaders/hero_outline.gdshader': 'res://Assets/Resources/Shaders/HeroOutline.gdshader',
    'user://saves/_world_team_probe.json': 'user://saves/worldTeamProbe.json',
    'user://world_team_follow.png': 'user://worldTeamFollow.png',
    'res://Assets/Scene/World/world_view.tscn': 'res://Assets/Scene/World/WorldView.tscn',
    'user://saves/world_slot.json': 'user://saves/worldSlot.json',
    'res://Addons/EventEditor/event_editor_panel.gd': 'res://Addons/EventEditor/EventEditorPanel.gd',
    'res://Addons/EventEditor/event_graph_store.gd': 'res://Addons/EventEditor/EventGraphStore.gd',
    'res://Assets/Scripts/UI/hud_input.gd': 'res://Assets/Scripts/UI/HudInput.gd',
    'res://Assets/Scripts/Quest/quest_store.gd': 'res://Assets/Scripts/Quest/QuestStore.gd',
    'res://Assets/Scripts/Quest/null_quest_service.gd': 'res://Assets/Scripts/Quest/NullQuestService.gd',
    'res://Assets/Scripts/Adventure/interactions/interaction_provider.gd': 'res://Assets/Scripts/Adventure/interactions/InteractionProvider.gd',
    'res://Assets/Scripts/Adventure/interactions/callable_provider.gd': 'res://Assets/Scripts/Adventure/interactions/CallableProvider.gd',
    'res://Assets/Scripts/Adventure/interactions/interaction_gateway.gd': 'res://Assets/Scripts/Adventure/interactions/InteractionGateway.gd',
    'res://Assets/Scripts/Adventure/interactions/dig_provider.gd': 'res://Assets/Scripts/Adventure/interactions/DigProvider.gd',
    'res://Assets/Scripts/Adventure/interactions/gather_provider.gd': 'res://Assets/Scripts/Adventure/interactions/GatherProvider.gd',
    'res://Assets/Scripts/Adventure/interactions/chest_provider.gd': 'res://Assets/Scripts/Adventure/interactions/ChestProvider.gd',
    'res://Assets/Scripts/Adventure/interactions/enter_provider.gd': 'res://Assets/Scripts/Adventure/interactions/EnterProvider.gd',
    'res://Assets/Scripts/Adventure/interactions/npc_talk_provider.gd': 'res://Assets/Scripts/Adventure/interactions/NpcTalkProvider.gd',
    'res://Assets/Scripts/UI/quest_reward_plane.gd': 'res://Assets/Scripts/UI/QuestRewardPlane.gd',
    'res://Assets/Scripts/Quest/module.gd': 'res://Assets/Scripts/Quest/Module.gd',
    'res://Assets/Resources/UI/Quest/quest_reward_cell.tscn': 'res://Assets/Resources/UI/Quest/QuestRewardCell.tscn',
    'res://Assets/Resources/UI/Quest/quest_row.tscn': 'res://Assets/Resources/UI/Quest/QuestRow.tscn',
    'res://Assets/Resources/UI/Quest/quest_tracker.tscn': 'res://Assets/Resources/UI/Quest/QuestTracker.tscn',
    'res://Assets/Resources/UI/Quest/quest_detail.tscn': 'res://Assets/Resources/UI/Quest/QuestDetail.tscn',
    'res://Assets/Resources/UI/World/world_hud.tscn': 'res://Assets/Resources/UI/World/WorldHud.tscn',
    'res://Assets/Resources/UI/Views/keybind_view.tscn': 'res://Assets/Resources/UI/Views/KeybindView.tscn',
}

METHOD_STR = {
    'set_reveal_radius': 'SetRevealRadius', 'set_wind_scales': 'SetWindScales',
    'update_pointer': 'UpdatePointer', 'reset_stick': 'ResetStick',
    'begin_at': 'BeginAt', 'end_drag': 'EndDrag', 'is_chat_open': 'IsChatOpen',
    'direction_changed': 'DirectionChanged', 'chat_submitted': 'ChatSubmitted',
}

STEM_MAP = {'_leg_l': 'LegL', '_leg_r': 'LegR'}

WARN_OK = {'shadowed_global_identifier', 'integer_division', 'unused_parameter', 'unused_variable',
           'unused_signal'}

UNIFORMS = set()
for sh in glob.glob('**/*.gdshader', recursive=True):
    for line in open(sh, encoding='utf-8', errors='ignore'):
        m = re.match(r'\s*uniform\s+\w+\s+(\w+)', line)
        if m:
            UNIFORMS.add(m.group(1))

LIVE_SIG = {}; LIVE_METHOD = {}; LIVE_MEMBER = {}
def _snake(n):
    return re.sub(r'([a-z0-9])([A-Z])', r'\1_\2', n).lower()
for _p in glob.glob('Assets/Scripts/**/*.gd', recursive=True) + glob.glob('Addons/**/*.gd', recursive=True):
    _q = _p.replace(os.sep, '/')
    if _q.startswith('Addons/ttsdk/') or _q.startswith('Addons/ttsdk.editor/'):
        continue
    try:
        _txt = open(_p, encoding='utf-8', errors='ignore').read()
    except Exception:
        continue
    for _m in re.finditer(r'^\s*(?:static\s+)?func\s+([A-Za-z_]\w*)', _txt, re.M):
        LIVE_METHOD.setdefault(_snake(_m.group(1)), _m.group(1))
    for _m in re.finditer(r'^\s*signal\s+([A-Za-z_]\w*)', _txt, re.M):
        LIVE_SIG.setdefault(_snake(_m.group(1)), _m.group(1))
    for _m in re.finditer(r'^\s*(?:@onready\s+|@export\s+)?var\s+([A-Za-z_]\w*)', _txt, re.M):
        LIVE_MEMBER.setdefault(_snake(_m.group(1)), _m.group(1))

ENGINE_STR = set('''get_global_rect get_global_mouse_position get_tree get_viewport get_node get_node_or_null get_parent
get_children get_meta set_meta has_meta has_method has_signal is_connected connect disconnect queue_free
add_child remove_child set_deferred call_deferred create_tween create_timer get_ticks_msec get_ticks_usec
push_error push_warning begin_node_move end_node_move'''.split())

def transform_string(s):
    if s in PATH_MAP:
        return PATH_MAP[s]
    if s in METHOD_STR:
        return METHOD_STR[s]
    if s.startswith('res://') or s.startswith('user://') or '/' in s:
        return s
    if s.startswith('get__') or s.startswith('set__'):
        return s
    if s in UNIFORMS or s in WARN_OK:
        return s
    if s.startswith('font_') or s.startswith('margin_'):
        return s
    if ' ' in s or '%s' in s or '=' in s or '\\n' in s:
        return s
    m = re.fullmatch(r'(_?[A-Za-z0-9_]+)\.(webp|png|json|gd|tscn|tres|mp3|wav|ogg)', s)
    if m:
        stem, ext = m.group(1), m.group(2)
        new = STEM_MAP.get(stem, camel(stem))
        return new + '.' + ext
    if re.fullmatch(r'_?[A-Za-z0-9_]+(_[A-Za-z0-9]+)+', s):
        key = s.strip('_')
        if s in ENGINE_STR or key in ENGINE_STR:
            return s
        if key in LIVE_SIG:
            return LIVE_SIG[key]
        if key in LIVE_METHOD:
            return LIVE_METHOD[key]
        if key in LIVE_MEMBER:
            return LIVE_MEMBER[key]
        return camel(s)
    return s

def splitSegs(line):
    segs, i, n, buf, inq = [], 0, len(line), '', None
    while i < n:
        ch = line[i]
        if inq:
            s = ''; j = i
            while j < n:
                if line[j] == '\\' and j + 1 < n:
                    s += line[j:j+2]; j += 2; continue
                s += line[j]
                if line[j] == inq:
                    j += 1; inq = None; break
                j += 1
            segs.append(('string', s)); i = j
            continue
        if ch == '#':
            if buf:
                segs.append(('code', buf)); buf = ''
            segs.append(('comment', line[i:]))
            return segs
        if ch in '"\'':
            if buf:
                segs.append(('code', buf)); buf = ''
            inq = ch; s = ch; j = i + 1
            while j < n:
                if line[j] == '\\' and j + 1 < n:
                    s += line[j:j+2]; j += 2; continue
                s += line[j]
                if line[j] == inq:
                    j += 1; inq = None; break
                j += 1
            segs.append(('string', s)); i = j
            continue
        buf += ch; i += 1
    if buf:
        segs.append(('code', buf))
    return segs

FUNC_RE = re.compile(r'^(\s*)(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(')

def indentLen(line):
    return len(line) - len(line.lstrip('\t '))

def splitParams(s):
    parts, depth, cur = [], 0, ''
    for ch in s:
        if ch in '([{':
            depth += 1
        elif ch in ')]}':
            depth -= 1
        if ch == ',' and depth == 0:
            parts.append(cur); cur = ''
        else:
            cur += ch
    if cur.strip():
        parts.append(cur)
    return [p.strip() for p in parts if p.strip()]

IDENT = re.compile(r'(?<![A-Za-z0-9_])[A-Za-z_][A-Za-z0-9_]*(?![A-Za-z0-9_])')

def process(text):
    lines = text.split('\n')
    methods, members, consts, signals = {}, {}, {}, {}
    for line in lines:
        m = FUNC_RE.match(line)
        if m:
            n = m.group(2)
            if n not in ENGINE:
                methods[n] = METHOD_OVERRIDE.get(n, pascal(n))
            continue
        m = re.match(r'^const\s+([A-Za-z_]\w*)\s*:=', line)
        if m:
            n = m.group(1)
            if not re.fullmatch(r'[A-Z][A-Z0-9_]*', n):
                consts[n] = upper_snake(n)
            continue
        m = re.match(r'^(?:@onready\s+|@export\s+|@export_range\([^)]*\)\s+)?var\s+([A-Za-z_]\w*)', line)
        if m:
            members[m.group(1)] = camel(m.group(1))
            continue
        m = re.match(r'^signal\s+([A-Za-z_]\w*)', line)
        if m:
            n = m.group(1)
            if not re.fullmatch(r'[A-Z][A-Za-z0-9]*', n):
                signals[n] = pascal(n)
            continue
        m = re.match(r'^enum\s+([A-Za-z_]\w*)', line)
        if m:
            n = m.group(1)
            if not re.fullmatch(r'[A-Z][A-Za-z0-9]*', n):
                signals[n] = pascal(n)

    globalMap = {}
    globalMap.update(members); globalMap.update(methods); globalMap.update(consts); globalMap.update(signals)

    result = []
    i, n = 0, len(lines)
    while i < n:
        m = FUNC_RE.match(lines[i])
        if not m:
            result.append(render(lines[i], lambda x: globalMap.get(x, x)))
            i += 1
            continue
        fIndent = indentLen(lines[i])
        sig = lines[i]; k = i
        while sig.count('(') - sig.count(')') > 0 and k + 1 < n:
            k += 1; sig += lines[k]
        ps, pe = sig.find('('), sig.rfind(')')
        params = []
        if ps >= 0 and pe > ps:
            for p in splitParams(sig[ps+1:pe]):
                pm = re.match(r'([A-Za-z_]\w*)', p)
                if pm:
                    params.append(pm.group(1))
        j = k + 1
        while j < n:
            if lines[j].strip() == '':
                j += 1; continue
            if indentLen(lines[j]) <= fIndent:
                break
            j += 1
        localsMap = {p: paramName(p) for p in params}
        for off in range(k - i + 1, j - i):
            mm = re.match(r'^\s*(?:var|for)\s+([A-Za-z_]\w*)', lines[i + off])
            if mm:
                nm = mm.group(1)
                if nm not in localsMap:
                    localsMap.setdefault(nm, localName(nm))
        def lookup(x, lm=localsMap):
            if x in lm:
                return lm[x]
            return globalMap.get(x, x)
        for off in range(j - i):
            result.append(render(lines[i + off], lookup))
        i = j
    return '\n'.join(result)

def render(line, lookup):
    out = []
    for kind, seg in splitSegs(line):
        if kind == 'string':
            if len(seg) >= 2 and seg[0] in '"\'':
                inner = seg[1:-1]
                out.append(seg[0] + transform_string(inner) + seg[-1])
            else:
                out.append(seg)
        elif kind == 'comment':
            out.append(seg)
        else:
            out.append(IDENT.sub(lambda m: lookup(m.group(0)), seg))
    return ''.join(out)

def writeRetry(path, content):
    for _ in range(6):
        try:
            with open(path, 'w', encoding='utf-8', newline='') as f:
                f.write(content)
            return
        except OSError:
            time.sleep(0.4)
    raise OSError(path)

def main():
    apply = '--apply' in sys.argv
    diff_all = []
    for src, dst in FILES:
        orig = open(src, encoding='utf-8').read()
        new = process(orig)
        diff = list(difflib.unified_diff(orig.split('\n'), new.split('\n'), 'orig/' + src, 'new/' + dst, lineterm='', n=1))
        diff_all.extend(diff)
        print(src, 'diff lines:', len(diff))
        if apply:
            writeRetry(src, new)
    open('Temp/_17a_diff.txt', 'w', encoding='utf-8').write('\n'.join(diff_all))
    if apply:
        print('written (rename files separately)')

main()
