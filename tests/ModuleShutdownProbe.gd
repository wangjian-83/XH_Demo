extends Node

## 11.1 逐模块关停探针：本档关谁由命令行传 --disable-modules=<id>（Kernel 解析同一参数）。
## 断言三件事：boot 完成；被关模块与其下游连坐链全部不在 active_modules()；
## 其余模块照常激活，进程不崩。全绿输出 PROBE ok，驱动脚本逐档跑。
## data 在 ModuleCatalog 标 required，驱动不关它。

func _ready() -> void:
	var _disableArg := ""
	for _arg in OS.get_cmdline_user_args():
		var _text := str(_arg)
		if _text.begins_with("--disable-modules="):
			_disableArg = _text.trim_prefix("--disable-modules=").strip_edges()
	var _disabledIds: Array = []
	if _disableArg != "":
		for _id in _disableArg.split(",", false):
			_disabledIds.append(_id.strip_edges())

	var _problems: Array[String] = []
	var _bootOk: bool = await Kernel.Boot()
	if not _bootOk:
		_problems.append("Kernel.boot 返回 false")

	var _activeSet := {}
	for _id in Kernel.ActiveModules():
		_activeSet[str(_id)] = true
	var _expected := ExpectedActive(_disabledIds)

	var _skipped: Array[String] = []
	for _id in ModuleCatalog.AllIds():
		if not _expected.has(_id):
			_skipped.append(_id)

	for _id in _disabledIds:
		if _activeSet.has(_id):
			_problems.append("被关模块 %s 仍在 active" % _id)
	for _id in _expected:
		if not _activeSet.has(_id):
			_problems.append("预期激活的 %s 不在 active" % _id)
	for _id in _expected:
		if _activeSet.has(_id) and not _expected.has(_id):
			_problems.append("预期跳过的 %s 却激活了" % _id)

	print("PROBE disable=%s skipped_chain=%s active=%d/9" % [
		_disableArg if _disableArg != "" else "(baseline)",
		",".join(_skipped) if not _skipped.is_empty() else "(none)",
		_activeSet.size()])
	if _problems.is_empty():
		print("PROBE ok")
	else:
		for _p in _problems:
			print("PROBE FAIL: " + _p)
	get_tree().quit(0 if _problems.is_empty() else 1)


## 复算 Kernel 的拓扑结果：从全体 id 出发，任何 deps 缺一即连锁跳过（不动点迭代）。
func ExpectedActive(disabledIds: Array) -> Dictionary:
	var _catalog := ModuleCatalog.MODULES
	var _active := {}
	for _id in _catalog.keys():
		if not disabledIds.has(_id):
			_active[_id] = true
	var _changed := true
	while _changed:
		_changed = false
		for _id in _active.keys():
			for _dep in _catalog[_id].get("deps", []):
				if not _active.has(str(_dep)):
					_active.erase(_id)
					_changed = true
					break
	return _active
