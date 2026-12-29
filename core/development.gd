class_name Development
extends RefCounted
## Players grow towards their potential, hold their level, and then decline and retire.

## How much a young player's potential can change in a year. Some turn out better than hoped and more turn out worse, and nobody can
## tell with goalies.
const SURPRISES := 2.4
const GOALIE_SURPRISES := 3.2
## Goalies last longer than skaters.
const GOALIE_EXTRA_YEARS := 3
## The most the whole league is adjusted in one year to keep talent stable.
const MAX_DRIFT := 3.0


## The average overall of the league's regulars in each group.
static func average_talent(league: League) -> Dictionary:
	var ratings := {"F": [], "D": [], "G": []}
	for team in league.teams:
		for player in team.everyone():
			(ratings[player.group()] as Array).append(player.overall())
	for player in league.free_agents:
		(ratings[player.group()] as Array).append(player.overall())
	var spots := {"F": 0, "D": league.quota("D"), "G": league.quota("G")}
	for position: String in ["C", "LW", "RW"]:
		spots["F"] += league.quota(position)
	var result := {}
	for group: String in ratings:
		var best: Array = ratings[group]
		best.sort()
		best.reverse()
		best = best.slice(0, int(spots[group]) * league.teams.size())
		var total := 0.0
		for value: int in best:
			total += value
		result[group] = total / maxf(best.size(), 1.0)
	return result


## Everyone gets a year older, and better or worse.
static func new_year(league: League) -> void:
	var everyone: Array[Player] = league.free_agents.duplicate()
	var taught := {}
	for team in league.teams:
		everyone.append_array(team.everyone())
		for player in team.everyone():
			taught[player] = team.coach.learning() if team.coach else 1.0
	for player in everyone:
		var before := player.overall()
		player.age += 1
		age_player(player, league.rng, (league.world.learning(league, player) if league.world else 1.0) * float(taught.get(player, 1.0)))
		Tendencies.grow_older(player, league.rng.seed, league.year, league.odds["tendencies"])
		Sense.grow_older(player, league.rng.seed, league.year, league.odds["sense"], _share_played(league, player))
		player.form = 0.0
		player.scout_error = roundi(player.scout_error * 0.7)
		player.scout_range = int(player.scout_range * 0.7)
		player.change = player.overall() - before
	var now := average_talent(league)
	for player in everyone:
		if Generational.is_one(player):
			continue
		var drift := clampf(float(league.talent[player.group()]) - float(now[player.group()]), -MAX_DRIFT, MAX_DRIFT)
		var before := player.overall()
		_change_ratings(player, drift, 0.0, league.rng)
		player.change += player.overall() - before
		player.potential = clampi(roundi(player.potential + drift), player.overall(), 99)


## The share of last season's games he was in, from 0 to 1. Those who play learn faster, see Sense.
static func _share_played(league: League, player: Player) -> float:
	if player.career.is_empty() or int(player.career[-1]["year"]) < league.year - 1:
		return 0.0
	return clampf(float((player.career[-1]["stats"] as Dictionary).get("gp", 0)) / float(league.rules["games_per_team"]), 0.0, 1.0)


## `learning` is how much a young player gets out of the year, 1 being the usual. See World.learning().
static func age_player(player: Player, rng: RandomNumberGenerator, learning := 1.0) -> void:
	var years := player.age - (GOALIE_EXTRA_YEARS if player.is_goalie() else 0)
	var overall := player.overall()
	if Generational.is_great(player) and player.age < Generational.GREAT_UNTIL:
		_change_ratings(player, Generational.GREAT_GROWTH, 0.0, rng)
		player.potential = 99
		return
	# Nothing stops a generational talent.
	if player.age <= 23 and not Generational.is_one(player):
		player.potential = clampi(roundi(player.potential + rng.randfn(-0.4, GOALIE_SURPRISES if player.is_goalie() else SURPRISES)), overall, 99)
	var change := rng.randfn(0.0, 1.1)
	if years <= 27 and player.potential > overall:
		var pace := clampf(0.12 + (years - 17) * 0.045, 0.12, 0.5)
		change += (player.potential - overall) * pace * rng.randf_range(0.4, 1.6) * learning
	elif years >= 31:
		change -= 0.6 + (years - 31) * 0.4
	_change_ratings(player, change, 1.0, rng, years >= 31)
	overall = player.overall()
	player.potential = overall if years >= 28 else clampi(player.potential, overall, 99)


static func _change_ratings(player: Player, amount: float, spread: float, rng: RandomNumberGenerator, declining := false) -> void:
	for key in Player.GOALIE_RATINGS if player.is_goalie() else Player.SKATER_RATINGS:
		var change := amount + (rng.randfn(0.0, spread) if spread > 0.0 else 0.0)
		# The legs go first.
		if declining and key == "skating":
			change -= 0.5
		# Rounding up or down at random keeps small changes from disappearing.
		player.set_rating(key, clampi(floori(player.rating(key) + change + rng.randf()), 20, 99))


## Players who decide to stop after the season.
static func retire_players(league: League) -> void:
	for team in league.teams:
		for player in team.everyone():
			if league.rng.randf() < _retire_chance(league, player):
				Rosters.leave(team, player)
				_retire(league, player, team)
	for player in league.free_agents.duplicate():
		if league.rng.randf() < _retire_chance(league, player):
			league.free_agents.erase(player)
			_retire(league, player, null)


static func _retire_chance(league: League, player: Player) -> float:
	var years := player.age - (GOALIE_EXTRA_YEARS if player.is_goalie() else 0)
	if player.age >= 43:
		return 1.0
	var spare := player.overall() - Contracts.replacement(league, player)
	var chance := 0.0
	if years >= 34:
		chance = (years - 33) * (0.05 if spare > 6.0 else 0.09)
	if years >= 31 and spare < 0.0:
		chance += 0.35
	return chance


static func _retire(league: League, player: Player, team: Team) -> void:
	var totals := player.career_totals()
	if int(totals.get("gp", 0)) == 0:
		return
	league.retired.append({
		"name": player.full_name(), "position": player.position, "last_year": league.year, "seasons": player.career.size(),
		"gp": totals["gp"], "g": totals.get("g", 0), "a": totals.get("a", 0), "w": totals.get("w", 0),
		"sv": totals.get("sv", 0), "ga": totals.get("ga", 0),
	})
	if team and (player.overall() >= Contracts.replacement(league, player) + 5.0 or team == league.user_team):
		league.add_news("%s (%s) retired at %d after %d games." % [player.full_name(), team.name, player.age, int(totals["gp"])], [team])


## Free agents nobody wanted find other work, apart from a few useful ones at each position.
static func clear_free_agents(league: League) -> void:
	for position in Player.POSITIONS:
		var waiting: Array[Player] = []
		for player in league.free_agents:
			if player.position == position:
				waiting.append(player)
		waiting.sort_custom(func(a: Player, b: Player) -> bool: return a.overall() > b.overall())
		var keep := 2 + int(league.teams.size() * league.quota(position) * 0.25)
		for i in waiting.size():
			var player := waiting[i]
			if i >= keep or player.age >= 36:
				league.free_agents.erase(player)
				if league.world and player.age < 36:
					league.world.welcome(player)
				else:
					_retire(league, player, null)
