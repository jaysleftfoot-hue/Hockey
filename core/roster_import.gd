class_name RosterImport
extends RefCounted
## Puts the players from a RosterFile onto teams, in a new league or in the current one.
## Teams keep their ids, names and colours; only their players change.

const SKIP := ""

var file: RosterFile
## Team name in the file -> team id, or SKIP.
var mapping := {}

## The teams that can receive players: { id, city, name }
var teams: Array = []


## `teams` are team entries as in league.json, or Team.to_dict().
func _init(p_file: RosterFile, p_teams: Array) -> void:
	file = p_file
	teams = p_teams
	for label: String in file.squads:
		mapping[label] = _find_team(label)


## Matches a team by id, name, full name, or by city when only one team plays there.
func _find_team(label: String) -> String:
	var wanted := RosterFile.simplify(label)
	var in_city: Array[String] = []
	for team: Dictionary in teams:
		var city := str(team.get("city", ""))
		var name := str(team.get("name", ""))
		for option: String in [str(team["id"]), name, city + name]:
			if RosterFile.simplify(option) == wanted and wanted != "":
				return str(team["id"])
		if RosterFile.simplify(city) == wanted:
			in_city.append(str(team["id"]))
	return in_city[0] if in_city.size() == 1 else SKIP


func team_labels() -> Array:
	return file.squads.keys()


func unmatched_labels() -> Array:
	return team_labels().filter(func(label: String) -> bool: return mapping[label] == SKIP)


## The players for each team id, once every name in the file has been given a team or skipped.
func squads_by_id() -> Dictionary:
	var result := {}
	for label: String in mapping:
		if mapping[label] == SKIP:
			continue
		if not result.has(mapping[label]):
			result[mapping[label]] = {"players": [], "reserves": []}
		for list: String in ["players", "reserves"]:
			(result[mapping[label]][list] as Array).append_array(file.squads[label][list])
	return result


## What each team is missing or has too many of, in plain words. `rules` are the league's rules.
func roster_notes(rules: Dictionary) -> Array[String]:
	var notes: Array[String] = []
	var squads := squads_by_id()
	for id: String in squads:
		var counts := {}
		for player: Dictionary in squads[id]["players"]:
			counts[player["position"]] = int(counts.get(player["position"], 0)) + 1
		var missing: Array[String] = []
		for position in Player.POSITIONS:
			var short := int(rules["roster"][position]) - int(counts.get(position, 0))
			if short > 0:
				missing.append("%d %s" % [short, Rosters.POSITION_NAMES[position] if short > 1 else str(Rosters.POSITION_NAMES[position]).trim_suffix("s").replace("men", "man")])
		if not missing.is_empty():
			notes.append("%s: %s will be made up to fill the roster." % [_team_name(id), ", ".join(missing)])
		var active: int = (squads[id]["players"] as Array).size()
		if active > int(rules["roster_max"]):
			notes.append("%s: %d active players, but the limit is %d. The rest go to the reserves." % [_team_name(id), active, int(rules["roster_max"])])
	return notes


func _team_name(id: String) -> String:
	for team: Dictionary in teams:
		if str(team["id"]) == id:
			return str(team.get("name", id))
	return id


## Puts the players into the contents of a league.json, ready for LeagueLoader.build().
func add_to_pack(data: Dictionary) -> void:
	var squads := squads_by_id()
	for entry: Dictionary in data["teams"]:
		if squads.has(str(entry["id"])):
			entry["players"] = squads[str(entry["id"])]["players"]
			entry["reserves"] = squads[str(entry["id"])]["reserves"]


## Why rosters can't be replaced right now, or "".
static func replace_problem(league: League) -> String:
	if league.phase in [League.PRESEASON, League.FREE_AGENCY]:
		return ""
	return "Rosters can be replaced from free agency until opening day. Right now, games and contracts are already tied to the current players. You can still start a new league with this file."


