extends "res://tests/test_base.gd"
## Checks GameSim: that watching changes nothing, that its plays add up, that it can't be broken by
## odd rules, and that no tactic is simply the best. Run from the project folder with:
##   godot --headless --path . --script res://tests/engine_tests.gd


func _initialize() -> void:
	_test_watching()
	_test_plays()
	_test_odd_rules()
	_test_talent()
	_test_goalies()
	_test_tactics()
	_finish()


## Plays the same two teams many times on several threads, taking turns at home.
## Returns { wins, goals, against } for the first team, per game.
func _series(first: Team, second: Team, rules: Dictionary, games: int) -> Dictionary:
	var results: Array = []
	results.resize(games)
	var work := WorkerThreadPool.add_group_task(func(i: int) -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = i * 104729 + 3
		results[i] = GameSim.play(first if i % 2 == 0 else second, second if i % 2 == 0 else first, rules, rng), games, 6)
	WorkerThreadPool.wait_for_group_task_completion(work)
	var totals := {"wins": 0.0, "goals": 0.0, "against": 0.0}
	for i in games:
		var result: GameResult = results[i]
		totals["wins"] += 1.0 if result.winner() == i % 2 else 0.0
		totals["goals"] += result.goals[i % 2]
		totals["against"] += result.goals[1 - i % 2]
	for key: String in totals:
		totals[key] /= games
	return totals


func _twin(team: Team, id: String) -> Team:
	var twin := Team.from_dict(team.to_dict())
	twin.id = id
	twin.backup_chance = 0.0
	twin.tactics = Tactics.complete({})
	for player in team.roster:
		twin.roster.append(Player.from_dict(player.to_dict()))
	return twin


func _text(result: GameResult) -> String:
	var box := {}
	for id: int in result.box:
		box[id] = result.box[id]
	return JSON.stringify([result.to_dict(), box, result.injuries.size()], "", true, true)


func _test_watching() -> void:
	var league := _new_league()
	SeasonCycle.advance(league)
	league.sim_until(10)
	var copy := _copy(league)
	var same := true
	var watched: Array[GameResult] = []
	var today: Fixture = null
	for fixture in league.fixtures:
		if fixture.day == league.day:
			today = fixture
			watched.append(_watch(league, fixture))
	_check(today != null and league.play(today) == watched[-1], "a game that was watched is not played again")
	league.sim_day()
	copy.sim_day()
	var i := 0
	for f in league.fixtures.size():
		if league.fixtures[f].day == league.day - 1:
			same = same and league.fixtures[f].result == watched[i] and _text(copy.fixtures[f].result) == _text(watched[i])
			i += 1
	_check(i > 0 and same, "with the same luck, a watched game goes exactly like a simulated one")
	copy.sim_until(30)
	league.sim_until(30)
	_check(_state(copy) == _state(league), "and nothing else in the league changes either")
	var fixture := league.fixtures[0]
	_check(_text(league.play_with(fixture, 1)) != _text(league.play_with(fixture, 2)), "other luck gives another game")

func _test_plays() -> void:
	var league := _new_league(3)
	var problems := {}
	for i in 60:
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		var home := league.teams[i % 16]
		var away := league.teams[(i + 5) % 16]
		var result := GameSim.play(home, away, league.rules, rng, true)
		var goals: Array[int] = [0, 0]
		var shots: Array[int] = [0, 0]
		var on_ice: Array = [[], []]
		var clock := 0.0
		var period := 0
		for play in result.plays:
			var side: int = play["side"]
			if play["period"] != period:
				period = play["period"]
				clock = 0.0
			if play["time"] < clock - 0.001:
				problems["time runs backwards"] = true
			clock = play["time"]
			match play["play"]:
				"change":
					on_ice[side] = play["players"]
					if (play["players"] as Array).size() < 3 or (play["players"] as Array).size() > 6:
						problems["%d skaters" % (play["players"] as Array).size()] = true
				"goal":
					goals[side] += 1
				"shot":
					if play["result"] in ["goal", "save"]:
						shots[side] += 1
					if absf(play["x"]) > 30.5 or absf(play["y"]) > 13.0:
						problems["a shot from outside the rink"] = true
			if side >= 0 and play.has("player") and not play["play"] in ["freeze", "misplay", "goalie_pulled", "goalie_back", "injury", "penalty", "fight"] and not play["player"] in on_ice[side]:
				problems["%s by someone on the bench" % play["play"]] = true
		if result.decided_in == "SO":
			goals[result.winner()] += 1
		if goals != result.goals or shots != result.shots:
			problems["plays and score differ"] = true
		var saves := 0.0
		var time := 0.0
		var plus := 0.0
		for player in home.roster:
			var line: Dictionary = result.box.get(player.id, {})
			if player.is_goalie():
				saves += line.get("sv", 0.0)
			else:
				time += line.get("toi", 0.0)
		for player in home.roster + away.roster:
			plus += result.box.get(player.id, {}).get("pm", 0.0)
		if time < 3600.0 * 4.6 or time > 3900.0 * 5.3:
			problems["%.0f skater minutes" % (time / 60.0)] = true
		if absf(plus) > 12.0:
			problems["plus/minus adds up to %.0f" % plus] = true
	_check(problems.is_empty(), "the play-by-play adds up to the result %s" % ", ".join(problems.keys()))


