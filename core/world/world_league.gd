class_name WorldLeague
extends RefCounted
## One league below or beside the main one: its clubs, its season so far, its playoffs and its past winners.
## Who meets whom follows from the round number, so no schedule has to be kept.

## How likely goals are, found by comparing with games in the full engine. See tests/world_tests.gd.
const GOALS := 3.05
const SKATER_EDGE := 0.065
const GOALIE_EDGE := 0.022
const HOME_EDGE := 0.035
const SHOTS := 29.0
## Kinds of leagues for grown professionals. Everyone else is still learning.
const PRO_KINDS: Array[String] = ["farm", "top"]

## The name of its file in world/leagues, such as "sweden_1".
var id := ""
var name := ""
var short := ""
## "farm", "top", "junior", "college" or "school"
var kind := "junior"
## Whose players are at home here: country codes, and parts of a country if only those count.
var countries: Array[String] = []
var regions: Array[String] = []
var youngest := 15
var oldest := 40
## The usual overall of a player here.
var level := 45.0
var games := 40
var playoff_teams := 4
var best_of := 5
## The largest share of players from elsewhere.
var imports := 0.25
var trophy := ""
var about := ""
var sponsors: Array[String] = []
var teams: Array[WorldTeam] = []

## Rounds played this season.
var round_number := 0
## The latest games: { home, away, goals: [home, away], overtime }, with team ids.
var latest: Array[Dictionary] = []
## Playoff rounds, each a list of series: { teams: [id, id], wins: [0, 0] }. The better team is first.
var bracket: Array = []
## The champion's team id once the season is over.
var champion := ""
## One entry per finished season, newest last: { year, champion, runner_up, first, scorer, goalie }
var history: Array[Dictionary] = []
## The usual overall of a first goalie this season.
var goalie_level := 45.0


static func from_plan(league_id: String, data: Dictionary) -> WorldLeague:
	var league := WorldLeague.new()
	league.id = league_id
	league.name = str(data["name"])
	league.short = str(data.get("short", league_id.left(4).to_upper()))
	league.kind = str(data.get("kind", "junior"))
	league.countries.assign(data["countries"] if data.has("countries") else [data["country"]])
	league.regions.assign(data.get("regions", []))
	league.youngest = int(data["ages"][0])
	league.oldest = int(data["ages"][1])
	league.level = float(data["level"])
	league.games = int(data.get("games", league.games))
	league.playoff_teams = int(data.get("playoff_teams", league.playoff_teams))
	league.best_of = int(data.get("best_of", league.best_of))
	league.imports = float(data.get("imports", league.imports))
	league.trophy = str(data.get("trophy", ""))
	league.about = str(data.get("about", ""))
	league.sponsors.assign(data.get("sponsors", []))
	for entry: Dictionary in data["teams"]:
		league.teams.append(WorldTeam.from_plan(entry, league_id))
	return league


func is_pro() -> bool:
	return kind in PRO_KINDS


func takes_age(age: int) -> bool:
	return age >= youngest and age <= oldest


func team_by_id(team_id: String) -> WorldTeam:
	for team in teams:
		if team.id == team_id:
			return team
	return null


func standings() -> Array[WorldTeam]:
	var sorted: Array[WorldTeam] = teams.duplicate()
	sorted.sort_custom(func(a: WorldTeam, b: WorldTeam) -> bool:
		if a.table_points() != b.table_points():
			return a.table_points() > b.table_points()
		if a.count("w") != b.count("w"):
			return a.count("w") > b.count("w")
		var first := a.count("gf") - a.count("ga")
		var second := b.count("gf") - b.count("ga")
		return first > second if first != second else a.id < b.id)
	return sorted


# --- The season ---

func start_season() -> void:
	round_number = 0
	latest.clear()
	bracket.clear()
	champion = ""
	var total := 0.0
	for team in teams:
		team.start_season()
		var best := 0
		for player in team.roster:
			if player.is_goalie():
				best = maxi(best, player.overall())
		total += best
	goalie_level = total / maxf(teams.size(), 1.0)


## With an odd number of teams one of them rests each round, so it takes more rounds.
func rounds() -> int:
	if teams.size() < 2:
		return 0
	return games if teams.size() % 2 == 0 else roundi(games * float(teams.size()) / (teams.size() - 1))


## The games of a round as [home, away]. Everyone meets everyone before anyone meets again.
func pairs(round_index: int) -> Array:
	var size := teams.size() + teams.size() % 2
	var turn := round_index % (size - 1)
	var again := round_index / (size - 1)
	var result: Array = []
	for i in size / 2:
		var a := 0 if i == 0 else (i - 1 + turn) % (size - 1) + 1
		var b := (size - 2 - i + turn) % (size - 1) + 1
		if a >= teams.size() or b >= teams.size():
			continue
		var swap := (again + (turn if i == 0 else i)) % 2 == 1
		result.append([teams[b], teams[a]] if swap else [teams[a], teams[b]])
	return result


