@tool
extends Control

## 预览覆盖层：只画物件/出生点/悬停框，地表由下面的 Terrain 着色器负责。

var preview: RandomMapPreview


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if preview != null:
		preview.DrawOverlay(self)
