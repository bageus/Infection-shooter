extends RefCounted
## Counts what the hero picks up while armed (the web tutorial prize). Static: one armed run at a time.
## Pickup scripts call note_item / note_ammo when they are taken; nothing is counted while disarmed.

## Weapon name (as the player reports it, or a pickup lists it) -> ammo pack id of the shop.
const PACK_OF_WEAPON := {"PISTOL": "pistol", "UZI": "uzi", "SHOTGUN": "shotgun", "AK": "rifle", "M4": "rifle",
	"SNIPER RIFLE": "sniper", "MINIGUN": "minigun", "GRENADE LAUNCHER": "grenade"}

static var _counts := {}
static var _armed := false


static func arm() -> void:
	_counts = {}
	_armed = true


## Stops counting and returns the tally: {"medkit": n, "dna": n, "armor": n, "ammo_<pack>": rounds}.
static func take() -> Dictionary:
	_armed = false
	var counts := _counts
	_counts = {}
	return counts


## One medkit, DNA or armor plate.
static func note_item(kind: String) -> void:
	_add(kind, 1)


## Rounds taken for the weapon named `weapon_name`; unknown weapons are not counted.
static func note_ammo(weapon_name: String, rounds: int) -> void:
	if PACK_OF_WEAPON.has(weapon_name):
		_add("ammo_" + PACK_OF_WEAPON[weapon_name], rounds)


static func _add(key: String, amount: int) -> void:
	if _armed and amount > 0:
		_counts[key] = int(_counts.get(key, 0)) + amount
