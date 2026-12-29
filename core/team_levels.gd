class_name TeamLevels
extends RefCounted
## Decides how good each team is when a league starts, from "team_levels" in league.json, such as
## { "contender": 8, "middle": 12, "needs_help": 6, "dumpster_fire": 6 }. The made-up players are dealt out
## unevenly, so the league as a whole stays as good as it was. Teams with players of their own are left alone.
## A team can ask for a "level" in league.json. The others change with every new league.

const LEVELS: Array[String] = ["contender", "middle", "needs_help", "dumpster_fire"]
const TITLES := {"contender": "Contender", "middle": "Middle of the pack", "needs_help": "Needs help", "dumpster_fire": "Dumpster fire"}
const ABOUT := {
	"contender": "Built to win now, with little cap space left.",
	"middle": "Could go either way. A few good moves make the difference.",
	"needs_help": "Weak today, but with cap space and prospects to work with.",
	"dumpster_fire": "Hard mode: bad contracts, no cap space and seldom many prospects.",
}
## The overall of the best and the worst team in each quarter of the league, whatever year it is.
const OVERALLS := {"contender": [90.0, 87.0], "middle": [86.0, 80.0], "needs_help": [79.0, 73.0], "dumpster_fire": [72.0, 64.0]}
## How many teams of the usual 32 are in each of those.
const USUAL := {"contender": 8, "middle": 12, "needs_help": 6, "dumpster_fire": 6}
## The best and the worst chance of getting good players at each level.
const PULL := {"contender": [1.25, 0.85], "middle": [0.35, -0.15], "needs_help": [-0.5, -0.8], "dumpster_fire": [-1.1, -1.45]}
## How much luck there is in who gets which player. More makes the levels more alike.
const LUCK := 1.9
## Which teams come first when the starting prospects are handed out. Below 0 is early.
const PROSPECT_TURN := {"contender": 0.35, "middle": 0.0, "needs_help": -0.45, "dumpster_fire": 0.6}
## How much luck a team has had with its prospects, the same for all of its drafts.
const PROSPECT_LUCK := 0.35
## Up to what age, and below what overall, a player counts as a prospect.
const PROSPECT_AGE := 22
const PROSPECT_OVERALL := 76
## How much of the cap a dumpster fire has already spent, and how much of that goes to players who are gone.
const SPENT := [0.93, 0.965]
const BUYOUT := [0.03, 0.055]
## The most of the cap that a team that needs help has spent, so that it has room to work with.
const ROOM := [0.8, 0.88]


## What is wrong with the levels in a league.json, or "".
static func problem(data: Dictionary) -> String:
	var levels: Variant = data.get("team_levels", {})
	if not levels is Dictionary:
		return "\"team_levels\" must be a set of levels, each with a number of teams."
	for key: Variant in levels:
		if not key in LEVELS:
			return "\"team_levels\" can have %s, not \"%s\"." % [", ".join(LEVELS), key]
		if LeagueLoader.number_problem(levels, key, [0, 1000]) != "":
			return "\"team_levels\": " + LeagueLoader.number_problem(levels, key, [0, 1000])
	for entry: Dictionary in data["teams"]:
		if entry.has("level") and not entry["level"] in LEVELS:
			return "Team %s: level must be %s." % [entry["id"], ", ".join(LEVELS)]
	return ""


## Deals out the made-up players. Call it when the rosters are full, before anyone gets a salary.
static func deal(league: League, data: Dictionary) -> void:
	var wanted: Dictionary = data.get("team_levels", {})
	var teams: Array[Team] = []
	var asked := {}
	for entry: Dictionary in data["teams"]:
		if (entry.get("players", []) as Array).is_empty() and (entry.get("reserves", []) as Array).is_empty():
			var team := league.team_by_id(str(entry["id"]))
			teams.append(team)
			if entry.has("level"):
				asked[team] = str(entry["level"])
				team.set_meta("asked", true)
	if wanted.is_empty() or teams.size() < 2:
		return
	var levels := _levels_for(teams.size(), wanted)
	if levels.is_empty():
		return
	var rosters := _uneven_rosters(league, teams, levels)
	# The best rosters go to the teams with the best level.
	for i in range(teams.size() - 1, 0, -1):
		var j := league.rng.randi_range(0, i)
		var other := teams[i]
		teams[i] = teams[j]
		teams[j] = other
	for i in rosters.size():
		var found := teams.find_custom(func(team: Team) -> bool: return asked.get(team) == levels[i])
		if found < 0:
			found = teams.find_custom(func(team: Team) -> bool: return not asked.has(team))
		var team := teams[maxi(found, 0)]
		teams.erase(team)
		team.level = levels[i]
		team.roster = rosters[i]


