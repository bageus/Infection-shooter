extends RefCounted
## Arena run stats and the bonus coins a run earns on top of the price of each kill: kill milestones,
## melee kills and kills with active abilities. One instance lives for one run.

const MELEE_COINS := 10
const SKILL_BATCH := 10
const SKILL_COINS := 10
## Kills 10 and 20 pay 5, 50 pays 10; from 100 every 50 kills up to 500 pay 10 more than the one before
## (100: 20 ... 500: 100); after 500 every 100 kills pay 100.
const FIRST_MILESTONES := {10: 5, 20: 5, 50: 10}
const STEP_FROM := 100
const STEP_TO := 500
const STEP_KILLS := 50
const STEP_COINS := 10
const LATE_KILLS := 100
const LATE_COINS := 100

var kills := 0
var melee_kills := 0
var skill_kills := 0
var by_kind := {}
## Coins earned this run: kill prices plus every bonus.
var earned := 0


## Bonus coins for reaching exactly `total` kills; 0 when it is not a milestone.
static func milestone_bonus(total: int) -> int:
	if FIRST_MILESTONES.has(total):
		return int(FIRST_MILESTONES[total])
	if total >= STEP_FROM and total <= STEP_TO and total % STEP_KILLS == 0:
		return floori(float(total) / STEP_KILLS) * STEP_COINS
	if total > STEP_TO and total % LATE_KILLS == 0:
		return LATE_COINS
	return 0


## Counts a kill worth `price` coins; `source` is "melee", "skill" or "" for everything else.
## Returns the bonuses it unlocked: [{"kind": "milestone"|"melee"|"skill", "coins": int, "at": int}].
func record_kill(enemy_kind: String, price: int, source: String) -> Array[Dictionary]:
	kills += 1
	by_kind[enemy_kind] = int(by_kind.get(enemy_kind, 0)) + 1
	earned += price
	var bonuses: Array[Dictionary] = []
	if source == "melee":
		melee_kills += 1
		bonuses.append({"kind": "melee", "coins": MELEE_COINS, "at": melee_kills})
	elif source == "skill":
		skill_kills += 1
		if skill_kills % SKILL_BATCH == 0:
			bonuses.append({"kind": "skill", "coins": SKILL_COINS, "at": skill_kills})
	var milestone := milestone_bonus(kills)
	if milestone > 0:
		bonuses.append({"kind": "milestone", "coins": milestone, "at": kills})
	for bonus in bonuses:
		earned += int(bonus["coins"])
	return bonuses
