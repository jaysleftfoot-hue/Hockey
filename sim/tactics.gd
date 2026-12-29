class_name Tactics
extends RefCounted
## How a coach wants his team to play. Every choice gains something and costs something, and how much depends on his
## own players and on how the other team plays, so none is best for every roster. meet() turns the choices of both teams
## into the numbers GameSim uses. Systems shows the same choices on the ice in the 3D match.
##
## Team.tactics holds what the GM has decided. Everything else is up to the coach, see suggest().

## The choices, the first being the neutral one, with a line for the tactics screen.
const OPTIONS := {
	"forecheck": {
		"balanced": "One forward chases, two wait behind him. Safe anywhere.",
		"aggressive": "Two forwards go deep. Wins pucks from slow defensemen, but allows odd-man rushes and tires legs.",
		"trap": "A wall in the middle. Stops teams that carry the puck in, but not those who shoot it in and chase.",
	},
	"backcheck": {
		"balanced": "The nearest forward comes back hard.",
		"hard": "All three race back. Fewer odd-man rushes against, but tired legs and fewer of our own.",
		"high": "One forward stays up the ice. More rushes for us, and for them.",
	},
	"defense": {
		"balanced": "Everyone guards his own area, the slot first.",
		"pressure": "Stay on your man. More turnovers for fast teams, but a lost man is alone in front.",
		"collapse": "Pack the slot and block shots. More shots against, from further out.",
	},
	"breakout": {
		"balanced": "Up the boards, one step at a time.",
		"stretch": "Long passes to a forward at their blue line. Beats a hard forecheck, but a trap picks them off.",
		"safe": "High off the glass. Few bad mistakes, but the puck often comes straight back.",
	},
	"attack": {
		"balanced": "Take what they give us.",
		"rush": "Carry it in with speed. More odd-man rushes, more turnovers. Hard against a trap.",
		"cycle": "Shoot it in and work the corners. Beats a trap and wears them down, if we're strong enough.",
		"points": "Feed the defensemen, with bodies in front. More rebounds, but needs good shots from the blue line.",
	},
	"offense": {
		"balanced": "Shoot when it's there.",
		"shoot": "Get pucks on net from anywhere. More shots, from worse places.",
		"patient": "Hold on for a better look. Fewer shots, from better places, and more turnovers.",
	},
	"power_play": {
		"umbrella": "Three up high for one-timers. Needs good shots. A diamond takes it away.",
		"overload": "Four on one side, working it low. Needs good hands. A box handles it.",
		"spread": "One up top, three across, one in front. The best chances, and the most pucks lost.",
	},
	"penalty_kill": {
		"box": "Two high, two low. Solid, but gives up shots from the top.",
		"diamond": "One high, two on the sides, one low. Covers the shooters, but not the corners.",
		"pressure": "Chase the puck everywhere. More cleared, but better chances when it fails.",
	},
	"ice_time": {
		"balanced": "Better lines play more.",
		"stars": "Lean on the top lines, who will tire.",
		"roll": "Use all four lines and keep them fresh.",
	},
	"match_lines": {
		"no": "Send out whoever is next.",
		"yes": "At home, send the checkers out against their top line.",
	},
	"pull_goalie": {
		"normal": "In the last two minutes when a goal behind.",
		"early": "A minute sooner.",
		"late": "Only in the last minute.",
	},
	"adjust": {
		"no": "The same plan all night.",
		"yes": "Late in the game: chase when we're behind, protect the middle when we lead.",
	},
}
## How ice time is shared between the lines and the pairs.
const LINE_SHARE := {"balanced": [0.285, 0.262, 0.237, 0.216], "stars": [0.32, 0.28, 0.22, 0.18], "roll": [0.26, 0.255, 0.245, 0.24]}
const PAIR_SHARE := {"balanced": [0.35, 0.335, 0.315], "stars": [0.385, 0.34, 0.275], "roll": [0.335, 0.335, 0.33]}

