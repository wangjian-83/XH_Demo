extends SceneTree

func _init() -> void:
	var _args: PackedStringArray = OS.get_cmdline_user_args()
	if _args.size() < 2:
		print("usage: src dst")
		quit(1)
		return
	var _file := FileAccess.open_encrypted_with_pass(_args[0], FileAccess.READ, "XunHuanGD.world_cache.v1")
	if _file == null:
		print("open failed err=", FileAccess.get_open_error())
		quit(2)
		return
	var _len := _file.get_length()
	var _bytes := _file.get_buffer(_len)
	_file.close()
	var _out := FileAccess.open(_args[1], FileAccess.WRITE)
	_out.store_buffer(_bytes)
	_out.close()
	print("decrypted bytes=", _bytes.size())
	quit(0)
