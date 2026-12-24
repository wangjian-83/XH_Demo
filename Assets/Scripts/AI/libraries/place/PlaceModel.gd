class_name PlaceModel
extends RefCounted

# 地点库数据模型：地点种类 -> 物件表变体列表。纯解析，不碰节点与世界。
# 地点来源先用物件表变体（物件仓库里 type 为 prop 且 variant 命中的实例），不另画地点层。

# 种类表：kind -> {name, variants, variantSet} .
var kinds: Dictionary = {}
# 变体反查：variant -> kind .
var variantToKind: Dictionary = {}


# 装载地点表，数据不是字典或没有 kinds 数组时返回 false。
func Load(data: Dictionary) -> bool:
	kinds.clear()
	variantToKind.clear()
	var _raw: Variant = data.get("kinds", null)
	if not (_raw is Array):
		return false
	for _entry in (_raw as Array):
		if not (_entry is Dictionary):
			continue
		# 当前种类记录 .
		var _row: Dictionary = _entry
		var _kind := str(_row.get("kind", "")).strip_edges()
		if _kind.is_empty():
			continue
		var _variants: Array = []
		var _variantSet: Dictionary = {}
		var _rawVariants: Variant = _row.get("variants", [])
		if _rawVariants is Array:
			for _variantRaw in (_rawVariants as Array):
				var _variant := str(_variantRaw).strip_edges()
				if _variant.is_empty():
					continue
				_variants.append(_variant)
				_variantSet[_variant] = true
				if not variantToKind.has(_variant):
					variantToKind[_variant] = _kind
		kinds[_kind] = {"name": str(_row.get("name", _kind)), "variants": _variants,
			"variantSet": _variantSet}
	return not kinds.is_empty()


# 有没有这个地点种类 .
func Has(kind: String) -> bool:
	return kinds.has(kind.strip_edges())


# 全部地点种类 id .
func Kinds() -> Array:
	return kinds.keys()


# 种类中文名，没配返回原 id .
func NameOf(kind: String) -> String:
	var _entry: Variant = kinds.get(kind.strip_edges(), null)
	if _entry is Dictionary:
		return str((_entry as Dictionary).get("name", kind))
	return kind


# 该种类匹配的物件变体列表 .
func VariantsOf(kind: String) -> Array:
	var _entry: Variant = kinds.get(kind.strip_edges(), null)
	if _entry is Dictionary:
		return ((_entry as Dictionary).get("variants", []) as Array).duplicate()
	return []


# 物件变体是否属于这个地点种类 .
func Matches(kind: String, variant: String) -> bool:
	var _entry: Variant = kinds.get(kind.strip_edges(), null)
	if not (_entry is Dictionary):
		return false
	return bool(((_entry as Dictionary).get("variantSet", {}) as Dictionary).has(variant))


# 物件变体归属的地点种类，没归属返回空串 .
func KindOfVariant(variant: String) -> String:
	return str(variantToKind.get(variant, ""))