## Where shots come from, in the order of GameSim.SHOT_KINDS, at even strength and on a power play.
const EVEN_SHARES: Array[float] = [0.32, 0.35, 0.23, 0.10]
const POINT_SHARES: Array[float] = [0.45, 0.27, 0.17, 0.11]
const CYCLE_SHARES: Array[float] = [0.29, 0.32, 0.25, 0.14]
const POWER_SHARES := {
	"": [0.26, 0.34, 0.27, 0.13], "umbrella": [0.34, 0.35, 0.20, 0.11], "overload": [0.19, 0.33, 0.33, 0.15], "spread": [0.22, 0.30, 0.31, 0.17],
}
## The most penalties a style can bring, compared with the usual. GameSim starts from this many and leaves some out.
const MOST_FOULS := 1.15
## Rating points that make a clear difference between two groups of players.
const CLEAR := 8.0
## How much a coach's own taste counts beside what suits his players. This is what makes coaches differ.
const TASTE := 0.42
## How a team protects a lead, and how it chases a game, when the coach adjusts.
const PROTECT := {"forecheck": "trap", "backcheck": "hard", "breakout": "safe"}
const CHASE := {"forecheck": "aggressive", "offense": "shoot"}


## What a team is like, next to other groups of players, and what it has been told to do.
class Book:
	var id := ""
	## Sets the coach's taste, and how much he follows it.
	var coach := 0
	var stubbornness := 1.0
	## The plan for the night, and what counts at this moment.
	var plan := {}
	var now := {}
	## 1 while protecting a lead, -1 while chasing the game.
	var mood := 0
	## Averages, corrected for what is usual at each position. "f" is for forwards and "d" for defensemen.
	var legs_f := 60.0
	var legs_d := 60.0
	var hands_f := 60.0
	var hands_d := 60.0
	var size_f := 60.0
	var size_d := 60.0
	var shot_f := 60.0
	var shot_d := 60.0
	var guard_d := 60.0
	## From -1 to 1: how much the forwards like it in front of the net.
	var net := 0.0
	## The special teams units.
	var power_shot := 60.0
	var power_hands := 60.0
	var kill_legs := 60.0
	var kill_guard := 60.0
	var ice_time := "balanced"
	## How the plan changes the number of penalties and how fast legs go.
	var fouls := 1.0
	var tire := 1.0
	## What applies while this team has the puck. Set by meet().
	var edge := Edge.new()
	## The edges for "even", "power" and "kill", kept until one of the teams changes its plan.
	var edges := {}


## What two plans do to the team with the puck, as multipliers. GameSim applies them.
class Edge:
	var breakout := 1.0
	## How often a failed breakout is a gift right in front of our own net.
	var gift := 1.0
	var entry := 1.0
	## How often the puck is carried in instead of shot in.
	var control := 1.0
	## How often carrying it in becomes an odd-man rush.
	var rush := 1.0
	## Winning the puck back after shooting it in.
	var dump := 1.0
	var attempts := 1.0
	var quality := 1.0
	## How good shots from the blue line are.
	var point := 1.0
	var losses := 1.0
	var blocked := 1.0
	var rebound := 1.0
	var shares: Array = EVEN_SHARES


# --- Choices ---

## A complete set of choices. Anything missing or unknown becomes the neutral choice.
static func complete(chosen: Dictionary) -> Dictionary:
	var result := {}
	for topic: String in OPTIONS:
		result[topic] = str(chosen[topic]) if is_set(chosen, topic) else (OPTIONS[topic] as Dictionary).keys()[0]
	return result


## Whether the GM has decided this himself.
static func is_set(chosen: Dictionary, topic: String) -> bool:
	return chosen.has(topic) and (OPTIONS[topic] as Dictionary).has(str(chosen[topic]))


## What a team does against another one: the GM's choices, and the coach's for the rest.
static func plan_for(us: Team, them: Team = null) -> Dictionary:
	return _plan(us, read_team(us, us.lineup()), read_team(them, them.lineup()) if them else null, them)


## What a computer coach picks: whatever suits his players, and stops the other team if he knows who it is.
static func suggest(team: Team, against: Team = null) -> Dictionary:
	return _suggest(read_team(team, team.lineup()), read_team(against, against.lineup()) if against else null, against)


