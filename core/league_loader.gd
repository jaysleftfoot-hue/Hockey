class_name LeagueLoader
extends RefCounted
## Finds league packs and turns one into a League.
## A pack is a folder with a league.json and, optionally, a names.json and a players.json (see PlayerRandomizer).
## Packs live in res://leagues (built in) or user://leagues (added by players).

const PACK_FOLDERS: Array[String] = ["res://leagues", "user://leagues"]
const DEFAULT_PACK := "res://leagues/default"
const DEFAULT_RULES := {
	"games_per_team": 60, "days_between_games": 2,
	"periods": 3, "period_minutes": 20,
	"overtime_minutes": 5, "overtime_skaters": 3, "shootout": true,
	"points_win": 2, "points_overtime_loss": 1, "points_tie": 1,
	# A cap of 0 means teams can spend what they like. Growth is in percent a year.
	"salary_cap": 90_000_000, "salary_cap_growth": 0, "minimum_salary": 800_000,
	"roster": {"C": 5, "LW": 4, "RW": 4, "D": 7, "G": 2}, "roster_max": 23, "reserve_max": 20,
	"max_contract_years": 7, "entry_contract_years": 3, "free_agency_days": 10,
	# 0 playoff teams picks a sensible number. Best-of can be a list with one entry per round.
	"playoffs": true, "playoff_teams": 0, "playoff_best_of": 7, "championship_name": "championship", "award_names": {},
	# -1 lottery teams means everyone who missed the playoffs.
	"draft_rounds": 5, "scouting_points": 500, "draft_lottery_teams": -1, "future_pick_years": 2,
	# The deadline is a share of the season. Activity 0 stops computer teams from suggesting trades.
	"trade_deadline": 0.75, "trade_difficulty": 1.0, "trade_activity": 1.0,
	# How often these happen: 1 is normal, 0 is never.
	"injuries": 1.0, "penalties": 1.0, "fighting": 1.0, "owner_can_fire": true,
	# How hard the GM's job is: 0 High School to 5 Bon Hall of Fame. See Difficulty.
	"difficulty": Difficulty.NORMAL,
	# How far a goalie's ratings move the score, how tired he gets, and about how often his backup starts.
	"goalie_impact": 1.0, "goalie_fatigue": 1.0, "backup_starts": Team.BACKUP_GOALIE_CHANCE,
	# Percent better or worse on the side that doesn't suit a player's shot. See Handedness.
	"shooting_hand_matters": true, "off_wing": Handedness.OFF_WING, "off_side_defense": Handedness.OFF_SIDE_DEFENSE,
}
## The lowest and highest values that make sense.
const RULE_LIMITS := {
	"games_per_team": [1, 200], "days_between_games": [1, 30], "periods": [1, 9], "period_minutes": [1, 60],
	"overtime_minutes": [0, 60], "overtime_skaters": [3, 5],
	"points_win": [0, 10], "points_overtime_loss": [0, 10], "points_tie": [0, 10],
	"salary_cap": [0, 1_000_000_000_000], "salary_cap_growth": [0, 25], "minimum_salary": [1, 1_000_000_000],
	"roster_max": [19, 60], "reserve_max": [5, 60], "max_contract_years": [1, 15], "entry_contract_years": [1, 5],
	"free_agency_days": [1, 60], "playoff_teams": [0, 64], "draft_rounds": [0, 12], "scouting_points": [0, 5000], "draft_lottery_teams": [-1, 64],
	"future_pick_years": [0, 5], "trade_deadline": [0, 1], "trade_difficulty": [0.5, 3], "trade_activity": [0, 10],
	"injuries": [0, 10], "penalties": [0, 5], "fighting": [0, 10],
	"goalie_impact": [0, 3], "goalie_fatigue": [0, 5], "backup_starts": [0, 0.6], "difficulty": [0, 5],
}
const PLAYER_LIMITS := {
	"age": [16, 50], "number": [0, 99], "potential": [0, 99], "salary": [0, 1_000_000_000], "contract_years": [0, 15],
}

## Explains why load_pack() returned null.
var error := ""


static func find_packs() -> Array[String]:
	var packs: Array[String] = []
	for folder in PACK_FOLDERS:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		for pack in DirAccess.get_directories_at(folder):
			var path := folder.path_join(pack)
			if FileAccess.file_exists(path.path_join("league.json")):
				packs.append(path)
	return packs


## Reads a pack's league.json without building the league. Empty on failure.
func read_pack(path: String) -> Dictionary:
	return _read_json(path.path_join("league.json"))


