class_name WorldYear
extends RefCounted
## What happens outside the main league between two seasons: everyone gets a year older, some stop, newcomers arrive at 15,
## and every league picks its players again. Also makes the main league's draft class out of the 18-year-olds.

const DRAFT_AGE := PlayerGenerator.PROSPECT_AGE
## How many of the best places in a draft class are filled by youngsters who were promising from the start.
const TALENT_SHARE := 0.6
## How far below his potential a player is at 15 and how much of that is left at 18. Drafted players are 18 to 33 below.
const GAP_AT_15 := [27.0, 48.0]
const CLASS_GAP := [18.0, 33.0]
## A professional this far below his league's level has to go.
const TOO_WEAK := 13.0
## The most a whole league is adjusted in one year to stay at its level.
const MAX_DRIFT := 2.0
## How many clubs' worth of players from elsewhere would like to come, compared with how many a league allows.
const WANDERLUST := 1.3
## The largest share of places in a league for the young that go to those in their last year.
const LAST_YEAR_SHARE := 0.2
## Before this age nobody moves abroad to play with professionals.
const FINISHED_SCHOOL := 21
## How far the young move for a place when there is none at home, in kilometres.
const CLOSE_ENOUGH := 2000.0


## Fills all leagues for the first time.
static func populate(league: League, world: World) -> void:
	world._year = league.year
	var pool: Array[Player] = []
	for age in range(int(world.settings["youngest"]), 21):
		for player in _newcomers(league, world):
			while player.age < age:
				player.age += 1
				Development.age_player(player, world.rng)
			# The best of these were drafted before the game began, so only the others are left.
			if age > DRAFT_AGE:
				var limit := Contracts.replacement(league, player) + world.rng.randfn(-4.0, 3.0)
				if player.potential > limit:
					Development._change_ratings(player, minf(limit - (21 - age) * 4.0 - player.overall(), 0.0), 0.0, world.rng)
					player.potential = clampi(roundi(limit), player.overall(), 99)
			pool.append(player)
	# Someone else's 18-year-olds are this year's draft class already when an old save gets its world.
	if league.draft and not league.draft.prospects.is_empty():
		pool = pool.filter(func(player: Player) -> bool: return player.age != DRAFT_AGE)
	place(league, world, pool)
	for world_league in world.leagues:
		world_league.start_season()


static func run(league: League, world: World, arrivals: Array[Player]) -> void:
	world._year = league.year
	var taken := World.spoken_for(league)
	var pool: Array[Player] = []
	for player in world.everyone():
		if not taken.has(player.id):
			_grow_older(league, world, player)
			if _goes_on(world, player):
				pool.append(player)
			else:
				_say_goodbye(league, world, player)
	pool.append_array(arrivals)
	pool.append_array(_newcomers(league, world))
	place(league, world, pool)
	_keep_level(world, World.spoken_for(league))
	for world_league in world.leagues:
		world_league.start_season()


static func _grow_older(league: League, world: World, player: Player) -> void:
	var before := player.overall()
	player.age += 1
	Development.age_player(player, world.rng, world.learning(league, player))
	player.change = player.overall() - before
	if player.age > DRAFT_AGE:
		player.scout_error = roundi(player.scout_error * 0.7)
		player.scout_range = int(player.scout_range * 0.8)


static func _goes_on(world: World, player: Player) -> bool:
	var years := player.age - (Development.GOALIE_EXTRA_YEARS if player.is_goalie() else 0)
	return player.age < 41 and (years < 32 or world.rng.randf() > (years - 31) * 0.09)


## Someone who stops playing. Only those who were in the main league go into its books.
static func _say_goodbye(league: League, world: World, player: Player) -> void:
	world.move(player, null)
	Development._retire(league, player, null)


## This year's most promising 15-year-olds. Countries that produce more good players have more of them.
static func _newcomers(league: League, world: World) -> Array[Player]:
	var positions: Array[String] = []
	for position in Player.POSITIONS:
		for i in league.quota(position):
			positions.append(position)
	var found: Array[Player] = []
	var strength := Draft.class_strength(world.rng)
	for i in roundi(class_size(league) * TALENT_SHARE):
		var position: String = positions[world.rng.randi() % positions.size()]
		var group: String = position if position in ["D", "G"] else "F"
		var potential := Draft.true_potential(league, group, i, strength, world.rng)
		var gap := world.rng.randf_range(GAP_AT_15[0], GAP_AT_15[1])
		found.append(_make(league, world, position, int(world.settings["youngest"]), potential - gap, potential, world.people.pick_country(world.rng)))
	return found


