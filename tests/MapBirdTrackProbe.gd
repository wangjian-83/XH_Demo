extends SceneTree
## 地图面板「自定义飞行轨迹」：存盘/读盘往返 + 列表刷新 + 区块在飞鸟段里。
func _initialize() -> void:
	Run()

func Run() -> void:
	var _scene: PackedScene = load("res://Addons/RandomMapEditor/MapEditorPanel.tscn")
	var _panel: Control = _scene.instantiate() as Control
	root.add_child(_panel)
	for _i in range(3):
		await process_frame
	var _track := {"mode": "curve", "curve": 0.7, "points": [[-0.1, 0.5], [0.5, 0.2], [1.1, 0.5]]}
	_panel.call("ApplyBird", {"tracks": [_track]})
	var _collected: Dictionary = _panel.call("CollectBird")
	var _tracks: Array = _collected.get("tracks", [])
	print("回读条数=", _tracks.size(), " 第一条第1点=", (_tracks[0]["points"][0] if _tracks.size() > 0 else null))
	var _list := _panel.get("trackList") as ItemList
	print("列表项=", _list.item_count, " 文本=", _list.get_item_text(0) if _list.item_count > 0 else "")
	quit(0)
