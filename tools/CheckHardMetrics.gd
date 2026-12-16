@tool
extends SceneTree

## ====================================================================
## 六项硬指标只读复核脚本（夸父 · 2026-11-01）
## 运行：在工程根执行
##   Godot_v4.5.2_console.exe --headless --script tools/CheckHardMetrics.gd
## 性质：只读。仅用 DirAccess 与 FileAccess 扫描 Assets/Scripts 下全部 .gd，
##   不写，不改工程内任何文件；逐项给出通过与否，退出码 0 全过，1 有失败。
## 判据来源（docs 优先，各行报告内已标注）：
##   一，资源前缀字面量：docs/结构优化清单_2026-11-01.md 块一5（底座 Core 与
##       Autoload 应当持有；业务模块里剩下的只允许出现在 ModuleCatalog 与
##       ConstDefine）＋ docs/施工单_disaster_layer，docs/施工单_bird_layer
##       自检口径（范式允许的逻辑脚本 preload 才可豁免）。
##   二，类型注册声明：docs/施工单_bird_layer，docs/施工单_disaster_layer
##       自检口径（新件范式禁用），全树期望为零。
##   三，业务脚本内核引用：施工单自检口径（Kernel 代码行零命中，仅注释可提及）；
##       业务范围＝九大模块目录，Core，Autoload，Boot 为底座件不计。
##   四，前导空格缩进：施工单自检口径（全文制表符，行首空格零命中）。
##   五，两大常量源漂移：docs/结构优化清单_2026-11-01.md 块一6（跨边界字段
##       只许 ConstDefine 一份）；同名即列明细，同名不同值即失败。
##   六，单文件超长：阈值 3000 行为派发单指定（WorldView 瘦身验收线）。
##   另注：docs/助手工作清单_2026-11-01.md 阶段 11.3 另有一套六项结构验收硬
##   指标（实现类引用，跨模块 preload，回叫字符串，直连信号，判空守卫，无订
##   阅消息），与本脚本六项口径不同，不在本脚本范围内。
## 自查纪律：全制表符缩进；无类型注册声明；源码零资源前缀字面量（前缀串与
##   关键字模式均由常量拼接而成，便于字面量级自查）。
## ====================================================================

## 范式允许的逻辑脚本 preload 目标文件名（同模块装配件，逻辑件，词表件）。
## 新增脚本 preload 必须先在此登记，未登记者按违规计数。
const PRELOAD_WHITELIST: Array[String] = [
	"AdventureModelDefine.gd", "AILogic.gd", "BattleBoardLogic.gd",
	"BattleOverlay.gd", "BattleViewLogic.gd", "BirdBrain.gd",
	"BirdFlyFx.gd", "BirdLayer.gd", "ClockLogic.gd", "ClockService.gd",
	"DataLogic.gd", "DisasterLayer.gd", "FishJumpFx.gd",
	"FishLayer.gd", "FogMinimapLayer.gd", "Formula.gd",
	"HotUpdateService.gd", "MapGenerator.gd", "MetaLogic.gd",
	"ModuleCatalog.gd", "ObjectStreamLayer.gd",
	"NullAdventureService.gd", "NullAIService.gd", "NullBattleService.gd",
	"NullClockService.gd", "NullDataService.gd", "NullMetaService.gd",
	"NullPoolService.gd", "NullUIService.gd", "NullUtilService.gd",
	"StatusService.gd", "UnitToken.gd", "UtilMgr.gd", "UtilService.gd",
	"WeatherLayer.gd", "WorldLogic.gd",
]

## 底座顶层目录：其中的资源前缀字面量按结构清单块一5 豁免。
const BASE_TOP_DIRS: Array[String] = ["Core", "Autoload"]
## 内核引用检查的底座豁免目录（装载件允许直连内核）。
const KERNEL_EXEMPT_TOP_DIRS: Array[String] = ["Core", "Autoload", "Boot"]
## 单文件行数告警阈值（派发单指定）。
const MAX_FILE_LINES := 3000
## 扫描根（相对工程根）。
const SCAN_ROOT := "Assets/Scripts"
## 运行期拼接的资源前缀串（源码内不出现连续字面量）。
const SCHEME := "res:" + "//"