## Prospects can lift a team past another, so the levels are settled by how strong the teams really turned out.
## Call it before contracts are made. Teams that asked for a level keep it.
static func settle(league: League) -> void:
	var teams := league.teams.filter(func(team: Team) -> bool: return team.level != "" and not team.has_meta("asked"))
	var levels := teams.map(func(team: Team) -> String: return team.level)
	levels.sort_custom(func(a: String, b: String) -> bool: return LEVELS.find(a) < LEVELS.find(b))
	teams.sort_custom(func(a: Team, b: Team) -> bool: return a.strength() > b.strength())
	for i in teams.size():
		teams[i].level = levels[i]
	# Two equal teams at different levels would get the same overall, so the first gets a slightly better center.
	for i in teams.size() - 1:
		if levels[i] != levels[i + 1] and is_equal_approx(teams[i].strength(), teams[i + 1].strength()):
			var center: Player = teams[i].depth("C")[0]
			for key: String in center.ratings:
				center.set_rating(key, mini(int(center.ratings[key]) + 1, 99))
			center.potential = maxi(center.potential, center.overall())


## Works out what overall goes with what strength, from how strong the teams are now. Between two updates a team
## can move up or down, and past the best overall, when its own players change.
static func set_scale(league: League) -> void:
	var strengths := league.teams.map(func(team: Team) -> float: return team.strength())
	strengths.sort()
	strengths.reverse()
	var levels := _levels_for(strengths.size(), USUAL)
	league.overall_scale = []
	for level in LEVELS:
		var first := levels.find(level)
		if first < 0:
			continue
		var last := levels.rfind(level)
		league.overall_scale.append([strengths[first], OVERALLS[level][0]])
		if last > first:
			league.overall_scale.append([strengths[last], OVERALLS[level][1]])
	share_scale(league)


static func share_scale(league: League) -> void:
	for team in league.teams:
		team.overall_scale = league.overall_scale


## The overall for a strength on a scale of [strength, overall], best first.
static func overall_for(strength: float, scale: Array) -> int:
	if strength >= scale[0][0]:
		return roundi(minf(scale[0][1] + (strength - scale[0][0]) * 1.5, 95.0))
	for i in range(1, scale.size()):
		if strength >= scale[i][0]:
			return roundi(remap(strength, scale[i][0], scale[i - 1][0], scale[i][1], scale[i - 1][1]))
	return roundi(maxf(scale[-1][1] - (scale[-1][0] - strength) * 2.0, 40.0))


## One level for each team, best first. The numbers are scaled when the league has more or fewer teams.
static func _levels_for(count: int, wanted: Dictionary) -> Array[String]:
	var total := 0.0
	for level in LEVELS:
		total += float(wanted.get(level, 0))
	var levels: Array[String] = []
	var so_far := 0.0
	for level in LEVELS:
		so_far += float(wanted.get(level, 0))
		while total > 0.0 and levels.size() < roundi(so_far / total * count):
			levels.append(level)
	return levels


