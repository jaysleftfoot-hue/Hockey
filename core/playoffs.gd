class_name Playoffs
extends RefCounted
## A knockout bracket of best-of series. Works for any number of teams from 2 up, with or without
## conferences. Top seeds get a bye when the number of teams isn't a power of two. With two divisions in each conference
## and eight places, the first three of each division get in, plus the best two of the rest: the wild cards.

## A series between two teams. The better seed starts at home. low is null for a bye.
class Series:
	var high: Team
	var low: Team
	var high_seed := 0
	var low_seed := 0
	var wins: Array[int] = [0, 0]
	var best_of := 7

	func winner() -> Team:
		if low == null:
			return high
		for side in 2:
			if wins[side] > best_of / 2:
				return high if side == 0 else low
		return null

	func winner_seed() -> int:
		return high_seed if winner() == high else low_seed


const REST_DAYS := 2
## Who is at home in each game (H is the better seed), by series length.
const HOME_PATTERN := {3: "HAH", 5: "HHAAH", 7: "HHAAHAH"}

## Each round is an Array of Series. Winners of neighbouring series meet in the next round.
var rounds: Array[Array] = []
## True when each half of the bracket is a conference, or part of one.
var by_conference := false
## True when the first two rounds are played inside the divisions, with wild cards.
var wild_cards := false


static func start(league: League) -> Playoffs:
	var playoffs := Playoffs.new()
	var slots := playoffs._seed_teams(league)
	var first: Array = []
	for i in range(0, slots.size(), 2):
		first.append(playoffs._make_series(league, slots[i], slots[i + 1], 1))
	playoffs.rounds.append(first)
	playoffs._schedule_round(league, league.day + REST_DAYS)
	return playoffs


## How many teams qualify. By default the biggest power of two that is no more than 60% of the league.
static func team_count(league: League) -> int:
	var wanted := int(league.rules["playoff_teams"])
	if wanted > 0:
		return mini(wanted, league.teams.size())
	var count := 2
	while count * 2 <= league.teams.size() * 0.6:
		count *= 2
	return count


## The teams that qualify in bracket order, as { team, seed }. A bye has a null team.
func _seed_teams(league: League) -> Array[Dictionary]:
	var count := team_count(league)
	var table := league.standings()
	var conferences: Array[String] = []
	for team in league.teams:
		if not team.conference in conferences:
			conferences.append(team.conference)
	var groups: Array = []
	var share := count / conferences.size()
	if conferences.size() > 1 and _is_power_of_two(conferences.size()) and count % conferences.size() == 0:
		for conference in conferences:
			var members := table.filter(func(team: Team) -> bool: return team.conference == conference)
			if members.size() >= share:
				groups.append(_division_winners_first(members).slice(0, share))
	by_conference = groups.size() == conferences.size() and conferences.size() > 1
	wild_cards = has_wild_cards(league)
	if wild_cards:
		var places: Array[Dictionary] = []
		# Each conference keeps its side of the bracket, whoever leads the league.
		var sides := divisions_of(table)
		sides.sort_custom(func(a: Array, b: Array) -> bool:
			return conferences.find(a[0][0].conference) < conferences.find(b[0][0].conference))
		for conference: Array in sides:
			places.append_array(_wild_card_places(conference, table))
		return places
	if not by_conference:
		groups = [table.slice(0, count)]
	var slots: Array[Dictionary] = []
	for group: Array in groups:
		for seed_number in _bracket_order(group.size()):
			slots.append({"team": group[seed_number - 1] if seed_number <= group.size() else null, "seed": seed_number})
	return slots


## The teams as [conference][division], in the order given. Empty unless there are two conferences of two equal divisions.
static func divisions_of(teams: Array) -> Array:
	var conferences := {}
	for team: Team in teams:
		var divisions: Dictionary = conferences.get_or_add(team.conference, {})
		(divisions.get_or_add(team.division, []) as Array).append(team)
	var groups: Array = conferences.values().map(func(divisions: Dictionary) -> Array: return divisions.values())
	if groups.size() != 2 or not groups.all(func(group: Array) -> bool:
			return group.size() == 2 and group.all(func(division: Array) -> bool: return division.size() * 4 == teams.size())):
		return []
	return groups


