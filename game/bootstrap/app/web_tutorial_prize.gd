extends RefCounted
## Web tutorial prize (tutorial_lvl): the first completion offers the uzi, the medkits, DNA, armor and ammo the
## hero picked up on the tutorial, and 300 coins. The victory menu shows them one at a time; each one is given
## when the player claims it. Claiming any prize marks the tutorial beaten, so replays give nothing. An
## unclaimed prize is offered again on the next completion.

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


## Called when a map ends. Returns the prize rows to offer, without giving anything yet:
## [{"icon": atlas id, "label": translation key, "count": int}]; empty when there is no prize.
static func prepare(level: String, completed: bool) -> Array[Dictionary]:
	var counts := TALLY.take()
	var rows: Array[Dictionary] = []
	if not completed or not MODE.is_web() or level != MAP or WALLET.is_beaten(MAP):
		return rows
	var profile := WALLET.profile()
	if "uzi" not in profile["owned"]:
		rows.append({"icon": "uzi", "label": "shopItem_uzi", "count": 1})
	for supply: String in ["health", "dna", "armor"]:
		var kind := "medkit" if supply == "health" else supply
		var room := SHOP.SUPPLY_CAP - int(profile["supplies"].get(supply, 0))
		var count := clampi(int(counts.get(kind, 0)), 0, room)
		if count > 0:
			rows.append({"icon": supply, "label": "shopItem_" + supply, "count": count})
	for pack: String in SHOP.AMMO:
		var rounds := int(counts.get("ammo_" + pack, 0))
		if rounds > 0:
			rows.append({"icon": "ammo_" + pack, "label": "shopItem_" + pack, "count": rounds})
	rows.append({"icon": "coin", "label": "summaryCoins", "count": COINS})
	return rows


## Gives one prize row. The first claim marks the tutorial beaten, so replays give nothing.
static func claim(row: Dictionary) -> void:
	var profile := WALLET.profile()
	var icon := str(row["icon"])
	var count := int(row["count"])
	if icon == "uzi":
		if "uzi" not in profile["owned"]:
			profile["owned"].append("uzi")
	elif icon == "coin":
		profile["coins"] = int(profile["coins"]) + count
	elif icon.begins_with("ammo_"):
		var pack := icon.trim_prefix("ammo_")
		profile["ammo"][pack] = int(profile["ammo"].get(pack, 0)) + count
	else:
		var have := int(profile["supplies"].get(icon, 0))
		profile["supplies"][icon] = mini(have + count, SHOP.SUPPLY_CAP)
	WALLET.mark_beaten(MAP) # also saves the profile
	WALLET.mark_dirty()
