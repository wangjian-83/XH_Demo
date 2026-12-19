extends Node

const worldLogic := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const npcView := preload("res://Assets/Scripts/Adventure/WorldNpcView.gd")

class TestFog extends RefCounted:
	var explored := true

	func RevealRadius() -> int:
		return 6

	func IsExplored(_cell: Vector2i) -> bool:
		return explored

var failures := 0


func checkResult(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _ready() -> void:
	var center := Vector2i(20, 20)
	var tile := Vector2(176, 88)
	var revealed := worldLogic.RevealCells(center, 6, {}, 50, 50, tile)
	var matches := true
	for y in range(10, 31):
		for x in range(10, 31):
			var cell := Vector2i(x, y)
			if worldLogic.isInCurrentSight(center, cell, 6, tile) != revealed.has(cell):
				matches = false
	checkResult(matches, "sight matches fog projection")
	var clip := Control.new()
	add_child(clip)
	clip.size = Vector2(500, 500)
	var token := Control.new()
	clip.add_child(token)
	token.position = Vector2(100, 100)
	token.size = Vector2(150, 176)
	var fog := TestFog.new()
	var view = npcView.new()
	add_child(view)
	view.Setup({
		"get__fog_layer": func(): return fog,
		"getMapClip": func(): return clip,
		"get__hero_cell": func(): return center,
	})
	view.NpcUnits["npc"] = {"token": token, "cell": center}
	checkResult(view.isNpcInPlayerSight("npc"), "near visible npc allowed")
	view.NpcUnits["npc"]["cell"] = Vector2i(35, 35)
	checkResult(view.isNpcInPlayerSight("npc"), "screen position controls chat range")
	view.NpcUnits["npc"]["cell"] = center
	fog.explored = false
	checkResult(view.isNpcInPlayerSight("npc"), "fog radius does not filter screen chat")
	fog.explored = true
	token.position = Vector2(600, 100)
	checkResult(not view.isNpcInPlayerSight("npc"), "offscreen npc excluded")
	token.position = Vector2(480, 100)
	checkResult(view.isNpcInPlayerSight("npc"), "partially visible npc included")
	token.position = Vector2(100, 100)
	view.NpcUnits["npc"]["hidden"] = true
	checkResult(not view.isNpcInPlayerSight("npc"), "hidden npc excluded")
	get_tree().quit(1 if failures else 0)
