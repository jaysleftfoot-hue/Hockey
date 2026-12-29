class_name World
extends RefCounted
## All hockey outside the main league: the farm league, school and junior leagues, and the leagues abroad.
##
## A player's team in the main league decides about his contract; his club here decides where he plays. So a reserve of a main
## league team is in that team's `reserves` and also in the roster of a club, and it is the same Player both times.
## Everyone else in the clubs belongs to nobody. WorldYear moves people around between two seasons.

## Players on file keep this many seasons outside the main league.
const PATH_LIMIT := 14
## What a row of Player.path holds.
const PATH_YEAR := 0
const PATH_CLUB := 1
const PATH_AGE := 2
const PATH_OVERALL := 3
const PATH_STATS := 4
const SKATER_STATS: Array[String] = ["gp", "g", "a"]
const GOALIE_STATS: Array[String] = ["gp", "w", "sv", "ga", "so"]

var settings := {}
var leagues: Array[WorldLeague] = []
var people: People
## All luck out here comes from this, so the main league's own luck is never touched.
var rng := RandomNumberGenerator.new()
## Whether short benches of the user's team are filled from the farm by themselves. Computer teams always do that.
var auto_call_ups := true

## Player id -> WorldTeam, for everyone who plays out here.
var _clubs := {}
## Main league team id -> its farm team.
var _farms := {}
## Players from the main league's free agent list who will look for a club here before the next season.
var _arrivals: Array[Player] = []
var _homes := {}


## Builds the leagues of a plan from WorldLoader and fills them with players.
static func create(league: League, plan: Dictionary) -> World:
	var world := World.new()
	world.settings = plan["settings"]
	world.people = People.of(league.names)
	world.rng.seed = PlayerRandomizer.seed_from("world/%d" % league.rng.seed)
	for id: String in plan["leagues"]:
		world.leagues.append(WorldLeague.from_plan(id, plan["leagues"][id]))
	world._find_farms()
	league.world = world
	for player in world._everyone_in_main(league):
		if player.nationality == "" or player.hometown == "":
			world.people.guess(player)
	WorldYear.populate(league, world)
	return world


## Adds a world to a league from a save that had none. The players and teams of the main league stay as they are.
static func add_to_old_league(league: League) -> void:
	var loader := WorldLoader.new()
	var plan := loader.read(league.pack, league.teams)
	if plan.is_empty():
		plan = loader.read(LeagueLoader.DEFAULT_PACK, league.teams)
	if plan.is_empty() or not plan["settings"]["enabled"]:
		return
	league.names["table"] = plan["countries"]
	if not league.names.has("countries"):
		league.names["countries"] = LeagueLoader.new()._read_names("").get("countries", {})
	var world := create(league, plan)
	if league.phase in [League.DRAFT, League.RESIGNING, League.FREE_AGENCY]:
		world.finish_season(league)
	elif league.phase == League.PLAYOFFS:
		world.day(league)
	elif league.phase == League.SEASON:
		world._play(league)


func _find_farms() -> void:
	_farms.clear()
	for world_league in leagues:
		for team in world_league.teams:
			if team.parent != "":
				_farms[team.parent] = team


# --- Looking things up ---

func league_by_id(id: String) -> WorldLeague:
	for world_league in leagues:
		if world_league.id == id:
			return world_league
	return null


func league_of(team: WorldTeam) -> WorldLeague:
	return league_by_id(team.league_id)


func team_by_id(id: String) -> WorldTeam:
	var world_league := league_by_id(id.get_slice("/", 0))
	return world_league.team_by_id(id) if world_league else null


## Where a player plays outside the main league, or null.
func club_of(player: Player) -> WorldTeam:
	return _clubs.get(player.id)


func farm_of(team: Team) -> WorldTeam:
	return _farms.get(team.id)


func player_by_id(id: int) -> Player:
	var club: WorldTeam = _clubs.get(id)
	if club:
		for player in club.roster:
			if player.id == id:
				return player
	return null


## Everyone who plays out here.
func everyone() -> Array[Player]:
	var all: Array[Player] = []
	for world_league in leagues:
		for team in world_league.teams:
			all.append_array(team.roster)
	return all