func load_pack(path: String, league_seed: int) -> League:
	var data := read_pack(path)
	return build(data, path, league_seed) if not data.is_empty() else null


## Turns the contents of a league.json into a league. `path` is the pack's folder.
func build(data: Dictionary, path: String, league_seed: int) -> League:
	if not _validate(data):
		return null
	var names := _read_names(path)
	if names.is_empty():
		return null
	error = Networks.problem_in(path, data["teams"])
	if error != "":
		return null
	var odds := PlayerRandomizer.read(path)
	if odds.is_empty():
		error = PlayerRandomizer.error
		return null
	var league := League.new()
	league.odds = odds
	league.name = str(data.get("name", "Hockey League"))
	league.pack = path
	league.start_date = str(data.get("start_date", "2026-10-07"))
	league.year = league.start_date.left(4).to_int()
	league.cap_grace_year = league.year
	league.rules = complete_rules(data.get("rules", {}))
	league.names = names
	var main_teams: Array[Team] = []
	for entry: Dictionary in data["teams"]:
		main_teams.append(Team.from_dict(entry))
	var world_loader := WorldLoader.new()
	var plan := world_loader.read(path, main_teams)
	if plan.is_empty():
		error = world_loader.error
		return null
	names["table"] = plan["countries"]
	league.set_sponsors(data.get("sponsors", []))
	league.rng.seed = league_seed

	var generated: Array[Player] = []
	var complete: Array[Team] = []
	for entry: Dictionary in data["teams"]:
		var team := Team.from_dict(entry)
		league.teams.append(team)
		add_custom_players(league, team, entry)
		generated.append_array(fill_roster(league, team))
		if not (entry.get("reserves", []) as Array).is_empty():
			complete.append(team)
	TeamLevels.deal(league, data)
	league.talent = Development.average_talent(league)
	_add_starting_prospects(league, complete)
	TeamLevels.settle(league)
	Contracts.update_market(league)
	for team in league.teams:
		release_extra_reserves(league, team)
	TeamLevels.settle(league)
	Coach.fill(league)
	for team in league.teams:
		price_players(league, team)
		TeamLevels.shape_contracts(league, team)
		_fit_under_cap(league, team, generated)
		make_numbers_unique(team)
	league.find_graphics()
	if plan["settings"]["enabled"]:
		World.create(league, plan)
	SeasonCycle.open(league)
	return league


## Gives a league from an older version of the game everything it was missing.
func upgrade(league: League) -> void:
	league.rules = complete_rules(league.rules)
	league.names = _read_names("")
	league.cap_grace_year = league.year
	league.talent = Development.average_talent(league)
	_add_starting_prospects(league, [])
	Contracts.update_market(league)
	Draft.prepare(league)
	Trades.update_directions(league)
	Owner.set_goal(league)


static func complete_rules(custom: Dictionary) -> Dictionary:
	var rules := DEFAULT_RULES.merged(custom, true)
	if rules["roster"] is Dictionary:
		rules["roster"] = (DEFAULT_RULES["roster"] as Dictionary).merged(rules["roster"], true)
	return rules


func _read_names(path: String) -> Dictionary:
	var names_path := path.path_join("names.json")
	if path == "" or not FileAccess.file_exists(names_path):
		names_path = DEFAULT_PACK.path_join("names.json")
	var names := _read_json(names_path)
	for key: String in ["first", "last"]:
		if not names.is_empty() and (not names.get(key) is Array or (names[key] as Array).is_empty()):
			error = "names.json needs a non-empty \"%s\" list." % key
			return {}
	return names


## Adds the players listed in a team's "players" and "reserves". They get a salary later if they have none.
static func add_custom_players(league: League, team: Team, entry: Dictionary) -> void:
	var generator := PlayerGenerator.new(league.names, league.rng, league.odds)
	for list: String in ["players", "reserves"]:
		for custom: Dictionary in entry.get(list, []):
			var player := Player.from_dict(custom, league.odds)
			player.id = league.new_player_id()
			generator.complete(player)
			(team.roster if list == "players" else team.reserves).append(player)


## Fills empty places with generated players and returns them. Spare players over the limit go to the reserves.
static func fill_roster(league: League, team: Team) -> Array[Player]:
	var generator := PlayerGenerator.new(league.names, league.rng, league.odds)
	var generated: Array[Player] = []
	for position in Player.POSITIONS:
		for depth in range(team.depth(position).size(), league.quota(position)):
			var player := generator.create(position, depth)
			player.id = league.new_player_id()
			generated.append(player)
			team.roster.append(player)
	while team.roster.size() > int(league.rules["roster_max"]):
		var worst: Player = null
		for player in team.roster:
			if team.depth(player.position).size() > league.quota(player.position) and (worst == null or player.overall() < worst.overall()):
				worst = player
		team.roster.erase(worst)
		team.reserves.append(worst)
	return generated


