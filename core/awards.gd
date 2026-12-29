class_name Awards
extends RefCounted
## Picks the season's award winners and writes the season into the league's history.

const NAMES := {
	"mvp": "Most Valuable Player", "scorer": "Top Scorer", "defenseman": "Best Defenseman",
	"goalie": "Best Goalie", "rookie": "Rookie of the Year", "playoff_mvp": "Playoff MVP",
}

## A usual starting goalie is worth as much as this many points to those who vote, over 82 games. Goals saved are added.
const MVP_GOALIE := 56.0
const ROOKIE_GOALIE := 48.0


## Adds an entry to league.history:
## { year, champion, champion_id, runner_up, best_record, user_team, user_record, user_place, awards }
static func give(league: League) -> void:
	var table := league.standings()
	var champion := league.playoffs.champion() if league.playoffs else table[0]
	var entry := {
		"year": league.year, "champion": champion.full_name(), "champion_id": champion.id,
		"runner_up": league.playoffs.runner_up().full_name() if league.playoffs else table[1].full_name(),
		"best_record": table[0].full_name(), "awards": _winners(league, champion),
		"user_team": "", "user_record": "", "user_place": 0,
	}
	if league.user_team:
		var team := league.user_team
		entry["user_team"] = team.full_name()
		entry["user_record"] = team.record_text()
		entry["user_place"] = table.find(team) + 1
	league.history.append(entry)
	champion.titles.append(league.year)
	if league.playoffs == null:
		league.add_news("%s finished first and won the %s." % [champion.name, league.rules["championship_name"]], [champion])


static func _winners(league: League, champion: Team) -> Array:
	var names: Dictionary = NAMES.merged(league.rules["award_names"], true)
	var enough_games := int(league.rules["games_per_team"]) * 0.4
	var season := int(league.rules["games_per_team"]) / 82.0
	var usual := _usual_save_percentage(league)
	# What a goalie did for his team: saves beyond what a usual goalie makes on as many shots.
	var saved := func(player: Player) -> float:
		return player.stat("sv") - usual * (player.stat("sv") + player.stat("ga"))
	# A great season on a good team impresses voters more.
	var valuable := func(player: Player, team: Team) -> float:
		if player.is_goalie():
			# Only a season to remember puts a goalie ahead of the top scorers.
			return MVP_GOALIE * season + saved.call(player) + team.points(league.rules) * 0.12
		return player.points() + team.points(league.rules) * 0.12
	var scoring := func(player: Player, _team: Team) -> float:
		return player.points() + player.stat("g") * 0.001 if not player.is_goalie() else -1.0
	var from_defense := func(player: Player, _team: Team) -> float:
		return player.points() + player.rating("defense") * 0.4 if player.position == "D" else -1.0
	var in_goal := func(player: Player, _team: Team) -> float:
		return 1000.0 + saved.call(player) if player.is_goalie() and player.stat("gp") >= enough_games else -1.0
	var as_rookie := func(player: Player, _team: Team) -> float:
		if not player.career.is_empty() or player.age > 23 or player.stat("gp") < enough_games:
			return -1.0
		return ROOKIE_GOALIE * season + saved.call(player) if player.is_goalie() else float(player.points())
	var in_playoffs := func(player: Player, team: Team) -> float:
		if team != champion:
			return -1.0
		var games := float(player.playoff_stats.get("gp", 0))
		if player.is_goalie():
			return (Player.save_percentage(player.playoff_stats) - 0.815) * 9.0 * games
		return float(player.playoff_stats.get("g", 0)) + float(player.playoff_stats.get("a", 0))
	var judges := {"mvp": valuable, "scorer": scoring, "defenseman": from_defense, "goalie": in_goal, "rookie": as_rookie}
	if league.playoffs:
		judges["playoff_mvp"] = in_playoffs

	var awards: Array = []
	for key: String in judges:
		var best: Player = null
		var best_team: Team = null
		var best_score := 0.0
		for team in league.teams:
			for player in team.everyone():
				var score: float = (judges[key] as Callable).call(player, team)
				if score > best_score:
					best = player
					best_team = team
					best_score = score
		if best:
			awards.append({
				"award": str(names[key]), "player": best.full_name(), "player_id": best.id, "team": best_team.id,
				"line": _stat_line(best, best.playoff_stats if key == "playoff_mvp" else best.stats),
			})
	return awards


static func _usual_save_percentage(league: League) -> float:
	var totals := {}
	for team in league.teams:
		for player in team.everyone():
			if player.is_goalie():
				Player.add_totals(totals, player.stats)
	return Player.save_percentage(totals)


static func _stat_line(player: Player, totals: Dictionary) -> String:
	if player.is_goalie():
		return "%d wins, %.3f SV%%" % [int(totals.get("w", 0)), Player.save_percentage(totals)]
	var goals := int(totals.get("g", 0))
	var assists := int(totals.get("a", 0))
	return "%d goals, %d assists, %d points" % [goals, assists, goals + assists]