static func has_wild_cards(league: League) -> bool:
	return bool(league.rules["playoffs"]) and team_count(league) == 16 and not divisions_of(league.teams).is_empty()


## One conference's side of the bracket. The better division winner meets the second wild card.
static func _wild_card_places(divisions: Array, table: Array[Team]) -> Array[Dictionary]:
	if table.find(divisions[1][0]) < table.find(divisions[0][0]):
		divisions = [divisions[1], divisions[0]]
	var rest := wild_card_race(divisions, table)
	var places: Array[Dictionary] = []
	for i in 2:
		var own: Array = divisions[i]
		for place: Array in [[own[0], 1], [rest[1 - i], 5 - i], [own[1], 2], [own[2], 3]]:
			places.append({"team": place[0], "seed": place[1]})
	return places


## Everyone in a conference outside the first three of a division, best first. The first two get in.
static func wild_card_race(divisions: Array, table: Array[Team]) -> Array:
	var rest: Array = divisions[0].slice(3) + divisions[1].slice(3)
	rest.sort_custom(func(a: Team, b: Team) -> bool: return table.find(a) < table.find(b))
	return rest


static func _is_power_of_two(number: int) -> bool:
	return number > 0 and number & (number - 1) == 0


## Winning a division is worth a top seed.
static func _division_winners_first(members: Array) -> Array:
	var winners: Array = []
	var others: Array = []
	var divisions := {}
	for team: Team in members:
		if team.division != "" and not divisions.has(team.division):
			divisions[team.division] = true
			winners.append(team)
		else:
			others.append(team)
	return winners + others if winners.size() < members.size() else members


## Seeds arranged so that the best two can only meet at the end: 1 8 4 5 2 7 3 6.
static func _bracket_order(count: int) -> Array[int]:
	var order: Array[int] = [1]
	while order.size() < count:
		var next: Array[int] = []
		for seed_number in order:
			next.append(seed_number)
			next.append(order.size() * 2 + 1 - seed_number)
		order = next
	return order


func _make_series(league: League, a: Dictionary, b: Dictionary, round_number: int) -> Series:
	var series := Series.new()
	var lengths: Variant = league.rules["playoff_best_of"]
	series.best_of = int(lengths[mini(round_number, (lengths as Array).size()) - 1]) if lengths is Array else int(lengths)
	var a_first := true
	if a["team"] == null:
		a_first = false
	elif b["team"] != null:
		var table := league.standings()
		var same_group: bool = not by_conference or ((a["team"] as Team).conference == (b["team"] as Team).conference and not (wild_cards and round_number > 2))
		a_first = int(a["seed"]) < int(b["seed"]) if same_group else table.find(a["team"]) < table.find(b["team"])
	var high := a if a_first else b
	var low := b if a_first else a
	series.high = high["team"]
	series.high_seed = int(high["seed"])
	series.low = low["team"]
	series.low_seed = int(low["seed"])
	return series


func _schedule_round(league: League, first_day: int) -> void:
	for index in rounds[-1].size():
		if (rounds[-1][index] as Series).winner() == null:
			_schedule_game(league, index, first_day)


func _schedule_game(league: League, index: int, game_day: int) -> void:
	var series: Series = rounds[-1][index]
	var game := series.wins[0] + series.wins[1]
	var pattern := str(HOME_PATTERN.get(series.best_of, ""))
	var at_home := pattern[game] == "H" if pattern != "" else game % 2 == 0
	var fixture := Fixture.new(game_day, series.high if at_home else series.low, series.low if at_home else series.high)
	fixture.series = index
	league.fixtures.append(fixture)


