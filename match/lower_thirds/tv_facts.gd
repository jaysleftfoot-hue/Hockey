class_name TvFacts
extends RefCounted
## What a lower third says, taken from a match as far as it has been shown. It only reads: nothing here changes the match
## or uses its luck, and nothing tells what is still to come.
##
## About one player ("goal", "penalty", "player", "goalie"):
##   { kind, side, tag ("GOAL"), note ("POWER PLAY"), number, name, short, first, last, line, brief (the same in fewer words), facts ([[value, label], ...]) }
## About both teams ("matchup", "summary"):
##   { kind, side (-1), tag, line, big (per side: the score or the record), rows ([[away, label, home], ...]) }
## Either can also have "replay": true, for the tag that says so.

const POSITIONS := {"C": "Center", "LW": "Left wing", "RW": "Right wing", "D": "Defense", "G": "Goalie"}
const ORDINALS: Array[String] = ["1ST", "2ND", "3RD"]


# --- Goals and penalties ---

## `play` is the "goal" in the recording of the game.
static func goal(sim: MatchDirector, play: Dictionary) -> Dictionary:
	var player: Player = sim._players[play["player"]]
	var goals := {}
	var assists := {}
	for entry in sim.result.scoring:
		goals[entry["scorer"]] = int(goals.get(entry["scorer"], 0)) + 1
		for id: int in entry["assists"]:
			assists[id] = int(assists.get(id, 0)) + 1
		if entry["period"] == play["period"] and is_equal_approx(entry["time"], play["time"]):
			break
	var tonight := int(goals.get(player.id, 1))
	var words := _person("goal", player, play["side"])
	words["tag"] = "GOAL"
	if int(play["period"]) > int(sim._rules["periods"]):
		words["note"] = "OVERTIME"
	elif tonight == 3:
		words["note"] = "HAT TRICK"
	elif play["empty_net"]:
		words["note"] = "EMPTY NET"
	else:
		words["note"] = {"PP": "POWER PLAY", "SH": "SHORT-HANDED"}.get(play["strength"], "")
	var helpers: Array[String] = []
	var last_names: Array[String] = []
	for id: int in play["assists"]:
		var helper: Player = sim._players[id]
		last_names.append(helper.last_name)
		helpers.append("%s (%d)" % [helper.last_name, total(sim, helper, "a") + int(assists.get(id, 1))])
	words["line"] = "Unassisted" if helpers.is_empty() else "%s: %s" % ["Assist" if helpers.size() == 1 else "Assists", ", ".join(helpers)]
	words["brief"] = "Unassisted" if helpers.is_empty() else "Assists: " + ", ".join(last_names) if helpers.size() > 1 else words["line"]
	words["facts"] = [[str(total(sim, player, "g") + tonight), "PLAYOFFS" if is_playoff(sim) else "SEASON"]]
	if tonight > 1:
		words["facts"].append([str(tonight), "TONIGHT"])
	words["facts"].append(_when(sim, play))
	return words


## `play` is the "penalty" or "fight" in the recording of the game.
static func penalty(sim: MatchDirector, play: Dictionary) -> Dictionary:
	var words := _person("penalty", sim._players[play["player"]], play["side"])
	words["tag"] = "PENALTY"
	words["line"] = str(play.get("foul", "fighting")).capitalize().replace("High Sticking", "High-sticking").replace("Cross Checking", "Cross-checking")
	words["brief"] = words["line"]
	if play.has("other"):
		var other: Player = sim._players[play["other"]]
		words["line"] += ", with #%d %s of %s" % [other.number, other.last_name, sim._teams[1 - int(play["side"])].id]
	words["facts"] = [[str(play.get("minutes", 5)), "MINUTES"], _when(sim, play)]
	return words


## The clock at that moment, as the score graphic shows it.
static func _when(sim: MatchDirector, play: Dictionary) -> Array:
	if not play.has("period") or not play.has("time"):
		return [BugState.clock_text(sim.clock, false), period_name(sim, sim.period)]
	var length := float(sim._rules["overtime_minutes" if int(play["period"]) > int(sim._rules["periods"]) else "period_minutes"]) * 60.0
	return [BugState.clock_text(length - float(play["time"]), false), period_name(sim, play["period"])]


# --- Quiet moments ---

