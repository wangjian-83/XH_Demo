import re, os, sys, time, difflib

ENGINE = {'_ready', '_process', '_physics_process', '_input', '_unhandled_input', '_gui_input',
          '_shortcut_input', '_notification', '_init', '_static_init', '_enter_tree', '_exit_tree',
          '_draw', '_to_string'}

PLATFORM_VIRTUALS = {
    '_get_name', '_get_logo', '_get_binary_extensions', '_has_valid_export_configuration',
    '_has_valid_project_configuration', '_get_export_option_visibility', '_get_platform_features',
    '_get_preset_features', '_get_debug_protocol', '_get_export_options', '_export_pack_patch',
    '_export_zip_patch', '_export_zip', '_export_pack', '_export_project',
}

def camel(name):
    parts = [p for p in name.split('_') if p]
    if not parts:
        return name
    out = parts[0]
    for p in parts[1:]:
        out += p[:1].upper() + p[1:]
    return out

def pascal(name):
    parts = [p for p in name.split('_') if p]
    return ''.join(p[:1].upper() + p[1:] for p in parts if p)

def localName(name):
    c = camel(name)
    return c if c.startswith('_') else '_' + c

def paramName(name):
    if name.startswith('_'):
        return '_' + camel(name.lstrip('_'))
    return camel(name)

IDENT = re.compile(r'(?<![A-Za-z0-9_])[A-Za-z_][A-Za-z0-9_]*(?![A-Za-z0-9_])')

def computeStates(lines):
    st, inq = [], None
    for line in lines:
        st.append(inq)
        i = 0
        while i < len(line):
            if inq and i + 2 < len(line) and line[i] == line[i+1] == line[i+2] == inq:
                i += 3; inq = None; continue
            ch = line[i]
            if inq:
                if ch == '\\':
                    i += 2; continue
                if ch == inq:
                    inq = None
            else:
                if ch == '#':
                    break
                if i + 2 < len(line) and line[i] == line[i+1] == line[i+2] and ch in '"\'':
                    inq = ch; i += 3; continue
                if ch in '"\'':
                    inq = ch
            i += 1
    return st

def splitSegs(line, start_state):
    segs, i, n, buf = [], 0, len(line), ''
    inq = start_state
    while i < n:
        if inq and i + 2 < n and line[i] == line[i+1] == line[i+2] == inq:
            segs.append(('string', line[i:i+3])); i += 3; inq = None; continue
        ch = line[i]
        if inq:
            s = ''; j = i
            while j < n:
                if j + 2 < n and line[j] == line[j+1] == line[j+2] == inq:
                    s += line[j:j+3]; j += 3; inq = None; break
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
            if i + 2 < n and line[i] == line[i+1] == line[i+2]:
                if buf:
                    segs.append(('code', buf)); buf = ''
                inq = ch; s = ch * 3; j = i + 3
                while j < n:
                    if j + 2 < n and line[j] == line[j+1] == line[j+2] == inq:
                        s += line[j:j+3]; j += 3; inq = None; break
                    if line[j] == '\\' and j + 1 < n:
                        s += line[j:j+2]; j += 2; continue
                    s += line[j]; j += 1
                segs.append(('string', s)); i = j
                continue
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

FUNC_RE = re.compile(r'^(\s*)(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(')

def indentLen(line):
    return len(line) - len(line.lstrip('\t '))

def parenBalance(s):
    depth, inq, i = 0, None, 0
    while i < len(s):
        if inq and i + 2 < len(s) and s[i] == s[i+1] == s[i+2] == inq:
            i += 3; inq = None; continue
        ch = s[i]
        if inq:
            if ch == '\\':
                i += 2; continue
            if ch == inq:
                inq = None
        elif ch in '"\'':
            inq = ch
        elif ch == '(':
            depth += 1
        elif ch == ')':
            depth -= 1
        i += 1
    return depth