static func _plan(us: Team, book: Book, other: Book, them: Team) -> Dictionary:
	for topic: String in OPTIONS:
		if not is_set(us.tactics, topic):
			return complete(_suggest(book, other, them).merged(us.tactics, true))
	return complete(us.tactics)


## Reads both teams before a game and makes their plans.
static func get_ready(sides: Array[GameSim.Bench], lineups: Array[Dictionary]) -> void:
	for i in 2:
		sides[i].book = read_team(sides[i].team, lineups[i])
	for i in 2:
		var side := sides[i]
		side.book.plan = _plan(side.team, side.book, sides[1 - i].book, sides[1 - i].team)
		side.choices = side.book.plan
		_play_as(side.book, 0)


static func read_team(team: Team, lineup: Dictionary) -> Book:
	var book := Book.new()
	book.id = team.id
	book.coach = hash(team.coach.name if team.coach else team.id)
	book.stubbornness = team.coach.stubbornness() if team.coach else 1.0
	var forwards: Array[Player] = []
	var defenders: Array[Player] = []
	for unit: Array in lineup["forwards"]:
		for player: Player in unit:
			if player:
				forwards.append(player)
	for unit: Array in lineup["defense"]:
		for player: Player in unit:
			if player:
				defenders.append(player)
	if forwards.is_empty() or defenders.is_empty():
		return book
	var f := _averages(forwards)
	var d := _averages(defenders)
	book.legs_f = f["skating"]
	book.hands_f = (f["passing"] + f["puck_handling"]) / 2.0
	book.size_f = f["checking"] + 4.0
	book.shot_f = f["shooting"]
	book.legs_d = d["skating"]
	book.hands_d = (d["passing"] + d["puck_handling"]) / 2.0 + 2.5
	book.size_d = d["checking"] - 4.0
	book.shot_d = d["shooting"] + 8.0
	book.guard_d = d["defense"] - 5.0
	for player in forwards:
		book.net += player.tendency("net") / forwards.size()
	# The first eight forwards by skill make up most of the power play, and the pairs in front the kill.
	book.power_shot = (book.shot_f + book.shot_d) / 2.0
	book.power_hands = (book.hands_f * 2.0 + book.hands_d) / 3.0
	book.kill_legs = (book.legs_f + book.legs_d) / 2.0
	book.kill_guard = book.guard_d
	book.ice_time = _share_ice(team)
	return book


static func _averages(players: Array[Player]) -> Dictionary:
	var totals := {"skating": 0.0, "shooting": 0.0, "passing": 0.0, "puck_handling": 0.0, "checking": 0.0, "defense": 0.0}
	for player in players:
		for key: String in totals:
			totals[key] += float(player.ratings.get(key, 50))
	for key: String in totals:
		totals[key] /= players.size()
	return totals


## How clearly one group is better than another, around -1 to 1.
static func _over(ours: float, theirs: float) -> float:
	return clampf((ours - theirs) / CLEAR, -1.5, 1.5)


