extends Node

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")

func _ready() -> void:
	Run.call_deferred()

func Run() -> void:
	for _side in [64, 128, 256, 512]:
		for _water in [0.15, 0.27, 0.40]:
			var _opts := {"width": _side, "height": _side, "players": 1, "seed": 20261129,
				"water": _water, "rock": 0.08, "forest": 0.16, "sea": 0.02,
				"zoneLandCells": 10000, "contentMode": "random", "monsterBase": 0}
			var _t0 := Time.get_ticks_msec()
			var _job: Variant = GEN.CreateJob(_opts)
			while not bool(_job.Done):
				_job.Step()
			var _ms := Time.get_ticks_msec() - _t0
			var _m: Dictionary = _job.Map if _job.Map is Dictionary else {}
			var _tiles: Array = _m.get("tiles", [])
			var _w := 0
			var _total := 0
			for _row in _tiles:
				for _t in (_row as Array):
					_total += 1
					if int(_t) == 3: _w += 1
			print("W %dx%d 设%.0f%% ms=%d 水=%.1f%%" % [_side, _side, _water*100.0, _ms, 100.0*float(_w)/float(maxi(1,_total))])
	get_tree().quit(0)