## Players who belong to a main league team or are in its draft class, by id. The main league saves them.
static func spoken_for(league: League) -> Dictionary:
	var found := {}
	for team in league.teams:
		for player in team.everyone():
			found[player.id] = player
	# Whoever is left over from last year's draft is on his own again.
	if league.draft and league.draft.year > league.year:
		for player in league.draft.prospects:
			found[player.id] = player
	return found


static func _everyone_in_main(league: League) -> Array[Player]:
	var all: Array[Player] = league.free_agents.duplicate()
	all.assign(spoken_for(league).values() + all)
	return all


## True when a league counts as home for a player: nobody closer to his country has a league for his age, and the
## league takes people from his part of the country.
func is_home(player: Player, world_league: WorldLeague) -> bool:
	var region := people.region_of(player) if not world_league.regions.is_empty() else ""
	return _is_home(player.nationality, region, player.age, world_league)


func _is_home(country: String, region: String, age: int, world_league: WorldLeague) -> bool:
	var key := [country, region, age, world_league.id]
	if not _homes.has(key):
		var closest := INF
		for other in leagues:
			if other.takes_age(age):
				closest = minf(closest, league_distance(country, other))
		_homes[key] = world_league.takes_age(age) and league_distance(country, world_league) <= closest + 1.0 \
			and (world_league.regions.is_empty() or not country in world_league.countries or region in world_league.regions)
	return _homes[key]


## Whether a youngster would leave home for this league. Nobody travels past a better one.
func _worth_the_trip(country: String, age: int, world_league: WorldLeague) -> bool:
	var key := [country, age, world_league.id]
	if not _homes.has(key):
		var distance := league_distance(country, world_league)
		_homes[key] = not leagues.any(func(other: WorldLeague) -> bool:
			return not other.is_pro() and other.takes_age(age) and other.level >= world_league.level and league_distance(country, other) < distance - 1.0)
	return _homes[key]


## Kilometres from a country to the closest country of a league.
func league_distance(country: String, world_league: WorldLeague) -> float:
	var closest := INF
	for other in world_league.countries:
		closest = minf(closest, people.distance(country, other))
	return closest


# --- Who plays where ---

func move(player: Player, club: WorldTeam) -> void:
	var old: WorldTeam = _clubs.get(player.id)
	if old == club:
		return
	if old:
		old.part_with(player)
		_file_stats(player, old)
		_clubs.erase(player.id)
	if club == null:
		return
	# Back with a club he left earlier this season: pick up where he stopped.
	if not player.path.is_empty() and int(player.path[-1][PATH_YEAR]) == _year and player.path[-1][PATH_CLUB] == club.id:
		player.club_stats = path_stats(player, player.path.pop_back())
	club.join(player)
	_clubs[player.id] = club


var _year := 0


## Writes a season, or a part of one, into a player's path and clears his totals.
func _file_stats(player: Player, club: WorldTeam) -> void:
	if int(player.club_stats.get("gp", 0)) > 0:
		var row: Array = [_year, club.id, player.age, player.overall()]
		for key: String in GOALIE_STATS if player.is_goalie() else SKATER_STATS:
			row.append(int(player.club_stats.get(key, 0)))
		player.path.append(row)
		if player.path.size() > PATH_LIMIT:
			player.path.pop_front()
	player.club_stats = {}


## The totals in a row of a player's path, by name.
static func path_stats(player: Player, row: Array) -> Dictionary:
	var totals := {}
	var keys := GOALIE_STATS if player.is_goalie() else SKATER_STATS
	for i in keys.size():
		totals[keys[i]] = int(row[PATH_STATS + i])
	return totals


