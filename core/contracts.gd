class_name Contracts
extends RefCounted
## What players are worth, what they ask for, and the rules for signing them.

## The best player in the league costs at most this share of the cap.
const MAX_CAP_SHARE := 0.16
## How much of the league's cap space the regulars' salaries add up to.
const MARKET_SHARE := 0.88
## How often a player over 23 whose contract ends wants to hear what other teams offer before he signs with anyone.
const TESTS_MARKET := 0.18
## How much more a player asks for each year beyond what he likes best, under and over 30.
const EXTRA_YEAR_YOUNG := 0.05
const EXTRA_YEAR_OLD := 0.08
## Used to set prices in leagues that play without a salary cap.
const PAYROLL_WITHOUT_CAP := 90_000_000
## Unsigned players drop their price each day, but never below this share of it.
const LOWEST_PRICE := 0.45
## How much a point of overall matters. There is only one goalie on the ice.
const GROUP_WEIGHT := {"F": 1.0, "D": 1.1, "G": 1.7}


## What a typical team can spend.
static func budget(league: League) -> int:
	var cap := int(league.rules["salary_cap"])
	return cap if cap > 0 else maxi(PAYROLL_WITHOUT_CAP, int(league.rules["minimum_salary"]) * league.roster_size() * 4)


## Works out what a point of overall costs this year, from the talent in the league and the cap.
## Stored so that it stays the same until the next update.
static func update_market(league: League) -> void:
	var groups := {"F": [], "D": [], "G": []}
	for team in league.teams:
		for player in team.everyone():
			(groups[player.group()] as Array).append(player.overall())
	for player in league.free_agents:
		(groups[player.group()] as Array).append(player.overall())
	var spots := {
		"F": league.quota("C") + league.quota("LW") + league.quota("RW"), "D": league.quota("D"), "G": league.quota("G"),
	}
	var total := 0.0
	for group: String in groups:
		var ratings: Array = groups[group]
		ratings.sort()
		ratings.reverse()
		# Someone at this level is easy to find. Only starting goalies are hard to replace.
		var regulars := int(spots[group]) * league.teams.size()
		var easy := int(league.teams.size() * 1.3) if group == "G" else int(regulars * 0.9)
		league.market[group] = float(ratings[mini(easy, ratings.size() - 1)]) - 1.0
		for i in mini(regulars, ratings.size()):
			total += pow(surplus(league, group, float(ratings[i])), 2.0)
	var minimum := int(league.rules["minimum_salary"])
	var to_share := (budget(league) * MARKET_SHARE - minimum * league.roster_size()) * league.teams.size()
	league.market["price"] = maxf(to_share, 0.0) / maxf(total, 1.0)


## The overall of a player who is easy to find at this position.
static func replacement(league: League, player: Player) -> float:
	return float(league.market[player.group()])


## How far a level of play is above what is easy to find.
static func surplus(league: League, group: String, level: float) -> float:
	return maxf(level - float(league.market[group]), 0.0) * float(GROUP_WEIGHT[group])


## A fair yearly salary on the open market.
static func market_value(league: League, player: Player) -> int:
	var level := float(player.overall())
	if player.age < 25:
		level += (player.scouted_potential() - level) * 0.2
	elif player.age > 32:
		level -= (player.age - 32) * 0.8
	level += Sense.worth(player)
	var minimum := int(league.rules["minimum_salary"])
	var extra := float(league.market["price"]) * pow(surplus(league, player.group(), level), 2.0)
	return round_salary(league, minf(minimum + extra, maxf(budget(league) * MAX_CAP_SHARE, minimum)))


## Salaries from this level up make the news.
static func big_deal(league: League) -> int:
	return maxi(budget(league) / 25, int(league.rules["minimum_salary"]) * 2)


static func round_salary(league: League, amount: float) -> int:
	var minimum := int(league.rules["minimum_salary"])
	return maxi(int(snappedf(amount, maxf(minimum / 32.0, 1.0))), minimum)


## The contract length a player is happiest with.
static func preferred_years(league: League, player: Player) -> int:
	var years := 5
	if player.age <= 22:
		years = 3
	elif player.age >= 35:
		years = 1
	elif player.age >= 33:
		years = 2
	elif player.age >= 30:
		years = 3
	elif player.overall() < replacement(league, player) + 3.0:
		years = 2
	return mini(years, int(league.rules["max_contract_years"]))


## The yearly salary a player wants for a deal of this length with this team.
static func asking_price(league: League, player: Player, team: Team, years: int) -> int:
	var price := market_value(league, player) * player.price_factor * Difficulty.salaries(league, team)
	var extra_years := years - preferred_years(league, player)
	if extra_years > 0:
		# Young players want to be paid for the raises they give up; old ones for years they may not play well.
		price *= 1.0 + extra_years * (EXTRA_YEAR_YOUNG if player.age < 30 else EXTRA_YEAR_OLD)
	else:
		price *= 1.0 - extra_years * 0.05
	if team.direction == "contending":
		price *= 0.96
	elif team.direction == "rebuilding":
		price *= 1.04
	return round_salary(league, price)


