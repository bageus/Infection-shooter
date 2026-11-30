extends RefCounted
## Mission hooks of the wave director's modes: the platform's endless level, and the web arena
## ("Wave N" caption before each wave, clearing the Horde wave completes the level).
const CAMPAIGN := preload("res://game/bootstrap/app/campaign_config.gd")
const PLATFORM := preload("res://game/infrastructure/platform/public/platform.gd")
const MAP_MODE := preload("res://game/bootstrap/app/planning_map_mode.gd")
const SPAWN_CONFIG := preload("res://game/features/spawning/public/spawn_config.gd")
const SHOP := preload("res://game/bootstrap/app/web_shop.gd")
const WALLET := preload("res://game/bootstrap/app/web_wallet.gd")
const POOL := preload("res://game/bootstrap/app/web_arena_pool.gd")
const WAVE_LOOT := preload("res://game/bootstrap/app/web_wave_loot.gd")
const MEDKITS := preload("res://game/bootstrap/app/web_medkits.gd")
const REWARDS := preload("res://game/bootstrap/app/web_rewards.gd")
const COIN_HUD := preload("res://game/bootstrap/app/web_coin_hud.gd")
const CREDIT := preload("res://game/features/player/public/kill_credit.gd")
const LEVEL_CAPTION := preload("res://game/bootstrap/app/level_caption.gd")
const TUTORIAL_PRIZE := preload("res://game/bootstrap/app/web_tutorial_prize.gd")


## Safe to call again: the director's signals are connected once.
static func sync(main: Node, director: Node, level: String) -> void:
	if not is_instance_valid(director):
		return
	var campaign := CAMPAIGN.new()
	campaign.load_file()
	director.set("endless", not level.is_empty() and level == campaign.endless_level(PLATFORM.detect_id()))
	director.set("web_source", MAP_MODE.is_web)
	if not director.has_meta(&"web_arena_bound"):
		director.set_meta(&"web_arena_bound", true)
		main.set_meta(&"web_director", director)
		director.connect("wave_announced", _announce.bind(main))
		director.connect("arena_cleared", _complete.bind(main))
		var enemies: Node = main.get("enemies")
		enemies.child_entered_tree.connect(_watch_kills.bind(main))
		for enemy in enemies.get_children():
			_watch_kills(enemy, main)
		main.tree_exiting.connect(end_run.bind(main))
		main.tree_exiting.connect(WALLET.flush)


## Every infected placed or spawned pays coins on its death (web maps only); a Horde's summons pay nothing.
static func _watch_kills(enemy: Node, main: Node) -> void:
	if enemy.has_signal("blood_death") and not enemy.has_meta("summoned_by"):
		enemy.connect("blood_death", _paid.bind(enemy, main))


static func _paid(position: Vector3, _excluded: Array, _death_id: int, enemy: Node, main: Node) -> void:
	if not MAP_MODE.is_web():
		return
	main.set_meta(&"web_last_kill", position)
	var kind := _kind(enemy.scene_file_path)
	var hud := _hud(main)
	for bonus in stats(main).record_kill(kind, WALLET.price(kind), str(enemy.get_meta(CREDIT.META, ""))):
		WALLET.add_coins(int(bonus["coins"]))
		hud.reward(int(bonus["coins"]), _caption(main, bonus))
	WALLET.add_kill(kind)
	hud.sync(WALLET.coins())


## What a bonus popup says under its coins.
static func _caption(main: Node, bonus: Dictionary) -> String:
	match str(bonus["kind"]):
		"melee":
			return main.tr("webRewardMelee")
		"skill":
			return main.tr("webRewardSkill").replace("%d", str(REWARDS.SKILL_BATCH))
	return main.tr("webRewardKills").replace("%d", str(bonus["at"]))


## Tutorial kills are counted for the end screen only; they pay nothing.
static func _watch_tutorial_kill(enemy: Node, main: Node) -> void:
	if enemy.has_signal("blood_death") and not enemy.has_meta("summoned_by"):
		enemy.connect("blood_death", _count_tutorial_kill.bind(enemy, main))


static func _count_tutorial_kill(_position: Vector3, _excluded: Array, _death_id: int, enemy: Node, main: Node) -> void:
	stats(main).record_kill(_kind(enemy.scene_file_path), 0, "")


