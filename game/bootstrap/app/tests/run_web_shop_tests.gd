extends SceneTree
## Web arena shop rules: coins, ad offers, caps, owned and rented weapons.

const SHOP := preload("res://game/bootstrap/app/web_shop.gd")
var failures := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + what)


func _init() -> void:
	var p := SHOP.new_profile()
	_check(SHOP.buy_ammo(p, "pistol") == "coins", "no coins, no ammo")
	p["coins"] = 1000
	_check(SHOP.buy_ammo(p, "pistol").is_empty() and p["coins"] == 920 and p["ammo"]["pistol"] == 60, "pistol ammo +60 for 80")
	_check(SHOP.buy_ammo(p, "shotgun").is_empty() and p["coins"] == 800 and p["ammo"]["shotgun"] == 24, "shotgun ammo +24 for 120")
	_check(SHOP.claim_ammo_ad(p, "shotgun").is_empty() and p["coins"] == 800 and p["ammo"]["shotgun"] == 48, "an ad gives the shotgun ammo free")
	_check(SHOP.claim_ammo_ad(p, "pistol") == "no_offer", "no ad offer for pistol ammo")
	_check(SHOP.buy_supply(p, "health").is_empty() and p["supplies"]["health"] == 1 and p["coins"] == 550, "a medkit costs 250")
	_check(SHOP.claim_supply_ad(p, "health").is_empty() and p["supplies"]["health"] == 2, "a medkit for an ad")
	p["supplies"]["health"] = 5
	_check(SHOP.buy_supply(p, "health") == "cap" and p["coins"] == 550, "supplies stack to 5, nothing is charged")
	_check(SHOP.buy_weapon(p, "shotgun") == "coins", "a shotgun is too expensive")
	p["coins"] = 2000
	_check(SHOP.buy_weapon(p, "shotgun").is_empty() and "shotgun" in p["owned"] and p["coins"] == 800, "buy a shotgun for 1200")
	_check(SHOP.buy_weapon(p, "shotgun") == "owned" and SHOP.rent_weapon(p, "shotgun") == "owned", "an owned weapon is not sold or rented again")
	_check(SHOP.rent_weapon(p, "ak").is_empty() and p["coins"] == 320 and "ak" in p["rented"], "rent an AK for 480")
	_check(SHOP.rent_weapon(p, "minigun") == "no_offer" and SHOP.rent_weapon(p, "minigun", true).is_empty(), "the minigun is rented only for an ad")
	p["slots"] = ["ak", "minigun", "pistol"]
	_check(SHOP.take_run_slots(p) == ["ak", "minigun", "pistol"] and p["rented"].is_empty() and p["slots"] == ["", "", "pistol"], "a run takes the slotted weapons; a rental is used up and frees its slot")
	p["slots"] = ["shotgun", "", ""]
	_check(SHOP.take_run_slots(p) == ["shotgun"] and p["owned"] == ["shotgun"] and p["slots"][0] == "shotgun", "an owned weapon stays in its slot")
	_check(SHOP.assign_slot(p, 1, "shotgun") == "" and p["slots"] == ["", "shotgun", ""], "a held weapon moves to the new slot and leaves its old one empty")
	_check(SHOP.assign_slot(p, 2, "rpg") == "not_held" and SHOP.assign_slot(p, 3, "pistol") == "unknown", "unheld weapons and bad slots are refused")
	p["rented"] = ["m16"]
	p["slots"] = ["", "", ""]
	_check(SHOP.take_run_slots(p) == ["pistol"], "a run with no slotted weapon starts with the pistol")
	_check(SHOP.assign_slot(p, 0, "m16") == "" and p["slots"] == ["m16", "", ""] and SHOP.take_run_slots(p) == ["m16"] and p["rented"].is_empty(), "a rental placed in a slot is taken into the run")
	_check(SHOP.buy_ammo(p, "nope") == "unknown", "unknown packs are refused")
	var loaded := SHOP.sanitize({"coins": -5, "ammo": {"pistol": 7, "bogus": 1}, "supplies": {"health": 99}, "owned": ["ak", "ak", "rpg"], "rented": "x"})
	_check(loaded["coins"] == 0 and loaded["ammo"] == {"pistol": 7} and loaded["supplies"]["health"] == 5 and loaded["owned"] == ["ak"] and loaded["rented"].is_empty(), "a save file is repaired")
	var g := SHOP.new_profile()
	g["coins"] = 5000
	_check(SHOP.buy_weapon(g, "launcher").is_empty() and "launcher" in g["owned"] and g["coins"] == 3000, "the grenade launcher costs 2000")
	_check(SHOP.buy_ammo(g, "grenade").is_empty() and g["ammo"]["grenade"] == 6 and g["coins"] == 2760, "a grenade pack is 6 rounds for 240")
	_check(SHOP.WEAPON_INDEX["launcher"] == 3 and SHOP.AMMO_WEAPONS["grenade"] == [3], "grenades feed the launcher (weapon 3)")
	_check(SHOP.assign_slot(g, 2, "launcher") == "" and SHOP.take_run_slots(g) == ["pistol", "launcher"], "a bought launcher runs from its slot")
	var d := SHOP.new_profile()
	_check(SHOP.claim_daily_ad(d, "2026-11-30") == "claim_first", "the daily ad needs today's free claim first")
	_check(SHOP.claim_daily(d, "2026-11-30").is_empty() and d["coins"] == 50, "the daily bonus pays 50 once a day")
	_check(SHOP.claim_daily(d, "2026-11-30") == "claimed", "a second daily claim the same day is refused")
	for i in 3:
		_check(SHOP.claim_daily_ad(d, "2026-11-30").is_empty(), "daily ad %d pays 50" % (i + 1))
	_check(SHOP.claim_daily_ad(d, "2026-11-30") == "cap" and d["coins"] == 200, "at most 3 daily ads a day")
	_check(SHOP.claim_daily(d, "2026-12-01").is_empty() and d["daily"]["ads"] == 0, "a new day resets the daily ads")
	_check(SHOP.sanitize({"daily": {"day": "x", "ads": 9}})["daily"] == {"day": "x", "ads": 3}, "a save file caps the daily ads")
	var a := SHOP.new_profile()
	_check(SHOP.buy_supply(a, "armor") == "coins" and SHOP.claim_supply_ad(a, "armor").is_empty() and a["supplies"]["armor"] == 1, "armor is free for an ad")
	print("web shop tests: %d failures" % failures)
	quit(1 if failures > 0 else 0)
