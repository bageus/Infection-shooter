extends SceneTree
## Web tutorial prize: counted pickups, offered on completion, given one claim at a time, once; web only.

const PRIZE := preload("res://game/bootstrap/app/web_tutorial_prize.gd")
const WALLET := preload("res://game/bootstrap/app/web_wallet.gd")
const MODE := preload("res://game/bootstrap/app/planning_map_mode.gd")
const TALLY := preload("res://game/features/pickups/public/pickup_tally.gd")
const SCRATCH := "user://test_tutorial_prize.json"
var failures := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + what)


func _fresh() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))
	WALLET.path = SCRATCH
	WALLET.reset_cache()


func _claim_all(rows: Array[Dictionary]) -> void:
	for row: Dictionary in rows:
		PRIZE.claim(row)


func _init() -> void:
	MODE.current = "web"
	_fresh()
	TALLY.note_item("medkit")
	_check(TALLY.take().is_empty(), "nothing is counted before the tutorial starts")
	PRIZE.begin("tutorial_lvl")
	TALLY.note_item("medkit")
	TALLY.note_item("medkit")
	TALLY.note_item("dna")
	TALLY.note_item("armor")
	TALLY.note_ammo("UZI", 45)
	TALLY.note_ammo("M4", 30)
	TALLY.note_ammo("GRENADE LAUNCHER", 6)
	TALLY.note_ammo("UNKNOWN", 9)
	var rows := PRIZE.prepare("tutorial_lvl", true)
	var ids := rows.map(func(row: Dictionary) -> String: return str(row["icon"]))
	_check(ids == ["uzi", "health", "dna", "armor", "ammo_uzi", "ammo_rifle", "ammo_grenade", "coin"], "rows: uzi, medkits, dna, armor, ammo, coins (%s)" % str(ids))
	_check(int(WALLET.profile()["coins"]) == 0 and not WALLET.is_beaten("tutorial_lvl"), "preparing the rows gives nothing")
	PRIZE.claim(rows[0])
	_check("uzi" in WALLET.profile()["owned"] and WALLET.is_beaten("tutorial_lvl"), "a claim gives the uzi and marks the tutorial beaten")
	_claim_all(rows.slice(1))
	var p := WALLET.profile()
	_check(p["supplies"]["health"] == 2 and p["supplies"]["dna"] == 1 and p["supplies"]["armor"] == 1, "2 medkits, 1 DNA, 1 armor are given")
	_check(p["ammo"]["uzi"] == 45 and p["ammo"]["rifle"] == 30 and p["ammo"]["grenade"] == 6 and not p["ammo"].has("pistol"), "ammo by pack; unknown weapons add nothing")
	_check(int(p["coins"]) == 300, "300 coins once claimed")

	# A replay gives nothing, even with pickups.
	PRIZE.begin("tutorial_lvl")
	TALLY.note_item("medkit")
	_check(PRIZE.prepare("tutorial_lvl", true).is_empty() and int(WALLET.profile()["coins"]) == 300, "a replay offers no prize and no coins")

	# An unclaimed prize stays offered: nothing claimed means the tutorial is not beaten.
	_fresh()
	PRIZE.begin("tutorial_lvl")
	TALLY.note_item("dna")
	_check(not PRIZE.prepare("tutorial_lvl", true).is_empty() and not WALLET.is_beaten("tutorial_lvl"), "an offer that is not claimed does not mark the tutorial beaten")

	# A failed run gives nothing and disarms the tally.
	_fresh()
	PRIZE.begin("tutorial_lvl")
	TALLY.note_item("dna")
	_check(PRIZE.prepare("tutorial_lvl", false).is_empty() and int(WALLET.profile()["coins"]) == 0, "a failed tutorial offers nothing")
	TALLY.note_item("dna")
	_check(TALLY.take().is_empty(), "the tally is disarmed after a failed run")

	# Stock caps: supplies stop at 5 and the offer is clamped to the room; an owned uzi is not offered.
	_fresh()
	var stock := WALLET.profile()
	stock["owned"] = ["uzi"]
	stock["supplies"]["health"] = 4
	PRIZE.begin("tutorial_lvl")
	for n in 7:
		TALLY.note_item("medkit")
	rows = PRIZE.prepare("tutorial_lvl", true)
	_check(rows[0]["icon"] == "health" and rows[0]["count"] == 1, "the medkit offer is clamped to the stock cap of 5")
	_check(not rows.any(func(row: Dictionary) -> bool: return row["icon"] == "uzi"), "an owned uzi is not offered again")
	_claim_all(rows)
	_check(int(WALLET.profile()["supplies"]["health"]) == 5, "medkits stop at the stock cap of 5")

	# Other maps and desktop never arm the tally.
	_fresh()
	PRIZE.begin("arena_forest_1")
	TALLY.note_item("medkit")
	_check(PRIZE.prepare("arena_forest_1", true).is_empty() and TALLY.take().is_empty(), "other maps are not counted")
	MODE.current = "desktop"
	PRIZE.begin("tutorial_lvl")
	TALLY.note_item("medkit")
	_check(PRIZE.prepare("tutorial_lvl", true).is_empty(), "desktop offers no web prize")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))
	print("web tutorial prize tests: %d failures" % failures)
	quit(1 if failures > 0 else 0)
