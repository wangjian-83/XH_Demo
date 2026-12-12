extends Node

## Temporary battle token preview: boot, request battle, keep window open.

func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	Kernel.Saves.SlotId = "battlePreview"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	if not await Kernel.Boot():
		print("PREVIEW boot failed")
		return
	var _tex := Kernel.Assets.LoadTexture("art/units/battle/swordsmanMale.webp")
	print("PREVIEW token_texture=", _tex != null, " size=", _tex.get_size() if _tex != null else Vector2.ZERO)
	Kernel.Events.Dispatch(Topics.BATTLE_REQUESTED, {
		"title": "荒村试炼",
		"enemies": ["白泽", "白泽", "妖蛮"],
		"level": 1,
		"loot": "battleCommon",
		"lootCount": 1,
		"seed": Time.get_ticks_usec(),
		"source": "probe",
	})
	for _i in range(90):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://battleTokenPreview.png")
	print("PREVIEW battle opened")
