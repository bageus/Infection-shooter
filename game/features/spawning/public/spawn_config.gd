extends RefCounted
## Authored waves of one spawn point: plain data, no scenes or physics.
## {"queues": [queue, ...]}; queues run independently and each one fires once.
## queue: {"enemies": [{"enemy": id, "count": int}, ...], "interval": float, "rule": id, "batch": int,
##  "start": id, "trigger": id, "delay": float, "health": float, "damage": float}
## (health and damage are percents of the enemy's base values). The first queue always starts by
## trigger. A flat legacy config {"enemy", "count", ...} is read as a single queue.

## Enemy kinds a point can spawn, in palette order.
const ENEMIES: Array[String] = ["hunger", "revenant", "brute", "titan", "colossus", "horde"]
const ENEMY_LABELS: Array[String] = ["Hunger", "Revenant", "Brute", "Titan", "Colossus", "Horde"]
const ENEMY_SCENES := {
	"hunger": "res://game/features/infected/public/infected_hunger.tscn",
	"revenant": "res://game/features/infected/public/infected_revenant.tscn",
	"brute": "res://game/features/infected/public/infected_brute.tscn",
	"titan": "res://game/features/infected/public/infected_titan.tscn",
	"colossus": "res://game/features/infected/public/infected_colossus.tscn",
	"horde": "res://game/features/infected/public/infected_horde.tscn",
}
## Costume skins, in palette order. Only these kinds wear them; the rest always spawn "normal".
const SKINS: Array[String] = ["normal", "no_tie", "janitor", "guard", "scientist", "hazmat"]
const SKIN_LABELS: Array[String] = ["Обычный", "Без галстука", "Уборщик", "Охранник", "Учёный", "Герметичный костюм"]
const SKIN_SHORT_LABELS: Array[String] = ["Обычн.", "Без гал.", "Уборщ.", "Охран.", "Учёный", "Герм."]
const SKIN_ENEMIES: Array[String] = ["hunger", "brute", "revenant"]
## Auto split of a 100% share: the usual suit 50/50 with janitors and guards mixed in as 20%.
## Scientists and hazmat suits are never mixed in automatically.
const SKIN_AUTO := {"normal": 40.0, "no_tie": 40.0, "janitor": 10.0, "guard": 10.0, "scientist": 0.0, "hazmat": 0.0}
## stream: one per interval; burst: a batch per interval; refill: one per
## interval while fewer than `batch` of this point's infected are alive.
const RULES: Array[String] = ["stream", "burst", "refill"]
const RULE_LABELS: Array[String] = ["Поток: по одному", "Пачками", "Подпитка: держать рядом"]
## any: the first death among the linked infected starts the wave; all: the last one.
const TRIGGERS: Array[String] = ["any", "all"]
const TRIGGER_LABELS: Array[String] = ["Любой из связанных", "Все связанные"]
## How a queue after the first one starts: `time` seconds after the previous queue
## started, or by the death of the infected linked to it (`trigger`).
const STARTS: Array[String] = ["time", "trigger"]
const START_LABELS: Array[String] = ["Через время после предыдущей", "По триггеру"]
## Loot of the infected this point spawns: auto = the usual enemy drops, none = nothing,
## manual = the usual drops with the chance (percent) that a dead infected drops anything.
const LOOT_MODES: Array[String] = ["auto", "none", "manual"]
const LOOT_LABELS: Array[String] = ["Авто", "Нет", "Вручную"]
const LOOT_CHANCE_DEFAULT := 50.0
const QUEUES_MAX := 8
const ENTRIES_MAX := 6
const DELAY_MAX := 600.0
const COUNT_MAX := 200
const BATCH_MAX := 30
const INTERVAL_MIN := 0.1
const INTERVAL_MAX := 60.0
const STAT_MIN := 50.0
const STAT_MAX := 200.0


static func defaults() -> Dictionary:
	return {"queues": [default_queue()], "loot": default_loot()}


static func default_loot() -> Dictionary:
	return {"mode": "auto", "chance": LOOT_CHANCE_DEFAULT}


static func default_queue() -> Dictionary:
	return {
		"enemies": [{"enemy": "hunger", "count": 20}], "interval": 1.0, "rule": "stream", "batch": 5,
		"start": "trigger", "trigger": "any", "delay": 10.0, "health": 100.0, "damage": 100.0,
	}


