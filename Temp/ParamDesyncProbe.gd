extends SceneTree

func _initialize() -> void:
	var _music = load("res://Assets/Scripts/Adventure/MusicRegionLayer.gd").new()
	_music.ConfigureRegions([{"name": "a", "music": "m.mp3", "x": 1.0, "y": 2.0, "radius": 5.0}])
	print("PD music regions=", _music.regions.size())

	var _speech = load("res://Assets/Scripts/Adventure/NpcSpeech.gd").new()
	_speech.Setup({}, {"lines": 1}, Callable())
	print("PD speech data=", _speech.data)

	var _gw = load("res://Assets/Scripts/Adventure/interactions/InteractionGateway.gd").new()
	_gw.SetMode("queued")
	print("PD gateway mode=", _gw.Mode())

	var _bird = load("res://Assets/Scripts/Adventure/BirdFlyFx.gd").new()
	root.add_child(_bird)
	_bird.StartAt(Vector2(10, 10), 1.0)
	_bird.HoldAltitude(50.0, 1.0)
	print("PD bird alt=", _bird.alt, " position=", _bird.position)
	quit()
