class_name Draft
extends RefCounted
## One year's draft: the class of prospects, the order, and whose turn it is.

## How many more prospects there are than picks.
const CLASS_SIZE := 1.3
## The first picks are drawn by lottery; the rest go in order of finish.
const LOTTERY_DRAWS := 2
## What people expect and what is true: points above an average regular for the first in a class, and how fast that drops with
## every full round.
const PROMISE: Array[float] = [13.5, 10.3, 0.55]
const TRUTH: Array[float] = [19.5, 17.2, 0.36]
## Teams are careful with goalies, because nobody can tell how they turn out.
const GOALIE_CARE := 0.5

var year := 0
var prospects: Array[Player] = []
## Every pick of this draft in order. Filled by start().
var order: Array[DraftPick] = []
var current := 0
## { number, round, team, player_id, name, position } for every pick made so far.
var chosen: Array[Dictionary] = []


## Creates the class for the coming draft and the picks for a new year.
static func prepare(league: League) -> void:
	league.draft = Draft.new()
	league.draft.year = league.year + 1
	add_picks(league)
	if rounds(league) > 0:
		var size := ceili(league.teams.size() * rounds(league) * CLASS_SIZE)
		league.draft.prospects = WorldYear.draft_class(league, league.world, size) if league.world else make_class(league, size)
		Generational.visit(league, league.draft.prospects)
		league.scouting_board.clear()
		if league.user_team and Scouting.class_text(league) != "":
			league.add_news("The %d draft: %s" % [league.draft.year, Scouting.class_text(league)])
		if Generational.text(league) != "":
			league.add_news("The %d draft: %s" % [league.draft.year, Generational.text(league)])


static func rounds(league: League) -> int:
	return int(league.rules["draft_rounds"])


## Every team owns its own picks this year and for as many years ahead as can be traded.
static func add_picks(league: League) -> void:
	for pick_year in range(league.year + 1, league.year + int(league.rules["future_pick_years"]) + 2):
		if league.picks.any(func(pick: DraftPick) -> bool: return pick.year == pick_year):
			continue
		for draft_round in range(1, rounds(league) + 1):
			for team in league.teams:
				league.picks.append(DraftPick.new(pick_year, draft_round, team))


## What people expect of the prospect at this place in the class, which is more than most of them will become.
static func expected_potential(league: League, group: String, place: int) -> float:
	return float(league.talent[group]) + PROMISE[0] - PROMISE[1] * pow(place / float(league.teams.size()), PROMISE[2])


## How good the prospect at this place really can become. `strength` is how special the top of the class is and how deep it is,
## see class_strength(). Goalies are closer together.
static func true_potential(league: League, group: String, place: int, strength: Vector2, rng: RandomNumberGenerator) -> float:
	var full_rounds := place / float(league.teams.size())
	var above := TRUTH[0] - TRUTH[1] * pow(full_rounds, TRUTH[2]) + strength.x * exp(-full_rounds * 3.0) + strength.y
	if group == "G" and above > 0.0:
		above *= 0.8
	return minf(float(league.talent[group]) + above + rng.randfn(0.0, 2.0), 98.0)


## No two classes are alike.
static func class_strength(rng: RandomNumberGenerator) -> Vector2:
	return Vector2(clampf(rng.randfn(0.0, 2.4), -5.0, 6.0), clampf(rng.randfn(0.0, 1.3), -3.0, 3.0))


## A class of 18-year-olds, best first. The mix of positions matches the rosters.
static func make_class(league: League, size: int) -> Array[Player]:
	var generator := PlayerGenerator.new(league.names, league.rng, league.odds)
	var positions: Array[String] = []
	for position in Player.POSITIONS:
		for i in league.quota(position):
			positions.append(position)
	var players: Array[Player] = []
	var strength := class_strength(league.rng)
	for i in size:
		var position: String = positions[league.rng.randi() % positions.size()]
		var group: String = position if position in ["D", "G"] else "F"
		var potential := true_potential(league, group, i, strength, league.rng)
		players.append(generator.create_prospect(league, position, potential))
	return players


## In the order people have them, or with `own` the order the user's scouts have them.
static func sort_by_scouts(league: League, players: Array[Player], own := false) -> void:
	var scores := {}
	for player in players:
		scores[player] = own_score(league, player) if own else scouted_score(league, player)
	players.sort_custom(func(a: Player, b: Player) -> bool: return scores[a] > scores[b] if scores[a] != scores[b] else a.id < b.id)


## How much people like a prospect: how far above the average player in his group he should end up.
static func scouted_score(league: League, player: Player) -> float:
	return score_for(league, player, player.scouted_potential()) + Sense.worth(player)


## How much the user's scouts like him.
static func own_score(league: League, player: Player) -> float:
	return score_for(league, player, player.seen_potential()) + (Sense.worth(player) if SenseRows.is_known(player) else 0.0)


static func score_for(league: League, player: Player, potential: int) -> float:
	var score := potential * 0.85 + player.overall() * 0.15 - float(league.talent[player.group()])
	return score * GOALIE_CARE - 1.0 if player.is_goalie() and score > 0.0 else score


