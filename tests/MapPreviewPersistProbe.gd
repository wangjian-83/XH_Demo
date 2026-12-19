extends Node

## 地图编辑器拆分探针：游戏只拿纯参数模板，编辑器预览数据单独放 EditorPreview 并走映射表.
## 1) 全部导出预设排除 EditorPreview 目录.
## 2) TemplateDoc 剔除 tiles/objects/starts/zones/counts/digCells, 只留参数.
## 3) PersistPreview / LoadPreviewFor / RemovePreview 经 EditorPreview/index.json 映射读写, 模板签名不符不认领.
## 只读写 EditorPreview 里的临时条目, 不改任何地图存档.
## 运行: Godot --headless --path . res://tests/MapPreviewPersistProbe.tscn

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const PANEL_SCENE := "res://Addons/RandomMapEditor/MapEditorPanel.tscn"
const EXPORT_PRESETS := "res://export_presets.cfg"
const PREVIEW_DIR := "res://EditorPreview"
const PREVIEW_INDEX := "res://EditorPreview/index.json"
const TEMP_TEMPLATE := "res://Assets/Resources/MapData/__probe_preview_tmp.json"

var passCount := 0
var fail := 0


func Check(cond: bool, label: String) -> void:
	if cond:
		passCount += 1
		print("PASS ", label)
	else:
		fail += 1
		printerr("FAIL ", label)


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	CheckExportExcludesPreview()
	await CheckTemplateAndMapping()
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func CheckExportExcludesPreview() -> void:
	var _text := FileAccess.get_file_as_string(EXPORT_PRESETS)
	var _lines := _text.split("\n")
	var _filterCount := 0
	var _allExcluded := true
	for _line in _lines:
		if _line.begins_with("exclude_filter="):
			_filterCount += 1
			if not _line.contains("EditorPreview/*"):
				_allExcluded = false
	Check(_filterCount > 0 and _allExcluded, "全部导出预设排除 EditorPreview/*（%d 个）" % _filterCount)


func CheckTemplateAndMapping() -> void:
	# 备份现有映射表, 跑完恢复, 不碰真实预览记录.
	var _hadIndex := FileAccess.file_exists(PREVIEW_INDEX)
	var _backupIndex := FileAccess.get_file_as_string(PREVIEW_INDEX) if _hadIndex else ""
	var _packed := load(PANEL_SCENE) as PackedScene
	var _panel: Node = _packed.instantiate()
	add_child(_panel)
	await get_tree().process_frame
	# 1) 纯参数模板只留参数.
	var _doc: Dictionary = {
		"id": "map_probe", "name": "探测图", "version": 1,
		"width": 32, "height": 32, "players": 1, "seed": 7,
		"options": {"water": 0.2},
		"tiles": [[0, 0], [0, 0]], "objects": [], "starts": [], "zones": [], "counts": [4], "digCells": [],
	}
	_panel.set("map", _doc)
	var _tpl: Dictionary = _panel.call("TemplateDoc")
	Check(not _tpl.has("tiles") and not _tpl.has("objects") and not _tpl.has("digCells")
		and not _tpl.has("zones") and not _tpl.has("counts") and not _tpl.has("starts"),
		"TemplateDoc 剔除全部生成数据块")
	Check(int(_tpl.get("width", 0)) == 32 and (_tpl.get("options", {}) as Dictionary).has("water"),
		"TemplateDoc 保留纯参数")
	# 2) 预览文件落在 EditorPreview 目录, 不进 MapData.
	var _previewPath: String = _panel.call("PreviewPathFor", TEMP_TEMPLATE)
	Check(_previewPath.begins_with("res://EditorPreview/") and _previewPath.ends_with(".preview.json"),
		"预览文件位于 EditorPreview 目录（%s）" % _previewPath)
	Check(not _previewPath.begins_with("res://Assets/"), "预览文件不放在 Assets/MapData 下")
	# 3) 写入预览 + 映射表, 回读拿到生成数据.
	var _sig: String = _panel.call("TemplateSignature", _tpl)
	_panel.set("previewSignature", _sig)
	Check(bool(_panel.call("PersistPreview", TEMP_TEMPLATE, _tpl)), "PersistPreview 写入预览记录")
	Check(FileAccess.file_exists(_previewPath), "预览文件已生成")
	var _index: Dictionary = _panel.call("LoadPreviewIndex")
	var _entry: Dictionary = _index.get(TEMP_TEMPLATE, {})
	Check(str(_entry.get("previewPath", "")) == _previewPath and str(_entry.get("templateHash", "")) == _sig,
		"映射表登记模板路径到预览文件与签名")
	var _back: Dictionary = _panel.call("LoadPreviewFor", TEMP_TEMPLATE, _tpl)
	Check(not _back.is_empty() and (_back.get("tiles", []) as Array).size() == 2,
		"LoadPreviewFor 按映射表回读预览地形")
	# 4) 模板参数变了, 旧预览不再被认领.
	var _changed: Dictionary = _tpl.duplicate(true)
	_changed["seed"] = 8
	Check((_panel.call("LoadPreviewFor", TEMP_TEMPLATE, _changed) as Dictionary).is_empty(),
		"模板签名不一致时忽略旧预览")
	# 5) 内存预览签名对不上新参数时, PersistPreview 拒绝并清旧记录.
	_panel.set("map", _changed)
	Check(not bool(_panel.call("PersistPreview", TEMP_TEMPLATE, _changed)),
		"参数变了未重新生成时 PersistPreview 拒绝")
	Check(not FileAccess.file_exists(_previewPath), "失配后旧预览文件被移除")
	Check(not (_panel.call("LoadPreviewIndex") as Dictionary).has(TEMP_TEMPLATE), "失配后映射表条目被移除")
	_panel.queue_free()
	await get_tree().process_frame
	# 恢复现场.
	if _hadIndex:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PREVIEW_DIR))
		var _file := FileAccess.open(PREVIEW_INDEX, FileAccess.WRITE)
		_file.store_string(_backupIndex)
		_file.close()
	else:
		if FileAccess.file_exists(PREVIEW_INDEX):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(PREVIEW_INDEX))
		var _dirPath := ProjectSettings.globalize_path(PREVIEW_DIR)
		if DirAccess.dir_exists_absolute(_dirPath) and DirAccess.get_files_at(_dirPath).is_empty():
			DirAccess.remove_absolute(_dirPath)
