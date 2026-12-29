class_name Trades
extends RefCounted
## What players and picks are worth in a trade, whether a computer team says yes, and trades
## that computer teams start themselves.

## A star this far above an easily found player is worth 100 points.
const STAR_SURPLUS := 22.0
## Extra pieces count for less and less: five average players don't add up to a star.
const PIECE_WEIGHTS: Array[float] = [1.0, 0.8, 0.5, 0.3, 0.15]
## Teams only give up a player worth this much if one of the pieces coming back is of real quality.
const STAR_VALUE := 22.0
const MAIN_PIECE_SHARE := 0.5
## Computer teams want to come out ahead, by more than the odd misjudged player is worth to a clever GM.
const MARGIN := 1.08
## How much of his value a player keeps for each year past 27, and the least that is left. An old star still helps this season.
const YEARLY_LOSS := 0.09
const LEAST_LEFT := 0.25
## How much less than the going rate a team accepts when it is the one that wants a trade: from the
## user, and from another computer team.
const EAGER_FOR_USER := 0.88
const EAGER := 0.8
const OFFER_DAYS := 10


# --- What things are worth ---

## The value of a player's ability and age, ignoring his contract. An established star is about 100.
static func quality(league: League, player: Player) -> float:
	# Computer teams notice hockey sense, but not all of what it is worth.
	var sense := Sense.worth(player)
	return _quality(league, player.group(), player.overall() + sense, player.scouted_potential() + sense, player.age)


static func _quality(league: League, group: String, overall: float, potential: float, age: int) -> float:
	var certainty := clampf(0.65 + (age - 18) * 0.06, 0.65, 1.0)
	var now := _points(league, group, overall)
	var peak := _points(league, group, overall + (potential - overall) * certainty)
	var years := age - (Development.GOALIE_EXTRA_YEARS if group == "G" else 0)
	if age <= 25:
		# Nobody pays the full price of a star for someone who might become one.
		return lerpf(peak, now, clampf(0.3 + (age - 18) * 0.08, 0.3, 0.8)) * 0.95
	# Years of good play left count for a lot.
	return now * clampf(1.0 - (years - 27) * YEARLY_LOSS, LEAST_LEFT, 1.0)


static func _points(league: League, group: String, level: float) -> float:
	return 100.0 * pow(Contracts.surplus(league, group, level) / STAR_SURPLUS, 2.4)


## What a player is worth in a trade, including his contract. Bad contracts can make this negative.
static func player_value(league: League, player: Player) -> float:
	var value := quality(league, player)
	if player.contract_years <= 1 and player.age > 23:
		value *= 0.8
	# One percent of the cap saved or wasted per year is worth about a point.
	# Salaries that are free to keep in the reserves are never a burden.
	var saved := (Contracts.market_value(league, player) - player.salary) * 100.0 / Contracts.budget(league)
	if player.salary <= league.reserve_relief() * 2:
		saved = maxf(saved, 0.0)
	var contract := saved * mini(player.contract_years, 4)
	return value + clampf(contract, -30.0, value * 0.35)


static func pick_value(league: League, pick: DraftPick) -> float:
	var teams := league.teams.size()
	var years_away := pick.year - league.draft.year
	var place := pick.number - 1
	if pick.number == 0:
		# Bad teams pick early. Further ahead, nobody knows who will be bad.
		var expected := lerpf(teams - 1 - pick.original.rank, (teams - 1) / 2.0, clampf(0.25 + years_away * 0.25, 0.0, 1.0))
		place = roundi((pick.draft_round - 1) * teams + expected)
	var potential := Draft.expected_potential(league, "F", place)
	return maxf(_quality(league, "F", potential - 26.0, potential, 18), 0.6 / pick.draft_round) * pow(0.85, years_away)


static func value(league: League, asset: Variant) -> float:
	return pick_value(league, asset) if asset is DraftPick else player_value(league, asset)


