class_name TeamForm
extends RefCounted
## What the results so far say about teams: form, streaks and the record at home and away.
## It only reads the schedule.


## "W", "L", "T", or "O" for a loss in overtime or a shootout.
static func letter(fixture: Fixture, team: Team) -> String:
	var side := 0 if fixture.home == team else 1
	var winner := fixture.result.winner()
	if winner == side:
		return "W"
	if winner == -1:
		return "T"
	return "L" if fixture.result.decided_in == "REG" else "O"


## Every team's results in order, by team id. Goes through the schedule once, so ask for all teams together.
static func everyone(league: League) -> Dictionary:
	var results := {}
	for team in league.teams:
		results[team.id] = []
	for fixture in league.fixtures:
		if fixture.result and not fixture.is_playoff():
			for team: Team in [fixture.home, fixture.away]:
				(results[team.id] as Array).append(letter(fixture, team))
	return results


## The finished games of one team, oldest first.
static func games(league: League, team: Team) -> Array[Fixture]:
	return league.fixtures.filter(func(fixture: Fixture) -> bool: return fixture.result != null and fixture.involves(team))


## Such as "W3", or "" before the first game.
static func streak(results: Array) -> String:
	if results.is_empty():
		return ""
	var length := 0
	for i in range(results.size() - 1, -1, -1):
		if results[i] != results[-1]:
			break
		length += 1
	return "%s%d" % [results[-1], length]


## Wins, losses and overtime losses, such as "12-5-2".
static func record_text(results: Array) -> String:
	var text := "%d-%d-%d" % [results.count("W"), results.count("L"), results.count("O")]
	return text + ("-%d" % results.count("T") if results.has("T") else "")


## The team's place in the table, starting at 1.
static func place(league: League, team: Team) -> int:
	return league.standings().find(team) + 1