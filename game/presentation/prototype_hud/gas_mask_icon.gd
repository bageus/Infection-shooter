extends TextureRect
## Gas mask glyph for the HUD: the interface atlas icon, scaled to fit the box. A TextureRect over an AtlasTexture
## takes the HUD icon tint like the other icons (a Control's own _draw does not).

const ATLAS := preload("res://assets/icon_interface.png")
const REGION := Rect2(1530, 666, 199, 216) # same region as web_shop_icons.gd "gasmask"


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = EXPAND_IGNORE_SIZE
	stretch_mode = STRETCH_KEEP_ASPECT_CENTERED
	var glyph := AtlasTexture.new()
	glyph.atlas = ATLAS
	glyph.region = REGION
	texture = glyph
