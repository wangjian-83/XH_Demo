extends Node

const WORLD_LOADER := preload("res://Assets/Scripts/Adventure/WorldLoader.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _bootOk: bool = await Kernel.Boot()
	Check(_bootOk, "kernelBoot")
	if not _bootOk:
		Finish()
		return
	Kernel.Saves.Backend = null
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	var _meta = Kernel.GetService("meta")
	var _loader := WORLD_LOADER.new()
	add_child(_loader)
	Check(_loader.has_method("RestoreLegacyPartyIfNeeded"), "旧档补满逻辑有独立入口")
	if not _loader.has_method("RestoreLegacyPartyIfNeeded"):
		Finish()
		return

	ZeroParty(_meta)
	_meta.SetPendingDefeat(false)
	_loader.RestoreLegacyPartyIfNeeded()
	Check(not _meta.BuildWorldParty().is_empty(), "普通全员 0 血旧档仍自动补满")

	ZeroParty(_meta)
	_meta.SetPendingDefeat(true)
	_loader.RestoreLegacyPartyIfNeeded()
	Check(_meta.BuildWorldParty().is_empty(), "pending defeat 重登不先免费补满")
	Check(_meta.HasPendingDefeat(), "pending defeat 标记保持到玩家处理")
	Finish()


func ZeroParty(meta) -> void:
	for _heroId in meta.BattleRoster():
		meta.SetHeroBattleState(str(_heroId), 0.0, 0.0)


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("[PENDING_DEFEAT_RELOAD] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