## What an asset is worth to one team. It never gives anything up below its general value
## and never pays above it, so nobody can profit by trading in circles.
static func _value_to(league: League, team: Team, asset: Variant, giving: bool) -> float:
	var worth := value(league, asset)
	if giving:
		worth = maxf(worth, 0.0)
	if worth <= 0.0:
		return worth
	var factor := 1.0
	var is_future: bool = asset is DraftPick or (asset as Player).age <= 21
	if team.direction == "rebuilding":
		if giving and is_future:
			factor = 1.12
		elif not giving and not is_future and (asset as Player).age >= 30:
			factor = 0.75
	elif team.direction == "contending":
		if giving and not is_future:
			factor = 1.1
		elif not giving and is_future:
			factor = 0.88
	if asset is Player and not is_future:
		var better := 0
		for other in team.everyone():
			if other != asset and other.position == (asset as Player).position and other.overall() >= (asset as Player).overall():
				better += 1
		if giving and better == 0:
			factor *= 1.1
		elif not giving and better >= Rosters.MINIMUM[(asset as Player).position]:
			factor *= 0.7
	return worth * factor


# --- Rules ---

## Why trading is closed right now, or "".
static func closed_reason(league: League) -> String:
	if league.phase == League.PLAYOFFS:
		return "There are no trades during the playoffs."
	if league.phase == League.SEASON and league.day > deadline_day(league):
		return "The trade deadline was %s. Trading opens again after the playoffs." % league.date_text(deadline_day(league))
	return ""


static func deadline_day(league: League) -> int:
	return int(league.fixtures[-1].day * float(league.rules["trade_deadline"])) if not league.fixtures.is_empty() else 0


## Why a player can't be part of any trade, or "".
static func untradeable_reason(league: League, player: Player) -> String:
	if player.contract_years <= 0:
		return "%s has no contract for next season, so he can't be traded." % player.full_name()
	if not player.extension.is_empty():
		return "%s just signed a new contract and can't be traded until after the season." % player.full_name()
	if Contracts.is_newly_signed(league, player):
		return "%s just signed as a free agent and can't be traded until after the season." % player.full_name()
	return ""


## Why the league would not allow this trade, or "". `name` for a team is "You" for the user.
static func rule_problem(league: League, offer: TradeOffer) -> String:
	var closed := closed_reason(league)
	if closed != "":
		return closed
	if offer.is_empty():
		return "Choose what each team gives."
	for side in 2:
		var team := offer.teams[side]
		for player in offer.players(side):
			if not team.has_player(player):
				return "%s is no longer with %s." % [player.full_name(), team.name]
			var reason := untradeable_reason(league, player)
			if reason != "":
				return reason
		for pick in offer.picks(side):
			if pick.owner != team or not pick in league.picks:
				return "%s no longer have the %s." % [team.name, pick.text()]
	for side in 2:
		var team := offer.teams[side]
		var problem := _cap_after(league, offer, side)
		if problem == "" and team == league.user_team:
			problem = _roster_after(league, offer, side)
		if problem != "":
			return problem
	return ""


static func _cap_after(league: League, offer: TradeOffer, side: int) -> String:
	var team := offer.teams[side]
	var change := 0
	for player in offer.players(side):
		change -= player.salary if player in team.roster else maxi(player.salary - league.reserve_relief(), 0)
	var arriving := offer.players(1 - side)
	for player in arriving:
		change += player.salary if player in offer.teams[1 - side].roster else maxi(player.salary - league.reserve_relief(), 0)
	var over := league.payroll(team) + change - league.salary_cap()
	if over <= 0 or change <= 0:
		return ""
	return "%s would be %s over the salary cap." % ["You" if team == league.user_team else team.name, Contracts.money(over)]


