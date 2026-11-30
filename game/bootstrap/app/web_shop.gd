extends RefCounted
## Web arena shop (main menu): what is sold and the buy / rent / ad-reward rules over a profile dictionary.
## profile: {"coins": int, "ammo": {weapon: int}, "supplies": {id: int}, "owned": [weapon], "rented": [weapon], "slots": [weapon or ""]}.
## Weapons bought are kept forever, rented ones last one run; ammo and supplies are stock that runs draw from.
## "slots" are the three run slots (buttons 1-3); a run starts with the weapons in them.
## An "ad" offer is free after a rewarded ad (the caller shows the ad, then calls claim_ad / rent_with_ad).

const SUPPLY_CAP := 5
const ARMOR_PLATE := 50.0
## Daily bonus: one free claim per day, then up to DAILY_ADS rewarded ads per day, each paying DAILY_COINS.
const DAILY_COINS := 50
const DAILY_ADS := 3
## Weapon ids in the order of the player's weapon array.
const WEAPON_INDEX := {"pistol": 0, "uzi": 1, "shotgun": 2, "launcher": 3, "ak": 4, "m16": 5, "sniper": 6, "minigun": 7}
## Ammo pack per weapon: amount, coin price (0 = only for an ad), ad = also free for an ad. The AK and M16 share a pack.
const AMMO := {
	"pistol": {"amount": 60, "price": 80, "ad": false}, "uzi": {"amount": 120, "price": 140, "ad": false},
	"shotgun": {"amount": 24, "price": 0, "ad": true}, "rifle": {"amount": 90, "price": 180, "ad": false},
	"sniper": {"amount": 18, "price": 200, "ad": false}, "minigun": {"amount": 300, "price": 0, "ad": true},
	"grenade": {"amount": 6, "price": 240, "ad": false},
}
const SUPPLIES := {
	"health": {"price": 250, "ad": true}, "antidote": {"price": 300, "ad": false},
	"armor": {"price": 350, "ad": true}, "dna": {"price": 400, "ad": false},
}
## Weapon: coin price, rent price (0 = not for coins), rent_ad = rent for an ad.
const WEAPONS := {
	"uzi": {"price": 600, "rent": 0, "rent_ad": false}, "shotgun": {"price": 1200, "rent": 300, "rent_ad": false},
	"m16": {"price": 1800, "rent": 450, "rent_ad": false}, "ak": {"price": 1900, "rent": 480, "rent_ad": false},
	"sniper": {"price": 2400, "rent": 600, "rent_ad": false}, "minigun": {"price": 3500, "rent": 0, "rent_ad": true},
	"launcher": {"price": 2000, "rent": 500, "rent_ad": false},
}


static func new_profile() -> Dictionary:
	return {"coins": 0, "ammo": {}, "supplies": {}, "owned": [], "rented": [], "slots": default_slots(), "daily": {"day": "", "ads": 0}}


## A profile read from a save file: unknown keys dropped, counts clamped, only known weapons.
static func sanitize(raw: Variant) -> Dictionary:
	var profile := new_profile()
	if not raw is Dictionary:
		return profile
	profile["coins"] = maxi(int(raw.get("coins", 0)), 0)
	for key: String in ["ammo", "supplies"]:
		var known: Dictionary = AMMO if key == "ammo" else SUPPLIES
		if raw.get(key) is Dictionary:
			for id: String in known:
				if raw[key].has(id):
					profile[key][id] = clampi(int(raw[key][id]), 0, SUPPLY_CAP if key == "supplies" else 100000)
	for key: String in ["owned", "rented"]:
		if raw.get(key) is Array:
			for id: Variant in raw[key]:
				if str(id) in WEAPONS and str(id) not in profile[key]:
					profile[key].append(str(id))
	profile["slots"] = _clean_slots(raw.get("slots"), profile)
	var daily: Dictionary = raw.get("daily") if raw.get("daily") is Dictionary else {}
	profile["daily"] = {"day": str(daily.get("day", "")), "ads": clampi(int(daily.get("ads", 0)), 0, DAILY_ADS)}
	return profile


## Three slots from a save: held weapons only, each at most once; the pistol starts in slot 1.
static func _clean_slots(raw: Variant, profile: Dictionary) -> Array:
	if not raw is Array or raw.size() != 3:
		return default_slots()
	var clean := ["", "", ""]
	for index in 3:
		var id := str(raw[index])
		if held(profile, id) and id not in clean:
			clean[index] = id
	return clean


static func default_slots() -> Array:
	return ["pistol", "", ""]


static func held(profile: Dictionary, id: String) -> bool:
	return id == "pistol" or id in profile["owned"] or id in profile["rented"]