## Picks the choice with the most points in every topic. The points follow what meet() does with it.
static func _suggest(us: Book, them: Book, other: Team) -> Dictionary:
	var theirs := {}
	if them:
		theirs = complete(_suggest(them, null, null).merged(other.tactics, true))
	else:
		# An opponent about as good as we are, without any style of his own.
		them = Book.new()
		var middle := (us.legs_f + us.legs_d + us.hands_f + us.hands_d + us.size_f + us.size_d + us.shot_f + us.shot_d + us.guard_d) / 9.0
		for key: String in ["legs_f", "legs_d", "hands_f", "hands_d", "size_f", "size_d", "shot_f", "shot_d", "guard_d", "power_shot", "power_hands", "kill_legs", "kill_guard"]:
			them.set(key, middle)
		theirs = complete({})
	var chase := _over(us.legs_f * 0.6 + us.size_f * 0.4, them.hands_d * 0.7 + them.legs_d * 0.3)
	var speed := _over(us.legs_f, them.legs_d)
	var danger := _over(them.legs_f, us.legs_d)
	var skill := _over(us.hands_f, them.guard_d)
	var muscle := _over(us.size_f * 0.6 + us.legs_f * 0.4, them.size_d * 0.5 + them.hands_d * 0.5)
	var bombs := _over(us.shot_d, them.shot_f)
	var cover := _over(us.legs_d, them.hands_f)
	var one_timers := _over(us.power_shot, us.power_hands)
	var hunters := _over(us.kill_legs, them.power_hands)
	var is_rush: bool = theirs["attack"] == "rush"
	var is_cycle: bool = theirs["attack"] == "cycle"
	var points := {
		"forecheck": {"balanced": 0.12, "aggressive": chase * 0.7 - danger * 0.4 - (0.3 if theirs["breakout"] == "stretch" else 0.0), "trap": -0.2 - chase * 0.5 + danger * 0.4 + (0.45 if is_rush else 0.0) - (0.4 if is_cycle else 0.0) + (0.25 if theirs["breakout"] == "stretch" else 0.0)},
		"backcheck": {"balanced": 0.15, "hard": danger * 0.8 + (0.3 if is_rush else 0.0) - speed * 0.2, "high": speed * 0.8 - danger * 0.3 - (0.3 if is_rush else 0.0)},
		"defense": {"balanced": 0.12, "pressure": cover * 0.8 - 0.12 + (0.2 if theirs["attack"] == "points" else 0.0) - (0.2 if is_cycle else 0.0), "collapse": 0.08 - cover * 0.6 - (0.35 if theirs["attack"] == "points" else 0.0)},
		"breakout": {"balanced": 0.15, "stretch": 0.12 + speed * 0.6 + (0.4 if theirs["forecheck"] == "aggressive" else 0.0) - (0.6 if theirs["forecheck"] == "trap" else 0.0), "safe": 0.08 - _over(us.hands_d, them.legs_f) * 0.7 + (0.2 if theirs["forecheck"] == "aggressive" else 0.0) - (0.2 if theirs["forecheck"] == "trap" else 0.0)},
		"attack": {"balanced": 0.18, "rush": 0.16 + speed * 0.5 + skill * 0.5 - (0.6 if theirs["forecheck"] == "trap" else 0.0), "cycle": muscle * 0.75 + (0.3 if theirs["forecheck"] == "trap" else 0.0) + (0.15 if theirs["defense"] == "pressure" else 0.0), "points": bombs * 0.8 - 0.14 + us.net * 0.5 + (0.25 if theirs["defense"] == "collapse" else 0.0) - (0.25 if theirs["defense"] == "pressure" else 0.0)},
		"offense": {"balanced": 0.12, "shoot": _over(us.shot_f, us.hands_f) * 0.6, "patient": _over(us.hands_f, us.shot_f) * 0.6},
		"power_play": {"umbrella": 0.05 + one_timers * 0.8, "overload": 0.05 - one_timers * 0.8, "spread": 0.2 + us.net * 0.8},
		"penalty_kill": {"box": 0.12, "diamond": -hunters * 0.2 + 0.05, "pressure": hunters * 0.7},
		"pull_goalie": {"normal": 0.2, "early": 0.08, "late": -0.05},
		"match_lines": {"no": 0.0, "yes": 0.1},
		"adjust": {"no": 0.0, "yes": 0.25},
	}
	match theirs["power_play"]:
		"umbrella": points["penalty_kill"]["diamond"] += 0.3
		"overload": points["penalty_kill"]["box"] += 0.3
	var result := {}
	for topic: String in points:
		var best := -INF
		for choice: String in points[topic]:
			var value: float = points[topic][choice] + TASTE * us.stubbornness * _taste(us.coach, choice, topic)
			if value > best:
				best = value
				result[topic] = choice
	result["ice_time"] = us.ice_time
	return result


## What a coach likes, from -0.5 to 0.5. Always the same for the same coach.
static func _taste(coach: int, choice: String, topic: String) -> float:
	return float(hash(Vector3i(coach, choice.hash(), topic.hash())) % 1000) / 1000.0 - 0.5


