extends "res://tests/test_base.gd"
## Checks that sport stays uncertain and that good decisions pay. Favorites win about as often as in the real NHL, a
## season is decided by both talent and luck, and a GM who knows what he is doing beats one who doesn't.
## The real numbers come from five years of NHL betting lines and standings (2021-22 to 2025-26). See "Upsets and
## difficulty" in README.md. Run from the project folder with:
##   godot --headless --path . --script res://tests/upset_tests.gd
## Add -- games, seasons or managers to run only that part.

const GmCareer := preload("res://tests/gm_career.gd")

## 160 pairings from the schedule, each played 40 times with other luck. A win rate over all 6400 games has a standard
## error of about 0.6 points, and up to 2 in the smaller groups below.
const PAIRINGS := 160
const TIMES := 40


func _initialize() -> void:
	var parts := {"games": _test_games, "seasons": _test_seasons, "managers": _test_managers}
	var wanted := OS.get_cmdline_user_args()
	for part: String in parts:
		if wanted.is_empty() or part in wanted:
			(parts[part] as Callable).call()
	_finish()


func _test_games() -> void:
	var league := _new_league(3)
	SeasonCycle.start_season(league)
	var step := league.fixtures.size() / PAIRINGS
	var results: Array = []
	results.resize(PAIRINGS * TIMES)
	var work := WorkerThreadPool.add_group_task(func(i: int) -> void:
		var fixture := league.fixtures[i / TIMES * step]
		var rng := RandomNumberGenerator.new()
		rng.seed = i * 7919 + 5
		results[i] = GameSim.play(fixture.home, fixture.away, league.rules, rng), results.size(), 6)
	WorkerThreadPool.wait_for_group_task_completion(work)

	var always_same := 0
	var spread := 0.0
	var noise := 0.0
	# Favorites by how much stronger they are, as [wins, games]. Playing at home is worth about half a point of strength.
	var groups := {"even": [0, 0], "slight": [0, 0], "clear": [0, 0], "heavy": [0, 0]}
	var all := [0, 0]
	var covers := 0
	var by_one := 0
	var by_four := 0
	var overtime := 0
	for pairing in PAIRINGS:
		var fixture := league.fixtures[pairing * step]
		var gap := fixture.home.strength() - fixture.away.strength() + 0.5
		var size := absf(gap)
		var group: Array = groups["even" if size < 0.7 else ("slight" if size < 1.7 else ("clear" if size < 3.2 else "heavy"))]
		var home_wins := 0
		for i in TIMES:
			var result: GameResult = results[pairing * TIMES + i]
			var margin := result.goals[0] - result.goals[1]
			home_wins += 1 if margin > 0 else 0
			var lead := margin if gap >= 0.0 else -margin
			for count: Array in [group, all]:
				count[0] += 1 if lead > 0 else 0
				count[1] += 1
			covers += 1 if lead >= 2 else 0
			by_one += 1 if absi(margin) == 1 else 0
			by_four += 1 if absi(margin) >= 4 else 0
			overtime += 1 if result.decided_in != "REG" else 0
		always_same += 1 if home_wins in [0, TIMES] else 0
		var chance := float(home_wins) / TIMES
		spread += pow(chance - 0.535, 2.0) / PAIRINGS
		noise += chance * (1.0 - chance) / (TIMES - 1) / PAIRINGS
	var games := float(results.size())
	var rate := func(count: Array) -> float: return 100.0 * count[0] / maxi(count[1], 1)
	_check(always_same == 0, "anyone can win: no team won all %d meetings with the same opponent (%d did)" % [TIMES, always_same])
	var favorites: float = rate.call(all)
	_check(favorites > 55.5 and favorites < 63.5, "the better team wins %.1f%% of games (NHL favorites: 56 to 60)" % favorites)
	var even: float = rate.call(groups["even"])
	var slight: float = rate.call(groups["slight"])
	var clear: float = rate.call(groups["clear"])
	var heavy: float = rate.call(groups["heavy"])
	_check(even > 45.0 and even < 57.0, "between equals it is a coin flip (%.1f%%)" % even)
	_check(slight > 50.0 and slight < 61.0, "slight underdogs win often (favorites %.1f%%, NHL about 55)" % slight)
	_check(clear > 56.0 and clear < 69.0, "clear favorites win %.1f%% (NHL 60 to 65)" % clear)
	_check(heavy > 66.0 and heavy < 84.0, "even heavy favorites lose one in four or so (they win %.1f%%, NHL 70 to 80)" % heavy)
	var real_spread := sqrt(maxf(spread - noise, 0.0))
	_check(real_spread > 0.09 and real_spread < 0.17, "true win chances differ by %.3f from game to game (NHL about 0.10 to 0.13)" % real_spread)
	_check(covers / games > 0.32 and covers / games < 0.41, "favorites win by two or more in %.1f%% of games (NHL 33 to 39)" % (100.0 * covers / games))
	_check(by_one / games > 0.38 and by_one / games < 0.47, "%.1f%% of games are decided by one goal (NHL 40 to 42)" % (100.0 * by_one / games))
	_check(by_four / games > 0.12 and by_four / games < 0.20, "%.1f%% are blowouts by four or more (NHL 15 to 17)" % (100.0 * by_four / games))
	_check(overtime / games > 0.18 and overtime / games < 0.26, "%.1f%% need overtime (NHL 21 to 23)" % (100.0 * overtime / games))