## Puts a held weapon into a run slot. A weapon already in another slot swaps with the one there, so no slot is left empty.
static func assign_slot(profile: Dictionary, slot: int, id: String) -> String:
	if slot < 0 or slot >= 3:
		return "unknown"
	if not held(profile, id):
		return "not_held"
	var slots: Array = profile["slots"]
	var from := slots.find(id)
	if from >= 0:
		slots[from] = slots[slot]
	slots[slot] = id
	return ""


## "" when it can be done, else the reason (coins, cap, owned, unknown).
static func buy_ammo(profile: Dictionary, pack: String) -> String:
	return _ammo(profile, pack, false)


static func claim_ammo_ad(profile: Dictionary, pack: String) -> String:
	return _ammo(profile, pack, true)


static func _ammo(profile: Dictionary, pack: String, by_ad: bool) -> String:
	if not AMMO.has(pack):
		return "unknown"
	var offer: Dictionary = AMMO[pack]
	var problem := _pay(profile, int(offer["price"]), bool(offer["ad"]), by_ad)
	if problem.is_empty():
		profile["ammo"][pack] = int(profile["ammo"].get(pack, 0)) + int(offer["amount"])
	return problem


static func buy_supply(profile: Dictionary, id: String) -> String:
	return _supply(profile, id, false)


static func claim_supply_ad(profile: Dictionary, id: String) -> String:
	return _supply(profile, id, true)


static func _supply(profile: Dictionary, id: String, by_ad: bool) -> String:
	if not SUPPLIES.has(id):
		return "unknown"
	if int(profile["supplies"].get(id, 0)) >= SUPPLY_CAP:
		return "cap"
	var offer: Dictionary = SUPPLIES[id]
	var problem := _pay(profile, int(offer["price"]), bool(offer["ad"]), by_ad)
	if problem.is_empty():
		profile["supplies"][id] = int(profile["supplies"].get(id, 0)) + 1
	return problem


## Free daily claim for the given day key (e.g. "2026-11-30"); "claimed" when today's is already taken.
static func claim_daily(profile: Dictionary, day: String) -> String:
	if profile["daily"]["day"] == day:
		return "claimed"
	profile["daily"] = {"day": day, "ads": 0}
	profile["coins"] += DAILY_COINS
	return ""


## Rewarded ad for the daily bonus: needs today's free claim first, at most DAILY_ADS a day.
static func claim_daily_ad(profile: Dictionary, day: String) -> String:
	if profile["daily"]["day"] != day:
		return "claim_first"
	if int(profile["daily"]["ads"]) >= DAILY_ADS:
		return "cap"
	profile["daily"]["ads"] = int(profile["daily"]["ads"]) + 1
	profile["coins"] += DAILY_COINS
	return ""


static func buy_weapon(profile: Dictionary, id: String) -> String:
	if not WEAPONS.has(id):
		return "unknown"
	if id in profile["owned"]:
		return "owned"
	var problem := _pay(profile, int(WEAPONS[id]["price"]), false, false)
	if problem.is_empty():
		profile["owned"].append(id)
	return problem


static func rent_weapon(profile: Dictionary, id: String, by_ad: bool = false) -> String:
	if not WEAPONS.has(id):
		return "unknown"
	if id in profile["owned"] or id in profile["rented"]:
		return "owned"
	var offer: Dictionary = WEAPONS[id]
	var problem := _pay(profile, int(offer["rent"]), bool(offer["rent_ad"]), by_ad)
	if problem.is_empty():
		profile["rented"].append(id)
	return problem


## Coins are spent unless the offer is claimed with an ad that it allows; "coins" when too poor, "no_offer" when unavailable.
static func _pay(profile: Dictionary, price: int, ad_offer: bool, by_ad: bool) -> String:
	if by_ad:
		return "" if ad_offer else "no_offer"
	if price <= 0:
		return "no_offer"
	if int(profile["coins"]) < price:
		return "coins"
	profile["coins"] = int(profile["coins"]) - price
	return ""


## Ammo pack -> weapon indices (player order) that draw from it; the first one held gets the ammo.
const AMMO_WEAPONS := {"pistol": [0], "uzi": [1], "shotgun": [2], "grenade": [3], "rifle": [4, 5], "sniper": [6], "minigun": [7]}


## Weapons a new run starts with, in slot order, empty slots dropped. A rental in a slot is used up by the run
## and frees its slot; a rental outside the slots stays rented. A run with no weapon starts with the pistol.
static func take_run_slots(profile: Dictionary) -> Array:
	var run: Array = []
	var slots: Array = profile["slots"]
	for index in 3:
		var id := str(slots[index])
		if id.is_empty():
			continue
		run.append(id)
		if id in profile["rented"]:
			profile["rented"].erase(id)
			slots[index] = ""
	return run if not run.is_empty() else ["pistol"]