static func _share_ice(team: Team) -> String:
	var lines: Array[float] = []
	for i: int in [0, 2]:
		var total := 0.0
		for position: String in ["C", "LW", "RW"]:
			var depth := team.depth(position)
			total += depth[i].overall() if i < depth.size() else 40
		lines.append(total / 3.0)
	if lines[0] - lines[1] > 12.0:
		return "stars"
	return "roll" if lines[0] - lines[1] < 7.0 else "balanced"


# --- During a game ---

## Coaches who adjust do so in the last period. Returns whether anyone changed his mind.
static func react(sides: Array[GameSim.Bench], goals: Array[int], left: float) -> bool:
	var changed := false
	for i in 2:
		var book := sides[i].book
		var lead := goals[i] - goals[1 - i]
		var mood := 0
		if book.plan["adjust"] == "yes":
			if lead < 0 and lead > -3 and left < (600.0 if lead == -1 else 900.0):
				mood = -1
			elif lead > 0 and left < (420.0 if lead == 1 else 780.0):
				mood = 1
		if mood != book.mood:
			_play_as(book, mood)
			changed = true
	if changed:
		for side in sides:
			side.book.edges.clear()
	return changed


static func _play_as(book: Book, mood: int) -> void:
	book.mood = mood
	book.now = book.plan
	if mood != 0:
		book.now = book.plan.merged(PROTECT if mood > 0 else CHASE, true)
	book.fouls = 1.0
	book.tire = 1.0
	match book.now["forecheck"]:
		"aggressive":
			book.fouls *= 1.07
			book.tire *= 1.10
		"trap":
			book.tire *= 0.96
	match book.now["backcheck"]:
		"hard":
			book.tire *= 1.07
		"high":
			book.tire *= 0.95
	match book.now["defense"]:
		"pressure":
			book.fouls *= 1.05
			book.tire *= 1.05
	if book.now["attack"] == "cycle":
		book.tire *= 1.03


## Works out again what both plans do to each other. Needed when either changes, or when the number of skaters does.
static func meet(sides: Array[GameSim.Bench]) -> void:
	for i in 2:
		var us := sides[i]
		var them := sides[1 - i]
		var kind := ""
		if us.mode == "5 even" and them.mode == "5 even":
			kind = "even"
		elif us.mode.ends_with("power") and not us.goalie_out and not them.goalie_out:
			kind = "power"
		elif us.mode.ends_with("kill"):
			kind = "kill"
		if us.book.edges.has(kind):
			us.book.edge = us.book.edges[kind]
			continue
		match kind:
			"even":
				us.book.edge = _even(us.book, them.book)
			"power":
				us.book.edge = _power_play(us.book, them.book)
			"kill":
				us.book.edge = _short_handed(us.book)
			_:
				us.book.edge = Edge.new()
				if us.ice.size() < 5 or us.goalie_out:
					us.book.edge.shares = POWER_SHARES[""]
				continue
		us.book.edges[kind] = us.book.edge