static func _roster_after(league: League, offer: TradeOffer, side: int) -> String:
	var team := offer.teams[side]
	var leaving := offer.players(side)
	var arriving := offer.players(1 - side)
	var total := team.everyone().size() - leaving.size() + arriving.size()
	var limit := Rosters.active_limit(league) + int(league.rules["reserve_max"])
	if total > limit and arriving.size() > leaving.size():
		return "You would have %d players and the limit is %d. Release someone first." % [total, limit]
	if Rosters.limits_apply(league):
		return Rosters.shortage(team, leaving, arriving)
	return ""


# --- Decisions ---

## What a computer team says to an offer: { accepted, reason, short } where short is how much value is missing.
static func answer(league: League, offer: TradeOffer, team: Team, margin := MARGIN) -> Dictionary:
	var side := offer.side_of(team)
	var gives: Array = offer.assets[side]
	var gets: Array = offer.assets[1 - side]
	if gives.is_empty():
		return _no("There is nothing in it for you. Ask for something in return.", 0.0) if gets.is_empty() else _judge_gift(league, team, gets)
	if gets.is_empty():
		return _no("We're not giving anything away. What are you offering?", _total_given(league, team, gives))
	margin *= float(league.rules["trade_difficulty"])
	if offer.side_of(league.user_team) >= 0 and team != league.user_team:
		margin *= Difficulty.trades(league)
	var given := _total_given(league, team, gives) * margin + 0.3
	var worths: Array[float] = []
	var bad_contract: Player = null
	for asset: Variant in gets:
		var worth := _value_to(league, team, asset, false)
		if worth < -2.0:
			bad_contract = asset
		worths.append(worth)
	worths.sort()
	worths.reverse()
	var received := 0.0
	for i in worths.size():
		# Bad contracts always count in full.
		received += worths[i] * (PIECE_WEIGHTS[mini(i, PIECE_WEIGHTS.size() - 1)] if worths[i] > 0.0 else 1.0)

	var star: Variant = gives[0]
	var star_worth := 0.0
	for asset: Variant in gives:
		var worth := _value_to(league, team, asset, true)
		if worth > star_worth:
			star = asset
			star_worth = worth
	if star_worth >= STAR_VALUE and worths[0] < star_worth * MAIN_PIECE_SHARE:
		return _no("%s is a key piece for us. We won't move %s for several smaller pieces. One of them has to be a real difference maker." % [
			asset_name(star), "it" if star is DraftPick else "him"], maxf(given - received, star_worth * MAIN_PIECE_SHARE - worths[0]))
	if received >= given:
		return {"accepted": true, "reason": _yes_reason(team, gets), "short": 0.0}
	var short := given - received
	if bad_contract and worths[-1] < -short * 0.5:
		return _no("%s's contract is a problem for us. He makes %s for %d more year%s and isn't worth it." % [
			bad_contract.full_name(), Contracts.money(bad_contract.salary), bad_contract.contract_years,
			"" if bad_contract.contract_years == 1 else "s"], short)
	if received < given * 0.5:
		return _no("That isn't close. %s is worth far more than what you're offering." % asset_name(star), short)
	for asset: Variant in gets:
		if asset is Player and _value_to(league, team, asset, false) < value(league, asset) * 0.72 and value(league, asset) > 3.0:
			if team.direction == "rebuilding" and (asset as Player).age >= 30:
				return _no("We're building for the future, and %s is %d. Offer us picks or younger players." % [asset_name(asset), (asset as Player).age], short)
			return _no("We already have enough good %s, so %s is worth less to us." % [
				Rosters.POSITION_NAMES[(asset as Player).position], asset_name(asset)], short)
	if team.direction == "contending" and gets.all(func(asset: Variant) -> bool: return asset is DraftPick or (asset as Player).age <= 21):
		return _no("We want to win now. Picks and prospects alone don't help us enough.", short)
	return _no("You're close, but we need a little more." if received >= given * 0.85 else "We'd be giving up more than we get. Add something of value.", short)


static func _judge_gift(league: League, team: Team, gets: Array) -> Dictionary:
	var total := 0.0
	for asset: Variant in gets:
		total += _value_to(league, team, asset, false)
	if total < 0.0:
		return _no("You'd have to add something for us to take on that contract.", -total)
	return {"accepted": true, "reason": "Sure, we'll take that.", "short": 0.0}