func _test_odd_rules() -> void:
	var league := _new_league(5)
	var finished := true
	for change: Dictionary in [
		{"penalties": 5.0, "fighting": 10.0, "injuries": 10.0}, {"penalties": 0.0}, {"overtime_skaters": 4, "shootout": false}, {"overtime_skaters": 5},
		{"periods": 1, "period_minutes": 1}, {"periods": 9, "period_minutes": 60}, {"overtime_minutes": 0}, {"overtime_minutes": 1, "endless_overtime": true, "shootout": false},
	]:
		for i in 12:
			var rng := RandomNumberGenerator.new()
			rng.seed = i
			var result := GameSim.play(league.teams[i], league.teams[15 - i], league.rules.merged(change, true), rng, i % 2 == 0)
			finished = finished and result.team_stats.size() == 2
			if bool(change.get("endless_overtime", false)):
				finished = finished and result.winner() != -1
			if change.get("penalties", 1.0) == 0.0:
				finished = finished and result.team_stats[0]["pim"] + result.team_stats[1]["pim"] == 0
	_check(finished, "games finish under all kinds of rules")


## Better players must win more, without making the result certain.
## Limits: over 32,000 games the team with the better goalie wins 54%. With 6,000 games chance moves that by 0.65 points
## (one standard error), so 52 to 57% is three of those or more to either side. The skaters are far from their limits.
func _test_talent() -> void:
	var league := _new_league(4)
	var even := _twin(league.teams[0], "EVEN")
	for group: String in ["skaters", "goalie"]:
		var better := _twin(league.teams[0], "BETTER")
		for player in better.roster:
			if player.is_goalie() == (group == "goalie"):
				for key: String in player.ratings:
					player.set_rating(key, mini(int(player.ratings[key]) + 5, 99))
		var share: float = _series(better, even, league.rules, 6000 if group == "goalie" else 1500)["wins"]
		var limits: Array = [0.52, 0.57] if group == "goalie" else [0.55, 0.80]
		_check(share > limits[0] and share < limits[1], "a team with 5 points better %s wins %.1f%% of its games" % [group, share * 100.0])


## Without a backup, a goalie plays even when his ratings are made lower.
func _with_one_goalie(team: Team, id: String) -> Team:
	var twin := _twin(team, id)
	for backup: Player in twin.depth("G").slice(1):
		twin.roster.erase(backup)
	return twin