## What the end screen shows for a finished web run; empty on other maps.
static func summary(main: Node) -> Dictionary:
	if MAP_MODE.is_web() and str(main.get("current_level")) == TUTORIAL_PRIZE.MAP and main.has_meta(&"web_stats"):
		return {"tutorial": true, "kills": stats(main).get("kills")}
	if not MAP_MODE.is_web() or not main.has_meta(&"web_director"):
		return {}
	var run: RefCounted = stats(main)
	var director: Node = main.get_meta(&"web_director")
	return {"waves": maxi(int(director.get("web_wave")), 0), "kills": run.get("kills"), "earned": run.get("earned"),
		"by_kind": run.get("by_kind"), "melee": run.get("melee_kills"), "skill": run.get("skill_kills")}


## The run's kill stats and bonus coins, created with the first kill.
static func stats(main: Node) -> RefCounted:
	if not main.has_meta(&"web_stats"):
		main.set_meta(&"web_stats", REWARDS.new())
	return main.get_meta(&"web_stats")


static func _kind(scene_path: String) -> String:
	for kind: String in SPAWN_CONFIG.ENEMY_SCENES:
		if SPAWN_CONFIG.ENEMY_SCENES[kind] == scene_path:
			return kind
	return "hunger"


## The coin balance and reward popups, created on first use and synced to the wallet.
static func _hud(main: Node) -> CanvasLayer:
	if main.has_meta(&"web_coins_label"):
		return main.get_meta(&"web_coins_label")
	var hud: CanvasLayer = COIN_HUD.new()
	main.add_child(hud)
	hud.start(WALLET.coins())
	main.set_meta(&"web_coins_label", hud)
	return hud


static func _show_coins(main: Node) -> void:
	_hud(main).sync(WALLET.coins())


## A new web run starts from the shop stock: the weapons in the shop's three slots, ammo that fits,
## antidotes and armor. Stock that does not fit stays in the shop.
static func begin_run(main: Node) -> void:
	var level := str(main.get("current_level"))
	TUTORIAL_PRIZE.begin(level)
	main.remove_meta(&"web_stats") # a new run counts from zero
	if MAP_MODE.is_web() and level == TUTORIAL_PRIZE.MAP:
		for enemy in main.get("enemies").get_children():
			_watch_tutorial_kill(enemy, main)
		main.get("enemies").child_entered_tree.connect(_watch_tutorial_kill.bind(main))
	if main.has_meta(&"web_coins_label"):
		main.get_meta(&"web_coins_label").start(WALLET.coins())
	MEDKITS.begin(main)
	if not MAP_MODE.is_web() or main.has_meta(&"web_run"):
		return
	var player: Node = main.get("player")
	var profile := WALLET.profile()
	var loadout: Dictionary = player.call("export_loadout")
	var slots: Array = []
	for id: String in SHOP.take_run_slots(profile):
		slots.append(int(SHOP.WEAPON_INDEX[id]))
	while slots.size() < 3:
		slots.append(-1)
	loadout["slots"] = slots
	player.call("import_loadout", loadout)
	var taken := _stock_into_run(player, profile, {})
	WALLET.mark_dirty()
	main.set_meta(&"web_run", taken)


## Puts shop stock into the live player: ammo that the held weapons can take, antidotes and armor up to their
## maximum. `taken` records the ammo added per pack, so end_run can return what is unspent.
static func _stock_into_run(player: Node, profile: Dictionary, taken: Dictionary) -> Dictionary:
	var held: Array = player.call("carried_weapon_indices")
	for pack: String in SHOP.AMMO_WEAPONS:
		var stock := int(profile["ammo"].get(pack, 0))
		for index: int in SHOP.AMMO_WEAPONS[pack]:
			if stock > 0 and index in held:
				var gun: Node = player.get("weapons")[index]
				var baseline := int(gun.call("carried_ammo"))
				var added := int(gun.call("add_reserve_ammo", stock))
				profile["ammo"][pack] = stock - added
				if taken.has(pack):
					taken[pack][2] += added
				else:
					taken[pack] = [index, baseline, added]
				break
	var syringes := mini(int(profile["supplies"].get("antidote", 0)), int(player.get("max_antidotes")) - int(player.get("antidotes")))
	if syringes > 0 and bool(player.call("add_antidote", syringes)):
		profile["supplies"]["antidote"] -= syringes
	while int(profile["supplies"].get("armor", 0)) > 0 and float(player.get("armor")) < float(player.get("max_armor")):
		player.set("armor", minf(float(player.get("armor")) + SHOP.ARMOR_PLATE, float(player.get("max_armor"))))
		profile["supplies"]["armor"] -= 1
	# Each DNA is one control ampule: the critical threshold rises at once, as with a DNA pickup.
	while int(profile["supplies"].get("dna", 0)) > 0:
		player.get("infection_runtime").call("add_control_ampule")
		profile["supplies"]["dna"] -= 1
	return taken


