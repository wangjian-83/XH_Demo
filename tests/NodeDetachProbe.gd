extends Node

## 11.2 逐业务节点摘除探针：--detach=<key> 进世界后把该业务节点从树上摘掉，
## 再跑 60 帧断言：被摘件不在树、其余件都还在、无脚本错误（脚本错误由驱动 grep 收）。
## 全绿输出 PROBE ok。清单与摘除点见 docs/业务节点摘除清单_2026-11-02.md。

const WORLD_PROPS := {
	"weather": "WeatherLayer",
	"fogMinimap": "_fogLayer",
	"objectStream": "objectStream",
	"bird": "birdLayer",
	"fish": "fishLayer",
	"disaster": "disasterLayer",
	"worldEvents": "_worldEvents",
}


func _ready() -> void:
	var _detach := ""
	for _arg in OS.get_cmdline_user_args():
		var _text := str(_arg)
		if _text.begins_with("--detach="):
			_detach = _text.trim_prefix("--detach=").strip_edges()
	if _detach == "":
		print("PROBE usage: --detach=<key>；可用: weather fogMinimap objectStream bird fish disaster worldEvents clockVeil clockDial")
		get_tree().quit(2)
		return

	var _problems: Array[String] = []
	Kernel.Saves.SlotId = "worldSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	var _bootOk: bool = await Kernel.Boot()
	if not _bootOk:
		_problems.append("Kernel.boot 失败")

	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	if _packed == null:
		print("PROBE FAIL: 世界场景不可加载")
		get_tree().quit(1)
		return
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	var _view: Node = _packed.instantiate()
	_host.add_child(_view)
	var _deadline := Time.get_ticks_msec() + 60000
	while not bool(_view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	if not bool(_view.get("loaded")):
		_problems.append("世界加载超时")

	var _target: Node = null
	if WORLD_PROPS.has(_detach):
		_target = _view.get(WORLD_PROPS[_detach]) as Node
		if _target == null:
			_problems.append("装配字段 %s 为空，无件可摘" % WORLD_PROPS[_detach])
		elif not is_instance_valid(_target) or not _target.is_inside_tree():
			_problems.append("装配字段 %s 不在树上" % WORLD_PROPS[_detach])
	elif _detach == "clockVeil":
		_target = get_tree().root.get_node_or_null("Kernel/Mod_clock/VeilLayer")
		if _target == null:
			_problems.append("夜幕层 VeilLayer 不在模块下")
	elif _detach == "clockDial":
		_target = get_tree().root.get_node_or_null("Kernel/Mod_clock/ClockLayer")
		if _target == null:
			_problems.append("表盘层 ClockLayer 不在模块下")
	else:
		print("PROBE FAIL: 未知档 %s" % _detach)
		get_tree().quit(1)
		return

	if _target != null and is_instance_valid(_target):
		var _parent := _target.get_parent()
		if _parent != null:
			_parent.remove_child(_target)
		_target.free()
	await get_tree().process_frame

	if WORLD_PROPS.has(_detach):
		if is_instance_valid(_target):
			_problems.append("被摘件仍存活")
		for _key in WORLD_PROPS:
			if _key == _detach:
				continue
			var _other: Node = _view.get(WORLD_PROPS[_key]) as Node
			if _other == null or not is_instance_valid(_other) or not _other.is_inside_tree():
				_problems.append("摘 %s 后其余件 %s 不在树上" % [_detach, _key])
	else:
		if is_instance_valid(_target):
			_problems.append("被摘时钟层仍存活")
		for _key in WORLD_PROPS:
			var _other: Node = _view.get(WORLD_PROPS[_key]) as Node
			if _other == null or not is_instance_valid(_other) or not _other.is_inside_tree():
				_problems.append("摘时钟层后世界件 %s 不在树上" % _key)

	for _i in 60:
		await get_tree().process_frame

	print("PROBE detach=%s" % _detach)
	if _problems.is_empty():
		print("PROBE ok")
	else:
		for _p in _problems:
			print("PROBE FAIL: " + _p)
	get_tree().quit(0 if _problems.is_empty() else 1)
