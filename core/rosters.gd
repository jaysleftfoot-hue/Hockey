class_name Rosters
extends RefCounted
## Moving players on, off and around a team, and the limits on doing so.
## Functions that can be refused return the reason in plain words, or "" when it worked.

## The fewest active players at each position that can fill every line.
const MINIMUM := {"C": 4, "LW": 4, "RW": 4, "D": 6, "G": 1}
const POSITION_NAMES := {"C": "centers", "LW": "left wingers", "RW": "right wingers", "D": "defensemen", "G": "goalies"}
## The share of his salary above the relief limit that a released player is still owed for each year left.
const RELEASE_COST := 0.33
## A computer team signs a free agent goalie who is at least this much better than its own best one.
const BETTER_GOALIE := 3
## And another free agent when he is at least this much better than the last man in the lines at his position.
const BETTER_PLAYER := 3
## Someone who is out for at least this many days leaves a hole in the lines.
const LONG_INJURY := 21


## Roster limits only matter while games are being played.
static func limits_apply(league: League) -> bool:
	return league.phase in [League.SEASON, League.PLAYOFFS]


static func active_limit(league: League) -> int:
	return int(league.rules["roster_max"])


## Why a team has no room for one more player besides `extra` others, or "".
static func space_problem(league: League, team: Team, extra := 0) -> String:
	var signed := extra
	for player in team.everyone():
		if player.contract_years > 0:
			signed += 1
	var limit := active_limit(league) + int(league.rules["reserve_max"])
	if signed < limit:
		return ""
	return "The team already has %d players, which is the limit. Release someone first." % limit


## Why a team could not fill its lines after these changes to the active roster, or "".
static func shortage(team: Team, leaving: Array[Player], arriving: Array[Player] = []) -> String:
	for position: String in MINIMUM:
		var count := 0
		for player in team.roster:
			if player.position == position and not player in leaving:
				count += 1
		for player in arriving:
			if player.position == position:
				count += 1
		if count < int(MINIMUM[position]):
			return "That would leave only %d %s on the active roster. You need at least %d." % [
				count, POSITION_NAMES[position], MINIMUM[position]]
	return ""


## Adds a player to the active roster if there is room, otherwise to the reserves.
static func join(league: League, team: Team, player: Player, to_reserves := false) -> void:
	if to_reserves or team.roster.size() >= active_limit(league):
		team.reserves.append(player)
	else:
		team.roster.append(player)
	give_number(team, player)


static func leave(team: Team, player: Player) -> void:
	team.roster.erase(player)
	team.reserves.erase(player)


## Keeps a player's number if it is free, and finds him another if not.
static func give_number(team: Team, player: Player) -> void:
	var used := {}
	for other in team.everyone():
		if other != player:
			used[other.number] = true
	for i in 98:
		if not used.has(player.number) and player.number > 0:
			return
		player.number = player.number % 98 + 1


static func send_down(league: League, team: Team, player: Player) -> String:
	if limits_apply(league):
		var problem := shortage(team, [player])
		if problem != "":
			return problem
	if team.reserves.size() >= int(league.rules["reserve_max"]):
		return "The reserves are full (%d players). Release someone first." % team.reserves.size()
	team.roster.erase(player)
	team.reserves.append(player)
	return ""


static func call_up(league: League, team: Team, player: Player) -> String:
	if team.roster.size() >= active_limit(league):
		return "The active roster is full (%d players). Send someone down first." % team.roster.size()
	var added := mini(player.salary, league.reserve_relief())
	if player.contract_years > 0 and added > league.cap_space(team) and not _cap_is_waived(league):
		return Contracts.cap_problem(league, team, added)
	team.reserves.erase(player)
	team.roster.append(player)
	return ""


## What releasing a player will still cost each year.
static func release_cost(league: League, player: Player) -> int:
	return int(maxi(player.salary - league.reserve_relief(), 0) * RELEASE_COST)


static func release(league: League, team: Team, player: Player) -> String:
	if limits_apply(league) and player in team.roster:
		var problem := shortage(team, [player])
		if problem != "":
			return problem
	_let_go(league, team, player)
	return ""


