extends Node

## 闸门0.2 探针：只在抖音模拟器运行时里真发 HTTPRequest、真读写 user://，全部 print 取证。


var _bridge_result := ""
var _official_result := ""


func _ready() -> void:
	print("PROBE_START godot=", Engine.get_version_info().string)
	print("PROBE_FEATURE_TT=", OS.has_feature("tt"))
	var tt_node_probe := get_node_or_null("/root/tt")
	print("PROBE_IS_RUN_IN_TT=", tt_node_probe.call("is_run_in_tt") if tt_node_probe != null else "NO_TT_NODE")
	await _http_get()
	await _http_login()
	_file_io()
	await _bridge_login()
	await _official_login()
	print("PROBE_DONE")


func _on_bridge_cb(args: Array) -> void:
	_bridge_result = JSON.stringify(args)


func _bridge_login() -> void:
	if not Engine.has_singleton("JavaScriptBridge"):
		print("PROBE_BRIDGE_NO_SINGLETON")
		return
	var bridge: Object = Engine.get_singleton("JavaScriptBridge")
	var ttobj: Variant = bridge.call("get_interface", "tt")
	print("PROBE_BRIDGE_TT_NULL=", ttobj == null)
	if ttobj == null:
		return
	var cb: Variant = bridge.call("create_callback", Callable(self, "_on_bridge_cb"))
	ttobj.login({"success": cb, "fail": cb})
	var t := get_tree().create_timer(8.0)
	while _bridge_result == "" and t.time_left > 0.0:
		await get_tree().process_frame
	print("PROBE_BRIDGE_RESULT=", _bridge_result if _bridge_result != "" else "TIMEOUT_8s")


func _official_login() -> void:
	var tt_node := get_node_or_null("/root/tt")
	print("PROBE_OFFICIAL_TT_NULL=", tt_node == null)
	if tt_node == null:
		return
	var task: Variant = tt_node.call("login_async")
	if task == null:
		print("PROBE_OFFICIAL_NULL_TASK")
		return
	task.success.connect(func(res: Variant) -> void: _official_result = "SUCCESS:" + str(res))
	task.fail.connect(func(res: Variant) -> void: _official_result = "FAIL:" + str(res))
	task.invoke()
	var t := get_tree().create_timer(8.0)
	while _official_result == "" and t.time_left > 0.0:
		await get_tree().process_frame
	print("PROBE_OFFICIAL_RESULT=", _official_result if _official_result != "" else "TIMEOUT_8s")


func _http_get() -> void:
	var req := HTTPRequest.new()
	req.timeout = 10.0
	add_child(req)
	var err := req.request("http://127.0.0.1:8791/healthz")
	print("PROBE_GET_START err=", err)
	if err != OK:
		req.queue_free()
		return
	var r: Array = await req.request_completed
	print("PROBE_GET_RESULT result=", r[0], " code=", r[1], " body=", (r[3] as PackedByteArray).get_string_from_utf8())
	req.queue_free()


func _http_login() -> void:
	var req := HTTPRequest.new()
	req.timeout = 10.0
	add_child(req)
	var err := req.request("http://127.0.0.1:8791/login", PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST, "{\"code\":\"dev_openid\"}")
	print("PROBE_LOGIN_START err=", err)
	if err != OK:
		req.queue_free()
		return
	var r: Array = await req.request_completed
	print("PROBE_LOGIN_RESULT result=", r[0], " code=", r[1], " body=", (r[3] as PackedByteArray).get_string_from_utf8())
	req.queue_free()


func _file_io() -> void:
	var path := "user://tt_probe.bin"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		print("PROBE_FILE_WRITE_ERR=", FileAccess.get_open_error())
		return
	f.store_buffer(PackedByteArray([1, 2, 3, 4, 5]))
	f.close()
	var g := FileAccess.open(path, FileAccess.READ)
	if g == null:
		print("PROBE_FILE_READ_ERR=", FileAccess.get_open_error())
		return
	var buf := g.get_buffer(5)
	g.close()
	print("PROBE_FILE_OK bytes=", buf.size(), " exists=", FileAccess.file_exists(path))