## Counts a finished playoff game and schedules the next one if the series goes on.
func record(league: League, fixture: Fixture) -> void:
	var series: Series = rounds[-1][fixture.series]
	var winner := fixture.home if fixture.result.winner() == 0 else fixture.away
	series.wins[0 if winner == series.high else 1] += 1
	if series.winner() == null:
		_schedule_game(league, fixture.series, fixture.day + REST_DAYS)
	else:
		var loser := series.low if winner == series.high else series.high
		league.add_news("%s beat %s %d-%d%s." % [
			winner.name, loser.name, series.wins.max(), series.wins.min(),
			" and won the %s" % league.rules["championship_name"] if rounds[-1].size() == 1 else " in the " + round_name(rounds.size() - 1).to_lower(),
		], [winner, loser])


## Starts the next round as soon as every series in this one is decided.
func advance(league: League) -> void:
	while not is_over() and rounds[-1].all(func(series: Series) -> bool: return series.winner() != null):
		var next: Array = []
		for i in range(0, rounds[-1].size(), 2):
			var pair: Array[Dictionary] = []
			for series: Series in [rounds[-1][i], rounds[-1][i + 1]]:
				pair.append({"team": series.winner(), "seed": series.winner_seed()})
			next.append(_make_series(league, pair[0], pair[1], rounds.size() + 1))
		rounds.append(next)
		_schedule_round(league, league.day + REST_DAYS)


func is_over() -> bool:
	return champion() != null


func champion() -> Team:
	return (rounds[-1][0] as Series).winner() if rounds[-1].size() == 1 else null


func runner_up() -> Team:
	var final: Series = rounds[-1][0]
	return final.low if champion() == final.high else final.high


## 0 for teams that didn't qualify, 1 for losing in the first round, and one more for each round won.
func rounds_reached(team: Team) -> int:
	var reached := 0
	for i in rounds.size():
		for series: Series in rounds[i]:
			if series.high == team or series.low == team:
				reached = i + 1
				if rounds[i].size() == 1 and series.winner() == team:
					reached += 1
	return reached


func round_count() -> int:
	var count := 1
	var size := rounds[0].size()
	while size > 1:
		size /= 2
		count += 1
	return count


func round_name(index: int) -> String:
	match round_count() - index:
		1:
			return "Final"
		2:
			return "Conference finals" if by_conference else "Semifinals"
		3:
			return "Second round" if wild_cards else "Quarterfinals"
	return "First round" if wild_cards else "Round %d" % (index + 1)


func current_series(team: Team) -> Series:
	for series: Series in rounds[-1]:
		if series.high == team or series.low == team:
			return series
	return null


func to_dict() -> Dictionary:
	var round_data: Array = []
	for entry in rounds:
		var series_data: Array = []
		for series: Series in entry:
			series_data.append({
				"high": series.high.id, "low": series.low.id if series.low else "", "high_seed": series.high_seed,
				"low_seed": series.low_seed, "wins": series.wins, "best_of": series.best_of,
			})
		round_data.append(series_data)
	return {"rounds": round_data, "by_conference": by_conference, "wild_cards": wild_cards}


static func from_dict(data: Dictionary, league: League) -> Playoffs:
	var playoffs := Playoffs.new()
	playoffs.by_conference = bool(data["by_conference"])
	playoffs.wild_cards = bool(data.get("wild_cards", false))
	for round_data: Array in data["rounds"]:
		var entry: Array = []
		for item: Dictionary in round_data:
			var series := Series.new()
			series.high = league.team_by_id(str(item["high"]))
			series.low = league.team_by_id(str(item["low"]))
			series.high_seed = int(item["high_seed"])
			series.low_seed = int(item["low_seed"])
			series.best_of = int(item["best_of"])
			for side in 2:
				series.wins[side] = int(item["wins"][side])
			entry.append(series)
		playoffs.rounds.append(entry)
	return playoffs