## Brings the clubs up to date with the main league: reserves who are old enough are with the farm team of whoever owns them,
## younger ones play in a league for their age, and players on a main league roster or the free agent list play nowhere else.
func sync(league: League) -> void:
	_year = league.year
	for team in league.teams:
		var farm: WorldTeam = _farms.get(team.id)
		var hurt := 0
		for player in team.reserves:
			var club: WorldTeam = _clubs.get(player.id)
			if farm and player.age >= int(settings["farm_age"]):
				if club != farm:
					move(player, farm)
				hurt += player.id if player.injury_days > 0 else 0
			elif club == null or club.parent != "":
				move(player, _club_for(player, farm))
		for player in team.roster:
			if _clubs.has(player.id):
				move(player, null)
		if farm and farm.hurt != hurt:
			farm.changed = true
	for player in league.free_agents:
		if _clubs.has(player.id):
			move(player, null)


## A place for one young player during the year: the league that is closest to home, and there the club that needs him most.
func _club_for(player: Player, otherwise: WorldTeam) -> WorldTeam:
	var best: WorldTeam = otherwise
	var best_score := INF
	for world_league in leagues:
		if world_league.kind == "farm" or not world_league.takes_age(player.age):
			continue
		var score := league_distance(player.nationality, world_league) + (0.0 if is_home(player, world_league) else 5000.0) \
			+ absf(world_league.level - player.overall()) * 40.0
		for team in world_league.teams:
			var here := score + team.count_group(player.group()) * 60.0
			if here < best_score:
				best = team
				best_score = here
	return best


## Someone out here who is good enough to fill a hole in a main league team right away, or null.
func find_replacement(league: League, position: String) -> Player:
	var best: Player = null
	for player in _available(league):
		if player.position == position and (best == null or player.overall() > best.overall()):
			best = player
	if best == null or best.overall() < Contracts.replacement(league, best) - 6.0:
		return null
	leave_for_main(league, best)
	return best


## Players out here who could sign with a main league team: old enough and not spoken for.
func _available(league: League) -> Array[Player]:
	var taken := spoken_for(league)
	var found: Array[Player] = []
	for world_league in leagues:
		if world_league.is_pro():
			for team in world_league.teams:
				for player in team.roster:
					if player.age >= int(settings["sign_age"]) and not taken.has(player.id):
						found.append(player)
	return found


func can_sign(league: League, player: Player) -> bool:
	return player.age >= int(settings["sign_age"]) and _clubs.has(player.id) and not spoken_for(league).has(player.id)


## Takes a player out of his club so that a main league team can have him.
func leave_for_main(league: League, player: Player) -> void:
	_year = league.year
	move(player, null)
	fill_in(league, player)


## Players out here are kept light. This gives one the looks, gear and tendencies that others have, always the same ones.
func fill_in(league: League, player: Player) -> void:
	PlayerRandomizer.fill(player, "%s/%s/%d" % [player.full_name(), player.position, player.id], league.odds)


## Signs a player from out here straight away. Returns why it isn't possible, or "".
func sign(league: League, team: Team, player: Player, salary: int, years: int) -> String:
	var problem := Contracts.sign_free_agent(league, team, player, salary, years)
	if problem == "":
		leave_for_main(league, player)
	return problem


## Puts a player from out here on the free agent list, where any team can sign him.
func offer(league: League, player: Player) -> void:
	leave_for_main(league, player)
	Rosters.to_free_agents(league, player)


## Each summer the best players out here try their luck as free agents.
func offer_best(league: League) -> void:
	var found := _available(league)
	found = found.filter(func(player: Player) -> bool:
		return player.age <= 32 and maxi(player.overall(), player.scouted_potential() - 4) >= Contracts.replacement(league, player) - 4.0)
	found.sort_custom(func(a: Player, b: Player) -> bool:
		var first := a.overall() - Contracts.replacement(league, a)
		var second := b.overall() - Contracts.replacement(league, b)
		return first > second if first != second else a.id < b.id)
	for player: Player in found.slice(0, ceili(float(settings["free_agents_from_abroad"]) * league.teams.size() / 16.0)):
		offer(league, player)


## Takes in a player the main league has no use for any more.
func welcome(player: Player) -> void:
	move(player, null)
	player.contract_years = 0
	player.salary = 0
	_arrivals.append(player)


# --- Through the year ---