var failTotal := 0
var preloadRegex: RegEx
var constDeclRegex: RegEx


func _init() -> void:
	var _code := Run()
	quit(_code)


## 主流程：收集脚本，跑六项检查，汇总输出，落退出码。
func Run() -> int:
	preloadRegex = RegEx.create_from_string(
		"preload\\s*\\(\\s*\"" + SCHEME + "([^\"]+)\"\\s*\\)")
	constDeclRegex = RegEx.create_from_string("^const[ \\t]+([A-Za-z_][A-Za-z0-9_]*)")
	var _files := CollectScripts()
	if _files.is_empty():
		printerr("未在 " + SCAN_ROOT + " 扫到任何 .gd，请确认在工程根执行。")
		return 2
	var _texts := {}
	var _totalLines := 0
	for _rel in _files:
		var _lines := ReadLines(SCHEME + SCAN_ROOT + "/" + _rel)
		_texts[_rel] = _lines
		_totalLines += _lines.size()
	print("==== 六项硬指标只读复核 ====")
	print("扫描根：", SCAN_ROOT, "；.gd 共 ", _files.size(), " 个，", _totalLines, " 行")
	print("判据来源：docs/结构优化清单_2026-11-01.md 块一5，块一6；docs/施工单_bird_layer_2026-11-01.md 与 docs/施工单_disaster_layer_2026-11-01.md 自检口径；超长阈值 3000 行为派发单指定。")
	print("另注：docs/助手工作清单_2026-11-01.md 阶段 11.3 另有一套结构验收硬指标，不在本脚本口径内。")
	print("")
	var _rows: Array[String] = []
	_rows.append(CheckSchemeLiterals(_files, _texts))
	_rows.append(CheckClassDecl(_files, _texts))
	_rows.append(CheckKernelRefs(_files, _texts))
	_rows.append(CheckSpaceIndent(_files, _texts))
	_rows.append(CheckConstDrift(_texts))
	_rows.append(CheckOverlong(_files, _texts))
	print("==== 汇总 ====")
	for _row in _rows:
		print(_row)
	print("")
	print("FAIL 总数：", failTotal, " ／ 6")
	print("METRICS_DONE")
	return 1 if failTotal > 0 else 0


## 递归收集扫描根下全部 .gd 的相对路径，排序保证输出稳定。
func CollectScripts() -> Array[String]:
	var _out: Array[String] = []
	WalkDir(SCHEME + SCAN_ROOT, "", _out)
	_out.sort()
	return _out


func WalkDir(absDir: String, relDir: String, out: Array[String]) -> void:
	var _target := absDir
	if relDir != "":
		_target += "/" + relDir
	var _dir := DirAccess.open(_target)
	if _dir == null:
		push_warning("无法打开目录：" + _target)
		return
	_dir.list_dir_begin()
	var _entry := _dir.get_next()
	while _entry != "":
		if not _entry.begins_with("."):
			var _rel := _entry
			if relDir != "":
				_rel = relDir + "/" + _entry
			if _dir.current_is_dir():
				WalkDir(absDir, _rel, out)
			elif _entry.ends_with(".gd"):
				out.append(_rel)
		_entry = _dir.get_next()
	_dir.list_dir_end()


## 读入单个脚本为行数组；兼容 BOM 与 CRLF。
func ReadLines(abs_path: String) -> PackedStringArray:
	var _fa := FileAccess.open(abs_path, FileAccess.READ)
	if _fa == null:
		push_warning("无法读取：" + abs_path)
		return PackedStringArray()
	var _text := _fa.get_as_text()
	_fa.close()
	if _text.length() > 0 and _text.unicode_at(0) == 0xFEFF:
		_text = _text.substr(1)
	var _lines := _text.split("\n")
	for _i in _lines.size():
		_lines[_i] = _lines[_i].trim_suffix("\r")
