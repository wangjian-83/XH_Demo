extends SceneTree

const GATEWAY := preload("res://Assets/Scripts/Adventure/interactions/InteractionGateway.gd")
const INTERACTIONS := preload("res://Assets/Scripts/Adventure/InteractionService.gd")
const LEDGER := preload("res://Assets/Scripts/Adventure/WorldDigLedger.gd")
const PATH_TASK := preload("res://Assets/Scripts/Adventure/PathTask.gd")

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
    print("=== 11G runtime probe ===")
    var _gateway = GATEWAY.new()
    _gateway.Setup(func(req: Dictionary) -> Dictionary:
        return {"ok": true, "requestId": int(req.get("requestId", 0))})
    var _local := _gateway.Submit({"kind": "object", "requestId": 7})
    Ok(bool(_local.get("ok", false)), "gateway local requestId")
    _gateway.mode = GATEWAY.MODE_QUEUED
    var _gateway2 = GATEWAY.new()
    _gateway2.Setup(func(req: Dictionary) -> Dictionary:
        return {"ok": true, "requestId": int(req.get("requestId", 0))})
    _gateway2.mode = GATEWAY.MODE_QUEUED
    var _queued := _gateway2.Submit({"kind": "object", "requestId": 8})
    Ok(bool(_queued.get("accepted", false)), "gateway queued accepted")
    _gateway2.Poll()
    var _duplicate := _gateway2.Submit({"kind": "object", "requestId": 8})
    Ok(_gateway2.seen.has(8) and _gateway2.done.has(8), "gateway duplicate guard (seen+done)")

    var _ledger := LEDGER.new()
    _ledger.Setup([{"x": 2, "y": 3, "type": "ore", "hits": 2, "hitsDone": 1, "loot": "ore", "lootCount": 1}],
        func() -> int: return 1)
    Ok(_ledger.HasGoods(Vector2i(2, 3)), "ledger hitsDone seed")
    var _dug := _ledger.Dig(Vector2i(2, 3))
    Ok(bool(_dug.get("done", false)), "ledger dig done")
    var _state := _ledger.ExportState()
    Ok(_state.size() == 0, "ledger respawn0 removes row")

    var _spec := PATH_TASK.ParseSpec({"to": "randomLeg", "maxBow": 120.0, "shape": "turnBack"})
    Ok(str(_spec.get("to", "")) == "randomLeg", "path spec to randomLeg")
    Ok(absf(float(_spec.get("maxBow", 0.0)) - 120.0) < 0.01, "path spec maxBow")
    Ok((_spec.get("shape", []) as Array).size() > 0, "path spec shape turnBack")

    var _service := INTERACTIONS.new()
    _service.Setup(null, null, null, func(_t: String) -> void: pass, func(_c: Vector2i) -> bool: return true)
    var _resolved := _service.ResolveRequest({"kind": "object", "requestId": 9,
        "object": {"id": "unknownObj", "type": "unknown", "variant": "unknown"},
        "actorCell": Vector2i(1, 1), "targetCell": Vector2i(1, 1), "objectId": "unknownObj"})
    Ok(int(_resolved.get("requestId", 0)) == 9, "service requestId passthrough")
    Ok(str(_resolved.get("error", "")) == "noProvider", "service noProvider error code")
    print("RESULT ", passCount, " passed ", fail, " failed")
    quit(1 if fail > 0 else 0)