static func _total_given(league: League, team: Team, gives: Array) -> float:
	var total := 0.0
	for asset: Variant in gives:
		total += _value_to(league, team, asset, true)
	return total


static func _no(reason: String, short: float) -> Dictionary:
	return {"accepted": false, "reason": reason, "short": short}


static func _yes_reason(team: Team, gets: Array) -> String:
	var has_future := gets.any(func(asset: Variant) -> bool: return asset is DraftPick or (asset as Player).age <= 21)
	if team.direction == "rebuilding" and has_future:
		return "Deal. That helps our rebuild."
	if team.direction == "contending" and not has_future:
		return "Deal. That makes us better right now."
	return "Deal. That works for us."


static func asset_name(asset: Variant) -> String:
	if asset is DraftPick:
		return "The %d round %d pick" % [(asset as DraftPick).year, (asset as DraftPick).draft_round]
	return (asset as Player).full_name()


## The cheapest single asset the first team could add to make the second team say yes, or null.
static func what_would_it_take(league: League, offer: TradeOffer, team: Team) -> Variant:
	var side := 1 - offer.side_of(team)
	var best: Variant = null
	var best_value := INF
	for asset: Variant in tradeable_assets(league, offer.teams[side]):
		if asset in offer.assets[side]:
			continue
		var worth := value(league, asset)
		if worth >= best_value:
			continue
		offer.assets[side].append(asset)
		if answer(league, offer, team)["accepted"] and rule_problem(league, offer) == "":
			best = asset
			best_value = worth
		offer.assets[side].pop_back()
	return best


static func tradeable_assets(league: League, team: Team) -> Array:
	var assets: Array = []
	for player in team.everyone():
		if untradeable_reason(league, player) == "":
			assets.append(player)
	for pick in league.picks:
		if pick.owner == team:
			assets.append(pick)
	return assets


## Carries out a trade. Check rule_problem() first.
static func complete(league: League, offer: TradeOffer) -> void:
	league.add_news("Trade: %s send %s to %s for %s." % [
		offer.teams[0].name, offer.list_text(0), offer.teams[1].name, offer.list_text(1)], [offer.teams[0], offer.teams[1]])
	var moves: Array = []
	for side in 2:
		for player in offer.players(side):
			moves.append([player, offer.teams[1 - side], player in offer.teams[side].reserves])
			Rosters.leave(offer.teams[side], player)
		for pick in offer.picks(side):
			pick.owner = offer.teams[1 - side]
	for move: Array in moves:
		Rosters.join(league, move[1], move[0], move[2])
	if offer.side_of(league.user_team) >= 0:
		Difficulty.note_deal(league)
	for team in offer.teams:
		if team != league.user_team and Rosters.limits_apply(league):
			Rosters.prepare(league, team)
	remove_stale_offers(league)


## Offers to the user go away when something in them is no longer possible.
static func remove_stale_offers(league: League) -> void:
	league.trade_offers.assign(league.trade_offers.filter(func(entry: Dictionary) -> bool:
		return int(entry["days"]) > 0 and rule_problem(league, entry["offer"]) == ""))


# --- Computer teams ---

## Ranks the teams and decides who is going for it and who is building for later.
static func update_directions(league: League) -> void:
	TeamLevels.set_scale(league)
	var scores := {}
	for team in league.teams:
		scores[team] = team.strength()
		if team.games_played() >= 15:
			# Results matter too once enough games have been played.
			var share := team.points(league.rules) / float(team.games_played() * maxi(int(league.rules["points_win"]), 1))
			scores[team] += (share - 0.55) * 12.0
	var order: Array[Team] = league.teams.duplicate()
	order.sort_custom(func(a: Team, b: Team) -> bool: return scores[a] > scores[b])
	for i in order.size():
		order[i].rank = i
		var place := (i + 0.5) / order.size()
		order[i].direction = "contending" if place < 0.35 else ("rebuilding" if place > 0.72 else "steady")