static func class_size(league: League) -> int:
	return ceili(league.teams.size() * maxi(Draft.rounds(league), 1) * Draft.CLASS_SIZE)


static func _make(league: League, world: World, position: String, age: int, overall: float, potential: float, country: String) -> Player:
	var generator := PlayerGenerator.new(league.names, world.rng, league.odds)
	generator.country = country
	var player := generator._new_player(position)
	player.id = league.new_player_id()
	player.age = age
	generator._roll_ratings(player, 50.0)
	if age <= DRAFT_AGE:
		player.potential = roundi(potential)
		Scouting.doubt(player, float(league.talent[player.group()]), world.rng)
		overall += player.scout_error * Scouting.SEEMS
	generator._shift_ratings(player, overall)
	player.potential = clampi(roundi(potential), player.overall(), 99)
	player.number = world.rng.randi_range(30, 39) if position == "G" else world.rng.randi_range(2, 98)
	if age > DRAFT_AGE and age <= 21:
		player.scout_range = 8
		player.scout_error = clampi(roundi(world.rng.randfn(0.0, 4.0)), -9, 9)
	return player


# --- Finding everyone a club ---

## Every league, best first, picks its players from whoever is left. Players keep their club when they can. Places nobody wants
## are filled with new players, and those nobody picks stop playing, unless a main league team is waiting for them.
static func place(league: League, world: World, pool: Array[Player]) -> void:
	var quotas: Dictionary = world.settings["team_size"]
	var farm_age := int(world.settings["farm_age"])
	var old_clubs := world._clubs.duplicate()
	var must := {}
	for world_league in world.leagues:
		for team in world_league.teams:
			team.roster.clear()
			team.changed = true
	world._clubs.clear()
	for team in league.teams:
		var farm: WorldTeam = world.farm_of(team)
		for player in team.reserves:
			if farm and player.age >= farm_age:
				_put(world, player, farm)
			else:
				must[player.id] = true
				pool.append(player)
	if league.draft and league.draft.year > league.year:
		for player in league.draft.prospects:
			if not must.has(player.id):
				must[player.id] = true
				pool.append(player)

	var by_age := {}
	for player in pool:
		if not must.has(player.id):
			# Whoever used to be on a main league team plays under other terms now.
			player.contract_years = 0
			player.salary = 0
			player.injury_days = 0
			player.injury = ""
		if not by_age.has(player.age):
			by_age[player.age] = []
		(by_age[player.age] as Array).append(player)
	var best_first := world.leagues.duplicate()
	best_first.sort_custom(func(a: WorldLeague, b: WorldLeague) -> bool: return a.level > b.level if a.level != b.level else a.id < b.id)
	for world_league: WorldLeague in best_first:
		_pick_players(world, world_league, by_age, must, old_clubs, quotas)

	var guests := {}
	for world_league in world.leagues:
		guests[world_league.id] = 0
		for team in world_league.teams:
			for player in team.roster:
				guests[world_league.id] += 0 if world.is_home(player, world_league) else 1
	for player in pool:
		if world._clubs.has(player.id):
			continue
		if must.has(player.id):
			var club := world._club_for(player, null)
			if club:
				_put(world, player, club)
		elif not _try_elsewhere(world, player, best_first, quotas, guests):
			player.club_stats = {}
			Development._retire(league, player, null)
	for world_league in world.leagues:
		_fill_up(league, world, world_league, quotas)


static func _put(world: World, player: Player, club: WorldTeam) -> void:
	club.join(player)
	world._clubs[player.id] = club


## How much a league wants a player. Leagues for the young compare them with others of their age.
static func _worth(world_league: WorldLeague, player: Player) -> float:
	if world_league.is_pro():
		return player.overall() + minf(player.potential - player.overall(), 15.0) * 0.15
	return player.overall() * 0.6 + player.scouted_potential() * 0.4 - (player.age - world_league.youngest) * 4.0


