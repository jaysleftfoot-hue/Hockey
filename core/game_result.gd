class_name GameResult
extends RefCounted
## The outcome of a game, made by GameSim.
## Index 0 is always the home team and index 1 the away team.

var goals: Array[int] = [0, 0]
var shots: Array[int] = [0, 0]
## "REG", "OT" or "SO"
var decided_in := "REG"
## One entry per goal: { period, time (seconds into the period), side, scorer, assists (player ids),
## strength ("EV", "PP" or "SH"), empty_net }
var scoring: Array[Dictionary] = []
## Player id -> stat line for this game. Not saved: it is added to season totals.
var box := {}
## Player id -> how hot or cold he is after this game, see Player.form. Not saved: the league applies it.
var form := {}
## Goalie id -> how many games in a row he has started after this one, 0 if he did not. Not saved: the league applies it.
var starts := {}
## Per side: { attempts, xg, hits, blocks, faceoffs, pim, pp, ppg, rushes }. Empty in results from older versions.
var team_stats: Array[Dictionary] = []
## Per side: how long linemates and partners played together, see Team.together. Not saved: the league applies it.
var together: Array[Dictionary] = []
## Who got hurt: { player, kind, days }. Not saved: the league applies it.
var injuries: Array[Dictionary] = []
## Everything that happened, in order, when the game was recorded for watching. Not saved.
## Each is { play, period, time (seconds into the period), side, with (the side with the puck),
## zone (as that side sees it, see GameSim) } and more depending on the play.
## Places are in metres as the side with the puck sees them: x runs up the ice from the centre to
## the net it attacks, y across it.
var plays: Array[Dictionary] = []


func line(player: Player) -> Dictionary:
	if not box.has(player.id):
		box[player.id] = {"gp": 1}
	return box[player.id]


func add(player: Player, key: String, amount: float) -> void:
	var stats := line(player)
	stats[key] = float(stats.get(key, 0)) + amount


func add_shot(side: int, shooter: Player, goalie: Player, is_goal: bool) -> void:
	shots[side] += 1
	add(shooter, "s", 1)
	add(goalie, "ga" if is_goal else "sv", 1)


func add_goal(side: int, period: int, time: float, scorer: Player, assists: Array[Player], strength := "EV", empty_net := false) -> void:
	goals[side] += 1
	add(scorer, "g", 1)
	var assist_ids: Array[int] = []
	for player in assists:
		add(player, "a", 1)
		assist_ids.append(player.id)
	scoring.append({"period": period, "time": time, "side": side, "scorer": scorer.id, "assists": assist_ids,
		"strength": strength, "empty_net": empty_net})


## Call once when the game is over.
func finish(goalies: Array[Player]) -> void:
	for side in 2:
		line(goalies[side])
	if goals[0] != goals[1]:
		add(goalies[winner()], "w", 1)


## 0 for home, 1 for away, -1 for a tie.
func winner() -> int:
	if goals[0] == goals[1]:
		return -1
	return 0 if goals[0] > goals[1] else 1


func score_text() -> String:
	var suffix := "" if decided_in == "REG" else " (%s)" % decided_in
	return "%d-%d%s" % [goals[1], goals[0], suffix]


func to_dict() -> Dictionary:
	return {"goals": goals, "shots": shots, "decided_in": decided_in, "scoring": scoring, "team_stats": team_stats}


static func from_dict(data: Dictionary) -> GameResult:
	var result := GameResult.new()
	for side in 2:
		result.goals[side] = int(data["goals"][side])
		result.shots[side] = int(data["shots"][side])
	result.decided_in = str(data["decided_in"])
	for entry: Dictionary in data["scoring"]:
		var assists: Array[int] = []
		for assist: Variant in entry["assists"]:
			assists.append(int(assist))
		result.scoring.append({
			"period": int(entry["period"]), "time": float(entry["time"]), "side": int(entry["side"]),
			"scorer": int(entry["scorer"]), "assists": assists,
			"strength": str(entry.get("strength", "EV")), "empty_net": bool(entry.get("empty_net", false)),
		})
	result.team_stats.assign(data.get("team_stats", []))
	return result