def process(text, members, methods, enums, pre=None):
    for a, b in (pre or []):
        if a not in text:
            raise SystemExit('PRE missing: %r' % a)
        text = text.replace(a, b)
    lines = text.split('\n')
    states = computeStates(lines)
    globalMap = {}
    globalMap.update(members)
    globalMap.update(methods)
    globalMap.update(enums)

    def applyLookup(segText, lookup):
        def rep(m):
            name = m.group(0)
            pre_txt = segText[:m.start()].rstrip()
            if pre_txt.endswith('.'):
                return globalMap.get(name, name)
            return lookup(name)
        return IDENT.sub(rep, segText)

    def renderLine(line, lookup, start_state=None):
        out = []
        for kind, seg in splitSegs(line, start_state):
            out.append(seg if kind == 'string' else applyLookup(seg, lookup))
        return ''.join(out)

    result = []
    i, n = 0, len(lines)
    while i < n:
        if states[i] is not None:
            result.append(renderLine(lines[i], lambda x: globalMap.get(x, x), states[i]))
            i += 1
            continue
        m = FUNC_RE.match(lines[i])
        if not m:
            result.append(renderLine(lines[i], lambda x: globalMap.get(x, x), states[i]))
            i += 1
            continue
        fIndent = indentLen(lines[i])
        fname = m.group(2)
        sig = lines[i]; k = i
        while parenBalance(sig) > 0 and k + 1 < n:
            k += 1; sig += '\n' + lines[k]
        pstart = sig.find('(')
        depth, pend = 0, -1
        for idx in range(pstart, len(sig)):
            ch = sig[idx]
            if ch == '(':
                depth += 1
            elif ch == ')':
                depth -= 1
                if depth == 0:
                    pend = idx; break
        params = []
        if pstart >= 0 and pend > pstart:
            for p in splitParams(sig[pstart+1:pend]):
                pm = re.match(r'([A-Za-z_]\w*)', p)
                if pm:
                    params.append(pm.group(1))
        j = k + 1
        while j < n:
            if lines[j].strip() == '':
                j += 1; continue
            if states[j] is None and indentLen(lines[j]) <= fIndent:
                break
            j += 1
        localsMap = {}
        paramsMap = {}
        for p in params:
            paramsMap[p] = paramName(p)
        for off in range(k - i + 1, j - i):
            if states[i + off] is not None:
                continue
            bl = lines[i + off]
            ml = re.match(r'^\s*var\s+([A-Za-z_]\w*)', bl)
            mf = re.match(r'^\s*for\s+([A-Za-z_]\w*)\s+in\b', bl)
            for mm in (ml, mf):
                if mm:
                    nm = mm.group(1)
                    if nm not in params and nm not in localsMap:
                        localsMap[nm] = localName(nm)
        def lookup(x, lm=localsMap, pm=paramsMap):
            if x in lm:
                return lm[x]
            if x in pm:
                return pm[x]
            return globalMap.get(x, x)
        for off in range(j - i):
            result.append(renderLine(lines[i + off], lookup, states[i + off]))
        i = j
    return '\n'.join(result)

def writeRetry(path, content):
    for _ in range(6):
        try:
            with open(path, 'w', encoding='utf-8', newline='') as f:
                f.write(content)
            return
        except OSError:
            time.sleep(0.4)
    raise OSError(path)