## Plays on until this share of the regular season is done, from 0 to 1.
func play_until(share: float, rng: RandomNumberGenerator) -> void:
	var target := mini(floori(share * rounds() + 0.0001), rounds())
	while round_number < target:
		latest.clear()
		for pair: Array in pairs(round_number):
			latest.append(_play(pair[0], pair[1], rng, true))
		round_number += 1


## Plays one game. Only the regular season counts for the standings and the players' totals.
func _play(home: WorldTeam, away: WorldTeam, rng: RandomNumberGenerator, counts: bool) -> Dictionary:
	var sides: Array[WorldTeam] = [home, away]
	var goalies: Array[Player] = []
	for team in sides:
		if team.changed:
			team.dress()
		goalies.append(team.pick_goalie(rng, not counts))
	var chances: Array[float] = []
	var goals: Array[int] = []
	for side in 2:
		var goalie := goalies[1 - side]
		var edge := (sides[side].skater_level - sides[1 - side].skater_level) * SKATER_EDGE \
			- ((goalie.overall() if goalie else 30) - goalie_level) * GOALIE_EDGE + (HOME_EDGE if side == 0 else -HOME_EDGE)
		chances.append(GOALS * exp(clampf(edge, -1.2, 1.2)))
		goals.append(_draw_goals(chances[side], rng))
	var overtime := goals[0] == goals[1]
	var shootout := false
	if overtime:
		goals[0 if rng.randf() < chances[0] / (chances[0] + chances[1]) else 1] += 1
		shootout = rng.randf() < 0.35
	var winner := 0 if goals[0] > goals[1] else 1
	if counts:
		for side in 2:
			sides[side].add_result(goals[side], goals[1 - side], "W" if side == winner else ("O" if overtime else "L"))
			for i in goals[side] - (1 if shootout and side == winner else 0):
				sides[side].add_goal(rng)
			var goalie := goalies[side]
			if goalie:
				var against := goals[1 - side] - (1 if shootout and side != winner else 0)
				var shots := maxi(roundi(rng.randfn(SHOTS + (sides[1 - side].skater_level - sides[side].skater_level) * 0.4, 5.5)), against)
				WorldTeam._count(goalie, "gp", 1)
				WorldTeam._count(goalie, "w", 1 if side == winner else 0)
				WorldTeam._count(goalie, "sv", shots - against)
				WorldTeam._count(goalie, "ga", against)
				WorldTeam._count(goalie, "so", 1 if against == 0 else 0)
	return {"home": home.id, "away": away.id, "goals": goals, "overtime": overtime}


## How many goals a team scores when it can expect `average`.
static func _draw_goals(average: float, rng: RandomNumberGenerator) -> int:
	var limit := exp(-average)
	var goals := -1
	var left := 1.0
	while left > limit:
		left *= rng.randf()
		goals += 1
	return goals


# --- The playoffs ---

## Every series that is still going plays a game. Starts the playoffs, and the next round, when it is time.
func playoff_day(rng: RandomNumberGenerator) -> void:
	if champion != "":
		return
	if bracket.is_empty():
		_start_playoffs()
		if champion != "":
			return
	var over := true
	for series: Dictionary in bracket[-1]:
		var wins: Array = series["wins"]
		if maxi(wins[0], wins[1]) > best_of / 2:
			continue
		var first := team_by_id(series["teams"][0])
		var second := team_by_id(series["teams"][1])
		var at_home: bool = (int(wins[0]) + int(wins[1])) % 4 < 2
		var result := _play(first if at_home else second, second if at_home else first, rng, false)
		var home_won: bool = result["goals"][0] > result["goals"][1]
		wins[0 if home_won == at_home else 1] += 1
		if maxi(wins[0], wins[1]) <= best_of / 2:
			over = false
	if over:
		_next_round()


func _start_playoffs() -> void:
	var size := 1
	while size * 2 <= mini(playoff_teams, teams.size()):
		size *= 2
	var best := standings().slice(0, size)
	if size == 1:
		champion = best[0].id if not best.is_empty() else ""
		return
	# First against last and so on, with the best two in different halves.
	var seeds: Array[int] = [0]
	while seeds.size() < size:
		var wider: Array[int] = []
		for place in seeds:
			wider.append(place)
			wider.append(seeds.size() * 2 - 1 - place)
		seeds = wider
	var first: Array = []
	for i in range(0, size, 2):
		first.append({"teams": [best[seeds[i]].id, best[seeds[i + 1]].id], "wins": [0, 0]})
	bracket.append(first)


static func series_winner(series: Dictionary) -> String:
	return str(series["teams"][0 if series["wins"][0] > series["wins"][1] else 1])


