extends Node
func _ready() -> void:
	call_deferred("Run")
func Run() -> void:
	if not await Kernel.Boot():
		print("ART boot FAIL"); get_tree().quit(2); return
	var _rows: Array = DataMgr.Instance.Table("heroes") as Array
	for _h in _rows:
		var _tag := str((_h as Dictionary).get("tag",""))
		var _name := str((_h as Dictionary).get("name",""))
		var _p := {}
		for _k in [_tag,_name]:
			var _cand = load("res://Assets/Scripts/UI/CharacterSelect/PortraitDefine.gd").ForHero(str(_k))
			if not _cand.is_empty(): _p=_cand; break
		var _tex: Texture2D = null
		if not _p.is_empty(): _tex = load(str(_p.get("tex",""))) as Texture2D
		print("ART hero=", _name, " tag=", _tag, " portrait=", not _p.is_empty(), " tex=", _tex != null)
	# 单位贴图直读
	for _f in ["res://Assets/Resources/Texture/units/swordsmanMale.webp","res://Assets/Resources/Texture/units/clamSpirit.webp"]:
		var _t = load(_f)
		print("ART file=", _f.get_file(), " loaded=", _t != null)
	# ground 纹理四张
	for _f in ["res://Assets/Resources/Texture/tiles/grassPlain.webp","res://Assets/Resources/Texture/world/terrain/water.webp","res://Assets/Resources/Texture/world/terrain/dirt.webp"]:
		var _t = load(_f)
		print("ART ground=", _f.get_file(), " loaded=", _t != null)
	get_tree().quit(0)