## Why this team can't add this salary, or "" when it can.
static func cap_problem(league: League, team: Team, salary: int) -> String:
	var promised := _promised(league, team)
	var space := maxi(league.cap_space(team) - promised, 0)
	if salary <= space:
		return ""
	if promised > 0:
		return "He costs %s, but you only have %s of cap space left after your other offers." % [money(salary), money(space)]
	return "He costs %s, but there is only %s of cap space left." % [money(salary), money(space)]


## Cap space set aside for offers the user has made to free agents.
static func _promised(league: League, team: Team) -> int:
	var total := 0
	if team == league.user_team:
		for bid in league.bids:
			total += int(bid["salary"])
	return total


## True when a player's team may offer him a new deal now.
static func can_extend(league: League, player: Player) -> bool:
	if not player.extension.is_empty() or league.phase in [League.DRAFT, League.FREE_AGENCY]:
		return false
	return player.contract_years == (0 if league.phase == League.RESIGNING else 1)


## True when he won't sign before free agency opens. He makes up his mind once for each contract, for every team alike.
static func wants_to_look_around(league: League, player: Player) -> bool:
	return player.age > 23 and absi(hash([player.id, league.year])) % 1000 < TESTS_MARKET * 1000.0


## Keeps a player whose contract is ending. During the season the new deal starts next year.
## Returns why it isn't possible, or "". `pay` is what the team pays against what he asks for.
static func extend(league: League, team: Team, player: Player, years: int, pay := 1.0) -> String:
	if not can_extend(league, player):
		return "%s can't sign a new contract right now." % player.full_name()
	if wants_to_look_around(league, player):
		return "%s wants to see what other teams offer before he decides. You can bid for him when free agency opens." % player.full_name()
	var salary := round_salary(league, asking_price(league, player, team, years) * pay)
	if player.contract_years > 0:
		player.extension = {"salary": salary, "years": years}
	else:
		var problem := cap_problem(league, team, salary)
		if problem != "":
			return problem
		player.salary = salary
		player.contract_years = years
	if salary >= big_deal(league) or team == league.user_team:
		league.add_news("%s re-signed %s: %s." % [team.name, player.full_name(), deal_text(salary, years)], [team])
	return ""


## Signs a free agent straight away. Returns why it isn't possible, or "".
static func sign_free_agent(league: League, team: Team, player: Player, salary: int, years: int) -> String:
	var problem := Rosters.space_problem(league, team)
	if problem == "":
		problem = cap_problem(league, team, salary)
	if problem != "":
		return problem
	league.free_agents.erase(player)
	player.salary = salary
	player.contract_years = years
	player.price_factor = 1.0
	player.signed_year = _signing_year(league)
	Rosters.join(league, team, player)
	if salary >= big_deal(league) or team == league.user_team:
		league.add_news("%s signed %s %s: %s." % [team.name, player.position, player.full_name(), deal_text(salary, years)], [team])
	return ""


## After the playoffs, new deals are for the season to come.
static func _signing_year(league: League) -> int:
	return league.year + 1 if league.phase in [League.DRAFT, League.RESIGNING, League.FREE_AGENCY] else league.year


## Players who just signed as free agents have to stay for a season.
static func is_newly_signed(league: League, player: Player) -> bool:
	return player.signed_year >= _signing_year(league)


## Puts an offer on the table during the free agent period. The player answers at the end of the day.
static func make_bid(league: League, player: Player, salary: int, years: int) -> String:
	withdraw_bid(league, player)
	var problem := Rosters.space_problem(league, league.user_team, league.bids.size())
	if problem == "":
		problem = cap_problem(league, league.user_team, salary)
	if problem == "":
		league.bids.append({"player": player, "salary": salary, "years": years})
	return problem


static func withdraw_bid(league: League, player: Player) -> void:
	league.bids.erase(bid_for(league, player))


static func bid_for(league: League, player: Player) -> Dictionary:
	for bid in league.bids:
		if bid["player"] == player:
			return bid
	return {}


## The assistant bids for today's free agents the way a computer team would, but sees them with his own eyes. See Assistant.
static func bid_for_user(league: League) -> void:
	var team := league.user_team
	var waiting := league.free_agents.duplicate()
	var seen := {}
	for player: Player in waiting:
		seen[player] = market_value(league, player) * pow(1.15, Assistant.mistake(league, player))
	waiting.sort_custom(func(a: Player, b: Player) -> bool: return seen[a] > seen[b])
	for player: Player in waiting:
		if league.bids.size() >= Assistant.offers(league):
			return
		var need := _need(league, team, player, Assistant.mistake(league, player))
		if need <= 0.0 or not bid_for(league, player).is_empty():
			continue
		var years := preferred_years(league, player)
		var salary := round_salary(league, asking_price(league, player, team, years) * (1.0 + 0.05 * need) * Assistant.pays(league))
		if salary <= spending_room(league, team) - _promised(league, team):
			Rosters.make_room(league, team, league.bids.size() + 1)
			make_bid(league, player, salary, years)