## Sets the order once the playoffs are done: worst team first, champion last.
func start(league: League) -> void:
	var finish := draft_order(league)
	_hold_lottery(league, finish)
	for draft_round in range(1, rounds(league) + 1):
		for team in finish:
			for pick in league.picks:
				if pick.year == year and pick.draft_round == draft_round and pick.original == team:
					order.append(pick)
					pick.number = order.size()
	sort_by_scouts(league, prospects)


## Teams outside the playoffs first (worst record first), then by how long they lasted.
static func draft_order(league: League) -> Array[Team]:
	var worst_first := league.standings()
	worst_first.reverse()
	var finish: Array[Team] = []
	var rounds_won := {}
	for team in worst_first:
		rounds_won[team] = league.playoffs.rounds_reached(team) if league.playoffs else 0
	for reached in range(0, 12):
		for team in worst_first:
			if int(rounds_won[team]) == reached:
				finish.append(team)
	return finish


## Teams that missed the playoffs draw for the first picks. Worse teams have better odds.
func _hold_lottery(league: League, finish: Array[Team]) -> void:
	var missed := 0
	for team in finish:
		if league.playoffs and league.playoffs.rounds_reached(team) == 0:
			missed += 1
	var entries := int(league.rules["draft_lottery_teams"])
	entries = missed if entries < 0 else mini(entries, missed)
	if entries < 2 or rounds(league) == 0:
		return
	var expected := finish[0]
	for draw in mini(LOTTERY_DRAWS, entries - 1):
		var weights: Array[float] = []
		for i in range(draw, entries):
			weights.append(pow(entries - i, 1.5))
		var winner := finish[draw + SimMath.pick(weights, league.rng)]
		finish.erase(winner)
		finish.insert(draw, winner)
	league.add_news("%s won the draft lottery and will pick first." % finish[0].name if finish[0] != expected \
		else "%s kept the first pick in the draft lottery." % finish[0].name, [finish[0]])


func is_done() -> bool:
	return current >= order.size() or prospects.is_empty()


## The pick being made now, or null when the draft is done.
func on_the_clock() -> DraftPick:
	return null if is_done() else order[current]


func choose(league: League, player: Player) -> void:
	var pick := order[current]
	prospects.erase(player)
	player.drafted = {"year": year, "round": pick.draft_round, "number": pick.number, "team": pick.owner.id}
	# Earlier picks sign for more, up to double the minimum.
	var minimum := int(league.rules["minimum_salary"])
	player.salary = Contracts.round_salary(league, minimum * (2.0 - pick.number / float(order.size())))
	player.contract_years = int(league.rules["entry_contract_years"])
	Rosters.join(league, pick.owner, player, true)
	chosen.append({
		"number": pick.number, "round": pick.draft_round, "team": pick.owner.id, "player_id": player.id,
		"name": player.full_name(), "position": player.position,
	})
	if pick.draft_round == 1:
		league.add_news("%s drafted %s %s with pick %d." % [pick.owner.name, player.position, player.full_name(), pick.number], [pick.owner])
	league.picks.erase(pick)
	current += 1


## The best prospect for the team on the clock, leaning towards positions it is short of.
## The user gets his assistant's opinion.
func suggestion(league: League) -> Player:
	return _best_for(league, order[current].owner, false)


func _best_for(league: League, team: Team, with_luck: bool) -> Player:
	var best: Player = null
	var best_score := -INF
	for player in prospects:
		var score := own_score(league, player) + Assistant.mistake(league, player) if team == league.user_team else score_for(league, player, Scouting.opinion_of(team, player))
		var waiting := 0
		for other in team.reserves:
			if other.position == player.position:
				waiting += 1
		score -= waiting * 7.0 / league.quota(player.position)
		if team.is_short_of_hand(player):
			score += 0.5
		if with_luck:
			score += league.rng.randfn(0.0, 1.5)
		if score > best_score:
			best = player
			best_score = score
	return best


## Lets the computer teams pick. Stops when it is the user's turn unless include_user is set.
func run(league: League, include_user := false, limit := 100_000) -> void:
	while limit > 0 and not is_done():
		if order[current].owner == league.user_team and not include_user:
			return
		choose(league, _best_for(league, order[current].owner, true))
		limit -= 1


func to_dict() -> Dictionary:
	var prospect_data: Array = []
	for player in prospects:
		prospect_data.append(player.to_dict())
	var order_data: Array = []
	for pick in order:
		order_data.append(pick.to_dict())
	return {"year": year, "prospects": prospect_data, "order": order_data, "current": current, "chosen": chosen}


static func from_dict(data: Dictionary, league: League) -> Draft:
	var draft := Draft.new()
	draft.year = int(data["year"])
	draft.current = int(data["current"])
	draft.chosen.assign(data["chosen"])
	for entry: Dictionary in data["prospects"]:
		draft.prospects.append(Player.from_dict(entry))
	for entry: Dictionary in data["order"]:
		var pick := DraftPick.from_dict(entry, league)
		# Unused picks are the same objects as in the league's list, so that trades change both.
		for other in league.picks:
			if other.year == pick.year and other.draft_round == pick.draft_round and other.original == pick.original:
				pick = other
		draft.order.append(pick)
	return draft