static func _pick_players(world: World, world_league: WorldLeague, by_age: Dictionary, must: Dictionary, old_clubs: Dictionary, quotas: Dictionary) -> void:
	var clubs := world_league.teams.size()
	if clubs == 0:
		return
	var wanted := {"F": [], "D": [], "G": []}
	var guests := {}
	var regional := not world_league.regions.is_empty()
	var number := absi(hash(world_league.id)) % 997
	for age: int in by_age:
		if not world_league.takes_age(age) or (world_league.kind == "farm" and age < int(world.settings["farm_age"])):
			continue
		for player: Player in by_age[age]:
			if world._clubs.has(player.id) or (world_league.is_pro() and player.overall() < world_league.level - TOO_WEAK):
				continue
			if must.has(player.id) and world_league.kind == "farm":
				continue
			var region := world.people.region_of(player) if regional else ""
			if not world._is_home(player.nationality, region, age, world_league):
				# The young finish school at home, and not everyone else wants to move away.
				if (age < FINISHED_SCHOOL if world_league.is_pro() else not world._worth_the_trip(player.nationality, age, world_league)) or (player.id * 7919 + number * 104729) % 1000 >= world_league.imports * WANDERLUST * 500.0:
					continue
				guests[player.id] = true
			var group := player.group()
			(wanted[group] as Array).append([_worth(world_league, player) - (3.0 if guests.has(player.id) else 0.0), player])
	for group: String in wanted:
		var places: Array[int] = []
		var total := 0
		for team in world_league.teams:
			# A farm team full of prospects still needs a few experienced players.
			var open := maxi(int(quotas[group]) - team.count_group(group), 0)
			if team.parent != "":
				open = maxi(open, {"F": 4, "D": 2, "G": 1}[group])
			places.append(open)
			total += open
		var list: Array = wanted[group]
		list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] if a[0] != b[0] else a[1].id < b[1].id)
		var guests_left := roundi(total * world_league.imports)
		var last_year_left := total if world_league.is_pro() else ceili(total * LAST_YEAR_SHARE)
		var chosen: Array[Player] = []
		for entry: Array in list:
			if chosen.size() >= total:
				break
			var player: Player = entry[1]
			var is_last := player.age == world_league.oldest and not must.has(player.id)
			if is_last and last_year_left <= 0:
				continue
			if guests.has(player.id):
				if guests_left <= 0:
					continue
				guests_left -= 1
			last_year_left -= 1 if is_last else 0
			chosen.append(player)
		_share_out(world, world_league, chosen, places, old_clubs)


## Players stay with their club if it has room. The others go to the clubs with the most open places.
static func _share_out(world: World, world_league: WorldLeague, chosen: Array[Player], places: Array[int], old_clubs: Dictionary) -> void:
	var movers: Array[Player] = []
	for player in chosen:
		var place := world_league.teams.find(old_clubs.get(player.id))
		if place >= 0 and places[place] > 0:
			places[place] -= 1
			_put(world, player, world_league.teams[place])
		else:
			movers.append(player)
	var turn := world.rng.randi() % maxi(places.size(), 1)
	for player in movers:
		var best := -1
		for i in places.size():
			var place := (i + turn) % places.size()
			if places[place] > 0 and (best < 0 or places[place] > places[best]):
				best = place
		places[best] -= 1
		turn += 1
		_put(world, player, world_league.teams[best])


## A second chance for a player nobody at home wanted: any league with an open place that suits him, closest first.
## `guests` counts the players from elsewhere in each league, by id.
static func _try_elsewhere(world: World, player: Player, order: Array, quotas: Dictionary, guests: Dictionary) -> bool:
	var best: WorldTeam = null
	var closest := INF
	for world_league: WorldLeague in order:
		if not world_league.takes_age(player.age) or absf(player.overall() - world_league.level) > TOO_WEAK * (1.0 if world_league.is_pro() else 2.0):
			continue
		if world_league.kind == "farm" and player.age < int(world.settings["farm_age"]) or not world_league.is_pro() and player.age == world_league.oldest:
			continue
		var team_size := int(quotas["F"]) + int(quotas["D"]) + int(quotas["G"])
		if not world.is_home(player, world_league) and guests[world_league.id] >= world_league.imports * team_size * world_league.teams.size():
			continue
		var distance := world.league_distance(player.nationality, world_league)
		if distance >= closest or (distance > CLOSE_ENOUGH and not world_league.is_pro()):
			continue
		for team in world_league.teams:
			if team.count_group(player.group()) < int(quotas[player.group()]):
				best = team
				closest = distance
				break
	if best:
		_put(world, player, best)
		guests[best.league_id] += 0 if world.is_home(player, world.league_of(best)) else 1
	return best != null


## New players for the places that are still open, from countries where this league is the one at home.
static func _fill_up(league: League, world: World, world_league: WorldLeague, quotas: Dictionary) -> void:
	for team in world_league.teams:
		for group: String in quotas:
			var needed := int(quotas[group])
			for i in range(team.count_group(group), needed):
				var position: String = group if group != "F" else ["C", "LW", "RW"][(i + world.rng.randi() % 3) % 3]
				_put(world, _filler(league, world, world_league, position), team)


