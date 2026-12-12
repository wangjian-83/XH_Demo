extends SceneTree

## 性能记账自测：回调 owner 是 RefCounted（战斗服务）时不能报类型错。
## 运行：godot --headless --path <项目> --script res://tests/test_perf_watch_owner.gd

const PERF_WATCH := preload("res://Assets/Scripts/Util/PerfWatch.gd")

var passCount := 0
var fail := 0


func _initialize() -> void:
	print("=== 性能记账 owner 自测 ===")
	var _watch = PERF_WATCH.new()
	# 强制开账：note_callback 需要 _enabled 才会走内部，用量大到过阈值的微秒数。
	_watch.set("_enabled", true)

	var _refOwner := RefOwner.new()
	var _refCb := Callable(_refOwner, "OnEvent")
	Check(TargetTextOk(_watch, "TOPIC", _refCb), "RefCounted owner 不报错")
	var _refText := TargetText(_watch, "TOPIC", _refCb)
	Check(_refText.ends_with(".OnEvent") and _refText.length() > len(".OnEvent"),
		"RefCounted owner 有前缀（实测 %s）" % _refText)

	# 真实场景：独立脚本文件上的方法，应打印脚本文件名而不是裸 RefCounted。
	var _service := FileOwner()
	var _fileCb := Callable(_service, "TargetText")
	var _fileText := TargetText(_watch, "TOPIC", _fileCb)
	Check(_fileText.begins_with("BattleService."),
		"脚本 owner 打印脚本名（实测 %s）" % _fileText)

	var _nodeOwner := Node.new()
	_nodeOwner.name = "NodeOwnerTest"
	var _nodeCb := Callable(_nodeOwner, "get_name")
	Check(TargetText(_watch, "TOPIC", _nodeCb).contains("NodeOwnerTest"), "Node owner 照旧打印节点名")
	_nodeOwner.free()

	var _freedOwner := RefOwner.new()
	var _freedCb := Callable(_freedOwner, "OnEvent")
	_freedOwner = null
	Check(TargetText(_watch, "TOPIC", _freedCb) == "OnEvent", "owner 已释放时只留方法名")

	print("\nRESULT: %d passed, %d failed" % [passCount, fail])
	quit(0 if fail == 0 else 1)


class RefOwner extends RefCounted:
	func OnEvent() -> void:
		pass


## 独立脚本文件上的 RefCounted，验证 real 场景（BattleService 这类）打得出来名字。
func FileOwner() -> Variant:
	var _script := load("res://Assets/Scripts/Battle/BattleService.gd") as GDScript
	return _script.new()


func TargetText(watch, topic: String, cb: Callable) -> String:
	return str(watch.call("TargetText", cb))


## 真调用 note_callback：这才是用户报错的那条路径。
func TargetTextOk(watch, topic: String, cb: Callable) -> bool:
	watch.call("NoteCallback", topic, cb, 5000)
	return true


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)
