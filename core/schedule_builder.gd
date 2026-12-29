class_name ScheduleBuilder
extends RefCounted
## Builds a season for any number of teams. A league with two conferences of two equal divisions meets division rivals
## most and the other conference least, and its games are spread over the week. Others play repeated round robins.
## With an odd number of teams, one team rests each round.

## How far from its usual day a game may be moved, before and after.
const EARLIER := 1
const LATER := 2


## `days_between` is the average number of days from one game of a team to the next.
static func build(teams: Array[Team], games_per_team: int, days_between: float, rng: RandomNumberGenerator) -> Array[Fixture]:
	var order: Array = teams.duplicate()
	_shuffle(order, rng)
	var rounds := _division_rounds(order, games_per_team, rng)
	if not rounds.is_empty():
		return _spread(rounds, days_between, rng)
	var fixtures: Array[Fixture] = []
	# Resting teams need extra rounds to reach the same number of games.
	var count := games_per_team
	if order.size() % 2 == 1:
		order.append(null)
		count = ceili(games_per_team * (order.size() - 1) / float(order.size() - 2))
	rounds = _round_robins(order, count)
	for i in rounds.size():
		for pair: Array in rounds[i]:
			fixtures.append(Fixture.new(int(i * days_between), pair[0], pair[1]))
	return fixtures


static func _shuffle(list: Array, rng: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swapped: Variant = list[i]
		list[i] = list[j]
		list[j] = swapped


## Rounds in which everyone plays once, as lists of [home, away]. A null in the list is a rest.
static func _round_robins(list: Array, count: int) -> Array[Array]:
	var order := list.duplicate()
	var size := order.size()
	var rounds: Array[Array] = []
	for number in count:
		var pairs: Array = []
		for i in size / 2:
			var a: Team = order[i]
			var b: Team = order[size - 1 - i]
			if a == null or b == null:
				continue
			# Alternate home ice within a cycle, then swap it for the next cycle.
			var flip := (number % (size - 1)) % 2 == 1 if i == 0 else i % 2 == 1
			if (number / (size - 1)) % 2 == 1:
				flip = not flip
			pairs.append([b, a] if flip else [a, b])
		rounds.append(pairs)
		# Circle method: the first team stays put and everyone else moves round one place.
		order.insert(1, order.pop_back())
	return rounds


## Rounds in which everyone in one group plays someone in the other, so that all have met `times` times.
static func _group_rounds(one: Array, other: Array, times: int) -> Array[Array]:
	var rounds: Array[Array] = []
	for time in times:
		for shift in one.size():
			var pairs: Array = []
			for i in one.size():
				var j := (i + shift) % one.size()
				var first_at_home := (i + j + time) % 2 == 0
				pairs.append([one[i], other[j]] if first_at_home else [other[j], one[i]])
			rounds.append(pairs)
	return rounds


## Every round of a season with divisions in random order, or nothing if the league isn't built for it.
static func _division_rounds(order: Array, games: int, rng: RandomNumberGenerator) -> Array[Array]:
	var divisions := Playoffs.divisions_of(order)
	var times := _meetings(divisions, games)
	if times.is_empty():
		return []
	var rounds: Array[Array] = []
	var add := func(parts: Array) -> void:
		for i in (parts[0] as Array).size():
			var pairs: Array = []
			for part: Array in parts:
				pairs.append_array(part[i])
			rounds.append(pairs)
	var size := (divisions[0][0] as Array).size()
	var inside: Array = []
	for division: Array in divisions[0] + divisions[1]:
		inside.append(_round_robins(division, times[0] * (size - 1)))
	add.call(inside)
	add.call([_group_rounds(divisions[0][0], divisions[0][1], times[1]), _group_rounds(divisions[1][0], divisions[1][1], times[1])])
	add.call([_group_rounds(divisions[0][0] + divisions[0][1], divisions[1][0] + divisions[1][1], times[2])])
	_shuffle(rounds, rng)
	return rounds


## How often a team meets each rival in its division, in the rest of its conference and in the other one.
## 84 games in a league of 32 make 4, 3 and 2. Empty if the divisions don't suit it or the numbers don't add up.
static func _meetings(divisions: Array, games: int) -> Array[int]:
	if divisions.is_empty():
		return []
	var size := (divisions[0][0] as Array).size()
	if size < 4 or size % 2 == 1:
		return []
	for far in range(games / (4 * size - 1), 0, -1):
		for near in range(far, games / size + 1):
			var left := games - far * 2 * size - near * size
			if left >= near * (size - 1) and left % (size - 1) == 0:
				return [left / (size - 1), near, far]
	return []


## Gives every game a day close to its round, so that there is hockey most nights, busy ones and quiet ones,
## and a team sometimes plays two days running but never three.
static func _spread(rounds: Array[Array], days_between: float, rng: RandomNumberGenerator) -> Array[Fixture]:
	var plays := {}
	var on_day := {}
	var busy := {}
	var fixtures: Array[Fixture] = []
	for i in rounds.size():
		var pairs := rounds[i]
		_shuffle(pairs, rng)
		var usual := int(i * days_between)
		for pair: Array in pairs:
			var best := -1
			var least := INF
			var last := usual + LATER
			var day := maxi(usual - EARLIER, 0)
			while day <= last or best < 0:
				if not busy.has(day):
					busy[day] = rng.randf_range(0.6, 1.7)
				var cost := float(on_day.get(day, 0)) / float(busy[day])
				for team: Team in pair:
					cost += _crowding(plays, team, day)
				if cost < least:
					least = cost
					best = day
				day += 1
			for team: Team in pair:
				plays[[team, best]] = true
			on_day[best] = int(on_day.get(best, 0)) + 1
			fixtures.append(Fixture.new(best, pair[0], pair[1]))
	var place := {}
	for i in fixtures.size():
		place[fixtures[i]] = i
	fixtures.sort_custom(func(a: Fixture, b: Fixture) -> bool: return a.day < b.day if a.day != b.day else place[a] < place[b])
	return fixtures


## How bad it is for a team to play on this day. Never twice a day or three days running.
static func _crowding(plays: Dictionary, team: Team, day: int) -> float:
	var on := func(other: int) -> bool: return plays.has([team, other])
	if on.call(day) or (on.call(day - 1) and (on.call(day - 2) or on.call(day + 1))) or (on.call(day + 1) and on.call(day + 2)):
		return INF
	return 3.0 if on.call(day - 1) or on.call(day + 1) else 0.0