## Lets the weakest reserves go when there are too many. Returns how many.
static func release_extra_reserves(league: League, team: Team) -> int:
	var released := 0
	while team.reserves.size() > int(league.rules["reserve_max"]):
		var worst := team.reserves[0]
		for player in team.reserves:
			if maxi(player.overall(), player.scouted_potential() - 8) < maxi(worst.overall(), worst.scouted_potential() - 8):
				worst = player
		team.reserves.erase(worst)
		Rosters.to_free_agents(league, worst)
		released += 1
	return released


## Teams start with the prospects they would have drafted in the last three years,
## except those that already list their own reserves.
func _add_starting_prospects(league: League, complete: Array[Team]) -> void:
	var rounds := int(league.rules["draft_rounds"])
	var luck := TeamLevels.prospect_luck(league)
	for years_ago in range(3, 0, -1):
		var players := Draft.make_class(league, league.teams.size() * rounds)
		Draft.sort_by_scouts(league, players)
		var order: Array[Team] = league.teams.duplicate()
		for i in range(order.size() - 1, 0, -1):
			var j := league.rng.randi_range(0, i)
			var swapped := order[i]
			order[i] = order[j]
			order[j] = swapped
		TeamLevels.order_for_prospects(league, order, luck)
		for i in players.size():
			var player := players[i]
			var team := order[i % order.size()]
			if team in complete or team.reserves.size() >= int(league.rules["reserve_max"]):
				continue
			for extra_year in years_ago:
				player.age += 1
				Development.age_player(player, league.rng)
				player.scout_error = roundi(player.scout_error * 0.7)
				player.scout_range = int(player.scout_range * 0.7)
			player.drafted = {"year": league.year + 1 - years_ago, "round": i / order.size() + 1, "number": i + 1, "team": team.id}
			player.salary = Contracts.round_salary(league, int(league.rules["minimum_salary"]) * (2.0 - (i + 1.0) / players.size()))
			player.contract_years = clampi(int(league.rules["entry_contract_years"]) + 1 - years_ago, 1, 5)
			team.reserves.append(player)


## Gives a team's players without a salary a fair one.
static func price_players(league: League, team: Team) -> void:
	for player in team.everyone():
		if player.salary <= 0:
			player.salary = Contracts.round_salary(league, Contracts.market_value(league, player) * league.rng.randf_range(0.8, 1.05))


## Scales generated salaries down if the team starts over the cap. Custom salaries are left alone.
func _fit_under_cap(league: League, team: Team, generated: Array[Player]) -> void:
	var minimum := int(league.rules["minimum_salary"])
	var over := league.payroll(team) - league.salary_cap() * 0.97
	var flexible: Array[Player] = []
	var total := 0.0
	for player in generated:
		if player in team.roster:
			flexible.append(player)
			total += player.salary - minimum
	if over <= 0.0 or total <= 0.0:
		return
	var keep := maxf(1.0 - over / total, 0.0)
	for player in flexible:
		player.salary = minimum + int((player.salary - minimum) * keep)


static func make_numbers_unique(team: Team) -> void:
	var used := {}
	for player in team.everyone():
		while used.has(player.number) and used.size() < 98:
			player.number = player.number % 98 + 1
		used[player.number] = true


func _validate(data: Dictionary) -> bool:
	if not data.get("teams") is Array or (data["teams"] as Array).size() < 2:
		error = "league.json needs a \"teams\" list with at least 2 teams."
		return false
	var ids := {}
	for entry: Variant in data["teams"]:
		if not entry is Dictionary or str((entry as Dictionary).get("id", "")).is_empty():
			error = "Every team needs an \"id\"."
			return false
		var id := str(entry["id"])
		if ids.has(id):
			error = "Two teams share the id \"%s\"." % id
			return false
		ids[id] = true
		error = Coach.problem(entry)
		if error != "":
			return false
		for list: String in ["players", "reserves"]:
			if not (entry as Dictionary).get(list, []) is Array:
				error = "\"%s\" for team %s must be a list." % [list, id]
				return false
			var players: Array = (entry as Dictionary).get(list, [])
			for i in players.size():
				var problem := player_problem(players[i])
				if problem != "":
					error = "Team %s, player %d in \"%s\": %s" % [id, i + 1, list, problem]
					return false
	error = TeamLevels.problem(data)
	if error != "":
		return false
	error = Sponsors.problem(data.get("sponsors", []))
	if error != "":
		return false
	if not data.get("rules", {}) is Dictionary:
		error = "\"rules\" must be a set of named values."
		return false
	error = _rules_problem(complete_rules(data.get("rules", {})), (data["teams"] as Array).size())
	return error == ""


