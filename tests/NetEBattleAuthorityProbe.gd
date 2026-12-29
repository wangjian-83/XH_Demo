extends Node

## E3 战斗 authority 探针：形状/本地委托/模式开关。桩服务，不连服务器。

const BASE_SCRIPT = preload("res://Assets/Scripts/Core/authority/BattleAuthority.gd")
const LOCAL_SCRIPT = preload("res://Assets/Scripts/Core/authority/LocalBattleAuthority.gd")
const REMOTE_SCRIPT = preload("res://Assets/Scripts/Core/authority/RemoteBattleAuthority.gd")
const PROTOCOL = preload("res://Assets/Scripts/Core/authority/AuthorityModel.gd")

var passCount := 0
var fail := 0
var finishedCount := 0


class FakeService extends RefCounted:
	var calls: Array = []

	func StartBattle(request: Dictionary) -> Dictionary:
		calls.append(request)
		return {"ok": true, "victory": true, "request": request}


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _base = BASE_SCRIPT.new()
	Check(_base.AuthorityMode() == PROTOCOL.AUTH_LOCAL, "基类默认 local")
	Check(str(_base.Start({}).get("error", "")) == "notImplemented", "基类 start 未实现")
	Check(_base.GetState().is_empty(), "基类空状态")

	var _local = LOCAL_SCRIPT.new()
	Check(_local.AuthorityMode() == PROTOCOL.AUTH_LOCAL, "本地块 mode=local")
	Check(str(_local.Start({}).get("error", "")) == "notImplemented", "未绑服务=not_implemented")
	var _svc := FakeService.new()
	_local.Bind(_svc)
	var _req := {"enemies": ["e1"], "title": "probe"}
	var _result: Dictionary = _local.Start(_req)
	Check(bool(_result.get("ok", false)) and bool(_result.get("victory", false)), "绑定后本地战斗成功")
	Check(_svc.calls.size() == 1 and str(_svc.calls[0].get("title", "")) == "probe", "请求透传给服务")
	Check(str(_local.GetState().get("request", {}).get("title", "")) == "probe", "状态记录请求")

	_local.Finished.connect(OnFinished)
	_local.RecordAction({"step": 1, "skill": "1"})
	var _settle: Dictionary = _local.Settle({"seed": 42, "roster": {"enemies": ["e1"]}, "result": {"victory": true}})
	Check(bool(_settle.get("ok", false)), "Settle 返回 ok")
	Check(finishedCount > 0, "Settle 触发 Finished 信号")
	var _packet: Dictionary = _settle.get("packet", {})
	var _packetKeys: Array = _packet.keys()
	_packetKeys.sort()
	Check(_packetKeys == ["actions", "digest", "result", "roster", "seed"], "结算包严格含 seed/roster/actions/result/digest 5 键")
	var _valid: Dictionary = BASE_SCRIPT.ValidateSettlementPacket(_packet)
	Check(bool(_valid.get("ok", false)), "结算包校验通过")
	var _packetResult: Dictionary = _packet.get("result", {})
	_packetResult["victory"] = false
	_packet["result"] = _packetResult
	var _mismatch: Dictionary = BASE_SCRIPT.ValidateSettlementPacket(_packet)
	Check(not bool(_mismatch.get("ok", false)) and str(_mismatch.get("error", "")) == "digestMismatch", "篡改结果返回 digestMismatch")

	var _remote = REMOTE_SCRIPT.new()
	Check(_remote.AuthorityMode() == PROTOCOL.AUTH_REMOTE, "远端块 mode=remote")
	Check(str(_remote.Start({}).get("error", "")) == "notImplemented", "远端块本轮不实现")

	Check(PROTOCOL.ModeFromFlags({"battleAuthority": "remote"}, "battleAuthority") == "remote", "开关 remote")
	Check(PROTOCOL.ModeFromFlags({}, "battleAuthority") == "local", "缺键默认 local")
	print("[NETE_BATTLE_AUTHORITY] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func OnFinished(_arg1: Variant = null, _arg2: Variant = null) -> void:
	finishedCount += 1


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)