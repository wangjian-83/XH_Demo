extends Node

## 一次性探针：打印世界物件流式件登记的全部贴图路径，逐条标扩展名。


var view: Node = null
var frames := 0
var started := false


func _ready() -> void:
	if not await Kernel.Boot():
		print("PROBE boot failed")
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	view = _packed.instantiate()
	add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		if frames > 20000:
			print("PROBE timeout")
			get_tree().quit(1)
		return
	started = true
	await get_tree().create_timer(1.5).timeout
	var _stream: Node = view.get("loader").get("objectStream")
	var _paths: Dictionary = _stream.get("texturePaths")
	var _keys := _paths.keys()
	_keys.sort()
	var _nonWebp := 0
	print("TEXLIST total=%d" % _keys.size())
	for _k in _keys:
		var _path := str(_k)
		var _ext := _path.get_extension().to_lower()
		if _ext != "webp":
			_nonWebp += 1
		print("  %-6s %s" % [_ext, _path.replace("art/", "")])
	print("TEXLIST non_webp=%d" % _nonWebp)
	# 世界里的怪物按对象类型统计一下
	var _specs: Dictionary = _stream.call("Specs")
	var _byKind: Dictionary = {}
	for _key in _specs:
		var _s: Variant = _specs[_key]
		var _items: Array = [_s] if _s is Dictionary else (_s if _s is Array else [])
		for _item in _items:
			if not (_item is Dictionary):
				continue
			var _spec: Dictionary = _item
			var _tpe := str(_spec.get("type", ""))
			var _pth := str(_spec.get("path", ""))
			if _tpe == "monster" or _pth.contains("/units/"):
				var _tag := _pth.replace("art/units/", "")
				_byKind[_tag] = int(_byKind.get(_tag, 0)) + 1
	print("MONSTER 世界怪物贴图分布=%s" % str(_byKind))
	get_tree().quit(0)