## Three first seasons. The spread of points has a standard error of about 7% over 96 teams.
func _test_seasons() -> void:
	var spreads := 0.0
	var by_level := {}
	var found := 0.0
	const LEAGUES := 3
	for number in LEAGUES:
		var league := _new_league(20 + number)
		league.user_team = null
		SeasonCycle.start_season(league)
		var strengths := league.teams.map(func(team: Team) -> float: return team.strength())
		while not league.is_season_over():
			league.sim_day()
		var points := league.teams.map(func(team: Team) -> float: return team.points(league.rules) * 82.0 / league.rules["games_per_team"])
		spreads += _spread(points) / LEAGUES
		found += _relation(strengths, points) / LEAGUES
		for i in league.teams.size():
			(by_level.get_or_add(league.teams[i].level, []) as Array).append(points[i])
	_check(spreads > 12.5 and spreads < 21.0, "teams differ by %.1f points in the standings (NHL 13 to 20, 16.9 on average)" % spreads)
	_check(found > 0.55 and found < 0.92, "the best team on paper often, but not always, finishes high (r %.2f)" % found)
	var averages: Array[float] = []
	for level in TeamLevels.LEVELS:
		var total := 0.0
		for points: float in by_level[level]:
			total += points / by_level[level].size()
		averages.append(total)
	_check(averages[0] > averages[1] and averages[1] > averages[2] and averages[2] > averages[3], "contenders %.0f points, middle %.0f, needs help %.0f, dumpster fires %.0f" % averages)


## Careers of simulated GMs with the same teams in the same leagues. See gm_career.gd. In 18 careers of six years each the
## clever GM had about 7 points a season more than the passive one, and the beginner about 19 fewer. Six careers of three
## years leave a standard error of about 5 on such a difference, so this only checks the order and the largest gap. Takes some minutes.
func _test_managers() -> void:
	const LEAGUES := 6
	const YEARS := 3
	var points := {}
	for type: String in ["passive", "beginner", "knowledgeable"]:
		points[type] = []
		for number in LEAGUES:
			var gm := GmCareer.new()
			gm.run(type, 40 + number, 4 + number * 5, YEARS)
			for row in gm.rows:
				points[type].append(row["pts"])
	var mean := func(type: String) -> float: return points[type].reduce(func(sum: float, x: float) -> float: return sum + x, 0.0) / points[type].size()
	var good: float = mean.call("knowledgeable")
	var idle: float = mean.call("passive")
	var bad: float = mean.call("beginner")
	print("      points a season: knowledgeable %.1f, passive %.1f, beginner %.1f" % [good, idle, bad])
	_check(good > bad + 10.0, "a GM who knows what he is doing is far ahead of a careless one")
	_check(good > idle, "a GM who knows what he is doing beats one who does nothing")
	_check(idle > bad, "and doing nothing beats buying names without a plan")


func _spread(values: Array) -> float:
	var mean: float = values.reduce(func(sum: float, x: float) -> float: return sum + x, 0.0) / values.size()
	return sqrt(values.reduce(func(sum: float, x: float) -> float: return sum + (x - mean) * (x - mean), 0.0) / values.size())


func _relation(a: Array, b: Array) -> float:
	var mean_a: float = a.reduce(func(sum: float, x: float) -> float: return sum + x, 0.0) / a.size()
	var mean_b: float = b.reduce(func(sum: float, x: float) -> float: return sum + x, 0.0) / b.size()
	var total := 0.0
	for i in a.size():
		total += (a[i] - mean_a) * (b[i] - mean_b)
	return total / a.size() / _spread(a) / _spread(b)