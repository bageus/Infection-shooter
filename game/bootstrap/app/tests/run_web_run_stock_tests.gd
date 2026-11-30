extends SceneTree
## A web run starts from the shop stock and returns unspent ammo: weapons, ammo that fits, antidotes, armor.

const ARENA := preload("res://game/bootstrap/app/web_arena.gd")
const WALLET := preload("res://game/bootstrap/app/web_wallet.gd")
const MODE := preload("res://game/bootstrap/app/planning_map_mode.gd")
var failures := 0


class FakeGun extends Node:
	var reserve := 10
	var capacity := 100

	func carried_ammo() -> int:
		return reserve

	func add_reserve_ammo(amount: int) -> int:
		var before := reserve
		reserve = mini(capacity, reserve + amount)
		return reserve - before


class FakeInfection extends RefCounted:
	var ampules := 0

	func add_control_ampule() -> float:
		ampules += 1
		return 0.0


class FakePlayer extends Node:
	var infection_runtime := FakeInfection.new()
	var weapons: Array = []
	var held: Array[int] = [0]
	var antidotes := 2
	var max_antidotes := 5
	var armor := 0.0
	var max_armor := 100.0

	var slots: Array = [0, -1, -1]

	func export_loadout() -> Dictionary:
		return {"slots": slots.duplicate(), "armor": armor, "ammo": []}

	func import_loadout(loadout: Dictionary) -> void:
		slots = loadout["slots"].duplicate()
		var next: Array[int] = []
		for index: int in slots:
			if index >= 0:
				next.append(index)
		held = next
		armor = float(loadout["armor"])

	func carried_weapon_indices() -> Array[int]:
		return held

	func add_antidote(amount: int) -> bool:
		antidotes = mini(max_antidotes, antidotes + amount)
		return true


class FakeMain extends Node:
	var player := FakePlayer.new()

	func _init() -> void:
		add_child(player)


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + what)


func _init() -> void:
	WALLET.path = "user://web_run_stock_test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(WALLET.path))
	WALLET.reset_cache()
	var main := FakeMain.new()
	for index in 8:
		var gun := FakeGun.new()
		main.player.weapons.append(gun)
		main.player.add_child(gun)
	var profile := WALLET.profile()
	profile["owned"] = ["shotgun"]
	profile["rented"] = ["ak"]
	profile["ammo"] = {"pistol": 150, "shotgun": 24, "rifle": 90}
	profile["supplies"] = {"antidote": 5, "armor": 3}
	MODE.restore(null, "")
	ARENA.begin_run(main)
	_check(main.player.held == [0] and profile["ammo"]["pistol"] == 150, "a campaign map ignores the stock")
	profile["slots"] = ["pistol", "ak", "shotgun"]
	MODE.restore(null, "web")
	ARENA.begin_run(main)
	_check(main.player.held == [0, 4, 2] and profile["rented"].is_empty(), "slotted AK (rented) and shotgun are equipped in slot order")
	_check(main.player.weapons[0].reserve == 100 and profile["ammo"]["pistol"] == 60, "pistol ammo fills to capacity, the rest stays in stock")
	_check(main.player.weapons[4].reserve == 100 and main.player.weapons[2].reserve == 34, "rifle and shotgun ammo go to the held weapons")
	_check(main.player.antidotes == 5 and profile["supplies"]["antidote"] == 2, "antidotes top up to the maximum")
	_check(main.player.armor == 100.0 and profile["supplies"]["armor"] == 1, "armor plates are used up to the maximum")
	main.player.weapons[0].reserve = 50 # spent 50 of the 90 taken
	ARENA.end_run(main)
	_check(profile["ammo"]["pistol"] == 100, "unspent ammo (40 of 90 taken) returns to the stock")
	ARENA.end_run(main)
	_check(profile["ammo"]["pistol"] == 100, "ending twice returns nothing more")
	main.set_meta(&"web_run", {})
	main.set_meta(&"medkits_from_shop", true)
	main.set_meta(&"medkits", 0)
	main.player.weapons[0].reserve = 40
	profile["ammo"]["pistol"] = 60
	profile["supplies"]["health"] = 2
	ARENA.sync_stock(main)
	_check(main.player.weapons[0].reserve == 100 and profile["ammo"]["pistol"] == 0, "ammo bought mid-run reaches the held weapon at once")
	_check(int(main.get_meta(&"medkits")) == 2 and profile["supplies"]["health"] == 0, "medkits bought mid-run join the run")
	profile["supplies"]["dna"] = 1
	ARENA.sync_stock(main)
	_check(main.player.infection_runtime.ampules == 1 and profile["supplies"]["dna"] == 0, "DNA bought mid-run adds a control ampule at once")
	profile["owned"].append("uzi")
	profile["slots"] = ["shotgun", "pistol", ""]
	ARENA.sync_slots(main)
	_check(main.player.slots == [2, 0, -1] and main.player.held == [2, 0], "slots changed in the pause menu reach the live hero at once")
	MODE.restore(null, "")
	main.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(WALLET.path))
	print("web run stock tests: %d failures" % failures)
	quit(1 if failures > 0 else 0)
