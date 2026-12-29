class_name WorldTeam
extends Team
## A club below or beside the main league. Its games are simulated lightly, from who dresses and how good they are.
## `roster` holds everyone who plays here, including players and prospects who belong to a main league team.

const FORWARDS := 12
const DEFENDERS := 6
## How much each line and pair is on the ice, compared with the others.
const LINE_ICE: Array[float] = [1.35, 1.1, 0.85, 0.7]
const PAIR_ICE: Array[float] = [1.2, 1.0, 0.8]
## What the coach adds to a player who belongs to the parent club when he picks who dresses.
const PROSPECT_BONUS := 3.0
const FORM_LENGTH := 10
## Counted for a place in the lineup that nobody can fill.
const EMPTY_SPOT := 30.0

## The WorldLeague's id. The team's own id is this, a slash and the code.
var league_id := ""
## Three letters, unique within the league.
var code := ""
## The id of the main league team this is the farm team of, or "".
var parent := ""
var school := ""
var venue := ""
var about := ""
var slogan := ""
var mascot := ""
var sponsor := ""
## Results of the last games, newest last: "W", "L" or "O" for a loss after overtime.
var recent := ""
var played := 0
## Set when somebody comes, goes or gets hurt, so that the lineup is picked again.
var changed := true
## How many of the players were hurt when the lineup was picked.
var hurt := 0
var skater_level := 0.0

var _dressed: Array[Player] = []
var _goalies: Array[Player] = []
## Running totals of how likely each dressed skater is to score or set up a goal.
var _scoring := PackedFloat32Array()
var _passing := PackedFloat32Array()
## Games that are already in the skaters' totals.
var _counted := 0


static func from_plan(data: Dictionary, in_league: String) -> WorldTeam:
	var team := WorldTeam.new()
	team.league_id = in_league
	team.code = str(data["id"])
	team.id = in_league + "/" + team.code
	team.city = str(data["city"])
	team.name = str(data["name"])
	team.primary = Color.from_string(str(data.get("primary", "")), Color.STEEL_BLUE)
	team.secondary = Color.from_string(str(data.get("secondary", "")), Color.WHITE)
	team.jersey = JERSEYS[absi(hash(team.id)) % JERSEYS.size()]
	for key: String in ["parent", "school", "about", "slogan", "mascot", "sponsor"]:
		team.set(key, str(data.get(key, "")))
	team.venue = str(data.get("arena", data.get("venue", "")))
	return team


func join(player: Player) -> void:
	roster.append(player)
	changed = true


func part_with(player: Player) -> void:
	count_games()
	roster.erase(player)
	changed = true


func count_group(group: String) -> int:
	var count := 0
	for player in roster:
		if player.group() == group:
			count += 1
	return count


## Picks who plays, and works out who is likely to score.
func dress() -> void:
	count_games()
	changed = false
	hurt = 0
	var ready := {"F": [], "D": [], "G": []}
	for player in roster:
		if player.is_healthy():
			(ready[player.group()] as Array).append(player)
		else:
			hurt += 1
	for group: String in ready:
		(ready[group] as Array).sort_custom(func(a: Player, b: Player) -> bool:
			var first := _value(a)
			var second := _value(b)
			return first > second if first != second else a.id < b.id)
	_dressed.clear()
	_scoring.clear()
	_passing.clear()
	_goalies.assign((ready["G"] as Array).slice(0, 2))
	if _goalies.is_empty():
		_goalies.assign(roster.filter(func(player: Player) -> bool: return player.is_goalie()).slice(0, 1))
	var level := 0.0
	var goals := 0.0
	var passes := 0.0
	for group: String in ["F", "D"]:
		var spots := FORWARDS if group == "F" else DEFENDERS
		var ice := LINE_ICE if group == "F" else PAIR_ICE
		var width := 3 if group == "F" else 2
		var best: Array = ready[group]
		for i in spots:
			if i >= best.size():
				level += EMPTY_SPOT
				continue
			var player: Player = best[i]
			var share := ice[i / width]
			level += player.overall()
			goals += share * (1.0 if group == "F" else 0.45) * exp((player.rating("shooting") * 0.7 + player.rating("skating") * 0.3) / 22.0)
			passes += share * (1.0 if group == "F" else 0.8) * exp((player.rating("passing") * 0.7 + player.rating("puck_handling") * 0.3) / 24.0)
			_dressed.append(player)
			_scoring.append(goals)
			_passing.append(passes)
	skater_level = level / (FORWARDS + DEFENDERS)


static func _value(player: Player) -> float:
	return player.overall() + (PROSPECT_BONUS if player.contract_years > 0 else 0.0)


## The goalie for the next game: usually the first, sometimes the second.
func pick_goalie(rng: RandomNumberGenerator, always_first := false) -> Player:
	var roll := rng.randf()
	if _goalies.is_empty():
		return null
	return _goalies[1] if _goalies.size() > 1 and roll < 0.28 and not always_first else _goalies[0]


## Adds one goal to the totals of whoever scored it and set it up.
func add_goal(rng: RandomNumberGenerator) -> void:
	if _dressed.is_empty():
		return
	var last := _dressed.size() - 1
	var scorer := mini(_scoring.bsearch(rng.randf() * _scoring[last]), last)
	_count(_dressed[scorer], "g", 1)
	var helper := scorer
	for chance: float in [0.94, 0.78]:
		if rng.randf() > chance:
			return
		var next := mini(_passing.bsearch(rng.randf() * _passing[last]), last)
		if next != scorer and next != helper:
			_count(_dressed[next], "a", 1)
			helper = next


static func _count(player: Player, key: String, amount: int) -> void:
	player.club_stats[key] = int(player.club_stats.get(key, 0)) + amount


## Skaters' games are counted in one go when something changes or somebody wants to know, because that is much faster.
func count_games() -> void:
	if played == _counted:
		return
	for player in _dressed:
		_count(player, "gp", played - _counted)
	_counted = played


## Files a finished game. `kind` is "W", "L" or "O".
func add_result(goals_for: int, goals_against: int, kind: String) -> void:
	played += 1
	record["gf"] = int(record.get("gf", 0)) + goals_for
	record["ga"] = int(record.get("ga", 0)) + goals_against
	var key: String = {"W": "w", "L": "l", "O": "otl"}[kind]
	record[key] = int(record.get(key, 0)) + 1
	recent = (recent + kind).right(FORM_LENGTH)


func table_points() -> int:
	return count("w") * 2 + count("otl")


func start_season() -> void:
	record = {}
	recent = ""
	played = 0
	_counted = 0
	changed = true


## Loading: the totals in the save already include every game played so far.
func resume(games: int) -> void:
	played = games
	_counted = games