## Stock bought during a run goes straight into the live player, so the HUD shows it at once.
static func sync_stock(main: Node) -> void:
	if not main.has_meta(&"web_run"):
		return
	var player: Node = main.get("player")
	if not is_instance_valid(player):
		return
	main.set_meta(&"web_run", _stock_into_run(player, WALLET.profile(), main.get_meta(&"web_run")))
	MEDKITS.add_stock(main)
	WALLET.mark_dirty()
	_refresh_hud(main)


## Slots changed in the pause menu reach the live hero at once: its three weapon slots follow the shop's.
## The carried ammo is left as it is.
static func sync_slots(main: Node) -> void:
	if not main.has_meta(&"web_run"):
		return
	var player: Node = main.get("player")
	if not is_instance_valid(player):
		return
	var loadout: Dictionary = player.call("export_loadout")
	loadout.erase("ammo")
	var slots: Array = []
	for raw: Variant in WALLET.profile()["slots"]:
		var id := str(raw)
		slots.append(int(SHOP.WEAPON_INDEX[id]) if not id.is_empty() else -1)
	loadout["slots"] = slots
	player.call("import_loadout", loadout)
	_refresh_hud(main)


## The HUD refreshes in its process step, which pauses with the tree; the pause menu's changes show at once.
static func _refresh_hud(main: Node) -> void:
	var hud := main.get_node_or_null("PrototypeHUD")
	if hud != null and hud.has_method("refresh_now"):
		hud.call("refresh_now")


## Ammo taken into the run and not spent goes back to the shop stock; safe to call twice.
static func end_run(main: Node, completed := false) -> void:
	var screen: Variant = main.get("game_over")
	if is_instance_valid(screen): # the end screen shows the run's numbers beside its buttons
		screen.set("run_summary", summary(main))
		screen.set("prize", TUTORIAL_PRIZE.prepare(str(main.get("current_level")), completed))
	MEDKITS.end(main)
	if not main.has_meta(&"web_run"):
		return
	var taken: Dictionary = main.get_meta(&"web_run")
	main.remove_meta(&"web_run")
	var player: Node = main.get("player")
	if not is_instance_valid(player):
		return
	var profile := WALLET.profile()
	for pack: String in taken:
		var gun: Node = player.get("weapons")[taken[pack][0]]
		var left := clampi(int(gun.call("carried_ammo")) - int(taken[pack][1]), 0, int(taken[pack][2]))
		profile["ammo"][pack] = int(profile["ammo"].get(pack, 0)) + left
	WALLET.mark_dirty()


static func _announce(wave: int, is_boss: bool, main: Node) -> void:
	if main.has_meta(&"web_last_kill"): # the previous wave just ended: its last enemy may drop loot
		WAVE_LOOT.drop(main, main.get_meta(&"web_last_kill"))
		main.remove_meta(&"web_last_kill")
	var caption: CanvasLayer = LEVEL_CAPTION.new()
	caption.caption = main.tr("webWaveHorde") if is_boss else main.tr("webWave").replace("%d", str(wave))
	caption.seconds = 2.0
	main.add_child(caption)
	_show_coins(main)


static func _complete(main: Node) -> void:
	end_run(main)
	if MAP_MODE.is_web() and POOL.is_arena(str(main.get("current_level"))):
		WALLET.mark_beaten(str(main.get("current_level")))
	WALLET.flush()
	if not bool(main.get("_ended")) and not bool(main.get("_dying")):
		main.call("_end_run", "MISSION COMPLETE")
