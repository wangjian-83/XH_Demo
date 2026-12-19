extends SceneTree

class EmptyStream:
	func CellTokens() -> Dictionary:
		return {}

func _initialize() -> void:
	RunProbe.call_deferred()

func RunProbe() -> void:
	var script: GDScript = load("res://Assets/Scripts/Adventure/DisasterLayer.gd")
	if script == null:
		quit(1)
		return
	var layer = script.new()
	var tiles: Array = []
	var image := Image.create(7, 7, false, Image.FORMAT_RGBA8)
	for y in range(7):
		var row: Array = []
		for x in range(7):
			var terrain: int = 3 if x == 3 else 0
			row.append(terrain)
			image.set_pixel(x, y, Color(float(terrain) / 255.0, 0, 0, 1))
		tiles.append(row)
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, 7, 7)
	grid.update()
	for y in range(7):
		grid.set_point_solid(Vector2i(3, y), true)
	layer.MapW = 7
	layer.MapH = 7
	layer.map = {"tiles": tiles}
	layer.typeImage = image
	layer.typeTexture = ImageTexture.create_from_image(image)
	layer.ObjectStream = EmptyStream.new()
	layer.setHint = func(_message: String): pass
	layer.BindWalkability(grid, [])
	var original := tiles.duplicate(true)
	var revision: int = layer.GridRev
	layer.TriggerDisasterAt(&"thunder", Vector2i(3, 3), 2)
	var ok: bool = tiles == original and layer.GridRev == revision
	var marks: Dictionary = layer.Scorched()
	ok = ok and not marks.is_empty()
	for y in range(7):
		for x in range(7):
			var cell := Vector2i(x, y)
			var pixel := image.get_pixel(x, y)
			ok = ok and grid.is_point_solid(cell) == (x == 3)
			ok = ok and absf(pixel.r - float(original[y][x]) / 255.0) < 0.002
			if x == 3:
				ok = ok and not marks.has(cell) and pixel.g == 0.0
			elif marks.has(cell):
				ok = ok and pixel.g > 0.99
	layer.MarkScorchedCell(Vector2i(0, 0))
	layer.MarkScorchedCell(Vector2i(3, 0))
	ok = ok and marks.has(Vector2i(0, 0)) and not marks.has(Vector2i(3, 0))
	layer.free()
	print("Lightning terrain, water and walkability: ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