## A skater's season and his game so far.
static func player(sim: MatchDirector, who: Player, side: int, so_far: Dictionary) -> Dictionary:
	var words := _person("player", who, side)
	var own: Dictionary = so_far["players"].get(who.id, {})
	var g := int(own.get("g", 0))
	var a := int(own.get("a", 0))
	words["tag"] = "PLAYOFF STATS" if is_playoff(sim) else "SEASON STATS"
	var parts: Array[String] = []
	var letters: Array[String] = []
	for entry: Array in [[g, "goal"], [a, "assist"], [int(own.get("s", 0)), "shot"]]:
		if entry[0] > 0:
			parts.append("%d %s" % [entry[0], _many(entry[1], entry[0]).to_lower()])
			letters.append("%d %s" % [entry[0], entry[1].left(1).to_upper()])
	words["line"] = "%s  •  Tonight: %s" % [who.position, ", ".join(parts)] if not parts.is_empty() else POSITIONS[who.position]
	words["brief"] = "Tonight: " + ", ".join(letters) if not parts.is_empty() else words["line"]
	g += total(sim, who, "g")
	a += total(sim, who, "a")
	words["facts"] = [[str(g), _many("GOAL", g)], [str(a), _many("ASSIST", a)], [str(g + a), _many("POINT", g + a)]]
	return words


static func goalie(sim: MatchDirector, who: Player, side: int, so_far: Dictionary) -> Dictionary:
	var words := _person("goalie", who, side)
	var own: Dictionary = so_far["players"].get(who.id, {})
	var saves := int(own.get("sv", 0))
	var against := int(own.get("ga", 0))
	words["tag"] = "IN GOAL TONIGHT"
	words["line"] = POSITIONS["G"]
	words["brief"] = words["line"]
	var totals: Dictionary = who.playoff_stats if is_playoff(sim) else who.stats
	var before := int(totals.get("sv", 0)) + int(totals.get("ga", 0))
	if before > 0:
		words["line"] = "%s: %s save percentage, %d %s" % ["Playoffs" if is_playoff(sim) else "Season", _share(int(totals.get("sv", 0)), before), int(totals.get("w", 0)), _many("WIN", int(totals.get("w", 0))).to_lower()]
		words["brief"] = "%s: %s, %d %s" % ["Playoffs" if is_playoff(sim) else "Season", _share(int(totals.get("sv", 0)), before), int(totals.get("w", 0)), _many("WIN", int(totals.get("w", 0))).to_lower()]
	words["facts"] = [[str(saves), _many("SAVE", saves)], [str(saves + against), _many("SHOT", saves + against)], [_share(saves, saves + against), "SAVE %"]]
	return words


## Before the game. `shown` comes from Networks.plan().
static func matchup(home: Team, away: Team, shown := {}) -> Dictionary:
	var words := {"kind": "matchup", "side": -1, "tag": "TONIGHT", "line": "Live from " + home.city, "big": ["", ""], "rows": []}
	if shown.has("round"):
		words["tag"] = Networks.round_text(shown).to_upper()
		if int(shown["best_of"]) > 1:
			words["line"] = "Game %d  •  %s" % [shown["game"], Networks.series_text(shown)]
	if home.games_played() > 0 and away.games_played() > 0:
		words["big"] = [home.record_text(), away.record_text()]
		words["rows"] = [[_average(away, "gf"), "GOALS PER GAME", _average(home, "gf")], [_average(away, "ga"), "GOALS AGAINST", _average(home, "ga")]]
	return words


## The end of a period or of the game.
static func summary(sim: MatchDirector, so_far: Dictionary, shown := {}) -> Dictionary:
	var words := {"kind": "summary", "side": -1, "tag": "", "line": "", "big": [str(sim.goals[0]), str(sim.goals[1])], "rows": []}
	if sim.is_finished():
		words["side"] = sim.result.winner()
		words["tag"] = {"OT": "FINAL IN OVERTIME", "SO": "FINAL IN A SHOOTOUT"}.get(sim.result.decided_in, "FINAL")
		if sim.result.winner() >= 0:
			words["line"] = Networks.series_text(shown, sim._teams[sim.result.winner()])
	else:
		words["tag"] = "END OF " + ("OVERTIME" if sim.is_overtime() else period_name(sim, sim.period) + " PERIOD")
	var plays: Array[String] = []
	for side in 2:
		plays.append("%d/%d" % [so_far["ppg"][side], so_far["pp"][side]])
	words["rows"] = [[str(sim.shots[1]), "SHOTS", str(sim.shots[0])], [plays[1], "POWER PLAY", plays[0]]]
	return words


