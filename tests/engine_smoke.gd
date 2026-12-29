extends "res://tests/match_tests.gd"
## Fast, deterministic 3D match director checks before longer match tests.
## godot --headless --path . --script res://tests/engine_smoke.gd

func _initialize() -> void:
	var league := _new_league(2)
	var rules := league.rules.merged({"period_minutes": 2, "overtime_minutes": 1}, true)
	for game_seed in [100, 101, 102]:
		var seen := _follow(league.teams[0], league.teams[3], rules, game_seed)
		var sim: MatchDirector = seen["sim"]
		var result: GameResult = seen["result"]
		print("Match %d: %d steps, %s, %s" % [game_seed, seen["steps"], str(sim.goals), sim.result.decided_in])
		_check(sim.is_finished(), "match reaches final whistle")
		_check(sim.goals == result.goals and sim.shots == result.shots, "displayed final score and shots match the simulation")
		_check(_goals_match(seen), "goals are shown at the recorded time and by the recorded scorer")
		_check(_all_acted(seen), "recorded plays are all acted out")
		_check(seen["fast"] == 0 and seen["far"] == 0, "skaters stay within speed and rink limits")
		_check(seen["wrong_ice"] == 0 and seen["lost"] == 0, "players remain accounted for through lines and penalties")
	_finish()