## Called after each day of the main league.
func day(league: League) -> void:
	_call_up_and_send_down(league)
	sync(league)
	if league.phase == League.SEASON:
		_play(league)
	elif league.phase == League.PLAYOFFS:
		for world_league in leagues:
			world_league.play_until(1.0, rng)
			if league.day % 2 == 0:
				world_league.playoff_day(rng)


func _play(league: League) -> void:
	if league.fixtures.is_empty():
		return
	var first := league.fixtures[0].day
	var last := league.fixtures[-1].day
	var share := clampf(float(league.day - first) / maxf(last + 1 - first, 1.0), 0.0, 1.0)
	for world_league in leagues:
		world_league.play_until(share, rng)


## Teams with a hole in the lineup get a healthy player from the farm, and send someone back when everyone is well again.
func _call_up_and_send_down(league: League) -> void:
	for team in league.teams:
		if team == league.user_team and not auto_call_ups:
			continue
		var healthy := {}
		var total := {}
		for player in team.roster:
			total[player.position] = int(total.get(player.position, 0)) + 1
			if player.injury_days <= 0:
				healthy[player.position] = int(healthy.get(player.position, 0)) + 1
		for position: String in Rosters.MINIMUM:
			var needed := int(Rosters.MINIMUM[position])
			if int(healthy.get(position, 0)) < needed and team.roster.size() < Rosters.active_limit(league):
				_call_up(league, team, position)
			elif int(total.get(position, 0)) > league.quota(position) and int(healthy.get(position, 0)) > needed \
					and team.roster.size() > league.roster_size():
				_send_down(league, team, position)


func _call_up(league: League, team: Team, position: String) -> void:
	var best: Player = null
	for player in team.reserves:
		if player.position == position and player.injury_days <= 0 and player.contract_years > 0 and (best == null or player.overall() > best.overall()):
			best = player
	if best and Rosters.call_up(league, team, best) == "" and team == league.user_team:
		var farm := farm_of(team)
		league.add_news("%s called up %s %s%s." % [team.name, best.position, best.full_name(), " from the " + farm.full_name() if farm else ""], [team])


func _send_down(league: League, team: Team, position: String) -> void:
	var worst: Player = null
	for player in team.roster:
		if player.position == position and player.injury_days <= 0 and (worst == null or player.overall() < worst.overall()):
			worst = player
	if worst and Rosters.send_down(league, team, worst) == "" and team == league.user_team:
		league.add_news("%s sent down %s %s." % [team.name, worst.position, worst.full_name()], [team])


## Called when the main league's season is over: every league finds its champion and the totals are filed.
func finish_season(league: League) -> void:
	sync(league)
	for world_league in leagues:
		world_league.finish(league.year, rng, int(settings["history_years"]))
		for team in world_league.teams:
			for player in team.roster:
				_file_stats(player, team)


## Between two seasons. The main league's players have been aged by now.
func new_season(league: League) -> void:
	sync(league)
	var arrivals := _arrivals.duplicate()
	_arrivals.clear()
	WorldYear.run(league, self, arrivals)
	sync(league)


## How much a young player learns this summer, 1 being the usual: more for those who played a lot at a level that tests them.
func learning(league: League, player: Player) -> float:
	var share := 0.0
	var tested := 0.0
	var last := league.year - 1
	for i in range(player.path.size() - 1, -1, -1):
		var row: Array = player.path[i]
		if int(row[PATH_YEAR]) != last:
			break
		var world_league := league_by_id(str(row[PATH_CLUB]).get_slice("/", 0))
		if world_league:
			var part := float(row[PATH_STATS]) / maxf(world_league.games * (0.7 if player.is_goalie() else 1.0), 1.0)
			share += part
			tested += part * clampf((world_league.level - player.overall() + 4.0) / 12.0, -1.0, 1.0)
	if not player.career.is_empty() and int(player.career[-1]["year"]) == last:
		var part := float(player.career[-1]["stats"].get("gp", 0)) / float(league.rules["games_per_team"])
		share += part
		tested += part
	var help := 0.3 * (minf(share, 1.0) - 0.8) + 0.1 * tested / maxf(share, 0.01) * minf(share, 1.0)
	return clampf(1.0 + float(settings["ice_time_matters"]) * help, 0.5, 1.5)