## Runs once a day while trading is open.
static func daily(league: League) -> void:
	for entry in league.trade_offers:
		entry["days"] = int(entry["days"]) - 1
	remove_stale_offers(league)
	if league.phase == League.SEASON and league.day % 14 == 0:
		update_directions(league)
	if closed_reason(league) != "" or float(league.rules["trade_activity"]) <= 0.0:
		return
	var busy := float(league.rules["trade_activity"])
	if league.phase != League.SEASON or deadline_day(league) - league.day < 15:
		busy *= 3.0
	if league.rng.randf() < 0.008 * league.teams.size() * busy:
		_look_for_trade(league, _random_computer_team(league), null)
	if league.user_team and league.trade_offers.size() < 3 and league.rng.randf() < 0.12 * busy:
		_look_for_trade(league, _random_computer_team(league), league.user_team)


static func _random_computer_team(league: League) -> Team:
	var others := league.teams.filter(func(team: Team) -> bool: return team != league.user_team)
	return others[league.rng.randi() % others.size()]


## A team tries to get a player it needs. With `partner` set it only asks that team.
static func _look_for_trade(league: League, team: Team, partner: Team) -> void:
	for attempt in 12:
		var other := partner if partner else _random_computer_team(league)
		if other == team:
			continue
		var wanted := _pick_target(league, team, other)
		if wanted == null:
			continue
		var offer := TradeOffer.new(team, other)
		offer.assets[1].append(wanted)
		if not _add_payment(league, offer, team, other) or rule_problem(league, offer) != "":
			continue
		# The team making the offer pays extra to get what it needs.
		if not answer(league, offer, team, EAGER_FOR_USER if other == league.user_team else EAGER)["accepted"]:
			continue
		if other == league.user_team:
			league.trade_offers.append({"offer": offer, "days": OFFER_DAYS})
			league.add_news("%s have offered you a trade." % team.name, [team, other])
			return
		if answer(league, offer, other, 0.95)["accepted"]:
			complete(league, offer)
			return


## Rebuilding teams look for youth, the rest for help where the other team is stronger than they are.
static func _pick_target(league: League, team: Team, other: Team) -> Player:
	var options: Array[Player] = []
	for player in other.everyone():
		if untradeable_reason(league, player) != "" or quality(league, player) < 4.0:
			continue
		if team.direction == "rebuilding":
			if player.age <= 24:
				options.append(player)
		else:
			var own := team.depth(player.position)
			var middle := own[own.size() / 2].overall() if not own.is_empty() else 0
			if player.overall() > middle and player.age >= 22:
				options.append(player)
	return options[league.rng.randi() % options.size()] if not options.is_empty() else null


## Finds one or two assets worth about as much as the target.
static func _add_payment(league: League, offer: TradeOffer, team: Team, other: Team) -> bool:
	var target := _value_to(league, other, offer.assets[1][0], true) * 1.05 + 0.4
	var assets := tradeable_assets(league, team)
	var worths := {}
	for asset: Variant in assets:
		worths[asset] = _value_to(league, other, asset, false)
	var main: Variant = null
	for asset: Variant in assets:
		var worth: float = worths[asset]
		if worth <= target * 1.12 and worth > 0.5 and (main == null or worth > worths[main]):
			main = asset
	if main == null:
		return false
	offer.assets[0].append(main)
	var missing := (target - float(worths[main])) / PIECE_WEIGHTS[1]
	if missing <= 0.0:
		return true
	var extra: Variant = null
	for asset: Variant in assets:
		if asset != main and float(worths[asset]) >= missing and (extra == null or worths[asset] < worths[extra]):
			extra = asset
	if extra == null or float(worths[extra]) > missing + target * 0.12:
		return false
	offer.assets[0].append(extra)
	return true
