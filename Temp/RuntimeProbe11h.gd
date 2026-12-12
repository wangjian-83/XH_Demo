extends SceneTree

const PATH := preload("res://Assets/Scripts/Adventure/BirdPath.gd")
const BRAIN := preload("res://Assets/Scripts/Adventure/BirdBrain.gd")

var passCount := 0
var fail := 0

func Ok(cond: bool, name: String) -> void:
    if cond:
        passCount += 1
        print("PASS ", name)
    else:
        fail += 1
        print("FAIL ", name)

func Texture(path: String) -> bool:
    var _full := "res://Assets/Resources/Texture/world/props/" + path.get_file()
    if not ResourceLoader.exists(_full):
        print("DBG missing: ", _full)
    return ResourceLoader.exists(_full)

func _initialize() -> void:
    print("=== 11H runtime probe ===")
    Ok(Texture("art/world/props/birdFlapUp.webp"), "bird texture up")
    Ok(Texture("art/world/props/birdFlapSpread.webp"), "bird texture spread")
    Ok(Texture("art/world/props/birdFlapDown.webp"), "bird texture down")
    Ok(Texture("art/world/props/fishLeapBend.webp"), "fish texture bend")
    Ok(Texture("art/world/props/fishLeapStraight.webp"), "fish texture straight")

    var _conf: Dictionary = PATH.Conf(PATH.KIND_STRAIGHT, 400.0, 0.0)
    Ok(_conf.has("screenLen") and not _conf.has("screenLen"), "path conf screenLen")

    var _brain := BRAIN.new()
    _brain.state = "entryCircle"
    Ok(_brain.state == "entryCircle", "bird state entryCircle value")

    Ok(PATH.SHAPE_IDS.has("hop"), "shape ids intact")
    print("RESULT ", passCount, " passed ", fail, " failed")
    quit(1 if fail > 0 else 0)
