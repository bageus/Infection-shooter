extends SceneTree
## Web tutorial prize: counted pickups, granted once on completion, the stock cap, web only.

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


func _init() -> void:
	MODE.current = "web"
	_fresh()
	# A pickup list is counted only while armed, and the tally is handed out once.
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
	var rows := PRIZE.award("tutorial_lvl", true)
	var ids := rows.map(func(row: Dictionary) -> String: return str(row["icon"]))
	_check(ids == ["uzi", "health", "dna", "armor", "ammo_uzi", "ammo_rifle", "ammo_grenade", "coin"], "rows: uzi, medkits, dna, armor, ammo, coins (%s)" % str(ids))
	var p := WALLET.profile()
	_check("uzi" in p["owned"] and p["supplies"]["health"] == 2 and p["supplies"]["dna"] == 1 and p["supplies"]["armor"] == 1, "uzi, 2 medkits, 1 DNA, 1 armor are given")
	_check(p["ammo"]["uzi"] == 45 and p["ammo"]["rifle"] == 30 and p["ammo"]["grenade"] == 6 and not p["ammo"].has("pistol"), "ammo by pack; unknown weapons add nothing")
	_check(int(p["coins"]) == 300 and WALLET.is_beaten("tutorial_lvl"), "300 coins and the tutorial counts as beaten")

	# A second completion gives nothing, even with pickups.
	PRIZE.begin("tutorial_lvl")
	TALLY.note_item("medkit")
	_check(PRIZE.award("tutorial_lvl", true).is_empty() and int(WALLET.profile()["coins"]) == 300, "a replay gives no prize and no coins")
	_check(int(WALLET.profile()["supplies"]["health"]) == 2, "a replay does not add medkits")

	# A failed run gives nothing and disarms the tally.
	_fresh()
	PRIZE.begin("tutorial_lvl")
	TALLY.note_item("dna")
	_check(PRIZE.award("tutorial_lvl", false).is_empty() and int(WALLET.profile()["coins"]) == 0, "a failed tutorial gives nothing")
	TALLY.note_item("dna")
	_check(TALLY.take().is_empty(), "the tally is disarmed after a failed run")
	_check(not WALLET.is_beaten("tutorial_lvl"), "a failed tutorial is not beaten")

	# Stock caps: supplies stop at 5, the uzi is not given twice.
	_fresh()
	var stock := WALLET.profile()
	stock["owned"] = ["uzi"]
	stock["supplies"]["health"] = 4
	PRIZE.begin("tutorial_lvl")
	for n in 7:
		TALLY.note_item("medkit")
	rows = PRIZE.award("tutorial_lvl", true)
	_check(int(WALLET.profile()["supplies"]["health"]) == 5 and not rows.any(func(row: Dictionary) -> bool: return row["icon"] == "uzi"), "medkits stop at the stock cap of 5; an owned uzi is not given again")

	# Other maps and desktop never arm the tally.
	_fresh()
	PRIZE.begin("arena_forest_1")
	TALLY.note_item("medkit")
	_check(PRIZE.award("arena_forest_1", true).is_empty() and TALLY.take().is_empty(), "other maps are not counted")
	MODE.current = "desktop"
	PRIZE.begin("tutorial_lvl")
	TALLY.note_item("medkit")
	_check(PRIZE.award("tutorial_lvl", true).is_empty(), "desktop gives no web prize")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))
	print("web tutorial prize tests: %d failures" % failures)
	quit(1 if failures > 0 else 0)
