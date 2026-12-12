extends SceneTree

const WEATHER := preload("res://Assets/Scripts/Adventure/WeatherLayer.gd")
const DISASTER := preload("res://Assets/Scripts/Adventure/DisasterLayer.gd")

var passCount := 0
var fail := 0

func Ok(cond: bool, name: String) -> void:
    if cond:
        passCount += 1
        print("PASS ", name)
    else:
        fail += 1
        print("FAIL ", name)

func _initialize() -> void:
    print("=== 11I runtime probe ===")
    var _textures: Array = WEATHER.CLOUD_TEXTURES
    Ok(_textures.size() == 12, "cloud texture count")
    var _allLoaded := true
    for _tex in _textures:
        if _tex == null:
            _allLoaded = false
    Ok(_allLoaded, "cloud textures loaded after rename")

    # 天灾字典键：从源码文本验证新键存在、旧键消失（字典构造在私有流程里，不易直接调）
    var _src := ""
    var _f := FileAccess.open("res://Assets/Scripts/Adventure/DisasterLayer.gd", FileAccess.READ)
    if _f != null:
        _src = _f.get_as_text()
        _f.close()
    for _newkey in ["bobAmp", "bobFreq", "landCell", "landOffset", "landScale", "landRotation", "orbitCenter", "untilHour"]:
        Ok(_src.find('"' + _newkey + '"') >= 0, "disaster key " + _newkey)
    for _oldkey in ["bobAmp", "bobFreq", "landCell", "landOffset", "landScale", "landRotation", "orbitCenter", "untilHour"]:
        Ok(_src.find('"' + _oldkey + '"') < 0, "old key gone " + _oldkey)

    print("RESULT ", passCount, " passed ", fail, " failed")
    quit(1 if fail > 0 else 0)