static func _filler(league: League, world: World, world_league: WorldLeague, position: String) -> Player:
	var rng := world.rng
	var player: Player
	if world_league.is_pro():
		var oldest := mini(world_league.oldest, 35)
		var age := clampi(roundi(rng.randfn(26.0, 3.5)), maxi(world_league.youngest, 20), oldest)
		var overall := world_league.level + rng.randfn(-1.0, 3.5)
		player = _make(league, world, position, age, overall, overall + maxf(25.0 - age, 0.0) * rng.randf_range(0.0, 1.5), _local_country(world, world_league, age))
	else:
		# Leagues for the young mostly miss their youngest players, because the oldest have just left.
		var span := world_league.oldest - world_league.youngest
		var age := world_league.youngest + floori(pow(rng.randf(), 2.0) * (span + 0.99))
		var overall := world_league.level + (age - world_league.youngest - span * 0.45) * 3.2 + rng.randfn(0.0, 3.5)
		var potential := overall + maxf(24.0 - age, 0.0) * 2.0 + rng.randfn(0.0, 4.0)
		player = _make(league, world, position, age, overall, minf(potential, 66.0), _local_country(world, world_league, age))
	if not world_league.regions.is_empty() and player.nationality in world_league.countries:
		var region: String = world_league.regions[rng.randi() % world_league.regions.size()]
		var other_names := world.people.region_of(player) != region
		world.people.move_to_region(player, region, str(player.id))
		if other_names:
			var names := world.people.names_for(player)
			player.first_name = names[0][rng.randi() % names[0].size()]
			player.last_name = names[1][rng.randi() % names[1].size()]
	return player


static func _local_country(world: World, world_league: WorldLeague, age: int) -> String:
	if world.rng.randf() < 0.9 or world.people.table.is_empty():
		return world_league.countries[world.rng.randi() % world_league.countries.size()]
	for attempt in 12:
		var code := world.people.pick_country(world.rng)
		if world._is_home(code, "", age, world_league):
			return code
	return world_league.countries[0]


## Keeps a professional league from getting better or worse over the years.
static func _keep_level(world: World, taken: Dictionary) -> void:
	for world_league in world.leagues:
		if not world_league.is_pro():
			continue
		var total := 0.0
		var count := 0
		for team in world_league.teams:
			for player in team.roster:
				total += player.overall()
				count += 1
		var drift := clampf(world_league.level - total / maxf(count, 1.0), -MAX_DRIFT, MAX_DRIFT)
		for team in world_league.teams:
			for player in team.roster:
				if not taken.has(player.id):
					Development._change_ratings(player, drift, 0.0, world.rng)
					player.potential = clampi(roundi(player.potential + drift), player.overall(), 99)


# --- The draft class ---

## The draft class for the coming season: the best 18-year-olds out here, best first. The class as a whole is always about as
## good as Draft.true_potential() says, so the main league stays balanced whatever happens out here.
static func draft_class(league: League, world: World, size: int) -> Array[Player]:
	var taken := World.spoken_for(league)
	var ranked: Array = []
	for player in world.everyone():
		if player.age == DRAFT_AGE and not taken.has(player.id):
			ranked.append([player.potential - float(league.talent[player.group()]), player])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] if a[0] != b[0] else a[1].id < b[1].id)
	var found: Array[Player] = []
	for entry: Array in ranked.slice(0, size):
		found.append(entry[1])
	var generator := PlayerGenerator.new(league.names, world.rng, league.odds)
	while found.size() < size:
		var player := _make(league, world, Player.POSITIONS[world.rng.randi() % 4], DRAFT_AGE, 40.0, 60.0, world.people.pick_country(world.rng))
		var club := world._club_for(player, null)
		if club:
			_put(world, player, club)
		found.append(player)
	var strength := Draft.class_strength(world.rng)
	for i in found.size():
		var player := found[i]
		# The last of a deep class are no worse than the league they play in.
		var potential := maxf(Draft.true_potential(league, player.group(), i, strength, world.rng), 50.0)
		player.potential = roundi(potential)
		# Everybody takes a new look at him in his draft year.
		Scouting.doubt(player, float(league.talent[player.group()]), world.rng)
		var seeming := Scouting.seeming(player, potential)
		generator._shift_ratings(player, seeming - clampf(seeming - player.overall(), CLASS_GAP[0], CLASS_GAP[1]))
		player.potential = clampi(roundi(potential), player.overall(), 99)
		player.scouted = 0
		player.verdict = ""
		player.contract_years = 0
		world.fill_in(league, player)
	return found
