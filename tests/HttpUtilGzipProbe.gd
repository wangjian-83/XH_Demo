extends Node

# HttpUtil gzip 协商与请求体压缩探针 .
# 跑法 :
#   Godot --headless --path . res://tests/HttpUtilGzipProbe.tscn

# 通过计数 .
var passCount := 0
# 失败计数 .
var fail := 0


func _ready() -> void:
	Check("desktopAcceptTrue", HttpUtil.ShouldAcceptGzipFor(false, "desktop", false))
	Check("mobileAcceptTrue", HttpUtil.ShouldAcceptGzipFor(false, "android", false))
	Check("douyinWebAcceptFalse", not HttpUtil.ShouldAcceptGzipFor(true, "douyin", false))
	Check("douyinWebCaseInsensitiveFalse", not HttpUtil.ShouldAcceptGzipFor(true, " DouYin ", true))
	Check("ttNodeWebAcceptFalse", not HttpUtil.ShouldAcceptGzipFor(true, "web", true))
	Check("plainWebAcceptTrue", HttpUtil.ShouldAcceptGzipFor(true, "web", false))
	Check("overrideFalseWins", not HttpUtil.ShouldAcceptGzipFor(false, "desktop", false, false))
	Check("overrideTrueWins", HttpUtil.ShouldAcceptGzipFor(true, "douyin", true, true))

	var _req := HttpUtil.NewRequest(10.0)
	Check("newRequestAcceptGzipTrue", _req.accept_gzip)
	_req.free()

	var _small := HttpUtil.PrepareBodyForSend("{\"ok\":true}", true)
	Check("smallBodyNotCompressed", not bool(_small["compressed"]))

	var _items: Array = []
	for _i in range(200):
		_items.append({"id": "item_%d" % (_i % 16), "qty": _i % 9})
	var _bigBody := JSON.stringify({
		"schemaVersion": 1,
		"saveRev": 0,
		"data": {
			"profile": {"name": "领主", "level": 18},
			"inventory": _items,
			"blob": "abcd1234".repeat(400),
		},
	})
	var _big: Dictionary = HttpUtil.PrepareBodyForSend(_bigBody, true)
	var _bytes: PackedByteArray = _big["bytes"]
	var _rawBytes := int(_big["rawBytes"])
	var _wireBytes := int(_big["wireBytes"])
	Check("bigBodyRawOver4K", _rawBytes > 4096)
	Check("bigBodyCompressed", bool(_big["compressed"]) and _wireBytes * 4 < _rawBytes and _wireBytes == _bytes.size())
	var _restored := _bytes.decompress_dynamic(_rawBytes + 1024, FileAccess.COMPRESSION_GZIP).get_string_from_utf8()
	Check("bigBodyRoundtripExact", _restored == _bigBody)

	var _noGzip := HttpUtil.PrepareBodyForSend(_bigBody, false)
	Check("allowGzipFalseNotCompressed", not bool(_noGzip["compressed"]) and int(_noGzip["wireBytes"]) == _rawBytes)

	print("[HTTP_GZIP] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func Check(label: String, ok: bool) -> void:
	print("CHECK ", label, "=", ok)
	if ok:
		passCount += 1
	else:
		fail += 1