static func _let_go(league: League, team: Team, player: Player) -> void:
	var cost := release_cost(league, player)
	if cost > 0 and player.contract_years > 0:
		team.dead_cap.append({"name": player.full_name(), "amount": cost, "years": player.contract_years})
	if player.salary >= Contracts.big_deal(league) or team == league.user_team:
		league.add_news("%s released %s." % [team.name, player.full_name()], [team])
	leave(team, player)
	to_free_agents(league, player)


static func to_free_agents(league: League, player: Player) -> void:
	player.contract_years = 0
	player.salary = 0
	player.extension = {}
	player.price_factor = 1.0 if league.phase in [League.RESIGNING, League.FREE_AGENCY] else 0.7
	league.free_agents.append(player)


## Teams that got their players from a custom league or an imported roster may start that season over the cap.
static func _cap_is_waived(league: League) -> bool:
	return league.year <= league.cap_grace_year


## Everything that stops a team from starting the season, in plain words.
static func season_problems(league: League, team: Team) -> Array[String]:
	var problems: Array[String] = []
	for position: String in MINIMUM:
		var count := team.depth(position).size()
		if count < int(MINIMUM[position]):
			problems.append("You have %d %s on the active roster and need at least %d." % [count, POSITION_NAMES[position], MINIMUM[position]])
	if team.roster.size() > active_limit(league):
		problems.append("You have %d active players and the limit is %d. Send some to the reserves." % [team.roster.size(), active_limit(league)])
	if team.reserves.size() > int(league.rules["reserve_max"]):
		problems.append("You have %d players in the reserves and the limit is %d. Release some." % [team.reserves.size(), int(league.rules["reserve_max"])])
	var over := -league.cap_space(team)
	if over > 0 and not _cap_is_waived(league):
		problems.append("You are %s over the salary cap. Trade or release someone." % Contracts.money(over))
	return problems


## Computer teams go through the free agents that nobody has signed. The best one goes to the team that needs him most
## and can pay him, then the next, so that good players do not sit at home while there is money for them.
static func sign_leftovers(league: League) -> void:
	var waiting: Array[Player] = []
	for player in league.free_agents:
		if not player.is_goalie() and player.overall() > Contracts.replacement(league, player):
			waiting.append(player)
	waiting.sort_custom(func(a: Player, b: Player) -> bool: return Trades.quality(league, a) > Trades.quality(league, b))
	for player in waiting:
		var best_team: Team = null
		var best_gain := BETTER_PLAYER - 1
		for team in league.teams:
			if team == league.user_team or player.age >= 31 and team.direction == "rebuilding":
				continue
			var gain := player.overall() - _last_regular(team, player.position)
			if gain > best_gain and Contracts.asking_price(league, player, team, 1) <= mini(Contracts.spending_room(league, team), league.cap_space(team)) \
					and space_problem(league, team) == "":
				best_team = team
				best_gain = gain
		if best_team:
			player.salary = Contracts.asking_price(league, player, best_team, 1)
			_sign_for_a_year(league, best_team, player)
			_pick_active(league, best_team)
			_trim_reserves(league, best_team)
			if player.salary >= Contracts.big_deal(league):
				league.add_news("%s signed %s %s: %s." % [best_team.name, player.position, player.full_name(), Contracts.deal_text(player.salary, 1)], [best_team])


## The overall of the last player who gets into the lines at a position, not counting those who are out for long.
static func _last_regular(team: Team, position: String) -> int:
	var places := int(MINIMUM[position])
	for player in Team.sorted_at(team.everyone(), position):
		if player.injury_days < LONG_INJURY:
			places -= 1
			if places == 0:
				return player.overall()
	return 0


## Gets a team ready to play: fills every position, puts the best players on the active roster and
## gets under the cap. Computer teams always use this; the GM can ask his assistant for it, who makes mistakes.
static func prepare(league: League, team: Team, by_assistant := false) -> void:
	for attempt in 40:
		_fill_positions(league, team, by_assistant)
		_pick_active(league, team, by_assistant)
		if league.cap_space(team) >= 0 or _cap_is_waived(league):
			break
		_shed_salary(league, team)
	if league.cap_space(team) < 0 and not _cap_is_waived(league):
		# Only possible with extreme custom contracts. The league forgives the rest.
		team.dead_cap.clear()
	_trim_reserves(league, team)