## Always returns a usable config; unknown ids and out-of-range numbers are repaired.
static func sanitize(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return defaults()
	var source: Dictionary = raw
	var queues: Array[Dictionary] = []
	if source.get("queues") is Array:
		for entry: Variant in source["queues"]:
			if queues.size() < QUEUES_MAX:
				queues.append(sanitize_queue(entry))
	if queues.is_empty():
		queues.append(sanitize_queue(source))
	queues[0]["start"] = "trigger"
	var result := {"queues": queues, "loot": sanitize_loot(source.get("loot"))}
	if source.get("web") is Dictionary:
		result["web"] = sanitize_web(source["web"])
	return result


## Web arena settings of a hole (only present on web maps). role "wave": the first queue is the
## wave 1 queue and grows each wave (see web_waves.gd). role "boss": spawns one Horde in `boss_wave`.
## unlocks: [{enemy, from_wave, share (% of the wave replaced at from_wave), step (more replaced per
## wave), cap (most replaced of that kind)}]; the new kind replaces the first kind of the queue.
const WEB_ROLES: Array[String] = ["wave", "boss"]
const WEB_ROLE_LABELS: Array[String] = ["Волны", "Орда (босс)"]
const WEB_UNLOCKS_MAX := 4
const WAVE_MAX := 200


static func default_web() -> Dictionary:
	return {"role": "wave", "add": 2, "min": 5, "max": 40, "alive": 60, "health_step": 5.0, "damage_step": 5.0, "unlocks": [], "boss_wave": 10}


static func default_unlock() -> Dictionary:
	return {"enemy": "revenant", "from_wave": 3, "share": 10.0, "step": 1, "cap": 15}


static func sanitize_web(raw: Variant) -> Dictionary:
	var web := default_web()
	if not raw is Dictionary:
		return web
	var source: Dictionary = raw
	if str(source.get("role", "")) in WEB_ROLES:
		web["role"] = str(source["role"])
	for key: String in ["add", "min", "max", "alive"]:
		if _number(source.get(key)):
			web[key] = clampi(int(source[key]), 0 if key == "add" else 1, COUNT_MAX)
	web["max"] = maxi(int(web["max"]), int(web["min"]))
	for key: String in ["health_step", "damage_step"]:
		if _number(source.get(key)):
			web[key] = clampf(float(source[key]), 0.0, 50.0)
	if _number(source.get("boss_wave")):
		web["boss_wave"] = clampi(int(source["boss_wave"]), 1, WAVE_MAX)
	var unlocks: Array[Dictionary] = []
	if source.get("unlocks") is Array:
		for item: Variant in source["unlocks"]:
			if unlocks.size() < WEB_UNLOCKS_MAX and item is Dictionary:
				unlocks.append(_unlock(item))
	web["unlocks"] = unlocks
	return web


static func _unlock(source: Dictionary) -> Dictionary:
	var unlock := default_unlock()
	if str(source.get("enemy", "")) in ENEMIES:
		unlock["enemy"] = str(source["enemy"])
	if _number(source.get("from_wave")):
		unlock["from_wave"] = clampi(int(source["from_wave"]), 1, WAVE_MAX)
	if _number(source.get("share")):
		unlock["share"] = clampf(float(source["share"]), 0.0, 100.0)
	for key: String in ["step", "cap"]:
		if _number(source.get(key)):
			unlock[key] = clampi(int(source[key]), 0, COUNT_MAX)
	return unlock


## Unknown modes fall back to auto (the usual drops), so maps saved before this setting keep them.
static func sanitize_loot(raw: Variant) -> Dictionary:
	var loot := default_loot()
	if raw is Dictionary:
		var source: Dictionary = raw
		if str(source.get("mode", "")) in LOOT_MODES:
			loot["mode"] = str(source["mode"])
		if _number(source.get("chance")):
			loot["chance"] = clampf(float(source["chance"]), 0.0, 100.0)
	return loot


static func sanitize_queue(raw: Variant) -> Dictionary:
	var config := default_queue()
	if not raw is Dictionary:
		return config
	var source: Dictionary = raw
	for key: String in ["rule", "trigger", "start"]:
		var allowed: Array[String] = RULES if key == "rule" else (TRIGGERS if key == "trigger" else STARTS)
		if str(source.get(key, "")) in allowed:
			config[key] = str(source[key])
	if _number(source.get("batch")):
		config["batch"] = clampi(int(source["batch"]), 1, BATCH_MAX)
	if _number(source.get("interval")):
		config["interval"] = clampf(float(source["interval"]), INTERVAL_MIN, INTERVAL_MAX)
	if _number(source.get("delay")):
		config["delay"] = clampf(float(source["delay"]), 0.0, DELAY_MAX)
	for key: String in ["health", "damage"]:
		if _number(source.get(key)):
			config[key] = clampf(float(source[key]), STAT_MIN, STAT_MAX)
	var entries: Array[Dictionary] = []
	if source.get("enemies") is Array:
		for entry: Variant in source["enemies"]:
			if entries.size() < ENTRIES_MAX and entry is Dictionary:
				entries.append(_entry(entry))
	elif source.has("enemy") or source.has("count"):
		entries.append(_entry(source))
	if not entries.is_empty():
		config["enemies"] = entries
	return config


static func _entry(source: Dictionary) -> Dictionary:
	var id := str(source.get("enemy", ""))
	var count: Variant = source.get("count")
	var entry := {"enemy": id if id in ENEMIES else "hunger", "count": clampi(int(count), 1, COUNT_MAX) if _number(count) else 20}
	var skins := _manual_skins(source.get("skins"))
	if not skins.is_empty():
		entry["skins"] = skins
	return entry


## Manual skin percents of one entry: only known skins with numbers. Missing skins follow the auto split.
static func _manual_skins(raw: Variant) -> Dictionary:
	var manual := {}
	if raw is Dictionary:
		for skin: String in SKINS:
			if _number(raw.get(skin)):
				manual[skin] = clampf(float(raw[skin]), 0.0, 100.0)
	return manual


## Share (percent) of every skin for an entry: manual values stay as set, the rest of the
## total is split by the auto ratios. Sums to 100 unless the manual values already exceed it.
static func skin_shares(manual: Dictionary) -> Dictionary:
	var shares := {}
	var manual_total := 0.0
	var auto_total := 0.0
	for skin: String in SKINS:
		if manual.has(skin):
			shares[skin] = float(manual[skin])
			manual_total += float(manual[skin])
		else:
			auto_total += float(SKIN_AUTO[skin])
	var rest := maxf(0.0, 100.0 - manual_total)
	for skin: String in SKINS:
		if not manual.has(skin):
			shares[skin] = rest * float(SKIN_AUTO[skin]) / auto_total if auto_total > 0.0 else 0.0
	return shares


## Sets one skin's manual share; the other manual shares stay as they are. Stored in the entry as "skins".
static func with_skin_share(manual: Dictionary, skin: String, percent: float) -> Dictionary:
	var result := manual.duplicate()
	result[skin] = clampf(percent, 0.0, 100.0)
	return result


## Skin of one spawned infected: picks by weight from `roll` (0 up to 1). Kinds without costumes stay "normal".
static func pick_skin(enemy_id: String, manual: Dictionary, roll: float) -> String:
	if not enemy_id in SKIN_ENEMIES:
		return "normal"
	var shares := skin_shares(manual)
	var total := 0.0
	for skin: String in SKINS:
		total += float(shares[skin])
	if total <= 0.0:
		return "normal"
	var at := roll * total
	for skin: String in SKINS:
		at -= float(shares[skin])
		if at < 0.0 and float(shares[skin]) > 0.0:
			return skin
	return "normal"


## Infected a queue spawns in total.
static func total_count(queue: Dictionary) -> int:
	var total := 0
	for entry: Dictionary in queue["enemies"]:
		total += int(entry["count"])
	return total


## Id that links a placed infected to one queue of a point: the bare point id for the
## first queue (as before queues existed), "<id>#<n>" for the others.
static func link_key(point_id: String, queue_index: int) -> String:
	return point_id if queue_index <= 0 else "%s#%d" % [point_id, queue_index]


## Inverse of link_key: [point_id, queue_index].
static func split_link(key: String) -> Array:
	var cut := key.rfind("#")
	if cut > 0 and key.substr(cut + 1).is_valid_int():
		return [key.substr(0, cut), int(key.substr(cut + 1))]
	return [key, 0]


static func scene_path(enemy_id: String) -> String:
	return str(ENEMY_SCENES.get(enemy_id, ENEMY_SCENES["hunger"]))


static func enemy_label(enemy_id: String) -> String:
	return ENEMY_LABELS[maxi(ENEMIES.find(enemy_id), 0)]


## One line for lists and the planner marker: "Hunger ×20 + Brute ×3 · 2 оч.".
static func summary(config: Dictionary) -> String:
	var queues: Array = sanitize(config)["queues"]
	return queue_summary(queues[0]) + (" · %d оч." % queues.size() if queues.size() > 1 else "")


static func queue_summary(queue: Dictionary) -> String:
	var parts: Array[String] = []
	for entry: Dictionary in queue["enemies"]:
		parts.append("%s ×%d" % [enemy_label(str(entry["enemy"])), int(entry["count"])])
	return " + ".join(parts)


static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))