## 行尾换行会让分隔多出一个空尾元素，去掉一个以对齐常规行数口径。	
	if _lines.size() > 0 and _lines[_lines.size() - 1] == "":
		_lines.remove_at(_lines.size() - 1)
	return _lines


## ① 资源前缀字面量计数：底座豁免＋白名单脚本 preload 豁免，其余记违规明细。
func CheckSchemeLiterals(files: Array[String], texts: Dictionary) -> String:
	var _total := 0
	var _baseHits := 0
	var _preloadHits := 0
	var _bad := []
	for _rel in files:
		var _lines: PackedStringArray = texts[_rel]
		var _inBase := InTopDirs(_rel, BASE_TOP_DIRS)
		for _i in _lines.size():
			var _line := _lines[_i]
			var _hits := CountHits(_line, SCHEME)
			if _hits == 0:
				continue
			_total += _hits
			if _inBase:
				_baseHits += _hits
				continue
			var _allow := WhitelistedPreloadCount(_line)
			_preloadHits += _allow
			if _allow < _hits:
				_bad.append([_rel, _i + 1, Clip(_line.strip_edges())])
	var _head := "① 资源前缀字面量计数：" + ("PASS" if _bad.is_empty() else "FAIL")
	_head += "（总命中 " + str(_total)
	_head += " ＝ 底座豁免 " + str(_baseHits)
	_head += " ＋ 范式 preload 豁免 " + str(_preloadHits)
	_head += " ＋ 业务件违规 " + str(_total - _baseHits - _preloadHits) + "）"
	_head += "\n　　口径：底座（Core，Autoload）豁免（结构清单块一5）；其余仅「逻辑脚本 preload」且目标名在白名单（现 "
	_head += str(PRELOAD_WHITELIST.size())
	_head += " 个）内可豁免（施工单范式）。"
	if _bad.is_empty():
		_head += "\n　　业务件违规 0 处。"
		return _head
	failTotal += 1
	for _row in _bad:
		_head += "\n　　· " + str(_row[0]) + " L" + str(_row[1]) + "：" + str(_row[2])
	return _head


## 统计一行里命中白名单的脚本 preload 次数。
func WhitelistedPreloadCount(line: String) -> int:
	var _allow := 0
	var _offset := 0
	while true:
		var _m := preloadRegex.search(line, _offset)
		if _m == null:
			break
		var _target := _m.get_string(1)
		if _target.ends_with(".gd") and PRELOAD_WHITELIST.has(_target.get_file()):
			_allow += 1
		_offset = _m.get_start(0) + 1
	return _allow


## ② 类型注册声明计数：全树期望零（新件范式，施工单自检口径）。
## 模式串里类型注册关键字由两段拼接而成（本脚本源码自查该关键字零命中）。
func CheckClassDecl(files: Array[String], texts: Dictionary) -> String:
	var _decl := RegEx.create_from_string("^[ \\t]*(" + "class_" + "name)[ \\t]+")
	var _total := 0
	var _filesWith := 0
	var _detail := ""
	for _rel in files:
		var _lines: PackedStringArray = texts[_rel]
		var _lnos := PackedStringArray()
		for _i in _lines.size():
			if _decl.search(_lines[_i]) != null:
				_lnos.append(str(_i + 1))
				_total += 1
		if not _lnos.is_empty():
			_filesWith += 1
			_detail += "\n　　· " + _rel + "：L" + "，L".join(_lnos)
	var _head := "② 类型注册声明计数：" + ("PASS" if _total == 0 else "FAIL")
	_head += "（" + str(_total) + " 处，分布在 " + str(_filesWith) + " 个文件）"
	_head += "\n　　口径：全树期望 0（新件范式禁用，存量件待收口）。"
	if _total == 0:
		return _head
	failTotal += 1
	return _head + "明细如下：" + _detail


