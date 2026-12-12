extends Node

## 地图内存分项微探针：不开世界，只按尺寸造同款数据结构，量每项占用。
## 对象：tiles(Array[Array[int]]) / 地表 RGBA8 Image / 同尺寸 ImageTexture /
##       迷雾 RGBA8 Image / AStarGrid2D。窗口模式跑（贴图显存才有值）。
## 输出：tests/mapMemParts.json + 控制台 PARTS 行。

const SIZES := [64, 128, 256, 512, 1024]
const MON := 1048576.0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _rows: Array = []
	for _size in SIZES:
		await get_tree().process_frame
		var _base := StaticMb()
		var _texBase := TexMb()

		var _t0 := Time.get_ticks_usec()
		var _tiles: Array = []
		for _y in range(_size):
			var _row: Array = []
			_row.resize(_size)
			_row.fill(0)
			_tiles.append(_row)
		var _tilesMs := float(Time.get_ticks_usec() - _t0) / 1000.0
		var _afterTiles := StaticMb()

		_t0 = Time.get_ticks_usec()
		var _image := Image.create(_size, _size, false, Image.FORMAT_RGBA8)
		_image.fill(Color(0, 0, 0, 1))
		var _imageMs := float(Time.get_ticks_usec() - _t0) / 1000.0
		var _afterImage := StaticMb()

		_t0 = Time.get_ticks_usec()
		var _texture := ImageTexture.create_from_image(_image)
		var _texMs := float(Time.get_ticks_usec() - _t0) / 1000.0
		var _afterTexStatic := StaticMb()
		var _afterTex := TexMb()

		_t0 = Time.get_ticks_usec()
		var _grid := AStarGrid2D.new()
		_grid.region = Rect2i(0, 0, _size, _size)
		_grid.cell_size = Vector2(1, 1)
		_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		_grid.update()
		var _gridMs := float(Time.get_ticks_usec() - _t0) / 1000.0
		var _afterGrid := StaticMb()

		var _res := {
			"size": _size,
			"cells": _size * _size,
			"tilesMb": _afterTiles - _base,
			"imageMb": _afterImage - _afterTiles,
			"textureStaticMb": _afterTexStatic - _afterImage,
			"textureVramMb": _afterTex - _texBase,
			"gridMb": _afterGrid - _afterTexStatic,
			"tilesMs": _tilesMs, "imageMs": _imageMs, "textureMs": _texMs, "gridMs": _gridMs,
			"tilesMsPerCell": _tilesMs * 1000.0 / float(_size * _size),
			"gridMsPerCell": _gridMs * 1000.0 / float(_size * _size),
		}
		_res["mapPartsTotalMb"] = float(_res["tilesMb"]) + float(_res["imageMb"]) \
			+ float(_res["gridMb"]) + float(_res["textureVramMb"])
		_rows.append(_res)
		print("PARTS %d tiles=%.2fMB image=%.2fMB tex_vram=%.2fMB grid=%.2fMB sum=%.2fMB (tiles %.0fms grid %.0fms)" % [
			_size, _res["tilesMb"], _res["imageMb"], _res["textureVramMb"], _res["gridMb"],
			_res["mapPartsTotalMb"], _tilesMs, _gridMs])

		# 释放并等一帧，避免下一档把上一档算进去。
		_tiles = []
		_image = null
		_texture = null
		_grid = null
		await get_tree().process_frame
		await get_tree().process_frame

	var _file := FileAccess.open("res://tests/mapMemParts.json", FileAccess.WRITE)
	if _file != null:
		_file.store_string(JSON.stringify(_rows, "\t"))
		_file.close()
	print("PARTS DONE")
	get_tree().quit(0)


func StaticMb() -> float:
	return Performance.get_monitor(Performance.MEMORY_STATIC) / MON


func TexMb() -> float:
	return Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / MON