# ---------------------------------------------------------------- 文件配置
CFG = {
 'ExportConfig.gd': (
   {'app_id': 'appId', 'brotli_on': 'brotliOn', 'brotli_policy': 'brotliPolicy',
    'canvas_resize_policy': 'canvasResizePolicy', 'subpackage_on': 'subpackageOn',
    'subpackage_info': 'subpackageInfo', 'ide_exe': 'ideExe', 'custom_game_js': 'customGameJs',
    'embed_godot_plugin': 'embedGodotPlugin', 'enable_ios_hpp': 'enableIosHpp',
    'export_template': 'exportTemplate', 'settings_debug_id': 'settingsDebugId',
    'device_orientation': 'deviceOrientation', 'debug_on': 'debugOn',
    'remote_debugger_on': 'remoteDebuggerOn', 'remote_debugger_url': 'remoteDebuggerUrl',
    'force_tt_audio_context': 'forceTtAudioContext', 'godot_plugin_info': 'godotPluginInfo',
    'provider_id': 'providerId'},
   {}, {}),
 'ExportFiles.gd': (
   {},
   {'is_ignore_exist': 'IsIgnoreExist', 'get_file_name': 'GetFileName',
    'get_exist_file_error': 'GetExistFileError', 'read_exist': 'ReadExist', 'write': 'Write',
    'add_subpackage_if_missing': 'AddSubpackageIfMissing',
    'remove_subpackage_if_exists': 'RemoveSubpackageIfExists',
    '_get_subpackages_str': 'GetSubpackagesStr', '_get_engine_version_str': 'GetEngineVersionStr',
    '_get_args_str': 'GetArgsStr'},
   {}),
 'ExportHelper.gd': (
   {'_http_error': 'httpError'},
   {'export_pack': 'ExportPack', 'download_file_text': 'DownloadFileText',
    'download_file': 'DownloadFile', 'get_http_error': 'GetHttpError',
    'tls_get_sync': 'TlsGetSync', '_parse_url': 'ParseUrl'},
   {'BROTLI_POLICY': 'BrotliPolicy'}),
 'ExportPlatform.gd': (
   {},
   {'_make_export_option': 'MakeExportOption', '_get_debugger_url': 'GetDebuggerUrl',
    '_extract_config_from_preset': 'ExtractConfigFromPreset',
    '_get_export_dir_safe': 'GetExportDirSafe', '_get_template_file_path': 'GetTemplateFilePath'},
   {}),
 'ExportPlatformSubpackage.gd': (
   {},
   {'_resolve_subpackage_root': 'ResolveSubpackageRoot', '_write_game_json': 'WriteGameJson'},
   {}),
 'ExportReport.gd': (
   {'wasm_file': 'wasmFile', 'pack_file': 'packFile', 'project_dir': 'projectDir',
    'pack_file_relative': 'packFileRelative', 'wasm_file_relative': 'wasmFileRelative'},
   {}, {}),
 'ExportSettings.gd': (
   {'_remote_config': 'remoteConfig', 'plugin_download_enabled': 'pluginDownloadEnabled',
    'plugin_download_url': 'pluginDownloadUrl', 'plugin_version': 'pluginVersion',
    'engine_templates': 'engineTemplates'},
   {'get_remote_config': 'GetRemoteConfig',
    'try_get_config_from_environment': 'TryGetConfigFromEnvironment',
    'fetch_remote_config': 'FetchRemoteConfig', '_parse_remote_config': 'ParseRemoteConfig',
    'get_engine_template_names': 'GetEngineTemplateNames',
    'get_template_config': 'GetTemplateConfig'},
   {}),
 'ExportTemplates.gd': (
   {'_instance': 'instance', '_templates': 'templates', '_download_dir': 'downloadDir',
    'download_url': 'downloadUrl', 'local_path': 'localPath', 'local_only': 'localOnly'},
   {'get_default_template': 'GetDefaultTemplate',
    'resolve_template_local_path': 'ResolveTemplateLocalPath',
    '_get_download_path': 'GetDownloadPath', 'add_template': 'AddTemplate',
    'get_available_templates': 'GetAvailableTemplates', 'download_template': 'DownloadTemplate',
    '_get_download_dir': 'GetDownloadDir', '_get_sdk_dir': 'GetSdkDir',
    'get_instance': 'GetInstance', 'delete_instance': 'DeleteInstance',
    'make_remote': 'MakeRemote', 'make_local': 'MakeLocal', 'make': 'Make'},
   {}),
 'Plugin.gd': (
   {},
   {},
   {}),
}

PRE = {
 'Plugin.gd': [
   ('export_platform.gd', 'ExportPlatform.gd'),
   ('export_platform_subpackage.gd', 'ExportPlatformSubpackage.gd'),
 ],
}

def main():
    apply = '--apply' in sys.argv
    d = 'Addons/ttsdk.editor'
    # 跨文件调用点：合并全部成员/方法/枚举映射，保证点号 receiver 同步
    allMembers, allMethods, allEnums = {}, {}, {}
    for members, methods, enums in CFG.values():
        allMembers.update(members); allMethods.update(methods); allEnums.update(enums)
    diff_all = []
    for fname in CFG:
        path = os.path.join(d, fname)
        orig = open(path, encoding='utf-8').read()
        new = process(orig, allMembers, allMethods, allEnums, PRE.get(fname))
        diff = list(difflib.unified_diff(orig.split('\n'), new.split('\n'), 'orig/' + fname, 'new/' + fname, lineterm='', n=1))
        diff_all.extend(diff)
        print(fname, 'diff lines:', len(diff))
        if apply:
            writeRetry(path, new)
    open('Temp/_16m_diff.txt', 'w', encoding='utf-8').write('\n'.join(diff_all))
    if apply:
        print('written all')

main()