static func _fill_positions(league: League, team: Team, by_assistant := false) -> void:
	for position in Player.POSITIONS:
		var count := 0
		for player in team.everyone():
			if player.position == position:
				count += 1
		while count < league.quota(position):
			var player := _cheap_free_agent(league, team, position, by_assistant)
			if player == null:
				player = league.world.find_replacement(league, position) if league.world else null
				if player == null:
					player = PlayerGenerator.new(league.names, league.rng, league.odds).create_replacement(league, position)
				player.salary = int(league.rules["minimum_salary"])
			else:
				player.salary = Contracts.asking_price(league, player, team, 1)
			_sign_for_a_year(league, team, player)
			count += 1
	# Two goalies are not enough when both are prospects who are years away.
	if team != league.user_team:
		var goalie := _cheap_free_agent(league, team, "G")
		if goalie and goalie.overall() >= Team.sorted_at(team.everyone(), "G")[0].overall() + BETTER_GOALIE:
			goalie.salary = Contracts.asking_price(league, goalie, team, 1)
			_sign_for_a_year(league, team, goalie)


static func _sign_for_a_year(league: League, team: Team, player: Player) -> void:
	league.free_agents.erase(player)
	player.contract_years = 1
	player.price_factor = 1.0
	player.signed_year = league.year
	team.roster.append(player)
	give_number(team, player)


static func _cheap_free_agent(league: League, team: Team, position: String, by_assistant := false) -> Player:
	var room := mini(Contracts.spending_room(league, team), league.cap_space(team))
	var best: Player = null
	for player in league.free_agents:
		if player.position == position and (best == null or Assistant.overall(league, player, by_assistant) > Assistant.overall(league, best, by_assistant)) \
				and Contracts.asking_price(league, player, team, 1) <= maxi(room, int(league.rules["minimum_salary"])):
			best = player
	return best


static func _pick_active(league: League, team: Team, by_assistant := false) -> void:
	var all := team.everyone()
	all.sort_custom(func(a: Player, b: Player) -> bool: return Assistant.overall(league, a, by_assistant) > Assistant.overall(league, b, by_assistant))
	team.roster.clear()
	team.reserves.clear()
	var counts := {}
	for player in all:
		var taken := int(counts.get(player.position, 0))
		if taken < league.quota(player.position):
			team.roster.append(player)
			counts[player.position] = taken + 1
		else:
			team.reserves.append(player)


## Lets go of the least useful reserves, as long as that costs nothing, until this many more players can be signed.
static func make_room(league: League, team: Team, places := 1) -> void:
	while space_problem(league, team, places - 1) != "":
		var worst: Player = null
		for player in team.reserves:
			if player.contract_years > 0 and release_cost(league, player) == 0 \
					and (worst == null or Trades.quality(league, player) < Trades.quality(league, worst)):
				worst = player
		if worst == null:
			return
		_let_go(league, team, worst)


## Releases the player who is most overpaid.
static func _shed_salary(league: League, team: Team) -> void:
	var worst: Player = null
	var worst_waste := -INF
	for player in team.everyone():
		if player.salary <= league.reserve_relief():
			continue
		var waste := float(player.salary - Contracts.market_value(league, player))
		if waste > worst_waste:
			worst = player
			worst_waste = waste
	if worst:
		_let_go(league, team, worst)


static func _trim_reserves(league: League, team: Team) -> void:
	for player in team.reserves.duplicate():
		# Nobody waits forever for a prospect.
		if player.age >= 24 and player.overall() < Contracts.replacement(league, player) - 3.0 and team != league.user_team:
			_let_go(league, team, player)
	while team.reserves.size() > int(league.rules["reserve_max"]):
		var worst := team.reserves[0]
		for player in team.reserves:
			if Trades.quality(league, player) < Trades.quality(league, worst):
				worst = player
		_let_go(league, team, worst)