func _next_round() -> void:
	var winners: Array[String] = []
	for series: Dictionary in bracket[-1]:
		winners.append(series_winner(series))
	if winners.size() == 1:
		champion = winners[0]
		return
	var places := {}
	var order := standings()
	for i in order.size():
		places[order[i].id] = i
	var next: Array = []
	for i in range(0, winners.size(), 2):
		var pair: Array = [winners[i], winners[i + 1]]
		if places[pair[0]] > places[pair[1]]:
			pair.reverse()
		next.append({"teams": pair, "wins": [0, 0]})
	bracket.append(next)


## Plays whatever is left and writes the season down.
func finish(year: int, rng: RandomNumberGenerator, keep: int) -> void:
	play_until(1.0, rng)
	while champion == "" and not teams.is_empty():
		playoff_day(rng)
	for team in teams:
		team.count_games()
	var entry := {"year": year, "champion": champion, "runner_up": "", "first": standings()[0].id if not teams.is_empty() else ""}
	if not bracket.is_empty():
		var final: Dictionary = bracket[-1][0]
		entry["runner_up"] = str(final["teams"][1 if series_winner(final) == str(final["teams"][0]) else 0])
	for award: String in ["scorer", "goalie"]:
		var best := leaders("points" if award == "scorer" else "sv_pct", 1)
		if not best.is_empty():
			var player: Player = best[0]
			entry[award] = {"name": player.full_name(), "id": player.id, "team": club_of(player).id, "text": stat_text(player)}
	history.append(entry)
	while history.size() > keep:
		history.pop_front()


func club_of(player: Player) -> WorldTeam:
	for team in teams:
		if player in team.roster:
			return team
	return null


## The best players this season by "points", "g", "a", "w" or "sv_pct".
func leaders(what: String, limit := 20) -> Array[Player]:
	var found: Array[Player] = []
	var most := 0
	for team in teams:
		team.count_games()
		most = maxi(most, team.played)
		for player in team.roster:
			if player.club_stats.is_empty() or player.is_goalie() != (what in ["w", "sv_pct"]):
				continue
			found.append(player)
	if what == "sv_pct":
		found = found.filter(func(player: Player) -> bool: return int(player.club_stats.get("gp", 0)) >= most * 0.3)
	found.sort_custom(func(a: Player, b: Player) -> bool:
		var first := number(a, what)
		var second := number(b, what)
		return first > second if first != second else a.id < b.id)
	return found.slice(0, limit)


## One of a player's numbers this season.
static func number(player: Player, what: String) -> float:
	if what == "points":
		return float(player.club_stats.get("g", 0)) + float(player.club_stats.get("a", 0))
	if what == "sv_pct":
		return Player.save_percentage(player.club_stats)
	return float(player.club_stats.get(what, 0))


## This season's numbers in a few words.
static func stat_text(player: Player) -> String:
	var line := player.club_stats
	if player.is_goalie():
		return "%d GP, %d W, %s" % [int(line.get("gp", 0)), int(line.get("w", 0)), ("%.3f" % Player.save_percentage(line)).trim_prefix("0")]
	return "%d GP, %d G, %d A" % [int(line.get("gp", 0)), int(line.get("g", 0)), int(line.get("a", 0))]


# --- Saving ---

func to_dict() -> Dictionary:
	var team_data: Array = []
	for team in teams:
		team.count_games()
		team_data.append({
			"id": team.code, "city": team.city, "name": team.name, "primary": team.primary.to_html(false), "secondary": team.secondary.to_html(false),
			"parent": team.parent, "school": team.school, "venue": team.venue, "about": team.about, "slogan": team.slogan, "mascot": team.mascot,
			"sponsor": team.sponsor, "record": team.record.duplicate(), "recent": team.recent, "played": team.played,
		})
	return {
		"name": name, "short": short, "kind": kind, "countries": countries, "regions": regions, "ages": [youngest, oldest], "level": level,
		"games": games, "playoff_teams": playoff_teams, "best_of": best_of, "imports": imports, "trophy": trophy, "about": about, "sponsors": sponsors,
		"teams": team_data, "round": round_number, "latest": latest.duplicate(true), "bracket": bracket.duplicate(true), "champion": champion,
		"history": history.duplicate(true), "goalie_level": goalie_level,
	}


static func from_dict(league_id: String, data: Dictionary) -> WorldLeague:
	var league := from_plan(league_id, data)
	for i in league.teams.size():
		var entry: Dictionary = data["teams"][i]
		league.teams[i].record = (entry["record"] as Dictionary).duplicate()
		league.teams[i].recent = str(entry["recent"])
		league.teams[i].resume(int(entry["played"]))
	league.round_number = int(data["round"])
	league.latest.assign(data["latest"])
	league.bracket = data["bracket"]
	league.champion = str(data["champion"])
	league.history.assign(data["history"])
	league.goalie_level = float(data["goalie_level"])
	return league
