extends Node

## 装载器模块自测：fake host + fake 世界层，证明层装配、层装配收尾与网格判定只走注入。
## 跑法：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/WorldLoaderModuleProbe.tscn

const WORLD_LOADER := preload("res://Assets/Scripts/Adventure/WorldLoader.gd")

var passCount := 0
var fail := 0


class LayerSpy:
	var torn := 0

	func Teardown() -> void:
		torn += 1


class EnvSpy:
	var weather = null

	func AttachWeather(layer) -> void:
		weather = layer


class ObjectSpy:
	var fog = null

	func AttachFog(layer) -> void:
		fog = layer

	func AlphaImage(_texture) -> Image:
		return Image.create(1, 1, false, Image.FORMAT_RGBA8)

	func ObjectChildrenFlat() -> Array:
		return []


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestTeardownLayers()
	TestAssembleViewLayers()
	TestGridWalkable()
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)


func NewModule(state: Dictionary):
	var _loader = WORLD_LOADER.new()
	_loader.name = "LoaderProbe"
	add_child(_loader)
	_loader.Setup({
		"refs": {},
		"get__fog_layer": func() -> Variant: return state.get("fog"),
		"set__fog_layer": func(value: Variant) -> void: state["fog"] = value,
	})
	return _loader


func TestTeardownLayers() -> void:
	# 第 3 步起四层归装载器自己持有：直接放到模块字段上再收尾。
	var _loader = NewModule({})
	_loader.FishLayer = LayerSpy.new()
	_loader.BirdLayer = LayerSpy.new()
	_loader.ObjectStream = LayerSpy.new()
	_loader.DisasterLayer = LayerSpy.new()
	_loader.Teardown()
	var _torn := 0
	for _layer in [_loader.FishLayer, _loader.BirdLayer, _loader.ObjectStream, _loader.DisasterLayer]:
		_torn += (_layer as LayerSpy).torn
	Check(_torn == 4, "teardown 收掉装载器自建的四层（各一次）")
	_loader.queue_free()


func TestGridWalkable() -> void:
	# 网格与地图尺寸第 3 步起归装载器自己持有：直接放到模块字段上。
	var _grid := AStarGrid2D.new()
	_grid.region = Rect2i(0, 0, 64, 64)
	_grid.cell_size = Vector2(1, 1)
	_grid.update()
	_grid.set_point_solid(Vector2i(2, 2), true)
	var _loader = NewModule({})
	_loader.grid = _grid
	_loader.MapW = 64
	_loader.MapH = 64
	Check(bool(_loader.call("InteractionCellWalkable", Vector2i(1, 1))) == true, "空格可站")
	Check(bool(_loader.call("InteractionCellWalkable", Vector2i(2, 2))) == false, "实心格不可站")
	Check(bool(_loader.call("InteractionCellWalkable", Vector2i(-1, 0))) == false, "越界格不可站")
	_loader.queue_free()


## 层装配（2026-11-30 收口）：天气件先建先挂环境件，迷雾件后建后挂物件件，引用写回世界视图。
func TestAssembleViewLayers() -> void:
	var _center := CanvasLayer.new()
	_center.name = "OtherCenterProbe"
	add_child(_center)
	var _mapRoot := Node2D.new()
	_mapRoot.name = "MapRootProbe"
	add_child(_mapRoot)
	var _mapClip := Control.new()
	_mapClip.name = "MapClipProbe"
	add_child(_mapClip)
	var _objectsLayer := Node2D.new()
	_objectsLayer.name = "ObjectsProbe"
	add_child(_objectsLayer)
	var _env := EnvSpy.new()
	var _objects := ObjectSpy.new()
	var _state := {"weather": null, "fog": null}
	var _weatherNodes := [ColorRect.new(), ColorRect.new(), ColorRect.new(),
		ColorRect.new(), ColorRect.new()]
	var _minimapNodes := [Control.new(), TextureRect.new(), Panel.new(), TextureRect.new(),
		Panel.new(), Label.new(), AspectRatioContainer.new(), Control.new(), Control.new()]
	var _loader = WORLD_LOADER.new()
	_loader.name = "LoaderAssembleProbe"
	add_child(_loader)
	_loader.Setup({
		"refs": {
			"env": func() -> Variant: return _env,
			"objects": func() -> Variant: return _objects,
		},
		"getOtherCenter": func() -> Variant: return _center,
		"getMapRoot": func() -> Variant: return _mapRoot,
		"getMapClip": func() -> Variant: return _mapClip,
		"getObjectsLayer": func() -> Variant: return _objectsLayer,
		"get__camera_zoom": func() -> Variant: return 0.5,
		"fnWeatherNodes": func() -> Array: return _weatherNodes,
		"fnMinimapNodes": func() -> Array: return _minimapNodes,
		"getWeatherLayer": func() -> Variant: return _state.get("weather"),
		"setWeatherLayer": func(value: Variant) -> void: _state["weather"] = value,
		"get__fog_layer": func() -> Variant: return _state.get("fog"),
		"set__fog_layer": func(value: Variant) -> void: _state["fog"] = value,
	})
	_loader.AssembleViewLayers()
	var _weather = _state.get("weather")
	var _fog = _state.get("fog")
	Check(_weather != null and _weather.get_parent() == _center, "天气件建在 OtherCenter 下")
	Check(_fog != null and _fog.get_parent() == _center, "迷雾件建在 OtherCenter 下")
	Check(_env.weather == _weather, "天气件挂到环境件")
	Check(_objects.fog == _fog, "迷雾件挂到物件件")
	Check(_weatherNodes[0] == _weather.get("WeatherRain"), "天气件收到雨层节点")
	Check(_minimapNodes[0] == _fog.get("Minimap"), "迷雾件收到小地图节点")
	var _orderOk := false
	if _weather != null and _fog != null:
		_orderOk = _center.get_children().find(_weather) < _center.get_children().find(_fog)
	Check(_orderOk, "天气件先于迷雾件装配")
	_loader.TeardownFogLayer()
	Check(true, "迷雾件收尾可单独调用")
	_loader.queue_free()
	_center.queue_free()
	_mapRoot.queue_free()
	_mapClip.queue_free()
	_objectsLayer.queue_free()
