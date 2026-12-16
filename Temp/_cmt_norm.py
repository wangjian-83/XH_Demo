import re
import sys


ALLOWED = set(' ,.!\"<>/;*()[]{}')

TOKENS = {
    'world_view': 'WorldView', 'hud_bar': 'HudBar', 'world_events': 'WorldEvents',
    'quest_tracker': 'QuestTracker', 'quest_detail': 'QuestDetail',
    'quest_store': 'QuestStore', 'quest_service': 'QuestService',
    'world_hud': 'WorldHud', 'world_input': 'WorldInput',
    'weather_layer': 'WeatherLayer', 'fog_minimap_layer': 'FogMinimapLayer',
    'main_controller': 'MainController', 'world_loading': 'WorldLoading',
    'world_npc_size_probe': 'WorldNpcSizeProbe', 'disaster_probe': 'DisasterProbe',
    'typhoon_shot': 'TyphoonShot', 'attach_hud': 'AttachHud', 'detach_hud': 'DetachHud',
    'toggle_detail': 'ToggleDetail', 'close_detail_if_open': 'CloseDetailIfOpen',
    'rebuild_cover': 'RebuildCover', 'walk_to': 'WalkTo', 'load_all': 'LoadAll',
    'begin_timed': 'BeginTimed', 'move_hero_to': 'MoveHeroTo',
    'update_hero_cell': 'UpdateHeroCell', 'order_children': 'OrderChildren',
    'configure_flight': 'ConfigureFlight', 'configure_map': 'ConfigureMap',
    'create_from_data': 'CreateFromData', 'to_byte_array': 'ToByteArray',
    'build_objects_staged': 'BuildObjectsStaged', 'resort_sprites': 'ResortSprites',
    'expire_disasters': 'ExpireDisasters', 'on_hero_move_finished': 'OnHeroMoveFinished',
    'on_hero_step': 'OnHeroStep', 'reveal_following_hero': 'RevealFollowingHero',
    'start_hero_stun': 'StartHeroStun', 'tick_npc_units': 'TickNpcUnits',
    'tick_path_job': 'TickPathJob', 'try_lightning_strike': 'TryLightningStrike',
    'debug_strike_now': 'DebugStrikeNow', 'debug_trigger_typhoon': 'DebugTriggerTyphoon',
    'handle_npc_talk': 'HandleNpcTalk', 'set_pixel': 'SetPixel', 'exit_tree': 'ExitTree',
    'hero_cell': 'heroCell', 'hero_id': 'heroId', 'building_id': 'buildingId',
    'click_point': 'clickPoint', 'duration_hours': 'durationHours', 'scene_id': 'sceneId',
    'scene_mode': 'sceneMode', 'outer_world': 'outerWorld', 'inner_world': 'innerWorld',
    'outer_px': 'outerPx', 'inner_px': 'innerPx', 'allow_walk': 'allowWalk',
    'on_done': 'onDone', 'on_cancel': 'onCancel', 'old_cell': 'oldCell',
    'map_root': 'mapRoot', 'map_clip': 'mapClip', 'layer_origin': 'layerOrigin',
    'glow_host': 'glowHost', 'include_passage': 'includePassage',
    'walk_amount': 'walkAmount', 'walk_last_pos': 'walkLastPos',
    'walk_phase': 'walkPhase', 'move_mode': 'moveMode', 'until_hour': 'untilHour',
    'window_search': 'windowSearch', 'z_index': 'zIndex', 'leg_l': 'legL',
    'leg_r': 'legR', 'reveal_every': 'revealEvery',
    'debug_weather_panel': 'debugWeatherPanel', 'walk_pose': 'WalkPose',
    'gate_pairs': 'gatePairs', 'turn_move': 'turnMove',
}


def snake_to_pascal(token):
    parts = token.lstrip('_').split('_')
    return ''.join(p[:1].upper() + p[1:] for p in parts if p)


def convert_token(m):
    raw = m.group(0)
    key = raw.lstrip('_')
    if raw.isupper():
        return key.replace('_', ' ')
    if key in TOKENS:
        return TOKENS[key]
    return snake_to_pascal(raw)