## What is wrong with a custom player, or "". Also used when importing rosters.
static func player_problem(data: Variant) -> String:
	if not data is Dictionary:
		return "should be a set of named values."
	var player: Dictionary = data
	if not str(player.get("position", "")) in Player.POSITIONS:
		return "position must be C, LW, RW, D or G."
	for key: String in PLAYER_LIMITS:
		var problem := number_problem(player, key, PLAYER_LIMITS[key])
		if problem != "":
			return problem
	if player.has("shoots") and not str(player["shoots"]) in ["L", "R"]:
		return "shoots must be \"L\" or \"R\"."
	var odd := PlayerRandomizer.problem(player)
	if odd != "":
		return odd
	if not player.get("ratings", {}) is Dictionary:
		return "ratings must be a set of named values."
	for key: String in player.get("ratings", {}):
		if key in Player.SKATER_RATINGS or key in Player.GOALIE_RATINGS:
			var problem := number_problem(player["ratings"], key, [1, 99])
			if problem != "":
				return problem
	return ""


## Why a value isn't a number within its limits, or "".
static func number_problem(values: Dictionary, key: String, limits: Array) -> String:
	if not values.has(key):
		return ""
	var value: Variant = values[key]
	if not (value is float or value is int) or value < limits[0] or value > limits[1]:
		return "%s must be a number from %s to %s." % [key.replace("_", " "), limits[0], limits[1]]
	return ""


static func _rules_problem(rules: Dictionary, team_count: int) -> String:
	for key: String in RULE_LIMITS:
		if number_problem(rules, key, RULE_LIMITS[key]) != "":
			return "Rule \"%s\" must be a number from %s to %s." % [key, RULE_LIMITS[key][0], RULE_LIMITS[key][1]]
	for key: String in ["shootout", "playoffs", "owner_can_fire", "shooting_hand_matters"]:
		if not rules[key] is bool:
			return "Rule \"%s\" must be true or false." % key
	if not rules["roster"] is Dictionary:
		return "Rule \"roster\" must list how many players a team has at each position."
	for key: String in ["off_wing", "off_side_defense"]:
		if not rules[key] is Dictionary:
			return "Rule \"%s\" must be a set of named values." % key
		for skill: String in rules[key]:
			if not skill in Handedness.OFF_WING or number_problem(rules[key], skill, [-50, 50]) != "":
				return "Rule \"%s\" can have shooting, passing and defending, each a percentage from -50 to 50." % key
	if not rules["award_names"] is Dictionary:
		return "Rule \"award_names\" must be a set of named values."
	var roster_size := 0
	for position: String in Rosters.MINIMUM:
		var wanted: Variant = rules["roster"][position]
		if not (wanted is float or wanted is int) or int(wanted) < int(Rosters.MINIMUM[position]):
			return "Rule \"roster\" needs at least %d at %s." % [Rosters.MINIMUM[position], position]
		roster_size += int(wanted)
	if int(rules["roster_max"]) < roster_size:
		return "Rule \"roster_max\" must be at least %d, the number of players in \"roster\"." % roster_size
	var cap := int(rules["salary_cap"])
	if cap > 0 and cap < int(rules["minimum_salary"]) * roster_size * 1.2:
		return "Rule \"salary_cap\" is too low to pay %d players the minimum salary. Use 0 for no cap." % roster_size
	if int(rules["playoff_teams"]) == 1 or int(rules["playoff_teams"]) > team_count:
		return "Rule \"playoff_teams\" must be from 2 to %d, or 0 to choose automatically." % team_count
	var lengths: Array = rules["playoff_best_of"] if rules["playoff_best_of"] is Array else [rules["playoff_best_of"]]
	if lengths.is_empty() or not lengths.all(_is_series_length):
		return "Rule \"playoff_best_of\" must be an odd number such as 7, or a list with one for each round."
	return ""


static func _is_series_length(length: Variant) -> bool:
	return (length is float or length is int) and int(length) % 2 == 1 and int(length) >= 1 and int(length) <= 15


func _read_json(path: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		error = "%s, line %d: %s" % [path, json.get_error_line() + 1, json.get_error_message()]
		return {}
	if not json.data is Dictionary or (json.data as Dictionary).is_empty():
		error = "%s should contain a JSON object." % path
		return {}
	return json.data