## Five against five. `us` has the puck.
static func _even(us: Book, them: Book) -> Edge:
	var edge := Edge.new()
	var ours := us.now
	var theirs := them.now
	var speed := _over(us.legs_f, them.legs_d)
	var skill := _over(us.hands_f, them.guard_d)

	# Getting out of our end.
	match theirs["forecheck"]:
		"aggressive":
			var chase := _over(them.legs_f * 0.6 + them.size_f * 0.4, us.hands_d * 0.7 + us.legs_d * 0.3)
			edge.breakout *= 0.908 - 0.11 * chase
			edge.gift *= 1.05
			edge.entry *= 1.04
			edge.rush *= 1.25 + 0.25 * speed
		"trap":
			edge.breakout *= 1.095
			edge.entry *= 0.97
			edge.control *= 0.88
			edge.rush *= 0.85
	match ours["breakout"]:
		"stretch":
			edge.breakout *= 0.955
			edge.gift *= 1.1
			edge.entry *= 1.05 + 0.03 * speed
			edge.rush *= 1.15 + 0.15 * speed
			if theirs["forecheck"] == "aggressive":
				edge.breakout *= 1.03
				edge.rush *= 1.12
			elif theirs["forecheck"] == "trap":
				edge.entry *= 0.93
		"safe":
			edge.gift *= 0.35
			edge.entry *= 0.985
			edge.control *= 0.9
			if theirs["forecheck"] == "aggressive":
				edge.breakout *= 1.03

	# Through the middle and into theirs.
	match theirs["backcheck"]:
		"hard":
			edge.rush *= 0.62
			edge.entry *= 0.985
		"high":
			edge.rush *= 1.32
			edge.attempts *= 1.015
	match ours["backcheck"]:
		"hard":
			edge.rush *= 0.86
		"high":
			edge.rush *= 1.32 + 0.2 * speed
			edge.breakout *= 1.01
	match ours["attack"]:
		"rush":
			edge.control *= 1.28
			edge.rush *= 1.22 + 0.25 * speed
			edge.losses *= 1.15 - 0.06 * skill
			edge.attempts *= 0.97
			if theirs["forecheck"] == "trap":
				edge.entry *= 0.94
		"cycle":
			var muscle := _over(us.size_f * 0.6 + us.legs_f * 0.4, them.size_d * 0.5 + them.hands_d * 0.5)
			edge.control *= 0.62
			edge.entry *= 1.05
			edge.dump *= 1.17 + 0.2 * muscle
			edge.losses *= 0.95 - 0.04 * muscle
			edge.rush *= 0.85
			edge.shares = CYCLE_SHARES
			if theirs["forecheck"] == "trap":
				edge.dump *= 1.12
				edge.entry *= 1.03
			if theirs["defense"] == "pressure":
				edge.quality *= 1.02
		"points":
			edge.shares = POINT_SHARES
			edge.point *= 1.42 + 0.22 * _over(us.shot_d, them.shot_f) + 0.25 * us.net
			edge.rebound *= 1.2
			edge.attempts *= 1.04
			if theirs["defense"] == "pressure":
				edge.attempts *= 0.95
				edge.losses *= 1.06
			elif theirs["defense"] == "collapse":
				edge.attempts *= 1.05

	# In their end.
	match theirs["defense"]:
		"pressure":
			var cover := _over(them.legs_d, us.hands_f)
			edge.attempts *= 0.95
			edge.losses *= 1.06 + 0.06 * cover
			edge.quality *= 1.055 - 0.02 * cover
		"collapse":
			edge.attempts *= 1.07
			edge.quality *= 0.96
			edge.blocked *= 1.12
	match ours["offense"]:
		"shoot":
			edge.attempts *= 1.12
			edge.quality *= 0.915
			edge.rebound *= 1.08
			if theirs["defense"] == "collapse":
				edge.blocked *= 1.06
		"patient":
			edge.attempts *= 0.90
			edge.quality *= 1.10 + 0.02 * skill
			edge.losses *= 1.03 - 0.03 * skill
	return edge


## A power play against a penalty kill.
static func _power_play(us: Book, them: Book) -> Edge:
	var edge := Edge.new()
	var shape: String = us.now["power_play"]
	var kill: String = them.now["penalty_kill"]
	edge.shares = POWER_SHARES[shape]
	match shape:
		"umbrella":
			var shot := _over(us.power_shot, them.kill_guard)
			edge.point *= 1.46 + 0.15 * shot
			edge.attempts *= 1.05
			edge.quality *= {"box": 1.05, "diamond": 0.94, "pressure": 1.0}[kill]
		"overload":
			var hands := _over(us.power_hands, them.kill_guard)
			edge.losses *= 0.96 - 0.05 * hands
			edge.quality *= {"box": 0.95, "diamond": 1.06, "pressure": 0.98}[kill] + 0.03 * hands
		"spread":
			edge.losses *= 1.12
			edge.quality *= {"box": 1.02, "diamond": 1.0, "pressure": 1.03}[kill] + 0.06 * us.net
	if kill == "pressure":
		var hunters := _over(them.kill_legs, us.power_hands)
		edge.losses *= 1.22 + 0.12 * hunters
		edge.breakout *= 0.98
		edge.quality *= 1.09 - 0.04 * hunters
	return edge


static func _short_handed(us: Book) -> Edge:
	var edge := Edge.new()
	if us.now["penalty_kill"] == "pressure":
		edge.rush *= 1.3
	return edge