## ③ 业务脚本内核引用计数：代码行（非整行注释）含「Kernel」即命中。
func CheckKernelRefs(files: Array[String], texts: Dictionary) -> String:
	var _total := 0
	var _filesWith := 0
	var _detail := ""
	for _rel in files:
		if InTopDirs(_rel, KERNEL_EXEMPT_TOP_DIRS):
			continue
		var _lines: PackedStringArray = texts[_rel]
		var _lnos := PackedStringArray()
		for _i in _lines.size():
			var _line := _lines[_i]
			if _line.contains("Kernel") and not IsComment(_line):
				_lnos.append(str(_i + 1))
				_total += 1
		if not _lnos.is_empty():
			_filesWith += 1
			_detail += "\n　　· " + _rel + "：L" + "，L".join(_lnos)
	var _head := "③ 业务脚本 Kernel 代码行引用计数：" + ("PASS" if _total == 0 else "FAIL")
	_head += "（" + str(_total) + " 行，分布在 " + str(_filesWith) + " 个文件）"
	_head += "\n　　口径：九大模块目录为业务件；Core，Autoload，Boot 为底座不计；整行注释不计（施工单自检口径：代码零命中，注释可提及）。"
	if _total == 0:
		return _head
	failTotal += 1
	return _head + "明细如下：" + _detail


## ④ 前导空格缩进行计数：行首连续空白里出现空格即命中（含空格混制表符）。
func CheckSpaceIndent(files: Array[String], texts: Dictionary) -> String:
	var _total := 0
	var _filesWith := 0
	var _detail := ""
	for _rel in files:
		var _lines: PackedStringArray = texts[_rel]
		var _lnos := PackedStringArray()
		for _i in _lines.size():
			if HasSpaceIndent(_lines[_i]):
				_lnos.append(str(_i + 1))
				_total += 1
		if not _lnos.is_empty():
			_filesWith += 1
			_detail += "\n　　· " + _rel + "：L" + "，L".join(_lnos)
	var _head := "④ 前导空格缩进行计数：" + ("PASS" if _total == 0 else "FAIL")
	_head += "（" + str(_total) + " 行，分布在 " + str(_filesWith) + " 个文件）"
	_head += "\n　　口径：行首空白（制表符或空格）中出现空格即命中；全文制表符缩进为施工单自检口径。"
	if _total == 0:
		return _head
	failTotal += 1
	return _head + "明细如下：" + _detail


## ⑤ 两大常量源漂移：同名常量比对，同名不同值即失败（结构清单块一6）。
func CheckConstDrift(texts: Dictionary) -> String:
	var _pathA := "Core/define/ConstDefine.gd"
	var _pathB := "Adventure/AdventureModelDefine.gd"
	var _linesA: PackedStringArray = texts.get(_pathA, PackedStringArray())
	var _linesB: PackedStringArray = texts.get(_pathB, PackedStringArray())
	if _linesA.is_empty() or _linesB.is_empty():
		failTotal += 1
		return "⑤ 两大常量源漂移：FAIL（找不到 " + _pathA + " 或 " + _pathB + "，无法比对）"
	var _defsA := ParseConsts(_linesA)
	var _defsB := ParseConsts(_linesB)
	var _drift := 0
	var _sameCount := 0
	var _detail := ""
	for _cname in _defsA:
		if not _defsB.has(_cname):
			continue
		var _va: String = _defsA[_cname]
		var _vb: String = _defsB[_cname]
		if _va == _vb:
			_sameCount += 1
		else:
			_drift += 1
		_detail += "\n　　· " + _cname + "：" + ("同名同值" if _va == _vb else "同名不同值")
		_detail += "｜ConstDefine=" + Clip(_va) + "｜AdventureModelDefine=" + Clip(_vb)
	var _head := "⑤ 两大常量源漂移：" + ("PASS" if _drift == 0 else "FAIL")
	_head += "（ConstDefine " + str(_defsA.size()) + " 个，AdventureModelDefine " + str(_defsB.size()) + " 个；同名 " + str(_sameCount + _drift) + "，其中不同值 " + str(_drift) + "）"
	_head += "\n　　口径：同名即漂移风险列入明细；同名不同值即失败（结构清单块一6：跨边界字段只许 ConstDefine 一份）。"
	if _detail == "":
		_head += "\n　　两源无同名常量。"
	if _drift > 0:
		failTotal += 1
	return _head + _detail