## An elite goalie changes a season and a weak one costs one, but either can have any kind of night.
func _test_goalies() -> void:
	const GAMES := 3000
	var league := _new_league(4)
	var even := _with_one_goalie(league.teams[0], "EVEN")
	var got := {}
	for level: int in [70, 95]:
		var team := _with_one_goalie(league.teams[0], "TRYING")
		var goalie := team.depth("G")[0]
		goalie.id += 100000
		for key: String in Player.GOALIE_RATINGS:
			goalie.set_rating(key, level)
			even.depth("G")[0].set_rating(key, 80)
		for each: Player in [goalie, even.depth("G")[0]]:
			for key: String in each.tendencies:
				each.tendencies[key] = 50
		var results: Array = []
		results.resize(GAMES)
		var work := WorkerThreadPool.add_group_task(func(i: int) -> void:
			var rng := RandomNumberGenerator.new()
			rng.seed = i * 104729 + 5
			results[i] = GameSim.play(team if i % 2 == 0 else even, even if i % 2 == 0 else team, league.rules, rng), GAMES, 6)
		WorkerThreadPool.wait_for_group_task_completion(work)
		var found := {"wins": 0.0, "poor": 0.0, "shutouts": 0.0, "scores": {}}
		var totals := {}
		for i in GAMES:
			var line: Dictionary = results[i].box[goalie.id]
			Player.add_totals(totals, line)
			found["wins"] += (1.0 if results[i].winner() == i % 2 else 0.0) / GAMES
			found["poor"] += (1.0 if Player.save_percentage(line) < 0.850 else 0.0) / GAMES
			found["shutouts"] += line.get("so", 0.0)
			if i < 100:
				found["scores"][JSON.stringify([results[i].goals, results[i].shots, results[i].scoring])] = true
		found["saves"] = Player.save_percentage(totals)
		got[level] = found
	var weak: Dictionary = got[70]
	var elite: Dictionary = got[95]
	# 25 points are worth about 0.034. The standard error of the difference is 0.0014.
	var gap: float = elite["saves"] - weak["saves"]
	_check(gap > 0.027 and gap < 0.042, "a goalie at 95 stops %.3f and one at 70 %.3f" % [elite["saves"], weak["saves"]])
	_check(elite["wins"] > 0.55 and elite["wins"] < 0.68 and weak["wins"] < 0.45 and weak["wins"] > 0.33, "in front of the same team they win %.0f%% and %.0f%%" % [elite["wins"] * 100.0, weak["wins"] * 100.0])
	_check(elite["poor"] > 0.03 and weak["shutouts"] > GAMES * 0.01, "the best still has %.0f%% of his nights under .850, and the weak one %.0f shutouts in %d games" % [elite["poor"] * 100.0, weak["shutouts"], GAMES])
	_check(elite["scores"].size() == 100 and weak["scores"].size() == 100, "the same game played 100 times goes 100 different ways")

	var team := _twin(league.teams[0], "RESTED")
	var starter := team.depth("G")[0]
	team.backup_chance = 0.3
	var luck := RandomNumberGenerator.new()
	luck.seed = 9
	var starts := {}
	for days_off: int in [1, 2]:
		starter.starts_in_row = 0
		starts[days_off] = 0.0
		for i in 4000:
			var rested := starter.starts_in_row == 0
			var starts_tonight: bool = team.lineup(luck, 2 if rested else days_off)["goalie"] == starter
			starts[days_off] += 1.0 / 4000.0 if starts_tonight else 0.0
			starter.starts_in_row = starter.starts_in_row + 1 if starts_tonight else 0
	_check(starts[2] > 0.62 and starts[2] < 0.82 and starts[1] < 0.6, "a starter plays %.0f%% of the games two days apart, and %.0f%% when there is one every day" % [starts[2] * 100.0, starts[1] * 100.0])
	var sim := GameSim.new()
	sim._rules = league.rules
	starter.starts_in_row = 0
	var fresh := sim._goalie_tired(starter, 1) + sim._goalie_tired(starter, 2)
	starter.starts_in_row = 4
	var usual := sim._goalie_tired(starter, 2)
	var yesterday := sim._goalie_tired(starter, 1)
	starter.starts_in_row = 60
	var worn := sim._goalie_tired(starter, 2)
	_check(fresh == 0.0 and usual == 0.0 and yesterday > 1.0 and worn > 1.0 and worn < 6.0, "playing yesterday costs him %.1f points and never having a night off %.1f" % [yesterday, worn])

func _test_tactics() -> void:
	var league := _new_league(6)
	for topic: String in Tactics.OPTIONS:
		for choice: String in (Tactics.OPTIONS[topic] as Dictionary).keys().slice(1):
			var usual := _twin(league.teams[2], "USUAL")
			var trying := _twin(league.teams[2], "TRYING")
			trying.tactics[topic] = choice
			var got := _series(trying, usual, league.rules, 3000)
			_check(absf(got["wins"] - 0.5) < 0.055, "%s / %s wins %.1f%%: %.2f goals for, %.2f against" % [topic, choice, got["wins"] * 100.0, got["goals"], got["against"]])