def normalize_body(body):
    s = body
    s = re.sub(r'(?:->|=>)', ' 到 ', s)
    s = re.sub(r'-{2,}', ' -- ', s)
    s = re.sub(r'—+', ' -- ', s)
    s = re.sub(r'res://', 'res 路径 ', s)
    s = re.sub(r'https?://', lambda m: m.group(0)[:-3] + ' ', s)
    s = re.sub(r'_?[A-Za-z][A-Za-z0-9]*(?:_[A-Za-z0-9]+)+', convert_token, s)
    s = re.sub(r'_([A-Za-z][A-Za-z0-9]*)', r'\1', s)
    s = re.sub(r'(\d+(?:\.\d+)?)\s*[%％]', r'百分之 \1', s)
    repl = [
        ('：', ' -- '), ('，', ', '), ('、', ', '), ('；', '; '), ('。', '. '),
        ('！', '! '), ('？', '. '), ('（', '('), ('）', ')'), ('【', '['), ('】', ']'),
        ('《', '<'), ('》', '>'), ('“', '"'), ('”', '"'), ('「', '"'), ('」', '"'),
        ('『', '"'), ('』', '"'), ('‘', '"'), ('’', '"'), ('—', ' -- '), ('–', ' -- '),
        ('―', ' -- '), ('→', ' 到 '), ('⇒', ' 到 '), ('←', ' 到 '), ('↔', ' 与 '),
        ('×', 'x'), ('÷', '/'), ('±', '加减'), ('≥', ' 大于等于 '), ('≤', ' 小于等于 '),
        ('≈', '约'), ('√', '根号'), ('…', '...'), ('＋', '加'), ('～', ' 到 '), ('~', ' 到 '),
        ('·', ' '), ('°', '度'), ('℃', '度'), ('%', '百分比'), ('％', '百分比'),
        ('<=', ' 小于等于 '), ('>=', ' 大于等于 '), ('!=', ' 不等于 '),
        ('^', ' 次方'), ('`', '"'), ("'", '"'), ('\\', '/'), ('|', '/'), ('&', ' 和 '),
        ('$', ' '), ('@', ' '), ('+', '加'),
    ]
    for a, b in repl:
        s = s.replace(a, b)
    s = re.sub(r'(?<!-)-(?!-)', ' ', s)
    s = re.sub(r'(?: -- ){2,}', ' -- ', s)
    s = s.replace('=', ' 等于 ')
    s = s.replace('_', ' ')
    s = s.replace(':', ', ')
    s = s.replace('?', '. ')
    s = re.sub(r'[ \t]+', ' ', s).strip()
    # 末尾孤立的标点清理成统一句点
    s = re.sub(r'^(.*?)(?: \. )+$', r'\1 .', s)
    return s


def normalize_comment_line(line):
    m = re.match(r'^(\s*)(#+)(.*)$', line.rstrip('\r\n'))
    if not m:
        return line
    indent, hashes, rest = m.group(1), m.group(2), m.group(3)
    body = rest.strip()
    if body == '':
        return indent + hashes
    new_body = normalize_body(body)
    if new_body == '':
        return indent + hashes
    return indent + hashes + ' ' + new_body


def check_body(comment):
    t = comment.lstrip('#').strip().replace('--', '').replace('==', '')
    bad = []
    for ch in t:
        if ch.isspace() or ch.isalnum() or ch in ALLOWED:
            continue
        bad.append(ch)
    return bad


def normalize_file(path, dry=False):
    raw = open(path, 'rb').read()
    text = raw.decode('utf-8')
    lines = text.splitlines(keepends=True)
    changed = 0
    out = []
    for l in lines:
        nl = '\r\n' if l.endswith('\r\n') else ('\n' if l.endswith('\n') else '')
        core = l[:-len(nl)] if nl else l
        if core.strip().startswith('#'):
            nc = normalize_comment_line(core)
            if nc != core:
                changed += 1
                if dry:
                    print(f'{path}: {core.strip()[:70]}  ==>  {nc.strip()[:70]}')
            core = nc
            bad = check_body(core.strip())
            if bad:
                print(f'STILL BAD {path}: {core.strip()} bad={bad}')
        out.append(core + nl)
    if not dry and changed:
        open(path, 'wb').write(''.join(out).encode('utf-8'))
    print(f'{path}: normalized {changed} comment lines')
    return changed


if __name__ == '__main__':
    dry = '--dry' in sys.argv
    for p in [a for a in sys.argv[1:] if not a.startswith('--')]:
        normalize_file(p, dry)