## Somebody worth a line at a stoppage, or nothing. `turn` changes from one to the next, and `seen` holds the ids of
## those who had theirs. The same moment of the same game always gives the same answer.
static func someone(sim: MatchDirector, so_far: Dictionary, turn: int, seen: Dictionary) -> Dictionary:
	var best := {}
	var most := 0.0
	for side in 2:
		for who: Player in sim.dressed[side]:
			if seen.has(who.id) or sim.is_hurt(who.id) or sim.is_boxed(who.id):
				continue
			var own: Dictionary = so_far["players"].get(who.id, {})
			var worth := 0.0
			if who.is_goalie():
				# Goalies need some work first, and it's their turn every other time.
				if int(own.get("sv", 0)) >= 8 and turn % 2 == 1 and so_far["goalies"][side] == who.id:
					worth = 10.0 + float(own["sv"]) / (float(own["sv"]) + float(own.get("ga", 0)))
			elif not own.is_empty():
				worth = float(own.get("g", 0)) * 3.0 + float(own.get("a", 0)) * 2.0 + float(own.get("s", 0)) * 0.6 + float(who.points()) * 0.02
				if worth < 1.8:
					worth = 0.0
			if worth > most:
				most = worth
				best = goalie(sim, who, side, so_far) if who.is_goalie() else player(sim, who, side, so_far)
				best["id"] = who.id
	return best


# --- Counting ---

## What has happened so far tonight: { players (id -> { g, a, s, sv, ga }), goalies (per side, the one in the net),
## pp, ppg (per side: power plays and goals on them) }. The result knows all of this too, but also what comes later.
static func so_far(sim: MatchDirector) -> Dictionary:
	var players := {}
	var goalies: Array[int] = [0, 0]
	var pp: Array[int] = [0, 0]
	var ppg: Array[int] = [0, 0]
	# When each minor that leaves a team short is over, as [time, player], by side.
	var minors: Array[Array] = [[], []]
	var add := func(id: int, key: String) -> void:
		var own: Dictionary = players.get_or_add(id, {})
		own[key] = int(own.get(key, 0)) + 1
	var moments := sim._moments
	# While play is stopped, the latest moment has been shown too.
	var known := moments.size() if sim.is_finished() else mini(sim._next + (0 if sim.phase == MatchDirector.Phase.PLAY else 1), moments.size())
	var regulation := int(sim._rules["periods"])
	for i in known:
		var moment := moments[i]
		var now := float(moment["time"])
		for before in range(1, int(moment["period"])):
			now += float(sim._rules["overtime_minutes" if before > regulation else "period_minutes"]) * 60.0
		for list in minors:
			while not list.is_empty() and list[0][0] <= now:
				list.pop_front()
		for play: Dictionary in moment["plays"]:
			var side: int = play["side"]
			match play["play"]:
				"change":
					goalies[side] = play["goalie"]
				"shot":
					if play["result"] in ["save", "goal"]:
						add.call(play["player"], "s")
						if goalies[1 - side] != 0:
							add.call(goalies[1 - side], "sv" if play["result"] == "save" else "ga")
				"goal":
					add.call(play["player"], "g")
					for id: int in play["assists"]:
						add.call(id, "a")
					if play["strength"] == "PP":
						ppg[side] += 1
						_let_out(minors[1 - side], now)
				"penalty":
					if play.has("other"):
						continue
					var halves := int(play["minutes"]) / 2
					var from := now
					for half in halves:
						from += 120.0
						minors[side].append([from, play["player"]])
					minors[side].sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
					if minors[side].size() > minors[1 - side].size():
						pp[1 - side] += halves
	return {"players": players, "goalies": goalies, "pp": pp, "ppg": ppg}


## A power play goal ends the first minor, and the rest of a double one starts at once.
static func _let_out(minors: Array, now: float) -> void:
	if minors.is_empty():
		return
	var first: Array = minors.pop_front()
	for other: Array in minors:
		if other[1] == first[1]:
			other[0] -= first[0] - now


# --- Words ---

static func _person(kind: String, who: Player, side: int) -> Dictionary:
	return {"kind": kind, "side": side, "tag": "", "note": "", "number": who.number, "name": who.full_name(), "first": who.first_name, "last": who.last_name,
		"short": "%s. %s" % [who.first_name.left(1), who.last_name] if who.first_name != "" else who.last_name, "line": "", "facts": []}


static func is_playoff(sim: MatchDirector) -> bool:
	return bool(sim._rules.get("endless_overtime", false))


## What he had before this game.
static func total(sim: MatchDirector, who: Player, key: String) -> int:
	return int((who.playoff_stats if is_playoff(sim) else who.stats).get(key, 0))


static func period_name(sim: MatchDirector, number: int) -> String:
	var extra := number - int(sim._rules["periods"])
	if extra > 0:
		return "OT" if extra == 1 else "%dOT" % extra
	return ORDINALS[number - 1] if number <= ORDINALS.size() else "%dTH" % number


static func _many(word: String, number: int) -> String:
	return word if number == 1 else word + "S"


static func _average(team: Team, key: String) -> String:
	return "%.2f" % (float(team.count(key)) / maxi(team.games_played(), 1))


## Such as .915, or 1.000.
static func _share(part: int, whole: int) -> String:
	return ("%.3f" % (float(part) / maxi(whole, 1))).trim_prefix("0")
