extends RefCounted
## Marks which of the player's attacks last hurt an infected, so a kill can be credited to it
## ("melee" or "skill"). A bullet or blast clears the mark (infected_capsule).

const META := &"kill_credit"


static func hit(enemy: Node, source: StringName, amount: float) -> void:
	enemy.set_meta(META, source)
	enemy.call("take_damage", amount)
