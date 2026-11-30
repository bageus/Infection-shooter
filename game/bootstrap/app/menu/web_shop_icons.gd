extends RefCounted
## Shop icons cut out of the interface atlas (assets/icon_interface.png) by item id.

const ATLAS := preload("res://assets/icon_interface.png")
const REFERENCE_SIZE := Vector2(1774, 887)
const REGIONS := {
	"health": Rect2(28, 24, 211, 199),
	"antidote": Rect2(1511, 249, 218, 204),
	"armor": Rect2(1312, 26, 216, 201),
	"coin": Rect2(1552, 39, 196, 196),
	"gasmask": Rect2(1530, 666, 199, 216),
	"dna": Rect2(40, 670, 131, 202),
	"ad": Rect2(1288, 687, 211, 177),
	"pistol": Rect2(480, 263, 236, 218),
	"uzi": Rect2(767, 256, 287, 215),
	"shotgun": Rect2(1065, 261, 428, 221),
	"m16": Rect2(248, 473, 404, 184),
	"ak": Rect2(651, 481, 391, 174),
	"sniper": Rect2(1038, 476, 456, 177),
	"minigun": Rect2(45, 254, 391, 226),
	"launcher": Rect2(538, 10, 455, 236),
	# ammo packs, keyed "ammo_<pack>"
	"ammo_pistol": Rect2(285, 38, 224, 196),
	"ammo_uzi": Rect2(405, 714, 167, 138),
	"ammo_shotgun": Rect2(599, 697, 214, 157),
	"ammo_rifle": Rect2(213, 672, 153, 192),
	"ammo_sniper": Rect2(1019, 30, 293, 200),
	"ammo_minigun": Rect2(1051, 686, 219, 177),
	"ammo_grenade": Rect2(840, 687, 191, 171),
}
static var _cache := {}


## Texture for an item id; null for an unknown id (callers show the text only).
static func texture(id: String) -> Texture2D:
	if not REGIONS.has(id):
		return null
	if not _cache.has(id):
		var atlas := AtlasTexture.new()
		atlas.atlas = ATLAS
		var ratio := Vector2(ATLAS.get_size()) / REFERENCE_SIZE
		var rect: Rect2 = REGIONS[id]
		atlas.region = Rect2(rect.position * ratio, rect.size * ratio)
		_cache[id] = atlas
	return _cache[id]


static func icon(id: String, size: Vector2) -> TextureRect:
	var view := TextureRect.new()
	view.texture = texture(id)
	view.custom_minimum_size = size
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return view
