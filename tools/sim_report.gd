extends SceneTree
## Plays whole seasons and prints how they compare with ten real seasons of top-level hockey:
## 12,282 games from 2016-17 to 2025-26. Averages show whether the hockey is right. The spreads show
## whether luck and skill are mixed the way they really are.
##   godot --headless --path . --script res://tools/sim_report.gd -- 12
## The number is how many seasons to play, each with a new league.

const GAMES_PER_TEAM := 82
## What: [real value, how far off is still fine]. Per team and game unless it says otherwise.
## Fine means about as far as real seasons differ from each other.
const REAL := {
	"goals": [3.00, 0.12], "shots": [30.3, 1.3], "save percentage": [0.906, 0.005], "blocked shots": [14.4, 0.9], "hits": [21.8, 1.6],
	"giveaways": [9.8, 2.5], "takeaways": [6.5, 1.4], "power plays": [2.94, 0.11], "power play %": [20.5, 0.9], "power play goals": [0.60, 0.03],
	"short-handed goals": [0.084, 0.012], "penalty minutes": [8.4, 0.9], "assists per goal": [1.68, 0.04],
	"defenders' goals %": [14.8, 1.2], "defenders' assists %": [31.2, 2.5], "defenders' shots %": [28.6, 2.5],
	"home wins %": [54.1, 1.6], "past regulation %": [22.5, 1.5], "shootouts, % of those": [33.0, 3.0],
	"goals: spread (sd)": [1.73, 0.05], "shots: spread (sd)": [6.96, 0.6], "hits: spread (sd)": [7.8, 1.6], "0 goals %": [5.5, 0.8], "1 goal %": [15.2, 1.2], "3 goals %": [21.4, 1.2],
	"6 or more goals %": [8.2, 1.2], "won by one %": [41.4, 2.5], "won by four or more %": [15.4, 1.5],
	"teams' goal difference, sd": [0.573, 0.08], "of which skill": [0.517, 0.08], "teams' points per game, sd": [0.195, 0.03],
	"longest winning streak": [5.8, 0.6], "starters' save %, sd": [0.0095, 0.0015], "of which skill ": [0.0058, 0.0015],
	"top defender, minutes": [24.1, 1.0], "sixth defender, minutes": [15.7, 1.2], "top forward, minutes": [20.1, 1.0], "twelfth forward, minutes": [10.8, 1.2],
	# The real 1st, 10th and 50th of 32 teams. Smaller leagues look at places higher up.
	"goals: leader": [52, 7], "goals: 10th": [40, 4], "goals: 50th": [29, 3], "points: leader": [119, 14], "points: 10th": [93, 8], "points: 50th": [69, 6],
}

var _found := {}


func _mean(values: Array) -> float:
	var total := 0.0
	for value: float in values:
		total += value
	return total / maxf(values.size(), 1.0)


func _spread(values: Array) -> float:
	var middle := _mean(values)
	return sqrt(_mean(values.map(func(value: float) -> float: return (value - middle) * (value - middle))))


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seasons := int(args[0]) if not args.is_empty() else 12
	var leagues: Array[League] = []
	var games: Array = []
	for number in seasons:
		var league := LeagueLoader.new().load_pack(LeagueLoader.DEFAULT_PACK, number + 1)
		leagues.append(league)
		var size := league.teams.size()
		for i in GAMES_PER_TEAM:
			# Everyone meets everyone in turn, by the circle method.
			for j in size / 2:
				var first := 0 if j == 0 else 1 + (j - 1 + i) % (size - 1)
				var second := 1 + (size - 2 - j + i) % (size - 1)
				games.append([number, first, second] if (i / (size - 1) + i + j) % 2 == 0 else [number, second, first])
	var results: Array = []
	results.resize(games.size())
	var start := Time.get_ticks_msec()
	# Games don't touch each other, so a few can be played at once.
	var work := WorkerThreadPool.add_group_task(func(i: int) -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = i * 7919 + 1
		var teams := leagues[games[i][0]].teams
		results[i] = GameSim.play(teams[games[i][1]], teams[games[i][2]], leagues[0].rules, rng), games.size(), 6)
	WorkerThreadPool.wait_for_group_task_completion(work)
	print("%d games, %.1f ms each" % [games.size(), (Time.get_ticks_msec() - start) / float(games.size())])
	_measure(leagues, games, results)
	var off := 0
	for what: String in REAL:
		var found: float = _found.get(what, NAN)
		var fine: bool = absf(found - REAL[what][0]) <= REAL[what][1]
		off += 0 if fine else 1
		print("%s %-28s %9.3f   real %.3f" % ["  " if fine else "->", what, found, REAL[what][0]])
	print("expected goals %.3f, attempts %.1f, faceoffs %.1f, empty net %.1f%%, injuries %.3f a game" % [_found["xg"], _found["attempts"], _found["faceoffs"], _found["empty"], _found["injuries"]])
	print("%d of %d off" % [off, REAL.size()])
	quit()


