extends Control
## Gas mask glyph for the HUD: the interface atlas icon, scaled to fit the box.

const ATLAS := preload("res://assets/icon_interface.png")
const REGION := Rect2(1530, 666, 199, 216) # same region as web_shop_icons.gd "gasmask"


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var fit := minf(size.x / REGION.size.x, size.y / REGION.size.y)
	var target := REGION.size * fit
	draw_texture_rect_region(ATLAS, Rect2((size - target) * 0.5, target), REGION)