## 解析一个词表件里的全部常量：名字 -> 值文本（跨行自动续到括号闭合）。
func ParseConsts(lines: PackedStringArray) -> Dictionary:
	var _out := {}
	var _i := 0
	while _i < lines.size():
		var _stripped := lines[_i].strip_edges()
		var _m := constDeclRegex.search(_stripped)
		if _m == null:
			_i += 1
			continue
		var _value := ValueAfterAssign(_stripped)
		var _balance := BracketBalance(_value)
		var _j := _i + 1
		while _balance > 0 and _j < lines.size():
			var _cont := lines[_j].strip_edges()
			_value += " " + _cont
			_balance += BracketBalance(_cont)
			_j += 1
		_out[_m.get_string(1)] = _value
		_i = _j
	return _out


## 取赋值符号之后的值文本。
func ValueAfterAssign(text: String) -> String:
	var _assign := text.find(":=")
	var _eq := text.find("=")
	var _cut := -1
	if _assign != -1 and (_eq == -1 or _assign < _eq):
		_cut = _assign + 2
	elif _eq != -1:
		_cut = _eq + 1
	if _cut == -1:
		return ""
	return text.substr(_cut).strip_edges()


## 括号配平计数：()，[]，{}；字符串字面量内不计，支持反斜杠转义。
func BracketBalance(text: String) -> int:
	var _n := 0
	var _inStr := false
	var _j := 0
	while _j < text.length():
		var _ch := text[_j]
		if _inStr:
			if _ch == "\\":
				_j += 1
			elif _ch == "\"":
				_inStr = false
		else:
			if _ch == "\"":
				_inStr = true
			elif _ch == "(" or _ch == "[" or _ch == "{":
				_n += 1
			elif _ch == ")" or _ch == "]" or _ch == "}":
				_n -= 1
		_j += 1
	return _n


## ⑥ 单文件超长告警：超过阈值即列出并判失败（派发单指定 3000 行）。
func CheckOverlong(files: Array[String], texts: Dictionary) -> String:
	var _over := 0
	var _maxName := ""
	var _maxLines := 0
	var _detail := ""
	for _rel in files:
		var _n: int = (texts[_rel] as PackedStringArray).size()
		if _n > _maxLines:
			_maxLines = _n
			_maxName = _rel
		if _n > MAX_FILE_LINES:
			_over += 1
			_detail += "
　　· " + _rel + "：" + str(_n) + " 行"
	var _head := "⑥ 单文件超长告警：" + ("PASS" if _over == 0 else "FAIL")
	_head += "（超 " + str(MAX_FILE_LINES) + " 行的文件 " + str(_over) + " 个）"
	_head += "
　　口径：单文件超 3000 行即告警列出（派发单指定，WorldView 瘦身验收线）。当前最大：" + _maxName + " " + str(_maxLines) + " 行。"
	if _over > 0:
		failTotal += 1
	return _head + _detail


## 相对路径首段是否属于指定顶层目录集合。
func InTopDirs(rel: String, names: Array[String]) -> bool:
	return names.has(rel.get_slice("/", 0))


## 整行注释判定：去左空白后以井号开头。
func IsComment(line: String) -> bool:
	return line.strip_edges(true, false).begins_with("#")


## 统计子串出现次数（不重叠）。
func CountHits(hay: String, needle: String) -> int:
	var _n := 0
	var _pos := hay.find(needle)
	while _pos != -1:
		_n += 1
		_pos = hay.find(needle, _pos + needle.length())
	return _n


## 行首空白里是否出现空格（含制表符后混空格）。
func HasSpaceIndent(line: String) -> bool:
	for _j in line.length():
		var _ch := line[_j]
		if _ch == "\t":
			continue
		if _ch == " ":
			return true
		return false
	return false


## 明细截断，避免单行刷屏。
func Clip(text: String) -> String:
	return text if text.length() <= 96 else text.substr(0, 96) + "…"
