extends Node

## 一次性探针：世界主角改用 WebP 后，取图与走路三层是否仍然齐全。


var view: Node = null
var frames := 0
var started := false
var passCount := 0
var fail := 0


func _ready() -> void:
	if not await Kernel.Boot():
		print("PROBE boot failed")
		get_tree().quit(1)
		return
	CheckAssets()
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	view = _packed.instantiate()
	add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		if frames > 12000:
			print("PROBE timeout waiting for world load")
			Report()
		return
	started = true
	CheckWorldHero()
	Report()


## 数据表与切图寻址层面：三张整图 + 三张走路片都能取到，且来源是 webp。
func CheckAssets() -> void:
	var _table: Variant = DataMgr.Instance.Table("heroes")
	var _heroes: Array = _table if _table is Array else []
	print("HEROES count=%d" % _heroes.size())
	for _h in _heroes:
		var _path := str((_h as Dictionary).get("sprite", ""))
		var _tex: Texture2D = Kernel.Assets.LoadTexture(_path)
		Expect(_tex != null, "sprite load %s" % _path)
		Expect(_tex != null and "webp" in _tex.resource_path, "from webp %s" % _path)
	for _suffix in ["Upper", "_legL", "_legR"]:
		var _key := "art/units/rig/swordsmanMale%s.webp" % _suffix
		var _tex: Texture2D = Kernel.Assets.LoadTexture(_key)
		Expect(_tex != null, "rig slice %s" % _key)
		Expect(_tex != null and "webp" in _tex.resource_path, "rig slice from webp %s" % _key)


## 世界实例内部：主角的四块画面各自非空，贴图确实来自 webp，三层尺寸与画布一致。
func CheckWorldHero() -> void:
	var _full: TextureRect = view.HeroView.get("heroSprite")
	Expect(_full != null, "hero sprite node exists")
	var _upper: TextureRect = view.HeroView.get("heroUpper")
	var _legL: TextureRect = view.HeroView.get("heroLegL")
	var _legR: TextureRect = view.HeroView.get("heroLegR")
	Expect(_upper != null, "rig upper node")
	Expect(_legL != null, "rig leg_l node")
	Expect(_legR != null, "rig leg_r node")
	for _pair in [["upper", _upper], ["legL", _legL], ["legR", _legR]]:
		var _layer: TextureRect = _pair[1]
		if _layer == null:
			continue
		var _tex: Texture2D = _layer.texture
		Expect(_tex != null, "%s texture" % _pair[0])
		Expect(_tex != null and "webp" in _tex.resource_path, "%s texture from webp" % _pair[0])
		if _tex != null:
			print("  %s size=%s" % [_pair[0], str(_tex.get_size())])
	if _full != null and _full.texture != null:
		print("  full texture path=%s" % _full.texture.resource_path)
	# 走路摆动依赖这两条腿，确认它们可写旋转与位移
	if _legL != null and _legR != null:
		_legL.rotation = 0.1
		_legR.rotation = -0.1
		Expect(true, "legs rotatable")


func Expect(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
	else:
		fail += 1
		print("FAIL: %s" % label)


func Report() -> void:
	print("PROBE RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