## Replaces the rosters of the teams in the file. Returns what happened, one line each.
## Players in the file who are already in the league keep their history. Everyone else who was on
## those teams becomes a free agent.
func replace_rosters(league: League) -> Array[String]:
	var squads := squads_by_id()
	var known := 0
	var added := 0
	var moved := {}
	var arrivals := {}
	league.bids.clear()
	# Find the players who are already in the league first, so that nobody is taken twice.
	for id: String in squads:
		var team := league.team_by_id(id)
		var fresh := {"players": [], "reserves": []}
		arrivals[id] = {"players": [], "reserves": [], "fresh": fresh}
		for list: String in ["players", "reserves"]:
			for entry: Dictionary in squads[id][list]:
				var player := _same_player(league, team, entry, moved)
				if player == null:
					(fresh[list] as Array).append(entry)
					added += 1
					continue
				moved[player] = true
				known += 1
				(arrivals[id][list] as Array).append(player)
				_update(player, entry)
	var touched: Array[Team] = []
	for team in league.teams:
		for player in team.everyone():
			if moved.has(player):
				Rosters.leave(team, player)
				if not team in touched:
					touched.append(team)
	for player: Player in moved:
		league.free_agents.erase(player)
	var released := 0
	for id: String in arrivals:
		var team := league.team_by_id(id)
		if not team in touched:
			touched.append(team)
		for player in team.everyone():
			Rosters.leave(team, player)
			Rosters.to_free_agents(league, player)
			released += 1
		team.roster.assign(arrivals[id]["players"])
		team.reserves.assign(arrivals[id]["reserves"])
		LeagueLoader.add_custom_players(league, team, arrivals[id]["fresh"])

	var made_up := 0
	var spare := 0
	for team in touched:
		made_up += LeagueLoader.fill_roster(league, team).size()
		spare += LeagueLoader.release_extra_reserves(league, team)
	league.talent = Development.average_talent(league)
	Contracts.update_market(league)
	for team in touched:
		LeagueLoader.price_players(league, team)
		LeagueLoader.make_numbers_unique(team)
	# Teams get this season to sort out the cap, as in a new league.
	league.cap_grace_year = league.year + (1 if league.phase == League.FREE_AGENCY else 0)
	Trades.update_directions(league)
	Trades.remove_stale_offers(league)
	Owner.set_goal(league)
	league.add_news("New rosters were imported for %d teams." % arrivals.size())
	# Ratings and contracts are new, so every farm team has to pick its lineup again.
	if league.world:
		for world_league in league.world.leagues:
			for club in world_league.teams:
				club.changed = true
	return _report(league, known, added, made_up, spare, released)


func _report(league: League, known: int, added: int, made_up: int, spare: int, released: int) -> Array[String]:
	var lines: Array[String] = ["%s imported: %d already in the league and %d new." % [_players(known + added), known, added]]
	if made_up > 0:
		lines.append("%s made up to fill empty places." % _players(made_up))
	if released > 0:
		lines.append("Not in the file and now without a team: %s." % _players(released))
	if spare > 0:
		lines.append("No room in the reserves and now without a team: %s." % _players(spare))
	lines.append_array(cap_notes(league))
	return lines


static func _players(count: int) -> String:
	return "%d player%s" % [count, "" if count == 1 else "s"]


## Names the teams that are over the salary cap.
static func cap_notes(league: League) -> Array[String]:
	var over: Array[String] = []
	for team in league.teams:
		if league.cap_space(team) < 0:
			over.append("%s (%s)" % [team.name, Contracts.money(-league.cap_space(team))])
	if over.is_empty():
		return []
	return ["Over the salary cap: %s. They can play this season, but have to be under the cap before the next one." % ", ".join(over)]


## Someone in the league with this name and position: on the same team if possible, otherwise of about the same age.
static func _same_player(league: League, team: Team, entry: Dictionary, taken: Dictionary) -> Player:
	var candidates: Array[Player] = league.free_agents.duplicate()
	for other in league.teams:
		candidates.append_array(other.everyone())
	var best: Player = null
	var best_gap := 100
	for player in candidates:
		if player.last_name != entry["last_name"] or player.first_name != entry["first_name"] \
				or player.position != entry["position"] or taken.has(player):
			continue
		var gap := absi(player.age - int(entry.get("age", player.age)))
		if not team.has_player(player):
			if gap > 1:
				continue
			gap += 50
		if gap < best_gap:
			best = player
			best_gap = gap
	return best


## Takes over whatever the file says and leaves the rest as it was.
static func _update(player: Player, entry: Dictionary) -> void:
	for key: String in entry["ratings"]:
		player.set_rating(key, entry["ratings"][key])
	for section in PlayerRandomizer.SECTIONS:
		PlayerRandomizer.section_of(player, section).merge(entry.get(section, {}), true)
	player.shoots = str(entry.get("shoots", player.shoots))
	player.age = int(entry.get("age", player.age))
	player.number = int(entry.get("number", player.number))
	player.salary = int(entry.get("salary", player.salary))
	player.contract_years = maxi(int(entry.get("contract_years", player.contract_years)), 1)
	if entry.has("potential") and int(entry["potential"]) != player.seen_potential():
		player.potential = int(entry["potential"])
		player.scout_error = 0
		player.scout_range = 0
		player.scouted = 0
		player.verdict = ""
	player.potential = maxi(player.potential, player.overall())
