extends SceneTree

const MODEL := preload("res://Assets/Scripts/Adventure/sim/WorldSimModelDefine.gd")
const SIM := preload("res://Assets/Scripts/Adventure/sim/WorldSim.gd")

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
    print("=== 11J runtime probe ===")
    # 错误码常量值与 CodeOf 映射闭环
    Ok(MODEL.CodeOf(MODEL.ERR_BAD_COMMAND) == 1, "badCommand code")
    Ok(MODEL.CodeOf(MODEL.ERR_OUT_OF_RANGE) == 3, "outOfRange code")
    Ok(MODEL.CodeOf(MODEL.ERR_BATTLE_BUSY) == 8, "battleBusy code")
    Ok(MODEL.CodeOf(MODEL.ERR_NOT_IMPLEMENTED) == 11, "notImplemented code")
    # 命令码 camel
    Ok(MODEL.WCMD_HERO_STEP == "heroStep", "heroStep cmd")
    Ok(MODEL.WCMD_QUERY_PATH == "queryPath", "queryPath cmd")
    Ok(MODEL.WEVT_HERO_MOVED == "heroMoved", "heroMoved event")
    Ok(MODEL.ERR_OUT_OF_RANGE == "outOfRange", "outOfRange err")
    # KnownCmdKinds 完整
    Ok(MODEL.IsKnownCmd(MODEL.WCMD_HERO_STEP), "heroStep known")
    Ok(MODEL.IsKnownCmd(MODEL.WCMD_CRAFT_CAPABILITY), "craftCapability known")
    Ok(not MODEL.IsKnownCmd("heroStep"), "old cmd rejected")
    print("RESULT ", passCount, " passed ", fail, " failed")
    quit(1 if fail > 0 else 0)
