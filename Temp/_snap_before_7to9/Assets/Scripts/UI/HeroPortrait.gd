extends RefCounted

# 角色头像: 把全身立绘裁成方形上半身, 卡池/队伍槽/名片/物品卡共用 .
# 用 ImageTexture 保证遮罩 shader 的 UV 稳定在 0 到 1 .

# 裁图边长占原图宽度比例 .
const CROP_SIZE := 0.55
# 方形头像覆盖目录 .
const AVATAR_DIR := "art/units/avatars/"

# 立绘路径到头像的缓存 .
static var cache: Dictionary = {}


# 物品格用图, 角色卡按 merge_key 找立绘, 其余用物品图标 .
static func ItemTexture(assets, data, itemDef: Dictionary) -> Texture2D:
	if str(itemDef.get("category", "")) == "character" and data != null:
		var _heroDef: Dictionary = data.Hero(str(itemDef.get("mergeKey", "")))
		if not _heroDef.is_empty():
			var _portrait := Texture(assets, _heroDef)
			if _portrait != null:
				return _portrait
	return assets.LoadIcon(str(itemDef.get("icon", "")))


# 取角色方形头像, 优先覆盖图, 否则自动裁切 .
static func Texture(assets, heroDef: Dictionary) -> Texture2D:
	var _spritePath := str(heroDef.get("sprite", ""))
	if _spritePath.is_empty():
		return null
	if cache.has(_spritePath):
		return cache[_spritePath] as Texture2D
	var _avatarPath := AVATAR_DIR + _spritePath.get_file().get_basename() + ".webp"
	var _avatar: Texture2D = assets.LoadTexture(_avatarPath)
	if _avatar != null:
		cache[_spritePath] = _avatar
		return _avatar
	var _source: Texture2D = assets.LoadTexture(_spritePath)
	if _source == null:
		return null
	var _image := _source.get_image()
	if _image == null:
		return null
	var _width := _image.get_width()
	var _height := _image.get_height()
	if _width <= 0 or _height <= 0:
		return null
	var _cropSize := maxi(1, int(float(_width) * CROP_SIZE))
	var _used := _image.get_used_rect()
	var _contentTop := _used.position.y if _used.size.y > 0 else 0
	@warning_ignore("integer_division")
	var _x := clampi((_width - _cropSize) / 2, 0, maxi(0, _width - _cropSize))
	var _y := clampi(_contentTop, 0, maxi(0, _height - _cropSize))
	var _cropped := _image.get_region(Rect2i(_x, _y, _cropSize, _cropSize))
	if _cropped == null:
		return null
	var _texture := ImageTexture.create_from_image(_cropped)
	cache[_spritePath] = _texture
	return _texture
