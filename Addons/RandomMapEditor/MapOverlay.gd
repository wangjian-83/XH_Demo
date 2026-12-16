@tool
extends Control

## 预览覆盖层, 只画物件/出生点/悬停框, 地表由下面的 Terrain 着色器负责.

var preview: RandomMapPreview


# 覆盖层不拦截鼠标, 让点击落到下层预览控件.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


# 有预览对象时把绘制交给它, 由预览统一画物件和悬停框.
func _draw() -> void:
	if preview != null:
		preview.DrawOverlay(self)
