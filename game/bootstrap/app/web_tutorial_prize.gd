extends RefCounted
## Web tutorial prize (tutorial_lvl): the first completion gives the uzi, the medkits, DNA, armor and ammo the
## hero picked up on the tutorial, and 300 coins. Later completions give nothing; the map counts as beaten.

const WALLET := preload("res://game/bootstrap/app/web_wallet.gd")
const SHOP := preload("res://game/bootstrap/app/web_shop.gd")
const MODE := preload("res://game/bootstrap/app/planning_map_mode.gd")
const TALLY := preload("res://game/features/pickups/public/pickup_tally.gd")
const MAP := "tutorial_lvl"
const COINS := 300


## Called when a web map starts: counts the pickups of the first tutorial run.
static func begin(level: String) -> void:
	if MODE.is_web() and level == MAP and not WALLET.is_beaten(MAP):
		TALLY.arm()


## Called when a map ends. Grants the prize once, on a completed tutorial, and returns its rows:
## [{"icon": atlas id, "label": translation key, "count": int}]; empty when nothing is given.
static func award(level: String, completed: bool) -> Array[Dictionary]:
	var counts := TALLY.take()
	var rows: Array[Dictionary] = []
	if not completed or not MODE.is_web() or level != MAP or WALLET.is_beaten(MAP):
		return rows
	var profile := WALLET.profile()
	if "uzi" not in profile["owned"]:
		profile["owned"].append("uzi")
		rows.append({"icon": "uzi", "label": "shopItem_uzi", "count": 1})
	for supply: String in ["health", "dna", "armor"]:
		var kind := "medkit" if supply == "health" else supply
		var added := _add_supply(profile, supply, int(counts.get(kind, 0)))
		if added > 0:
			rows.append({"icon": supply, "label": "shopItem_" + supply, "count": added})
	for pack: String in SHOP.AMMO:
		var rounds := int(counts.get("ammo_" + pack, 0))
		if rounds > 0:
			profile["ammo"][pack] = int(profile["ammo"].get(pack, 0)) + rounds
			rows.append({"icon": "ammo_" + pack, "label": "shopItem_" + pack, "count": rounds})
	profile["coins"] = int(profile["coins"]) + COINS
	rows.append({"icon": "coin", "label": "summaryCoins", "count": COINS})
	WALLET.mark_beaten(MAP) # also saves the profile
	WALLET.mark_dirty()
	return rows


## Adds up to the shop's stock cap of one supply; returns how many were added.
static func _add_supply(profile: Dictionary, id: String, amount: int) -> int:
	var have := int(profile["supplies"].get(id, 0))
	var added := clampi(amount, 0, SHOP.SUPPLY_CAP - have)
	profile["supplies"][id] = have + added
	return added