func _measure(leagues: Array[League], games: Array, results: Array) -> void:
	var sums := {}
	var add := func(key: String, amount: float) -> void: sums[key] = float(sums.get(key, 0.0)) + amount
	var goals: Array = []
	var shots: Array = []
	var hits: Array = []
	var teams := {}
	var totals := {}
	for i in games.size():
		var result: GameResult = results[i]
		var scored: Array = result.goals.duplicate()
		var margin := absi(scored[0] - scored[1])
		if result.decided_in == "SO":
			scored[result.winner()] -= 1
			add.call("shootouts", 1)
		add.call("extra", 1 if result.decided_in != "REG" else 0)
		add.call("home", 1 if result.winner() == 0 else 0)
		add.call("one", 1 if margin == 1 else 0)
		add.call("four", 1 if margin >= 4 else 0)
		add.call("injuries", result.injuries.size())
		for goal in result.scoring:
			add.call("empty", 1 if goal["empty_net"] else 0)
			add.call("short", 1 if goal["strength"] == "SH" else 0)
		for side in 2:
			goals.append(float(scored[side]))
			shots.append(float(result.shots[side]))
			hits.append(float(result.team_stats[side]["hits"]))
			for key: String in result.team_stats[side]:
				add.call(key, result.team_stats[side][key])
			var id := Vector2i(games[i][0], games[i][1 + side])
			if not teams.has(id):
				teams[id] = []
			teams[id].append([float(scored[side] - scored[1 - side]), 2.0 if result.winner() == side else (1.0 if result.decided_in != "REG" else 0.0)])
		for id: int in result.box:
			var key := Vector2i(games[i][0], id)
			if not totals.has(key):
				totals[key] = {}
			Player.add_totals(totals[key], result.box[id])
	var n := goals.size()
	_found["goals"] = _mean(goals)
	_found["shots"] = _mean(shots)
	_found["hits"] = _mean(hits)
	for entry: Array in [["blocked shots", "blocks"], ["power plays", "pp"], ["power play goals", "ppg"], ["short-handed goals", "short"], ["penalty minutes", "pim"], ["xg", "xg"], ["attempts", "attempts"], ["faceoffs", "faceoffs"]]:
		_found[entry[0]] = float(sums.get(entry[1], 0.0)) / n
	_found["power play %"] = 100.0 * sums["ppg"] / sums["pp"]
	for entry: Array in [["home wins %", "home"], ["past regulation %", "extra"], ["won by one %", "one"], ["won by four or more %", "four"]]:
		_found[entry[0]] = 100.0 * sums[entry[1]] / games.size()
	_found["shootouts, % of those"] = 100.0 * sums["shootouts"] / sums["extra"]
	_found["injuries"] = sums["injuries"] / games.size()
	_found["empty"] = 100.0 * sums["empty"] / (_found["goals"] * n)
	_found["goals: spread (sd)"] = _spread(goals)
	_found["shots: spread (sd)"] = _spread(shots)
	_found["hits: spread (sd)"] = _spread(hits)
	_found["0 goals %"] = 100.0 * goals.count(0.0) / n
	_found["1 goal %"] = 100.0 * goals.count(1.0) / n
	_found["3 goals %"] = 100.0 * goals.count(3.0) / n
	_found["6 or more goals %"] = 100.0 * goals.filter(func(count: float) -> bool: return count >= 6.0).size() / n
	_measure_teams(leagues.size(), teams)
	_measure_players(leagues, totals, n)


