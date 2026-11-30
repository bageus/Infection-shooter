extends SceneTree

const REWARDS := preload("res://game/bootstrap/app/web_rewards.gd")
var failures := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + what)


func _init() -> void:
	var expected := {9: 0, 10: 5, 20: 5, 30: 0, 50: 10, 100: 20, 150: 30, 200: 40, 250: 50, 450: 90, 500: 100, 510: 0, 550: 0, 600: 100, 700: 100}
	for kills: int in expected:
		_check(REWARDS.milestone_bonus(kills) == expected[kills], "milestone at %d kills pays %d" % [kills, expected[kills]])
	var run := REWARDS.new()
	var bonuses: Array[Dictionary] = []
	for _i in 9:
		_check(run.record_kill("hunger", 1, "").is_empty(), "no bonus before the tenth kill")
	bonuses = run.record_kill("brute", 3, "")
	_check(bonuses.size() == 1 and bonuses[0]["kind"] == "milestone" and bonuses[0]["coins"] == 5, "tenth kill pays the 5 coin milestone")
	_check(run.kills == 10 and run.by_kind == {"hunger": 9, "brute": 1} and run.earned == 9 + 3 + 5, "stats count kills, kinds and coins")
	bonuses = run.record_kill("hunger", 1, "melee")
	_check(run.melee_kills == 1 and bonuses.size() == 1 and bonuses[0]["kind"] == "melee" and bonuses[0]["coins"] == 10, "a melee kill pays 10")
	var skilled := REWARDS.new()
	var paid := 0
	for _i in 25:
		for bonus in skilled.record_kill("hunger", 1, "skill"):
			if bonus["kind"] == "skill":
				paid += int(bonus["coins"])
	_check(skilled.skill_kills == 25 and paid == 20, "every ten ability kills pay 10")
	var both := REWARDS.new()
	for _i in 9:
		both.record_kill("hunger", 1, "")
	_check(both.record_kill("hunger", 1, "melee").size() == 2, "a melee kill on a milestone pays both")
	print("web rewards tests: %d failures" % failures)
	quit(1 if failures > 0 else 0)