## A computer team keeps the players it wants and can afford. The rest become free agents.
## The user's assistant does the same, with his own view of the players and their prices.
static func keep_own_players(league: League, team: Team, by_assistant := false) -> void:
	var expiring: Array[Player] = []
	for player in team.everyone():
		if player.contract_years == 0:
			expiring.append(player)
	expiring.sort_custom(func(a: Player, b: Player) -> bool: return Trades.quality(league, a) > Trades.quality(league, b))
	var pay := Assistant.pays(league) if by_assistant else 1.0
	for player in expiring:
		var off := Assistant.mistake(league, player) if by_assistant else 0.0
		var level := replacement(league, player) - off
		var useful := player.overall() >= level + (6.0 if player.age >= 34 else 1.0)
		var promising := player.age <= 23 and player.scouted_potential() >= level + 5.0
		if not useful and not promising:
			continue
		# Some players want to see what else is out there.
		if wants_to_look_around(league, player):
			continue
		var years := preferred_years(league, player)
		if asking_price(league, player, team, years) * pay <= spending_room(league, team):
			extend(league, team, player, years, pay)


## Cap space left after keeping enough back to fill the empty roster places.
static func spending_room(league: League, team: Team) -> int:
	var empty := 0
	for position in Player.POSITIONS:
		var signed := 0
		for player in team.everyone():
			if player.position == position and player.contract_years > 0:
				signed += 1
		empty += maxi(league.quota(position) - signed, 0)
	var space := mini(league.cap_space(team), int(budget(league) * 1.2) - league.payroll(team))
	return space - maxi(empty - 1, 0) * int(int(league.rules["minimum_salary"]) * 1.3)


## One day of the free agent period: players weigh up their offers and pick a team.
static func free_agency_day(league: League) -> void:
	var available := league.free_agents.duplicate()
	available.sort_custom(func(a: Player, b: Player) -> bool: return market_value(league, a) > market_value(league, b))
	var signings := {}
	for i in available.size():
		var player: Player = available[i]
		var bid := bid_for(league, player)
		# Without an offer from the user, not everyone gets looked at or decides today.
		if bid.is_empty() and (i >= league.teams.size() * 6 or league.rng.randf() < 0.5):
			continue
		_choose_team(league, player, bid, signings)
	league.bids.clear()
	for player in league.free_agents:
		player.price_factor = maxf(player.price_factor * 0.93, LOWEST_PRICE)


static func _choose_team(league: League, player: Player, bid: Dictionary, signings: Dictionary) -> void:
	var best_team: Team = null
	var best_salary := 0
	var best_years := preferred_years(league, player)
	var best_score := 0.0
	if not bid.is_empty():
		best_team = league.user_team
		best_salary = int(bid["salary"])
		best_years = int(bid["years"])
		best_score = _appeal(league, player, best_team, best_salary, best_years) + league.rng.randf() * 0.02
	for team in league.teams:
		if team == league.user_team or int(signings.get(team, 0)) >= 3:
			continue
		var need := _need(league, team, player)
		if need <= 0.0:
			continue
		var years := preferred_years(league, player)
		var salary := round_salary(league, asking_price(league, player, team, years) * (1.0 + 0.1 * need * league.rng.randf()))
		if salary > spending_room(league, team):
			continue
		var score := _appeal(league, player, team, salary, years) + league.rng.randf() * 0.02
		if score > best_score:
			best_team = team
			best_salary = salary
			best_years = years
			best_score = score
	if best_team == null:
		return
	withdraw_bid(league, player)
	if best_team != league.user_team:
		Rosters.make_room(league, best_team)
	if sign_free_agent(league, best_team, player, best_salary, best_years) == "":
		signings[best_team] = int(signings.get(best_team, 0)) + 1
	if not bid.is_empty() and best_team != league.user_team:
		league.add_news("%s turned down your offer and chose %s: %s." % [
			player.full_name(), best_team.name, deal_text(best_salary, best_years)], [league.user_team, best_team])


## How good an offer looks to the player: 1.0 is exactly what he asked for.
static func _appeal(league: League, player: Player, team: Team, salary: int, years: int) -> float:
	return salary / float(asking_price(league, player, team, years))


## How much a computer team wants a free agent, from 0 (not at all) to 1. `off` is how much better he seems than he is.
static func _need(league: League, team: Team, player: Player, off := 0.0) -> float:
	var better := 0
	for other in team.everyone():
		if other.position == player.position and other.contract_years > 0 and other.overall() >= player.overall() + off:
			better += 1
	var spots := league.quota(player.position)
	if better >= spots:
		return 0.0
	# A team that is starting over leaves the older stars to others.
	if team.direction == "rebuilding" and player.age >= 31 and better < spots / 2:
		return 0.15
	return minf(1.0 - better / float(spots) + (0.1 if team.is_short_of_hand(player) else 0.0), 1.0)


static func money(amount: int) -> String:
	return "$%.2fM" % (amount / 1_000_000.0) if amount >= 100_000 else "$%d" % amount


static func deal_text(salary: int, years: int) -> String:
	return "%d year%s at %s a year" % [years, "" if years == 1 else "s", money(salary)]