## Skill is whatever shows up in both halves of a season. The rest is luck.
func _measure_teams(seasons: int, teams: Dictionary) -> void:
	var seen: Array = []
	var points: Array = []
	var skill: Array = []
	var streaks: Array = []
	for number in seasons:
		var halves: Array = [[], []]
		var whole: Array = []
		var earned: Array = []
		for id: Vector2i in teams:
			if id.x != number:
				continue
			var split: Array = [[], []]
			var streak := 0
			var longest := 0
			for i: int in teams[id].size():
				split[i % 2].append(teams[id][i][0])
				streak = streak + 1 if teams[id][i][1] == 2.0 else 0
				longest = maxi(longest, streak)
			streaks.append(float(longest))
			for half in 2:
				halves[half].append(_mean(split[half]))
			whole.append(_mean(split[0] + split[1]))
			earned.append(_mean(teams[id].map(func(game: Array) -> float: return game[1])))
		var together := 0.0
		for i: int in whole.size():
			together += (halves[0][i] - _mean(halves[0])) * (halves[1][i] - _mean(halves[1])) / (whole.size() - 1)
		skill.append(together)
		seen.append(_spread(whole))
		points.append(_spread(earned))
	_found["teams' goal difference, sd"] = _mean(seen)
	_found["of which skill"] = sqrt(maxf(_mean(skill), 0.0))
	_found["teams' points per game, sd"] = _mean(points)
	_found["longest winning streak"] = _mean(streaks)


func _measure_players(leagues: Array[League], totals: Dictionary, n: int) -> void:
	var sums := {}
	var minutes := {"D": [], "F": []}
	var spreads: Array = []
	var luck: Array = []
	var leaders := {"g": [[], [], []], "p": [[], [], []]}
	for number in leagues.size():
		var percentages: Array = []
		var size := leagues[number].teams.size()
		var scored := {"g": [], "p": []}
		for team in leagues[number].teams:
			var times := {"D": [], "F": []}
			for player in team.roster:
				var line: Dictionary = totals.get(Vector2i(number, player.id), {})
				if line.is_empty():
					continue
				for key: String in line:
					sums[key] = float(sums.get(key, 0.0)) + line[key]
				if player.is_goalie():
					var faced: float = line.get("sv", 0.0) + line.get("ga", 0.0)
					if line["gp"] >= 40:
						percentages.append(line["sv"] / faced)
						luck.append(0.906 * 0.094 / faced)
					continue
				var group := "D" if player.position == "D" else "F"
				for key: String in ["g", "a", "s"]:
					sums[group + key] = float(sums.get(group + key, 0.0)) + float(line.get(key, 0.0))
				times[group].append(line["toi"] / line["gp"] / 60.0)
				scored["g"].append(float(line.get("g", 0.0)))
				scored["p"].append(float(line.get("g", 0.0)) + float(line.get("a", 0.0)))
			for group: String in times:
				times[group].sort()
				times[group].reverse()
				minutes[group].append(times[group])
		spreads.append(_spread(percentages))
		for key: String in leaders:
			scored[key].sort()
			scored[key].reverse()
			for i in 3:
				leaders[key][i].append(scored[key][[0, size / 4, size * 3 / 2][i]])
	_found["save percentage"] = sums["sv"] / (sums["sv"] + sums["ga"])
	_found["assists per goal"] = sums["a"] / sums["g"]
	_found["giveaways"] = sums["give"] / n
	_found["takeaways"] = sums["take"] / n
	_found["defenders' goals %"] = 100.0 * sums["Dg"] / (sums["Dg"] + sums["Fg"])
	_found["defenders' assists %"] = 100.0 * sums["Da"] / (sums["Da"] + sums["Fa"])
	_found["defenders' shots %"] = 100.0 * sums["Ds"] / (sums["Ds"] + sums["Fs"])
	_found["starters' save %, sd"] = _mean(spreads)
	_found["of which skill "] = sqrt(maxf(_mean(spreads) ** 2 - _mean(luck), 0.0))
	for entry: Array in [["top defender, minutes", "D", 0], ["sixth defender, minutes", "D", 5], ["top forward, minutes", "F", 0], ["twelfth forward, minutes", "F", 11]]:
		_found[entry[0]] = _mean(minutes[entry[1]].filter(func(times: Array) -> bool: return times.size() > entry[2]).map(func(times: Array) -> float: return times[entry[2]]))
	for i in 3:
		var place: String = ["leader", "10th", "50th"][i]
		_found["goals: " + place] = _mean(leaders["g"][i])
		_found["points: " + place] = _mean(leaders["p"][i])