# --- Saving ---

## Brings every player's totals up to date. Has to come before anybody is saved.
func count_games() -> void:
	for world_league in leagues:
		for team in world_league.teams:
			team.count_games()


func to_dict(league: League) -> Dictionary:
	var taken := _saved_by_league(league)
	var league_data := {}
	for world_league in leagues:
		var data := world_league.to_dict()
		for i in world_league.teams.size():
			var players: Array = []
			for player in world_league.teams[i].roster:
				# Those the main league saves are only named here.
				players.append(player.id if taken.has(player.id) else _to_row(player))
			data["teams"][i]["players"] = players
		league_data[world_league.id] = data
	return {
		"settings": settings, "rng_seed": str(rng.seed), "rng_state": str(rng.state), "auto_call_ups": auto_call_ups, "year": _year, "leagues": league_data,
	}


static func from_dict(data: Dictionary, league: League) -> World:
	var world := World.new()
	world.settings = data["settings"]
	world.people = People.of(league.names)
	world.rng.seed = str(data["rng_seed"]).to_int()
	world.rng.state = str(data["rng_state"]).to_int()
	world.auto_call_ups = bool(data.get("auto_call_ups", true))
	world._year = int(data["year"])
	var taken := _saved_by_league(league)
	for id: String in data["leagues"]:
		var entry: Dictionary = data["leagues"][id]
		var world_league := WorldLeague.from_dict(id, entry)
		world.leagues.append(world_league)
		for i in world_league.teams.size():
			var club := world_league.teams[i]
			for saved: Variant in entry["teams"][i]["players"]:
				var player: Player = _from_row(saved) if saved is Array else taken.get(int(saved))
				if player:
					club.roster.append(player)
					world._clubs[player.id] = club
	world._find_farms()
	return world


## Everyone the main league saves, by id. A reserve who was just released is still with his farm team until the next day.
static func _saved_by_league(league: League) -> Dictionary:
	var found := spoken_for(league)
	for player in league.free_agents:
		found[player.id] = player
	return found


## A player as a short list, because there are thousands.
static func _to_row(player: Player) -> Array:
	var ratings: Array = []
	for key: String in Player.GOALIE_RATINGS if player.is_goalie() else Player.SKATER_RATINGS:
		ratings.append(int(player.rating(key)))
	var stats: Array = []
	for key: String in GOALIE_STATS if player.is_goalie() else SKATER_STATS:
		stats.append(int(player.club_stats.get(key, 0)))
	var row: Array = [
		player.id, player.first_name, player.last_name, player.age, player.position, player.number, player.shoots, player.potential,
		player.scout_error, player.scout_range, player.nationality, player.hometown, ratings, stats, player.path, player.change,
	]
	# Only for the few who have been in the main league or were drafted.
	if not player.career.is_empty() or not player.drafted.is_empty() or player.scouted > 0:
		row.append(player.career)
		row.append(player.drafted)
		row.append(player.scouted)
		row.append(player.verdict)
	return row


static func _from_row(row: Array) -> Player:
	var player := Player.new()
	player.id = int(row[0])
	player.first_name = str(row[1])
	player.last_name = str(row[2])
	player.age = int(row[3])
	player.position = str(row[4])
	player.number = int(row[5])
	player.shoots = str(row[6])
	player.potential = int(row[7])
	player.scout_error = int(row[8])
	player.scout_range = int(row[9])
	player.nationality = str(row[10])
	player.hometown = str(row[11])
	var ratings := Player.GOALIE_RATINGS if player.is_goalie() else Player.SKATER_RATINGS
	for i in ratings.size():
		player.ratings[ratings[i]] = int(row[12][i])
	var keys := GOALIE_STATS if player.is_goalie() else SKATER_STATS
	for i in keys.size():
		if int(row[13][0]) > 0:
			player.club_stats[keys[i]] = int(row[13][i])
	player.path = row[14]
	player.change = int(row[15])
	if row.size() > 16:
		player.career.assign(row[16])
		player.drafted = row[17]
	if row.size() > 18:
		player.scouted = int(row[18])
		player.verdict = str(row[19])
	return player