## Full rosters made from everyone the teams have now, strongest first. First centers are only swapped with
## first centers and so on, so every team keeps a sensible mix.
static func _uneven_rosters(league: League, teams: Array[Team], levels: Array[String]) -> Array[Array]:
	var pulls: Array[float] = []
	var piles: Array[Team] = []
	for i in levels.size():
		var first := levels.find(levels[i])
		var pull: Array = PULL[levels[i]]
		pulls.append(lerpf(pull[0], pull[1], float(i - first) / maxi(levels.count(levels[i]) - 1, 1)))
		piles.append(Team.new())
	for position in Player.POSITIONS:
		for depth in league.quota(position):
			var players: Array[Player] = []
			for team in teams:
				players.append(team.depth(position)[depth])
			players.sort_custom(func(a: Player, b: Player) -> bool: return a.overall() > b.overall())
			var turns: Array[Array] = []
			for i in piles.size():
				turns.append([pulls[i] + league.rng.randfn(0.0, LUCK), i])
			turns.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
			for i in players.size():
				piles[turns[i][1]].roster.append(players[i])
	piles.sort_custom(func(a: Team, b: Team) -> bool: return a.strength() > b.strength())
	var rosters: Array[Array] = []
	for pile in piles:
		rosters.append(pile.roster)
	return rosters


## Whether each team drafted well or badly before the league started.
static func prospect_luck(league: League) -> Dictionary:
	var luck := {}
	for team in league.teams:
		luck[team] = league.rng.randfn(0.0, PROSPECT_LUCK)
	return luck


## How good a team's prospects are, as far as the scouts can tell. A few stars count for more than many hopefuls.
static func prospect_score(team: Team) -> float:
	var total := 0.0
	for player in team.everyone():
		if player.age <= PROSPECT_AGE and player.overall() < PROSPECT_OVERALL:
			total += pow(maxf(player.scouted_potential() - 66.0, 0.0), 1.6)
	return total


## The place of a team's prospects in its league, 1 being the best.
static func prospect_place(league: League, team: Team) -> int:
	var ours := prospect_score(team)
	return 1 + league.teams.filter(func(other: Team) -> bool: return prospect_score(other) > ours).size()


## Puts the teams in the order in which they get their starting prospects each round.
static func order_for_prospects(league: League, order: Array[Team], luck: Dictionary) -> void:
	if order.all(func(team: Team) -> bool: return team.level == ""):
		return
	var turns := {}
	for team in order:
		turns[team] = league.rng.randf() + float(PROSPECT_TURN.get(team.level, 0.0)) + float(luck[team])
	order.sort_custom(func(a: Team, b: Team) -> bool: return turns[a] < turns[b])


## Gives a team that needs help cheaper contracts if it has too little cap space. Leaves a dumpster fire with overpaid veterans on long contracts, and with money still owed to someone who is gone.
static func shape_contracts(league: League, team: Team) -> void:
	var cap := league.salary_cap()
	var rng := league.rng
	if team.level == "needs_help" and cap > 0:
		var over := league.payroll(team) - cap * rng.randf_range(ROOM[0], ROOM[1])
		var least := int(league.rules["minimum_salary"])
		var above := 0.0
		for player in team.roster:
			above += maxi(player.salary - least, 0)
		for player in team.roster:
			if over > 0.0 and above > 0.0:
				player.salary = Contracts.round_salary(league, player.salary - maxi(player.salary - least, 0) * minf(over / above, 1.0))
	if team.level != "dumpster_fire" or cap <= 0:
		return
	var names: Dictionary = league.names
	team.dead_cap.append({
		"name": "%s %s" % [names["first"][rng.randi() % (names["first"] as Array).size()], names["last"][rng.randi() % (names["last"] as Array).size()]],
		"amount": Contracts.round_salary(league, cap * rng.randf_range(BUYOUT[0], BUYOUT[1])), "years": rng.randi_range(2, 3)})
	var extra := cap * rng.randf_range(SPENT[0], SPENT[1]) - league.payroll(team)
	var minimum := float(league.rules["minimum_salary"])
	var shares := {}
	var total := 0.0
	for player in team.roster:
		shares[player] = maxf(player.salary - minimum, minimum * 0.25) * (3.0 if player.age >= 28 else 0.7)
		total += shares[player]
	for player in team.roster:
		if extra > 0.0:
			player.salary = Contracts.round_salary(league, player.salary + extra * shares[player] / total)
	var paid := team.roster.duplicate()
	paid.sort_custom(func(a: Player, b: Player) -> bool: return a.salary > b.salary)
	var longest := int(league.rules["max_contract_years"])
	for player: Player in paid.slice(0, 7):
		if player.age >= 27:
			player.contract_years = clampi(maxi(player.contract_years, rng.randi_range(3, 5)), 1, longest)